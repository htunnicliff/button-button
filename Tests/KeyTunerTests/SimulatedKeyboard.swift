import Foundation
@testable import KeyTuner

/// An in-memory keyboard that speaks the VIA protocol, for testing KeyTuner without hardware.
final class SimulatedKeyboard: VIATransport, @unchecked Sendable {
    let rows: Int
    let cols: Int
    let layers: Int
    var protocolVersion: UInt16 = 12
    var keymap: [UInt16]
    var encoders: [String: UInt16] = [:]
    /// Custom values by "channel.id"; channels not listed answer "unhandled".
    var customValues: [String: [UInt8]] = [:]
    var supportedChannels: Set<UInt8> = [3]
    var layoutOptions: UInt32 = 0
    var macroCount: UInt8 = 4
    var macroBuffer = [UInt8](repeating: 0, count: 64)
    private(set) var saves: [UInt8] = []
    /// Set to answer Keychron's extension commands like Keychron firmware does.
    var keychronFirmware: String?
    var keychronDebounce: (mode: UInt8, time: UInt8) = (4, 5)

    private let lock = NSLock()

    init(rows: Int = 2, cols: Int = 3, layers: Int = 2) {
        self.rows = rows
        self.cols = cols
        self.layers = layers
        keymap = (0..<(layers * rows * cols)).map { UInt16(0x04 + $0 % 26) }
        customValues = ["3.1": [200], "3.2": [1], "3.3": [128], "3.4": [10, 255]]
    }

    func code(layer: Int, row: Int, col: Int) -> UInt16 {
        lock.withLock { keymap[(layer * rows + row) * cols + col] }
    }

    func transact(_ request: [UInt8], echoLength: Int) throws -> [UInt8] {
        lock.withLock { reply(to: request) }
    }

    private func reply(to request: [UInt8]) -> [UInt8] {
        var data = request + [UInt8](repeating: 0, count: max(0, 32 - request.count))
        func u16(_ high: UInt8, _ low: UInt8) -> Int { Int(high) << 8 | Int(low) }
        switch data[0] {
        case 0x01:
            data[1] = UInt8(protocolVersion >> 8)
            data[2] = UInt8(protocolVersion & 0xFF)
        case 0x02 where data[1] == 0x02:
            for (index, shift) in [24, 16, 8, 0].enumerated() { data[2 + index] = UInt8(truncatingIfNeeded: layoutOptions >> UInt32(shift)) }
        case 0x03 where data[1] == 0x02:
            layoutOptions = data[2...5].reduce(0) { $0 << 8 | UInt32($1) }
        case 0x04:
            let code = keymap[(Int(data[1]) * rows + Int(data[2])) * cols + Int(data[3])]
            data[4] = UInt8(code >> 8)
            data[5] = UInt8(code & 0xFF)
        case 0x05:
            keymap[(Int(data[1]) * rows + Int(data[2])) * cols + Int(data[3])] = UInt16(u16(data[4], data[5]))
        case 0x06:
            keymap = keymap.indices.map { _ in 0x0004 }
        case 0x07:
            guard supportedChannels.contains(data[1]) else { data[0] = 0xFF; break }
            let key = "\(data[1]).\(data[2])"
            let count = customValues[key]?.count ?? 1
            customValues[key] = Array(data[3..<(3 + count)])
        case 0x08:
            guard supportedChannels.contains(data[1]), let value = customValues["\(data[1]).\(data[2])"] else {
                data[0] = 0xFF
                break
            }
            for (index, byte) in value.enumerated() { data[3 + index] = byte }
        case 0x09:
            saves.append(data[1])
        case 0x0C:
            data[1] = macroCount
        case 0x0D:
            data[1] = UInt8(macroBuffer.count >> 8)
            data[2] = UInt8(macroBuffer.count & 0xFF)
        case 0x0E:
            let offset = u16(data[1], data[2])
            for index in 0..<Int(data[3]) { data[4 + index] = macroBuffer[offset + index] }
        case 0x0F:
            let offset = u16(data[1], data[2])
            for index in 0..<Int(data[3]) { macroBuffer[offset + index] = data[4 + index] }
        case 0x11:
            data[1] = UInt8(layers)
        case 0x12, 0x13:
            let offset = u16(data[1], data[2])
            for index in 0..<Int(data[3]) {
                let byte = offset + index
                let slot = byte / 2
                if data[0] == 0x12 {
                    data[4 + index] = byte % 2 == 0 ? UInt8(keymap[slot] >> 8) : UInt8(keymap[slot] & 0xFF)
                } else if byte % 2 == 0 {
                    keymap[slot] = UInt16(data[4 + index]) << 8 | (keymap[slot] & 0xFF)
                } else {
                    keymap[slot] = (keymap[slot] & 0xFF00) | UInt16(data[4 + index])
                }
            }
        case 0x14:
            let code = encoders["\(data[1]).\(data[2]).\(data[3])"] ?? 0x00A9
            data[4] = UInt8(code >> 8)
            data[5] = UInt8(code & 0xFF)
        case 0x15:
            encoders["\(data[1]).\(data[2]).\(data[3])"] = UInt16(u16(data[4], data[5]))
        case 0xA0 where keychronFirmware != nil:
            data[1] = 2
        case 0xA1 where keychronFirmware != nil:
            for (index, byte) in Array(keychronFirmware!.utf8).prefix(30).enumerated() { data[1 + index] = byte }
        case 0xA2 where keychronFirmware != nil:
            data[1] = 0
            data[2] = 0xE7 // default layer, Bluetooth, 2.4 GHz, debounce, Snap Click, Keychron RGB
        case 0xA3 where keychronFirmware != nil:
            data[1] = 2
        case 0xA7 where keychronFirmware != nil && data[1] == 0x05:
            data[2] = 0
            data[4] = keychronDebounce.mode
            data[5] = keychronDebounce.time
        case 0xA7 where keychronFirmware != nil && data[1] == 0x06:
            keychronDebounce = (data[2], data[3])
            data[2] = 0
        default:
            data[0] = 0xFF
        }
        return Array(data.prefix(32))
    }
}
