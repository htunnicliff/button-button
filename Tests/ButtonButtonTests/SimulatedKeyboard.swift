import Foundation
import Synchronization

@testable import ButtonButton

/// An in-memory keyboard that speaks the VIA protocol, for testing ButtonButton without hardware.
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

    // Vial
    /// The xz-compressed layout to serve; setting it makes this a Vial keyboard (VIA protocol 9).
    var vialDefinition: Data? { didSet { if vialDefinition != nil { protocolVersion = 9 } } }
    var vialUnlocked = false
    var vialUnlockKeys: [(UInt8, UInt8)] = [(0, 0), (1, 2)]
    private var vialUnlockCounter = 0
    private var vialUnlocking = false
    var vialEncoders: [String: UInt16] = [:]
    var tapDances = [[UInt8]](repeating: [UInt8](repeating: 0, count: 10), count: 4)
    var combos = [[UInt8]](repeating: [UInt8](repeating: 0, count: 10), count: 4)
    var keyOverrides = [[UInt8]](repeating: [UInt8](repeating: 0, count: 10), count: 2)
    var vialSettings: [UInt16: [UInt8]] = [7: [200, 0], 22: [0], 6: [0x88, 0x13]]

    /// Serialises requests like a real keyboard's single command buffer.
    private let lock = Mutex(())

    init(rows: Int = 2, cols: Int = 3, layers: Int = 2) {
        self.rows = rows
        self.cols = cols
        self.layers = layers
        keymap = (0..<(layers * rows * cols)).map { UInt16(0x04 + $0 % 26) }
        customValues = ["3.1": [200], "3.2": [1], "3.3": [128], "3.4": [10, 255]]
    }

    func code(layer: Int, row: Int, col: Int) -> UInt16 {
        lock.withLock { _ in keymap[(layer * rows + row) * cols + col] }
    }

    func transact(_ request: [UInt8], echoLength: Int) throws -> [UInt8] {
        lock.withLock { _ in reply(to: request) }
    }

    private func reply(to request: [UInt8]) -> [UInt8] {
        var data = request + [UInt8](repeating: 0, count: max(0, 32 - request.count))
        func u16(_ high: UInt8, _ low: UInt8) -> Int { Int(high) << 8 | Int(low) }
        if data[0] == 0xFE, let definition = vialDefinition {
            return vialReply(to: data, definition: definition)
        }
        switch data[0] {
        case 0x0F where vialDefinition != nil && !vialUnlocked:
            data[0] = 0xFF  // Vial refuses macro changes while locked
        case 0x14 where vialDefinition != nil, 0x15 where vialDefinition != nil:
            data[0] = 0xFF  // Vial has its own knob commands
        case 0x01:
            data[1] = UInt8(protocolVersion >> 8)
            data[2] = UInt8(protocolVersion & 0xFF)
        case 0x02 where data[1] == 0x02:
            for (index, shift) in [24, 16, 8, 0].enumerated() {
                data[2 + index] = UInt8(truncatingIfNeeded: layoutOptions >> UInt32(shift))
            }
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
            guard supportedChannels.contains(data[1]) else {
                data[0] = 0xFF
                break
            }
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
                // Like firmware, reads past the end of the keymap return zeros and writes are ignored.
                guard slot < keymap.count else { continue }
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
            data[2] = 0xE7  // default layer, Bluetooth, 2.4 GHz, debounce, Snap Click, Keychron RGB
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

    private func vialReply(to request: [UInt8], definition: Data) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 32)
        func le16(_ value: UInt16) -> [UInt8] { [UInt8(value & 0xFF), UInt8(value >> 8)] }
        let u16 = { (offset: Int) in UInt16(request[offset]) | UInt16(request[offset + 1]) << 8 }
        switch request[1] {
        case 0x00:
            out[0] = 6
        case 0x01:
            let size = definition.count
            out[0] = UInt8(size & 0xFF)
            out[1] = UInt8((size >> 8) & 0xFF)
        case 0x02:
            let start = Int(u16(2)) * 32
            let chunk = definition.dropFirst(start).prefix(32)
            for (index, byte) in chunk.enumerated() { out[index] = byte }
        case 0x03:
            let ccw = vialEncoders["\(request[2]).\(request[3]).0"] ?? 0x00AA
            let cw = vialEncoders["\(request[2]).\(request[3]).1"] ?? 0x00A9
            out[0] = UInt8(ccw >> 8)
            out[1] = UInt8(ccw & 0xFF)
            out[2] = UInt8(cw >> 8)
            out[3] = UInt8(cw & 0xFF)
        case 0x04:
            vialEncoders["\(request[2]).\(request[3]).\(request[4])"] = UInt16(request[5]) << 8 | UInt16(request[6])
        case 0x05:
            out = [UInt8](repeating: 0xFF, count: 32)
            out[0] = vialUnlocked ? 1 : 0
            out[1] = vialUnlocking ? 1 : 0
            for (index, key) in vialUnlockKeys.enumerated() {
                out[2 + index * 2] = key.0
                out[3 + index * 2] = key.1
            }
        case 0x06:
            vialUnlocking = true
            vialUnlockCounter = 3
        case 0x07:
            if vialUnlocking {
                vialUnlockCounter -= 1
                if vialUnlockCounter == 0 {
                    vialUnlocking = false
                    vialUnlocked = true
                }
            }
            out[0] = vialUnlocked ? 1 : 0
            out[1] = vialUnlocking ? 1 : 0
            out[2] = UInt8(vialUnlockCounter)
        case 0x08:
            vialUnlocked = false
        case 0x09:
            out = [UInt8](repeating: 0xFF, count: 32)
            let after = u16(2)
            let ids = vialSettings.keys.sorted().filter { $0 > after }
            for (index, id) in ids.prefix(16).enumerated() {
                out[index * 2] = UInt8(id & 0xFF)
                out[index * 2 + 1] = UInt8(id >> 8)
            }
        case 0x0A:
            if let value = vialSettings[u16(2)] {
                out[0] = 0
                for (index, byte) in value.enumerated() { out[1 + index] = byte }
            } else {
                out[0] = 1
            }
        case 0x0B:
            let id = u16(2)
            if let size = vialSettings[id]?.count {
                vialSettings[id] = Array(request[4..<(4 + size)])
                out[0] = 0
            } else {
                out[0] = 1
            }
        case 0x0D:
            let index = Int(request[3])
            switch request[2] {
            case 0x00:
                out[0] = UInt8(tapDances.count)
                out[1] = UInt8(combos.count)
                out[2] = UInt8(keyOverrides.count)
            case 0x01:
                out[0] = 0
                out.replaceSubrange(1...10, with: tapDances[index])
            case 0x02: tapDances[index] = Array(request[4...13])
            case 0x03:
                out[0] = 0
                out.replaceSubrange(1...10, with: combos[index])
            case 0x04: combos[index] = Array(request[4...13])
            case 0x05:
                out[0] = 0
                out.replaceSubrange(1...10, with: keyOverrides[index])
            case 0x06: keyOverrides[index] = Array(request[4...13])
            default: out[0] = 1
            }
        default:
            out[0] = 0xFF
        }
        _ = le16
        return out
    }
}
