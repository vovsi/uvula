import AppKit
import ServiceManagement

/// Where the app keeps its local files: `~/Library/Application Support/Uvula/` (dir 0700).
enum AppPaths {
    static let supportFolderName = "Uvula"
    /// Folder of builds released as "Dynamic Island"; moved to `supportFolderName` on launch.
    static let legacySupportFolderName = "DynamicIsland"

    static var supportDirectory: URL {
        applicationSupport.appendingPathComponent(supportFolderName, isDirectory: true)
    }

    fileprivate static var legacySupportDirectory: URL {
        applicationSupport.appendingPathComponent(legacySupportFolderName, isDirectory: true)
    }

    private static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
}

/// One-time migrations after renames: the bundle (`DynamicIsland.app`, `Dynamic Island.app` → `Uvula.app`;
/// the updater keeps the existing bundle path) and the Application Support folder.
enum BundleRename {
    static let bundleFileName = "Uvula.app"

    /// Where the running app's bundle lives now; `Bundle.main` keeps the pre-rename path until relaunch.
    private(set) static var bundleURL = Bundle.main.bundleURL

    static func migrateIfNeeded() {
        migrateSupportDirectory()
        migrateBundle()
    }

    private static func migrateSupportDirectory() {
        let fm = FileManager.default
        let legacy = AppPaths.legacySupportDirectory
        let target = AppPaths.supportDirectory
        guard fm.fileExists(atPath: legacy.path), !fm.fileExists(atPath: target.path) else { return }
        do {
            try fm.moveItem(at: legacy, to: target)
        } catch {
            NSLog("Support folder rename failed: \(error.localizedDescription)")
        }
    }

    private static func migrateBundle() {
        let current = Bundle.main.bundleURL
        guard current.pathExtension == "app",
              current.lastPathComponent != bundleFileName,
              !current.path.contains("/build/") else { return }

        let target = current.deletingLastPathComponent().appendingPathComponent(bundleFileName)
        let fm = FileManager.default
        guard !fm.fileExists(atPath: target.path) else { return }

        let loginItemEnabled = SMAppService.mainApp.status == .enabled
        do {
            try fm.moveItem(at: current, to: target)
        } catch {
            NSLog("Bundle rename failed: \(error.localizedDescription)")
            return
        }
        bundleURL = target
        LSRegisterURL(target as CFURL, true)

        if loginItemEnabled {
            try? SMAppService.mainApp.unregister()
            try? SMAppService.mainApp.register()
        }
    }
}
