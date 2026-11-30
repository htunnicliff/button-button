import Foundation

/// VIA raw-HID command IDs (QMK quantum/via.h).
enum VIACommand {
    static let getProtocolVersion: UInt8 = 0x01
    static let getKeyboardValue: UInt8 = 0x02
    static let setKeyboardValue: UInt8 = 0x03
    static let getKeycode: UInt8 = 0x04
    static let setKeycode: UInt8 = 0x05
    static let resetKeymap: UInt8 = 0x06
    static let customSetValue: UInt8 = 0x07
    static let customGetValue: UInt8 = 0x08
    static let customSave: UInt8 = 0x09
    static let macroGetCount: UInt8 = 0x0C
    static let macroGetBufferSize: UInt8 = 0x0D
    static let macroGetBuffer: UInt8 = 0x0E
    static let macroSetBuffer: UInt8 = 0x0F
    static let getLayerCount: UInt8 = 0x11
    static let getKeymapBuffer: UInt8 = 0x12
    static let setKeymapBuffer: UInt8 = 0x13
    static let getEncoder: UInt8 = 0x14
    static let setEncoder: UInt8 = 0x15
}

enum VIAError: LocalizedError {
    case outOfRange(String, Int)

    var errorDescription: String? {
        switch self {
        case .outOfRange(let what, let value):
            return String(localized: "\(what) \(value) is out of range for the VIA protocol.")
        }
    }
}

/// Something that carries 32-byte VIA packets to a keyboard and returns its reply: a real HID device,
/// or a simulated keyboard in tests. Called on a background queue; may block.
protocol VIATransport: AnyObject, Sendable {
    func transact(_ request: [UInt8], echoLength: Int) throws -> [UInt8]
}

extension HIDDeviceHandle: VIATransport {
    func transact(_ request: [UInt8], echoLength: Int) throws -> [UInt8] {
        try transact(request, echoLength: echoLength, timeout: 1.0)
    }
}

/// Talks VIA to one keyboard. All requests run one at a time on a private serial queue.
final class VIAClient: @unchecked Sendable {
    /// Payload bytes per buffer read/write (32-byte packet minus a 4-byte header).
    private static let chunk = 28

    let transport: any VIATransport
    private let queue = DispatchQueue(label: "ButtonButton.VIA")

    init(transport: any VIATransport) {
        self.transport = transport
    }

    @discardableResult
    func send(_ bytes: [UInt8], echo: Int = 1) async throws -> [UInt8] {
        let transport = self.transport
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[UInt8], Error>) in
            queue.async {
                do {
                    let reply = try transport.transact(bytes, echoLength: echo)
                    // 0xFF in place of the command byte is VIA's "unhandled command" answer.
                    // (Replies matched without an echo, such as Vial's, may legitimately start with 0xFF.)
                    if echo > 0, reply.first == 0xFF, bytes.first != 0xFF { throw HIDError.unhandled(bytes.first ?? 0) }
                    continuation.resume(returning: reply)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func hi(_ value: Int) -> UInt8 { UInt8(truncatingIfNeeded: value >> 8) }
    private static func lo(_ value: Int) -> UInt8 { UInt8(truncatingIfNeeded: value) }

    /// Converts a layer, row, column or encoder index to a protocol byte, rejecting values that don't fit.
    private static func byte(_ value: Int, _ what: String) throws -> UInt8 {
        guard let byte = UInt8(exactly: value) else { throw VIAError.outOfRange(what, value) }
        return byte
    }

    /// Buffer reads and writes use a 16-bit offset.
    private static func checkBufferSize(_ size: Int) throws {
        guard size >= 0, size <= 0x10000 else { throw VIAError.outOfRange("Buffer size", size) }
    }

    // MARK: Basics

    func protocolVersion() async throws -> Int {
        let reply = try await send([VIACommand.getProtocolVersion])
        return Int(reply[1]) << 8 | Int(reply[2])
    }

    func layerCount() async throws -> Int {
        let reply = try await send([VIACommand.getLayerCount])
        return Int(reply[1])
    }

    // MARK: Keyboard values

    /// VIA "keyboard value" ids (id_get_keyboard_value / id_set_keyboard_value).
    enum KeyboardValue: UInt8 {
        case uptime = 0x01
        case layoutOptions = 0x02
        case switchMatrixState = 0x03
        case firmwareVersion = 0x04
        case deviceIndication = 0x05
    }

    func keyboardValue(_ value: KeyboardValue, parameters: [UInt8] = [], length: Int) async throws -> [UInt8] {
        let header = [VIACommand.getKeyboardValue, value.rawValue] + parameters
        let reply = try await send(header, echo: 2)
        let end = min(reply.count, header.count + length)
        return header.count < end ? Array(reply[header.count..<end]) : []
    }

    func setKeyboardValue(_ value: KeyboardValue, _ bytes: [UInt8]) async throws {
        try await send([VIACommand.setKeyboardValue, value.rawValue] + bytes)
    }

    /// The layout options the keyboard has stored (VIA packs every choice into one 32-bit value).
    func layoutOptions() async throws -> UInt32 {
        let bytes = try await keyboardValue(.layoutOptions, length: 4)
        guard bytes.count == 4 else { return 0 }
        return bytes.reduce(0) { $0 << 8 | UInt32($1) }
    }

    func setLayoutOptions(_ packed: UInt32) async throws {
        try await setKeyboardValue(.layoutOptions, [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: packed >> $0) })
    }

    // MARK: Keymap

    func readKeymap(layers: Int, rows: Int, cols: Int) async throws -> [UInt16] {
        let total = layers * rows * cols * 2
        try VIAClient.checkBufferSize(total)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(total)
        var offset = 0
        while offset < total {
            let size = min(VIAClient.chunk, total - offset)
            let reply = try await send([VIACommand.getKeymapBuffer, VIAClient.hi(offset), VIAClient.lo(offset), UInt8(size)], echo: 4)
            bytes.append(contentsOf: reply[4..<(4 + size)])
            offset += size
        }
        return stride(from: 0, to: total, by: 2).map { UInt16(bytes[$0]) << 8 | UInt16(bytes[$0 + 1]) }
    }

    /// Writes keycodes starting at layer 0, row 0, col 0.
    func writeKeymap(_ keycodes: [UInt16]) async throws {
        var bytes: [UInt8] = []
        for code in keycodes {
            bytes.append(UInt8(truncatingIfNeeded: code >> 8))
            bytes.append(UInt8(truncatingIfNeeded: code))
        }
        try VIAClient.checkBufferSize(bytes.count)
        var offset = 0
        while offset < bytes.count {
            let size = min(VIAClient.chunk, bytes.count - offset)
            let packet =
                [VIACommand.setKeymapBuffer, VIAClient.hi(offset), VIAClient.lo(offset), UInt8(size)] + bytes[offset..<(offset + size)]
            try await send(packet)
            offset += size
        }
    }

    func setKeycode(layer: Int, row: Int, col: Int, keycode: UInt16) async throws {
        try await send([
            VIACommand.setKeycode, VIAClient.byte(layer, "Layer"), VIAClient.byte(row, "Row"), VIAClient.byte(col, "Column"),
            UInt8(truncatingIfNeeded: keycode >> 8), UInt8(truncatingIfNeeded: keycode),
        ])
    }

    func resetKeymap() async throws {
        try await send([VIACommand.resetKeymap])
    }

    // MARK: Rotary encoder (the knob)

    func encoderKeycode(layer: Int, id: Int, clockwise: Bool) async throws -> UInt16 {
        let reply = try await send(
            [VIACommand.getEncoder, VIAClient.byte(layer, "Layer"), VIAClient.byte(id, "Encoder"), clockwise ? 1 : 0], echo: 4)
        return UInt16(reply[4]) << 8 | UInt16(reply[5])
    }

    func setEncoderKeycode(layer: Int, id: Int, clockwise: Bool, keycode: UInt16) async throws {
        try await send([
            VIACommand.setEncoder, VIAClient.byte(layer, "Layer"), VIAClient.byte(id, "Encoder"), clockwise ? 1 : 0,
            UInt8(truncatingIfNeeded: keycode >> 8), UInt8(truncatingIfNeeded: keycode),
        ])
    }

    // MARK: Lighting and other "custom" values

    func customGet(channel: UInt8, valueID: UInt8, extra: [UInt8], length: Int) async throws -> [UInt8] {
        let header = [VIACommand.customGetValue, channel, valueID] + extra
        // Match only command, channel and value ID: firmware writes the value right after them.
        let reply = try await send(header, echo: 3)
        let start = header.count
        let end = min(reply.count, start + length)
        return start < end ? Array(reply[start..<end]) : []
    }

    func customSet(channel: UInt8, valueID: UInt8, extra: [UInt8], data: [UInt8]) async throws {
        try await send([VIACommand.customSetValue, channel, valueID] + extra + data)
    }

    func customSave(channel: UInt8) async throws {
        try await send([VIACommand.customSave, channel])
    }

    // MARK: Macros

    func macroCount() async throws -> Int {
        let reply = try await send([VIACommand.macroGetCount])
        return Int(reply[1])
    }

    func macroBufferSize() async throws -> Int {
        let reply = try await send([VIACommand.macroGetBufferSize])
        return Int(reply[1]) << 8 | Int(reply[2])
    }

    func readMacroBuffer(size: Int) async throws -> [UInt8] {
        try VIAClient.checkBufferSize(size)
        var bytes: [UInt8] = []
        var offset = 0
        while offset < size {
            let length = min(VIAClient.chunk, size - offset)
            let reply = try await send([VIACommand.macroGetBuffer, VIAClient.hi(offset), VIAClient.lo(offset), UInt8(length)], echo: 4)
            bytes.append(contentsOf: reply[4..<(4 + length)])
            offset += length
        }
        return bytes
    }

    func writeMacroBuffer(_ bytes: [UInt8]) async throws {
        try VIAClient.checkBufferSize(bytes.count)
        var offset = 0
        while offset < bytes.count {
            let length = min(VIAClient.chunk, bytes.count - offset)
            let packet =
                [VIACommand.macroSetBuffer, VIAClient.hi(offset), VIAClient.lo(offset), UInt8(length)] + bytes[offset..<(offset + length)]
            try await send(packet)
            offset += length
        }
    }
}
