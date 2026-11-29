import Foundation

struct KeymapBackup: Codable {
    var keyboard: String
    var vendorID: Int
    var productID: Int
    var rows: Int
    var cols: Int
    var layers: [[String]]
    var encoders: [String: String]?
}

enum StoreError: LocalizedError {
    case backup(String)
    var errorDescription: String? {
        switch self {
        case .backup(let message): return message
        }
    }
}

