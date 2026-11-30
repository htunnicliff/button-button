import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// The JSON written by "Export Keymap Backup". Keycodes are stored as "0x0004"-style hex strings.
struct KeymapBackup: Codable {
    var keyboard: String
    var vendorID: Int
    var productID: Int
    var rows: Int
    var cols: Int
    var layers: [[String]]
    var encoders: [String: String]?
}

/// Wraps a backup for SwiftUI's `fileExporter`.
struct KeymapBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    var backup: KeymapBackup

    init(backup: KeymapBackup) {
        self.backup = backup
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        backup = try JSONDecoder().decode(KeymapBackup.self, from: data)
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return FileWrapper(regularFileWithContents: try encoder.encode(backup))
    }
}

enum StoreError: LocalizedError {
    case backup(String)

    var errorDescription: String? {
        switch self {
        case .backup(let message): return message
        }
    }
}
