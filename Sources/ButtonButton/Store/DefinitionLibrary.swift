import Foundation

/// Remembers one VIA definition per keyboard, keyed by vendor and product id, in Application Support.
struct DefinitionLibrary {
    /// Where definitions live. Overridable for tests.
    let directory: URL

    static var standard: DefinitionLibrary {
        let base =
            FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return DefinitionLibrary(directory: base.appendingPathComponent("ButtonButton/Definitions", isDirectory: true))
    }

    static func key(vendorID: Int, productID: Int) -> String {
        String(format: "%04X-%04X", vendorID & 0xFFFF, productID & 0xFFFF)
    }

    private func url(vendorID: Int, productID: Int) -> URL {
        directory.appendingPathComponent(Self.key(vendorID: vendorID, productID: productID) + ".json")
    }

    func load(vendorID: Int, productID: Int) -> Data? {
        try? Data(contentsOf: url(vendorID: vendorID, productID: productID))
    }

    func save(_ data: Data, vendorID: Int, productID: Int) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(vendorID: vendorID, productID: productID), options: .atomic)
    }

    func remove(vendorID: Int, productID: Int) {
        try? FileManager.default.removeItem(at: url(vendorID: vendorID, productID: productID))
        try? FileManager.default.removeItem(at: sourceURL(vendorID: vendorID, productID: productID))
    }

    private func sourceURL(vendorID: Int, productID: Int) -> URL {
        directory.appendingPathComponent(Self.key(vendorID: vendorID, productID: productID) + ".source")
    }

    /// Where a saved definition came from ("file", "via" or "firmware"), kept beside it.
    func source(vendorID: Int, productID: Int) -> String? {
        (try? String(contentsOf: sourceURL(vendorID: vendorID, productID: productID), encoding: .utf8))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func setSource(_ source: String, vendorID: Int, productID: Int) {
        try? source.write(to: sourceURL(vendorID: vendorID, productID: productID), atomically: true, encoding: .utf8)
    }

    func contains(vendorID: Int, productID: Int) -> Bool {
        FileManager.default.fileExists(atPath: url(vendorID: vendorID, productID: productID).path)
    }

    /// Moves the single definition.json from earlier versions into the library, keyed by its own ids.
    func migrateLegacyDefinition() {
        let legacy = directory.deletingLastPathComponent().appendingPathComponent("definition.json")
        guard let data = try? Data(contentsOf: legacy),
            let definition = try? KeyboardDefinition.parse(data),
            let vendor = definition.vendorID, let product = definition.productID
        else { return }
        if !contains(vendorID: vendor, productID: product) {
            try? save(data, vendorID: vendor, productID: product)
        }
        try? FileManager.default.removeItem(at: legacy)
    }
}
