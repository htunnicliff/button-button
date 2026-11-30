import Foundation

/// ButtonButton used to be called KeyTuner. On first launch under the new name, bring over what the old
/// app saved: remembered keyboard layouts (Application Support) and settings (its UserDefaults domain).
enum RenameMigration {
    static let oldFolderName = "KeyTuner"
    static let oldDefaultsDomain = "local.keytuner"
    private static let doneKey = "migratedFromKeyTuner"

    static func run(
        fileManager: FileManager = .default, defaults: UserDefaults = .standard, oldDomain: String = oldDefaultsDomain,
        applicationSupport: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    ) {
        guard !defaults.bool(forKey: doneKey) else { return }
        defer { defaults.set(true, forKey: doneKey) }

        if let applicationSupport {
            let old = applicationSupport.appendingPathComponent(oldFolderName, isDirectory: true)
            let new = applicationSupport.appendingPathComponent("ButtonButton", isDirectory: true)
            if fileManager.fileExists(atPath: old.path), !fileManager.fileExists(atPath: new.path) {
                do {
                    try fileManager.moveItem(at: old, to: new)
                    Log.layouts.info("Moved saved layouts from KeyTuner to ButtonButton")
                } catch {
                    Log.layouts.error("Couldn't move KeyTuner's saved layouts: \(error.localizedDescription, privacy: .public)")
                }
            }
        }

        // Only keys KeyTuner wrote, and only where ButtonButton has no value of its own yet.
        if let old = defaults.persistentDomain(forName: oldDomain) {
            for (key, value) in old
            where (key == SettingsKey.downloadLayoutsFromVIA || key.hasPrefix("layoutChoices.")) && defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
    }
}
