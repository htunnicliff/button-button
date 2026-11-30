import Foundation

/// Vial's extensions to the VIA protocol (vial-qmk quantum/vial.h). Every command starts with 0xFE, and
/// replies overwrite the packet from byte 0, so they are matched without an echo. Multi-byte values are
/// little-endian.
struct VialClient {
    let client: VIAClient

    private enum Command {
        static let prefix: UInt8 = 0xFE
        static let keyboardID: UInt8 = 0x00
        static let size: UInt8 = 0x01
        static let definition: UInt8 = 0x02
        static let getEncoder: UInt8 = 0x03
        static let setEncoder: UInt8 = 0x04
        static let unlockStatus: UInt8 = 0x05
        static let unlockStart: UInt8 = 0x06
        static let unlockPoll: UInt8 = 0x07
        static let lock: UInt8 = 0x08
        static let settingsQuery: UInt8 = 0x09
        static let settingsGet: UInt8 = 0x0A
        static let settingsSet: UInt8 = 0x0B
        static let dynamicEntry: UInt8 = 0x0D
    }

    private enum Entry {
        static let counts: UInt8 = 0x00
        static let tapDanceGet: UInt8 = 0x01
        static let tapDanceSet: UInt8 = 0x02
        static let comboGet: UInt8 = 0x03
        static let comboSet: UInt8 = 0x04
        static let keyOverrideGet: UInt8 = 0x05
        static let keyOverrideSet: UInt8 = 0x06
    }

    enum VialError: LocalizedError {
        case badDefinition
        case rejected

        var errorDescription: String? {
            switch self {
            case .badDefinition: String(localized: "The keyboard's built-in layout couldn't be read.")
            case .rejected: String(localized: "The keyboard didn't accept that change. It may need to be unlocked first.")
            }
        }
    }

    private func vial(_ bytes: [UInt8]) async throws -> [UInt8] {
        try await client.send([Command.prefix] + bytes, echo: 0)
    }

    private static func u16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
    }

    private static func le(_ value: UInt16) -> [UInt8] {
        [UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)]
    }

    // MARK: Identity and definition

    /// The Vial protocol version, or nil if the firmware isn't Vial (it answers VIA's "unhandled").
    func protocolVersion() async -> Int? {
        guard let reply = try? await vial([Command.keyboardID]), reply.count >= 4, reply[0] != 0xFF else { return nil }
        let version = Int(reply[0]) | Int(reply[1]) << 8 | Int(reply[2]) << 16 | Int(reply[3]) << 24
        return (1...1000).contains(version) ? version : nil
    }

    /// The keyboard's layout definition, stored xz-compressed in its firmware.
    func definition() async throws -> Data {
        let sizeReply = try await vial([Command.size])
        let size = Int(sizeReply[0]) | Int(sizeReply[1]) << 8 | Int(sizeReply[2]) << 16 | Int(sizeReply[3]) << 24
        guard size > 0, size < 1_000_000 else { throw VialError.badDefinition }
        var compressed = Data()
        var page: UInt16 = 0
        while compressed.count < size {
            let chunk = try await vial([Command.definition] + Self.le(page))
            compressed.append(contentsOf: chunk.prefix(min(32, size - compressed.count)))
            page += 1
        }
        guard let json = try? (compressed as NSData).decompressed(using: .lzma) as Data else { throw VialError.badDefinition }
        return json
    }

    // MARK: Knobs

    func encoder(layer: Int, id: Int) async throws -> (counterclockwise: UInt16, clockwise: UInt16) {
        let reply = try await vial([Command.getEncoder, UInt8(clamping: layer), UInt8(clamping: id)])
        return (UInt16(reply[0]) << 8 | UInt16(reply[1]), UInt16(reply[2]) << 8 | UInt16(reply[3]))
    }

    func setEncoder(layer: Int, id: Int, clockwise: Bool, keycode: UInt16) async throws {
        _ = try await vial([
            Command.setEncoder, UInt8(clamping: layer), UInt8(clamping: id), clockwise ? 1 : 0,
            UInt8(truncatingIfNeeded: keycode >> 8), UInt8(truncatingIfNeeded: keycode),
        ])
    }

    // MARK: Unlocking

    struct UnlockStatus: Equatable {
        var unlocked: Bool
        var inProgress: Bool
        /// Matrix positions to hold down to unlock.
        var keys: [MatrixPosition]
    }

    struct MatrixPosition: Hashable {
        let row: Int
        let col: Int
    }

    func unlockStatus() async throws -> UnlockStatus {
        let reply = try await vial([Command.unlockStatus])
        var keys: [MatrixPosition] = []
        var index = 2
        while index + 1 < reply.count, reply[index] != 0xFF, reply[index + 1] != 0xFF {
            keys.append(MatrixPosition(row: Int(reply[index]), col: Int(reply[index + 1])))
            index += 2
        }
        return UnlockStatus(unlocked: reply[0] == 1, inProgress: reply[1] == 1, keys: keys)
    }

    func startUnlock() async throws {
        _ = try await vial([Command.unlockStart])
    }

    /// Returns whether the board is unlocked and how many more polls (about 100 ms each) the keys must stay held.
    func pollUnlock() async throws -> (unlocked: Bool, remaining: Int) {
        let reply = try await vial([Command.unlockPoll])
        return (reply[0] == 1, Int(reply[2]))
    }

    func lock() async throws {
        _ = try await vial([Command.lock])
    }

    // MARK: Tap dance, combos, key overrides

    struct Counts: Equatable {
        var tapDance = 0
        var combos = 0
        var keyOverrides = 0
    }

    func entryCounts() async throws -> Counts {
        let reply = try await vial([Command.dynamicEntry, Entry.counts])
        return Counts(tapDance: Int(reply[0]), combos: Int(reply[1]), keyOverrides: Int(reply[2]))
    }

    private func entry(get: UInt8, index: Int) async throws -> [UInt8] {
        let reply = try await vial([Command.dynamicEntry, get, UInt8(clamping: index)])
        guard reply[0] == 0 else { throw VialError.rejected }
        return Array(reply[1...10])
    }

    private func setEntry(set: UInt8, index: Int, bytes: [UInt8]) async throws {
        let reply = try await vial([Command.dynamicEntry, set, UInt8(clamping: index)] + bytes)
        guard reply[0] == 0 else { throw VialError.rejected }
    }

    func tapDance(_ index: Int) async throws -> VialTapDance {
        let bytes = try await entry(get: Entry.tapDanceGet, index: index)
        return VialTapDance(
            onTap: Self.u16(bytes, 0), onHold: Self.u16(bytes, 2), onDoubleTap: Self.u16(bytes, 4),
            onTapHold: Self.u16(bytes, 6), tappingTerm: Self.u16(bytes, 8))
    }

    func setTapDance(_ index: Int, _ value: VialTapDance) async throws {
        let bytes = [value.onTap, value.onHold, value.onDoubleTap, value.onTapHold, value.tappingTerm].flatMap(Self.le)
        try await setEntry(set: Entry.tapDanceSet, index: index, bytes: bytes)
    }

    func combo(_ index: Int) async throws -> VialCombo {
        let bytes = try await entry(get: Entry.comboGet, index: index)
        return VialCombo(keys: (0..<4).map { Self.u16(bytes, $0 * 2) }, output: Self.u16(bytes, 8))
    }

    func setCombo(_ index: Int, _ value: VialCombo) async throws {
        let keys = (value.keys + [0, 0, 0, 0]).prefix(4)
        try await setEntry(set: Entry.comboSet, index: index, bytes: (Array(keys) + [value.output]).flatMap(Self.le))
    }

    func keyOverride(_ index: Int) async throws -> VialKeyOverride {
        let bytes = try await entry(get: Entry.keyOverrideGet, index: index)
        return VialKeyOverride(
            trigger: Self.u16(bytes, 0), replacement: Self.u16(bytes, 2), layers: Self.u16(bytes, 4),
            triggerMods: bytes[6], negativeMods: bytes[7], suppressedMods: bytes[8], options: bytes[9])
    }

    func setKeyOverride(_ index: Int, _ value: VialKeyOverride) async throws {
        let bytes =
            Self.le(value.trigger) + Self.le(value.replacement) + Self.le(value.layers)
            + [value.triggerMods, value.negativeMods, value.suppressedMods, value.options]
        try await setEntry(set: Entry.keyOverrideSet, index: index, bytes: bytes)
    }

    // MARK: QMK settings

    /// Every setting id the firmware supports.
    func supportedSettings() async throws -> [Int] {
        var ids: [Int] = []
        var after: UInt16 = 0
        while true {
            let reply = try await vial([Command.settingsQuery] + Self.le(after))
            var finished = false
            for offset in stride(from: 0, to: 32, by: 2) {
                let id = Self.u16(reply, offset)
                if id == 0xFFFF {
                    finished = true
                    break
                }
                ids.append(Int(id))
                after = id
            }
            if finished || ids.count > 512 { return ids }
        }
    }

    /// A setting's raw value (little-endian, `size` bytes).
    func setting(_ id: Int, size: Int) async throws -> Int {
        let reply = try await vial([Command.settingsGet] + Self.le(UInt16(id)))
        guard reply[0] == 0 else { throw VialError.rejected }
        return (0..<size).reduce(0) { $0 | Int(reply[1 + $1]) << (8 * $1) }
    }

    func setSetting(_ id: Int, size: Int, value: Int) async throws {
        let bytes = (0..<size).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }
        let reply = try await vial([Command.settingsSet] + Self.le(UInt16(id)) + bytes)
        guard reply[0] == 0 else { throw VialError.rejected }
    }
}

// MARK: - Entries

struct VialTapDance: Equatable {
    var onTap: UInt16 = 0
    var onHold: UInt16 = 0
    var onDoubleTap: UInt16 = 0
    var onTapHold: UInt16 = 0
    var tappingTerm: UInt16 = 200

    var isEmpty: Bool { onTap == 0 && onHold == 0 && onDoubleTap == 0 && onTapHold == 0 }
}

struct VialCombo: Equatable {
    var keys: [UInt16] = [0, 0, 0, 0]
    var output: UInt16 = 0

    var isEmpty: Bool { output == 0 && keys.allSatisfy { $0 == 0 } }
}

struct VialKeyOverride: Equatable {
    var trigger: UInt16 = 0
    var replacement: UInt16 = 0
    /// One bit per layer the override is active on.
    var layers: UInt16 = 0xFFFF
    var triggerMods: UInt8 = 0
    var negativeMods: UInt8 = 0
    var suppressedMods: UInt8 = 0
    var options: UInt8 = 0

    /// Option bits (vial.h).
    static let enabledBit: UInt8 = 1 << 7
    static let activationTriggerDown: UInt8 = 1 << 0
    static let activationRequiredModDown: UInt8 = 1 << 1
    static let activationNegativeModUp: UInt8 = 1 << 2
    static let oneMod: UInt8 = 1 << 3

    var isEnabled: Bool {
        get { options & Self.enabledBit != 0 }
        set { options = newValue ? options | Self.enabledBit : options & ~Self.enabledBit }
    }

    var isEmpty: Bool { trigger == 0 && replacement == 0 }
}

/// The QMK settings ButtonButton offers on Vial boards: ids and sizes from vial-qmk quantum/qmk_settings.c.
/// Bit-field settings (Grave Escape and Auto Shift options, Magic) are left out.
struct VialSetting: Identifiable, Hashable {
    enum Kind: Hashable {
        case milliseconds(ClosedRange<Int>)
        case count(ClosedRange<Int>)
        case toggle
    }

    let id: Int
    let section: String
    let label: String
    let help: String
    let size: Int
    let kind: Kind

    static let known: [VialSetting] = [
        VialSetting(
            id: 7, section: String(localized: "Tap-Hold"), label: String(localized: "Tapping term"),
            help: String(localized: "How long a key must be held to count as a hold."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 22, section: String(localized: "Tap-Hold"), label: String(localized: "Permissive hold"),
            help: String(localized: "Count a hold when another key is tapped while it's down."),
            size: 1, kind: .toggle),
        VialSetting(
            id: 23, section: String(localized: "Tap-Hold"), label: String(localized: "Hold on other key press"),
            help: String(localized: "Count a hold as soon as another key is pressed."), size: 1,
            kind: .toggle),
        VialSetting(
            id: 24, section: String(localized: "Tap-Hold"), label: String(localized: "Retro tapping"),
            help: String(localized: "Send the tap if a hold is released without pressing another key."),
            size: 1, kind: .toggle),
        VialSetting(
            id: 26, section: String(localized: "Tap-Hold"), label: String(localized: "Chordal hold"),
            help: String(localized: "Only count a hold when the other key is on the opposite hand."),
            size: 1, kind: .toggle),
        VialSetting(
            id: 25, section: String(localized: "Tap-Hold"), label: String(localized: "Quick tap term"),
            help: String(localized: "Tap then hold within this time to repeat the tap instead."),
            size: 2, kind: .milliseconds(0...1000)),
        VialSetting(
            id: 27, section: String(localized: "Tap-Hold"), label: String(localized: "Flow tap term"),
            help: String(localized: "While typing quickly, treat tap-hold keys as taps."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 20, section: String(localized: "Tap-Hold"), label: String(localized: "Tapping toggle"),
            help: String(localized: "Taps needed to toggle a TT layer key."), size: 1,
            kind: .count(1...20)),
        VialSetting(
            id: 2, section: String(localized: "Combos"), label: String(localized: "Combo term"),
            help: String(localized: "How close together combo keys must be pressed."), size: 2,
            kind: .milliseconds(0...500)),
        VialSetting(
            id: 5, section: String(localized: "One-Shot Keys"), label: String(localized: "Tap toggle"),
            help: String(localized: "Taps needed to lock a one-shot key on."), size: 1,
            kind: .count(0...20)),
        VialSetting(
            id: 6, section: String(localized: "One-Shot Keys"), label: String(localized: "Timeout"),
            help: String(localized: "How long a one-shot key waits for the next key."), size: 2,
            kind: .milliseconds(0...10000)),
        VialSetting(
            id: 4, section: String(localized: "Auto Shift"), label: String(localized: "Timeout"),
            help: String(localized: "Hold a key this long to get its shifted character."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 18, section: String(localized: "Typing"), label: String(localized: "Tap code delay"),
            help: String(localized: "Pause between press and release for sent keys."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 19, section: String(localized: "Typing"), label: String(localized: "Tap-hold Caps Lock delay"),
            help: String(localized: "How long Caps Lock is held when tapped from a tap-hold key."), size: 2, kind: .milliseconds(0...1000)),
        VialSetting(
            id: 9, section: String(localized: "Mouse Keys"), label: String(localized: "Delay"),
            help: String(localized: "Wait before the cursor starts moving."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 10, section: String(localized: "Mouse Keys"), label: String(localized: "Interval"),
            help: String(localized: "Time between cursor movements."), size: 2, kind: .milliseconds(0...1000)
        ),
        VialSetting(
            id: 11, section: String(localized: "Mouse Keys"), label: String(localized: "Move delta"),
            help: String(localized: "Distance per movement."), size: 2, kind: .count(1...100)),
        VialSetting(
            id: 12, section: String(localized: "Mouse Keys"), label: String(localized: "Max speed"),
            help: String(localized: "Top cursor speed."), size: 2, kind: .count(1...100)),
        VialSetting(
            id: 13, section: String(localized: "Mouse Keys"), label: String(localized: "Time to max"),
            help: String(localized: "Steps to reach top speed."), size: 2, kind: .count(0...200)),
        VialSetting(
            id: 14, section: String(localized: "Mouse Keys"), label: String(localized: "Wheel delay"),
            help: String(localized: "Wait before scrolling starts."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 15, section: String(localized: "Mouse Keys"), label: String(localized: "Wheel interval"),
            help: String(localized: "Time between scroll steps."), size: 2,
            kind: .milliseconds(0...1000)),
        VialSetting(
            id: 16, section: String(localized: "Mouse Keys"), label: String(localized: "Wheel max speed"),
            help: String(localized: "Top scroll speed."), size: 2, kind: .count(1...100)),
        VialSetting(
            id: 17, section: String(localized: "Mouse Keys"), label: String(localized: "Wheel time to max"),
            help: String(localized: "Steps to reach top scroll speed."), size: 2,
            kind: .count(0...200)),
    ]
}
