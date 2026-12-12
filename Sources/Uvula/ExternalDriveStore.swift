import AppKit

/// Mounted volume that Finder would show an eject button for.
struct ExternalDrive: Identifiable, Equatable {
    let url: URL
    let name: String

    var id: URL { url }
}

/// Tracks ejectable volumes (external disks, card readers, disk images) and ejects them like Finder does.
@MainActor
final class ExternalDriveStore: ObservableObject {
    static let shared = ExternalDriveStore()

    @Published private(set) var drives: [ExternalDrive] = []
    /// Volume being ejected right now.
    @Published private(set) var ejecting: URL?
    /// Last failed eject, keyed by volume, until the next attempt or until the volume goes away.
    @Published private(set) var errors: [URL: String] = [:]

    private static let keys: [URLResourceKey] = [
        .volumeLocalizedNameKey, .volumeIsEjectableKey, .volumeIsRemovableKey,
        .volumeIsInternalKey, .volumeIsLocalKey, .volumeIsBrowsableKey, .volumeIsRootFileSystemKey,
    ]

    private init() {
        let center = NSWorkspace.shared.notificationCenter
        let names: [Notification.Name] = [
            NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification,
        ]
        for name in names {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
        }
        refresh()
    }

    func refresh() {
        let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: Self.keys, options: [.skipHiddenVolumes]
        ) ?? []
        drives = urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(Self.keys)),
                  values.volumeIsLocal == true,
                  values.volumeIsBrowsable != false,
                  values.volumeIsRootFileSystem != true,
                  values.volumeIsEjectable == true || values.volumeIsRemovable == true || values.volumeIsInternal == false
            else { return nil }
            return ExternalDrive(url: url, name: values.volumeLocalizedName ?? url.lastPathComponent)
        }
        let present = Set(drives.map(\.url))
        errors = errors.filter { present.contains($0.key) }
    }

    /// Unmounts the volume and ejects its whole disk, as Finder's eject button does. For the disk set in
    /// Settings the custom command runs first (it may eject the disk itself).
    func eject(_ drive: ExternalDrive) {
        guard ejecting == nil else { return }
        ejecting = drive.url
        errors[drive.url] = nil
        let url = drive.url
        let command = Self.usesCommand(drive) ? AppSettings.ejectCommand : ""
        Task.detached {
            let failure: String?
            do {
                if !command.isEmpty {
                    _ = try await Shell.run("/bin/zsh", ["-c", command])
                }
                let mounted = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? [])
                    .contains { $0.standardizedFileURL.path == url.standardizedFileURL.path }
                if mounted {
                    try NSWorkspace.shared.unmountAndEjectDevice(at: url)
                }
                failure = nil
            } catch {
                failure = Self.plain(error.localizedDescription)
            }
            await MainActor.run {
                let store = ExternalDriveStore.shared
                store.ejecting = nil
                if let failure {
                    store.errors[url] = tr("Couldn't eject: ", "Не удалось извлечь: ") + failure
                }
                store.refresh()
            }
        }
    }

    private static func usesCommand(_ drive: ExternalDrive) -> Bool {
        let volume = AppSettings.ejectVolume
        guard !volume.isEmpty, !AppSettings.ejectCommand.isEmpty else { return false }
        if volume.contains("/") {
            return URL(fileURLWithPath: volume).standardizedFileURL.path == drive.url.standardizedFileURL.path
        }
        return volume == drive.name
    }

    /// Script output with terminal colour codes stripped.
    nonisolated private static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
    }
}
