import Foundation
import SwiftUI

/// Run status written by the Morning News service (`RunStatus` in its `app/morning.py`).
enum MorningRunStatus: String {
    case idle
    case running
    case done
    case failed
}

/// One reading of the Morning News progress file, as the island shows it.
struct MorningProgress: Equatable {
    enum State: Equatable {
        case running
        case done
        case failed
    }

    var state: State
    /// 0–1.
    var fraction: Double
    var step: String?
    var stepNumber: Int?
    var stepsTotal: Int
    var phase: String?
    var total: Int
    var processed: Int
    var etaSeconds: Int?
    var updatedAt: Date?

    var color: Color {
        switch state {
        case .running: return Color(red: 0.3, green: 0.68, blue: 1.0)
        case .done: return .green
        case .failed: return .orange
        }
    }

    var percentText: String { "\(Int((fraction * 100).rounded()))%" }

    /// "Step 2/3 · Outages · analyzing · 3/10", or the outcome once the run is over.
    var detail: String {
        switch state {
        case .done: return tr("Done", "Готово")
        case .failed: return tr("Finished with errors", "Завершено с ошибками")
        case .running: break
        }
        var parts: [String] = []
        if let stepNumber, stepsTotal > 0 { parts.append(tr("Step \(stepNumber)/\(stepsTotal)", "Шаг \(stepNumber)/\(stepsTotal)")) }
        if let step { parts.append(Self.stepTitle(step)) }
        if let phase { parts.append(Self.phaseTitle(phase)) }
        if total > 0 { parts.append("\(processed)/\(total)") }
        return parts.joined(separator: " · ")
    }

    var etaText: String? {
        guard state == .running, let etaSeconds, etaSeconds > 0 else { return nil }
        if etaSeconds < 60 { return tr("~\(etaSeconds) s", "~\(etaSeconds) с") }
        let minutes = Int((Double(etaSeconds) / 60).rounded())
        return tr("~\(minutes) min", "~\(minutes) мин")
    }

    private static func stepTitle(_ step: String) -> String {
        switch step {
        case "digest": return tr("News", "Новости")
        case "outages": return tr("Outages", "Отключения")
        case "chats": return tr("Chats", "Чаты")
        default: return step
        }
    }

    private static func phaseTitle(_ phase: String) -> String {
        switch phase {
        case "collecting", "reading": return tr("reading", "чтение")
        case "dedup": return tr("removing duplicates", "удаление дублей")
        case "filtering": return tr("filtering", "фильтрация")
        case "analyzing": return tr("analyzing", "анализ")
        case "map": return tr("going through topics", "разбор тем")
        case "reduce": return tr("summing up", "сводка")
        case "done": return tr("finishing", "завершение")
        default: return phase
        }
    }
}

/// Follows the progress file the Morning News service rewrites every second while its morning run is going.
/// The service announces a run through the webhook (`WebhookServer`); from then on the file is read once a
/// second until the run ends. It sits in a Docker bind mount, where file system events are not reliable,
/// so the rest of the time its modification date is only looked at now and then, in case a call was missed.
@MainActor
final class MorningProgressStore: ObservableObject {
    static let shared = MorningProgressStore()

    /// Nil while nothing runs (or no file is set up).
    @Published private(set) var progress: MorningProgress?

    private static let runningPollInterval: TimeInterval = 1
    private static let idlePollInterval: TimeInterval = 30
    /// After the webhook the file is read every second for this long even before it says "running".
    private static let startGrace: TimeInterval = 30
    /// A run whose file was not rewritten for this long is taken as dead (service stopped mid-run).
    private static let staleAfter: TimeInterval = 20
    /// How long the finished bar stays up.
    private static let finishedLinger: TimeInterval = 4

    private var timer: Timer?
    private var pollInterval: TimeInterval = 0
    private var watchedPath = ""
    private var lastModified: Date?
    /// A run was seen going; only then is its end worth showing.
    private var sawRunning = false
    private var hideWorkItem: DispatchWorkItem?
    /// Fast polling until then, set by the webhook.
    private var fastUntil: Date?

    private static let dateParser = ISO8601DateFormatter()

    func start() {
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.pathMayHaveChanged() }
        }
        pathMayHaveChanged()
    }

    /// Webhook: a run has started. `progressFile` (a path on this Mac) replaces the one set in Settings.
    func runStarted(progressFile: String?) {
        if let progressFile, !progressFile.isEmpty,
           FileManager.default.fileExists(atPath: (progressFile as NSString).expandingTildeInPath) {
            AppSettings.morningProgressPath = progressFile
        }
        pathMayHaveChanged()
        guard !watchedPath.isEmpty else { return }
        fastUntil = Date().addingTimeInterval(Self.startGrace)
        lastModified = nil
        poll()
    }

    private func pathMayHaveChanged() {
        let path = AppSettings.morningProgressPath
        guard path != watchedPath else { return }
        watchedPath = path
        lastModified = nil
        sawRunning = false
        publish(nil)
        guard !path.isEmpty else {
            timer?.invalidate()
            timer = nil
            pollInterval = 0
            return
        }
        poll()
    }

    private func schedulePoll(interval: TimeInterval) {
        guard interval != pollInterval else { return }
        timer?.invalidate()
        pollInterval = interval
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.poll() }
        }
        timer.tolerance = interval / 4
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func poll() {
        // A path written from outside (`defaults write`) posts no change notification in this process.
        guard AppSettings.morningProgressPath == watchedPath else {
            pathMayHaveChanged()
            return
        }
        defer {
            let fast = progress?.state == .running || (fastUntil.map { $0 > Date() } ?? false)
            schedulePoll(interval: fast ? Self.runningPollInterval : Self.idlePollInterval)
        }
        let path = (watchedPath as NSString).expandingTildeInPath
        guard let modified = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date else {
            lastModified = nil
            sawRunning = false
            publish(nil)
            return
        }
        if modified != lastModified {
            lastModified = modified
            apply(Self.read(path))
        } else if let current = progress, current.state == .running, isStale(current.updatedAt ?? modified) {
            sawRunning = false
            publish(nil)
        }
    }

    private func isStale(_ updatedAt: Date) -> Bool {
        Date().timeIntervalSince(updatedAt) > Self.staleAfter
    }

    private func apply(_ file: ProgressFile?) {
        guard let file, let status = MorningRunStatus(rawValue: file.status) else {
            sawRunning = false
            publish(nil)
            return
        }
        let updatedAt = file.updatedAt.flatMap(Self.dateParser.date(from:))
        switch status {
        case .idle:
            sawRunning = false
            publish(nil)
        case .running:
            guard !isStale(updatedAt ?? lastModified ?? Date()) else {
                sawRunning = false
                publish(nil)
                return
            }
            sawRunning = true
            fastUntil = nil
            hideWorkItem?.cancel()
            hideWorkItem = nil
            publish(Self.progress(file, state: .running, updatedAt: updatedAt))
        case .done, .failed:
            // A run that ended before the app looked has nothing left to show.
            guard sawRunning else {
                if hideWorkItem == nil { publish(nil) }
                return
            }
            sawRunning = false
            publish(Self.progress(file, state: status == .done ? .done : .failed, updatedAt: updatedAt))
            let item = DispatchWorkItem { [weak self] in
                MainActor.assumeIsolated {
                    self?.hideWorkItem = nil
                    self?.publish(nil)
                }
            }
            hideWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.finishedLinger, execute: item)
        }
    }

    private func publish(_ value: MorningProgress?) {
        guard progress != value else { return }
        progress = value
    }

    private static func progress(_ file: ProgressFile, state: MorningProgress.State, updatedAt: Date?) -> MorningProgress {
        MorningProgress(
            state: state,
            fraction: state == .running ? min(max((file.percent ?? 0) / 100, 0), 1) : 1,
            step: file.step,
            stepNumber: file.stepNumber,
            stepsTotal: file.stepsTotal ?? 0,
            phase: file.phase,
            total: file.total ?? 0,
            processed: file.processed ?? 0,
            etaSeconds: file.etaSec,
            updatedAt: updatedAt
        )
    }

    private static func read(_ path: String) -> ProgressFile? {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try? decoder.decode(ProgressFile.self, from: data)
    }

    private struct ProgressFile: Decodable {
        let status: String
        let updatedAt: String?
        let percent: Double?
        let step: String?
        let stepNumber: Int?
        let stepsTotal: Int?
        let phase: String?
        let total: Int?
        let processed: Int?
        let etaSec: Int?
    }
}
