import Foundation

/// VIA's public keyboard library: the definitions VIA itself downloads, served from usevia.app.
/// Requests carry only the keyboard's vendor and product id.
enum VIALibrary {
    struct Index: Decodable {
        let v2: [Int]
        let v3: [Int]
    }

    enum LibraryError: LocalizedError {
        case notInLibrary
        case badResponse(Int)

        var errorDescription: String? {
            switch self {
            case .notInLibrary: String(localized: "VIA's library doesn't have a layout for this keyboard.")
            case .badResponse(let code): String(localized: "VIA's library answered with HTTP \(code).")
            }
        }
    }

    private static let base = URL(string: "https://usevia.app/definitions/")!

    /// VIA's combined id: vendor in the high 16 bits, product in the low 16.
    static func vendorProductID(vendorID: Int, productID: Int) -> Int {
        (vendorID & 0xFFFF) << 16 | (productID & 0xFFFF)
    }

    private static var session: URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpAdditionalHeaders = ["User-Agent": "ButtonButton"]
        configuration.timeoutIntervalForRequest = 15
        return URLSession(configuration: configuration)
    }

    static func supportedKeyboards() async throws -> Index {
        struct Wrapper: Decodable { let vendorProductIds: Index }
        let data = try await fetch(base.appendingPathComponent("supported_kbs.json"))
        return try JSONDecoder().decode(Wrapper.self, from: data).vendorProductIds
    }

    static func download(id: Int, version: String) async throws -> Data {
        try await fetch(base.appendingPathComponent("\(version)/\(id).json"))
    }

    /// The newest definition VIA has for a keyboard, or `LibraryError.notInLibrary`.
    static func definition(vendorID: Int, productID: Int) async throws -> Data {
        let id = vendorProductID(vendorID: vendorID, productID: productID)
        let index = try await supportedKeyboards()
        if index.v3.contains(id) { return try await download(id: id, version: "v3") }
        if index.v2.contains(id) { return try await download(id: id, version: "v2") }
        throw LibraryError.notInLibrary
    }

    private static func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 200
        guard status == 200 else { throw LibraryError.badResponse(status) }
        // The site answers unknown paths with its HTML app shell rather than a 404.
        guard data.first == UInt8(ascii: "{") else { throw LibraryError.notInLibrary }
        return data
    }
}
