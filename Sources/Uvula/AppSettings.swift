import Foundation

enum AppSettings {
    static let collapseOnMouseExitKey = "collapseOnMouseExit"
    static let hapticFeedbackKey = "hapticFeedback"
    static let autoCheckUpdatesKey = "autoCheckUpdates"
    static let eventAlertLeadKey = "eventAlertLeadMinutes"
    static let eventAlertTrailKey = "eventAlertTrailMinutes"
    static let eventAlertSoundKey = "eventAlertSound"
    static let lowBatteryAlertKey = "lowBatteryAlert"
    static let lowBatteryThresholdKey = "lowBatteryThresholdPercent"
    static let phoneBatteryEnabledKey = "phoneBatteryEnabled"
    static let phoneBatteryPathKey = "phoneBatteryPath"
    static let ecoFlowEnabledKey = "ecoFlowEnabled"
    static let ecoFlowSerialKey = "ecoFlowSerial"
    static let ecoFlowNameKey = "ecoFlowName"
    static let ecoFlowRegionKey = "ecoFlowRegion"
    static let languageKey = "language"
    static let topRowScaleKey = "topRowScale"
    static let powerSavingKey = "powerSaving"
    static let meetAccountKey = "meetAccountEmail"
    static let islandThemeKey = "islandTheme"
    static let morningProgressPathKey = "morningProgressPath"
    static let webhookPortKey = "webhookPort"
    static let ejectVolumeKey = "ejectCommandVolume"
    static let ejectCommandKey = "ejectCommand"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            collapseOnMouseExitKey: true,
            hapticFeedbackKey: true,
            autoCheckUpdatesKey: true,
            eventAlertLeadKey: 5,
            eventAlertTrailKey: 5,
            eventAlertSoundKey: true,
            lowBatteryAlertKey: true,
            lowBatteryThresholdKey: 20,
            phoneBatteryEnabledKey: false,
            ecoFlowEnabledKey: false,
            ecoFlowRegionKey: EcoFlowClient.Region.europe.rawValue,
            languageKey: AppLanguage.system.rawValue,
            topRowScaleKey: defaultTopRowScale,
            powerSavingKey: false,
            islandThemeKey: IslandTheme.dark.rawValue,
        ])
    }

    /// Google account the Meet link is opened with (empty — the browser's default account).
    static var meetAccount: String {
        (UserDefaults.standard.string(forKey: meetAccountKey) ?? "").trimmingCharacters(in: .whitespaces)
    }

    static func isGoogleMeet(_ url: URL) -> Bool { url.host?.lowercased() == "meet.google.com" }

    static func meetURLWithAccount(_ url: URL) -> URL {
        let account = meetAccount
        guard !account.isEmpty, isGoogleMeet(url), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var items = (parts.queryItems ?? []).filter { $0.name != "authuser" }
        items.append(URLQueryItem(name: "authuser", value: account))
        parts.queryItems = items
        return parts.url ?? url
    }

    static var collapseOnMouseExit: Bool { UserDefaults.standard.bool(forKey: collapseOnMouseExitKey) }
    static var powerSaving: Bool { UserDefaults.standard.bool(forKey: powerSavingKey) }
    static var hapticFeedback: Bool { UserDefaults.standard.bool(forKey: hapticFeedbackKey) }
    static var autoCheckUpdates: Bool { UserDefaults.standard.bool(forKey: autoCheckUpdatesKey) }

    /// How much the expanded island's top row (weather, battery badges, header buttons) is scaled
    /// relative to the notch height.
    static let topRowScaleRange: ClosedRange<Double> = 0.6...1.6
    static let defaultTopRowScale = 1.3

    static var topRowScale: CGFloat {
        clampedTopRowScale(UserDefaults.standard.double(forKey: topRowScaleKey))
    }

    static func clampedTopRowScale(_ value: Double) -> CGFloat {
        guard value > 0 else { return CGFloat(defaultTopRowScale) }
        return CGFloat(min(max(value, topRowScaleRange.lowerBound), topRowScaleRange.upperBound))
    }
    /// Minutes before a schedule event starts when the collapsed island starts signalling it.
    static var eventAlertLead: Int { UserDefaults.standard.integer(forKey: eventAlertLeadKey) }
    /// Minutes after a schedule event starts the signal stays on.
    static var eventAlertTrail: Int { UserDefaults.standard.integer(forKey: eventAlertTrailKey) }
    static var eventAlertSound: Bool { UserDefaults.standard.bool(forKey: eventAlertSoundKey) }
    /// Warn beside the collapsed notch when an accessory drops to this level and is not charging.
    static var lowBatteryAlert: Bool { UserDefaults.standard.bool(forKey: lowBatteryAlertKey) }
    static var lowBatteryThreshold: Int { UserDefaults.standard.integer(forKey: lowBatteryThresholdKey) }

    /// iPhone level written as a plain number to a file by a Shortcuts automation on the phone
    /// (iCloud Drive syncs it here).
    static var phoneBatteryEnabled: Bool { UserDefaults.standard.bool(forKey: phoneBatteryEnabledKey) }

    static var phoneBatteryPath: String {
        get {
            let stored = UserDefaults.standard.string(forKey: phoneBatteryPathKey) ?? ""
            return stored.isEmpty ? defaultPhoneBatteryPath : stored
        }
        set { UserDefaults.standard.set(newValue, forKey: phoneBatteryPathKey) }
    }

    /// iCloud Drive → Uvula/battery.txt; falls back to the DynamicIsland folder of older builds while a
    /// Shortcuts automation still writes there.
    static var defaultPhoneBatteryPath: String {
        let iCloud = NSHomeDirectory() + "/Library/Mobile Documents/com~apple~CloudDocs/"
        let current = iCloud + "Uvula/battery.txt"
        let legacy = iCloud + "DynamicIsland/battery.txt"
        let fm = FileManager.default
        return !fm.fileExists(atPath: current) && fm.fileExists(atPath: legacy) ? legacy : current
    }

    /// Progress file of the Morning News service (`data/morning_progress.json`); empty — not shown.
    static var morningProgressPath: String {
        get { (UserDefaults.standard.string(forKey: morningProgressPathKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        set { UserDefaults.standard.set(newValue, forKey: morningProgressPathKey) }
    }

    /// Volume (path like /Volumes/Name, or just its name) whose eject button runs `ejectCommand` instead.
    static var ejectVolume: String {
        (UserDefaults.standard.string(forKey: ejectVolumeKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Shell command that stops whatever uses `ejectVolume` and ejects it; empty — plain eject.
    static var ejectCommand: String {
        (UserDefaults.standard.string(forKey: ejectCommandKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Loopback port of the local webhook (`WebhookServer`).
    static var webhookPort: UInt16 {
        let stored = UserDefaults.standard.integer(forKey: webhookPortKey)
        return (1...Int(UInt16.max)).contains(stored) ? UInt16(stored) : WebhookServer.defaultPort
    }

    // MARK: - EcoFlow

    /// Charge of an EcoFlow power station, read from the EcoFlow IoT Open Platform.
    /// The two API keys live in the secrets file (see `Secrets`), never in `UserDefaults`.
    static var ecoFlowEnabled: Bool { UserDefaults.standard.bool(forKey: ecoFlowEnabledKey) }

    static let ecoFlowAccessKeyAccount = "ecoflow.accessKey"
    static let ecoFlowSecretKeyAccount = "ecoflow.secretKey"

    static var ecoFlowSerial: String {
        get { UserDefaults.standard.string(forKey: ecoFlowSerialKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: ecoFlowSerialKey) }
    }

    /// Name shown in the island; empty falls back to the product name.
    static var ecoFlowName: String {
        get { UserDefaults.standard.string(forKey: ecoFlowNameKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: ecoFlowNameKey) }
    }

    static var ecoFlowRegion: EcoFlowClient.Region {
        get { EcoFlowClient.Region(rawValue: UserDefaults.standard.string(forKey: ecoFlowRegionKey) ?? "") ?? .europe }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: ecoFlowRegionKey) }
    }

    /// Whether both API keys are already stored.
    static var ecoFlowConfigKeysStored: Bool {
        Secrets.has(ecoFlowAccessKeyAccount) && Secrets.has(ecoFlowSecretKeyAccount)
    }

    /// Everything a poll needs, or `nil` while any of it is missing.
    static var ecoFlowConfig: EcoFlowService.Config? {
        guard let accessKey = Secrets.string(ecoFlowAccessKeyAccount),
              let secretKey = Secrets.string(ecoFlowSecretKeyAccount)
        else { return nil }
        let serial = ecoFlowSerial
        guard !serial.isEmpty else { return nil }

        let name = ecoFlowName.trimmingCharacters(in: .whitespacesAndNewlines)
        return EcoFlowService.Config(
            region: ecoFlowRegion,
            accessKey: accessKey,
            secretKey: secretKey,
            serial: serial,
            name: name.isEmpty ? "EcoFlow" : name
        )
    }

    /// Per-calendar block chosen in Settings (EventKit calendar identifier → block).
    static var calendarBlocks: [String: CalendarBlock] {
        get {
            let raw = UserDefaults.standard.dictionary(forKey: calendarBlocksKey) as? [String: String] ?? [:]
            return raw.compactMapValues(CalendarBlock.init(rawValue:))
        }
        set { UserDefaults.standard.set(newValue.mapValues(\.rawValue), forKey: calendarBlocksKey) }
    }

    private static let calendarBlocksKey = "calendarBlocks"

    /// City for the weather; empty means "current location".
    static var weatherCity: String {
        get { UserDefaults.standard.string(forKey: weatherCityKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: weatherCityKey) }
    }

    private static let weatherCityKey = "weatherCity"
}
