import Foundation

/// ButtonButton used to be called KeyTuner, and before its first release its bundle identifier was
/// local.buttonbutton. On first launch, bring over what those builds saved: remembered keyboard layouts
/// (Application Support) and settings (their UserDefaults domains).
enum RenameMigration {
    static let oldFolderName = "KeyTuner"
    /// Newest first: a key found in an earlier domain wins.
    static let oldDefaultsDomains = ["local.buttonbutton", "local.keytuner"]
    private static let doneKey = "migratedFromKeyTuner"

    static func run(
        fileManager: FileManager = .default, defaults: UserDefaults = .standard, oldDomains: [String] = oldDefaultsDomains,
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

        // Only keys the old builds wrote, and only where ButtonButton has no value of its own yet.
        for oldDomain in oldDomains {
            guard let old = defaults.persistentDomain(forName: oldDomain) else { continue }
            for (key, value) in old
            where (key == SettingsKey.downloadLayoutsFromVIA || key.hasPrefix("layoutChoices.")) && defaults.object(forKey: key) == nil {
                defaults.set(value, forKey: key)
            }
        }
    }
}
