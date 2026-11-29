import Foundation

struct KeycodeEntry: Identifiable, Hashable {
    let code: UInt16
    let label: String
    let help: String
    var id: UInt16 { code }
}

struct KeycodeCategory: Identifiable {
    let name: String
    let entries: [KeycodeEntry]
    var id: String { name }
}

/// QMK keycode values (keycodes v1, used by VIA protocol 12+ and Keychron's V Max firmware).
enum Keycodes {
    static func hex(_ code: UInt16) -> String { String(format: "0x%04X", code) }

    static let basicLabels: [UInt16: String] = {
        var map: [UInt16: String] = [0x00: "None", 0x01: "▽"]
        for (index, letter) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { map[UInt16(0x04 + index)] = String(letter) }
        for (index, digit) in "1234567890".enumerated() { map[UInt16(0x1E + index)] = String(digit) }
        for index in 0..<12 { map[UInt16(0x3A + index)] = "F\(index + 1)" }
        for index in 0..<12 { map[UInt16(0x68 + index)] = "F\(index + 13)" }
        for index in 0..<9 { map[UInt16(0x59 + index)] = "P\(index + 1)" }
        for index in 0..<9 { map[UInt16(0x87 + index)] = "Int\(index + 1)" }
        for index in 0..<9 { map[UInt16(0x90 + index)] = "Lang\(index + 1)" }
        let fixed: [(UInt16, String)] = [
            (0x28, "Enter"), (0x29, "Esc"), (0x2A, "Bksp"), (0x2B, "Tab"), (0x2C, "Space"),
            (0x2D, "-"), (0x2E, "="), (0x2F, "["), (0x30, "]"), (0x31, "\\"), (0x32, "#~"),
            (0x33, ";"), (0x34, "'"), (0x35, "`"), (0x36, ","), (0x37, "."), (0x38, "/"),
            (0x39, "Caps"), (0x46, "PrtSc"), (0x47, "ScrLk"), (0x48, "Pause"), (0x49, "Ins"),
            (0x4A, "Home"), (0x4B, "PgUp"), (0x4C, "Del"), (0x4D, "End"), (0x4E, "PgDn"),
            (0x4F, "→"), (0x50, "←"), (0x51, "↓"), (0x52, "↑"),
            (0x53, "NumLk"), (0x54, "P/"), (0x55, "P*"), (0x56, "P-"), (0x57, "P+"), (0x58, "PEnt"),
            (0x62, "P0"), (0x63, "P."), (0x64, "ISO\\"), (0x65, "App"), (0x66, "KbPwr"), (0x67, "P="),
            (0x74, "Exec"), (0x75, "Help"), (0x76, "Menu"), (0x77, "Select"), (0x78, "StopKey"),
            (0x79, "Again"), (0x7A, "Undo"), (0x7B, "Cut"), (0x7C, "Copy"), (0x7D, "Paste"),
            (0x7E, "Find"), (0x7F, "KbMute"), (0x80, "KbVol+"), (0x81, "KbVol-"),
            (0xA5, "SysPwr"), (0xA6, "Sleep"), (0xA7, "Wake"),
            (0xA8, "Mute"), (0xA9, "Vol+"), (0xAA, "Vol-"), (0xAB, "Next"), (0xAC, "Prev"),
            (0xAD, "Stop"), (0xAE, "Play"), (0xAF, "MSel"), (0xB0, "Eject"), (0xB1, "Mail"),
            (0xB2, "Calc"), (0xB3, "MyComp"), (0xB4, "Search"), (0xB5, "WebHome"), (0xB6, "WebBack"),
            (0xB7, "WebFwd"), (0xB8, "WebStop"), (0xB9, "Refresh"), (0xBA, "Favs"),
            (0xBB, "FFwd"), (0xBC, "Rewind"), (0xBD, "Bri+"), (0xBE, "Bri-"), (0xBF, "CtlPanel"),
            (0xC0, "Assist"), (0xC1, "MCtl"), (0xC2, "LPad"),
            (0xCD, "Ms↑"), (0xCE, "Ms↓"), (0xCF, "Ms←"), (0xD0, "Ms→"),
            (0xD1, "Click1"), (0xD2, "Click2"), (0xD3, "Click3"),
            (0xE0, "LCtl"), (0xE1, "LSft"), (0xE2, "LOpt"), (0xE3, "LCmd"),
            (0xE4, "RCtl"), (0xE5, "RSft"), (0xE6, "ROpt"), (0xE7, "RCmd"),
        ]
        for (code, label) in fixed { map[code] = label }
        return map
    }()

    /// Lowercased label → keycode, for typing names like "Enter" or "LCmd" into macros or the hex box.
    static let reverseBasic: [String: UInt16] = {
        var map: [String: UInt16] = [:]
        for (code, label) in basicLabels.sorted(by: { $0.key < $1.key }) where map[label.lowercased()] == nil {
            map[label.lowercased()] = code
        }
        return map
    }()

    static let specialLabels: [UInt16: String] = {
        var map: [UInt16: String] = [:]
        let legacyRGB = ["RGB Tog", "RGB Mode+", "RGB Mode-", "RGB Hue+", "RGB Hue-", "RGB Sat+",
                         "RGB Sat-", "RGB Val+", "RGB Val-", "RGB Spd+", "RGB Spd-"]
        for (index, label) in legacyRGB.enumerated() { map[UInt16(0x7820 + index)] = label }
        let matrixRGB = ["RM On", "RM Off", "RM Tog", "RM Next", "RM Prev", "RM Hue+", "RM Hue-",
                         "RM Sat+", "RM Sat-", "RM Val+", "RM Val-", "RM Spd+", "RM Spd-"]
        for (index, label) in matrixRGB.enumerated() { map[UInt16(0x7840 + index)] = label }
        map[0x7C00] = "Boot"
        map[0x7C01] = "Reboot"
        map[0x7C03] = "Clear EEPROM"
        return map
    }()

    static func modsLabel(_ mods: Int) -> String {
        let side = mods & 0x10 != 0 ? "R" : "L"
        var parts: [String] = []
        if mods & 0x01 != 0 { parts.append(side + "Ctl") }
        if mods & 0x02 != 0 { parts.append(side + "Sft") }
        if mods & 0x04 != 0 { parts.append(side + "Opt") }
        if mods & 0x08 != 0 { parts.append(side + "Cmd") }
        return parts.isEmpty ? "?" : parts.joined(separator: "+")
    }

    private static func basicName(_ code: Int) -> String {
        basicLabels[UInt16(code & 0xFF)] ?? hex(UInt16(code & 0xFF))
    }

    /// Short label for a keycap.
    static func label(for code: UInt16, custom: [CustomKeycode] = []) -> String {
        let value = Int(code)
        switch value {
        case 0x0000...0x00FF:
            return basicLabels[code] ?? hex(code)
        case 0x0100...0x1FFF:
            return "\(modsLabel((value >> 8) & 0x1F))(\(basicName(value)))"
        case 0x2000...0x3FFF:
            return "\(basicName(value))\n/\(modsLabel((value >> 8) & 0x1F))"
        case 0x4000...0x4FFF:
            return "\(basicName(value))\n/L\((value >> 8) & 0x0F)"
        case 0x5000...0x51FF:
            return "LM\((value >> 5) & 0x0F)(\(modsLabel(value & 0x1F)))"
        case 0x5200...0x521F:
            return "TO(\(value & 0x1F))"
        case 0x5220...0x523F:
            return "MO(\(value & 0x1F))"
        case 0x5240...0x525F:
            return "DF(\(value & 0x1F))"
        case 0x5260...0x527F:
            return "TG(\(value & 0x1F))"
        case 0x5280...0x529F:
            return "OSL(\(value & 0x1F))"
        case 0x52A0...0x52BF:
            return "OSM(\(modsLabel(value & 0x1F)))"
        case 0x52C0...0x52DF:
            return "TT(\(value & 0x1F))"
        case 0x7700...0x777F:
            return "M\(value - 0x7700)"
        case 0x7E00...0x7E3F:
            let index = value - 0x7E00
            return index < custom.count ? custom[index].display : "KB\(index)"
        case 0x7E40...0x7E5F:
            return "USER\(value - 0x7E40)"
        default:
            return specialLabels[code] ?? hex(code)
        }
    }

    /// Accepts "0x2004", "KC_A", "a", "Enter", "LCmd"...
    static func parseKeycode(_ text: String) -> UInt16? {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased().hasPrefix("0x") { return UInt16(trimmed.dropFirst(2), radix: 16) }
        if trimmed.lowercased().hasPrefix("kc_") { trimmed = String(trimmed.dropFirst(3)) }
        return reverseBasic[trimmed.lowercased()]
    }

    private static func range(_ first: Int, _ last: Int) -> [UInt16] {
        (first...last).map { UInt16($0) }
    }

    static func categories(layers: Int, macroCount: Int, custom: [CustomKeycode]) -> [KeycodeCategory] {
        func entries(_ codes: [UInt16], help: (UInt16) -> String = { _ in "" }) -> [KeycodeEntry] {
            codes.map { code in
                let extra = help(code)
                return KeycodeEntry(code: code, label: label(for: code, custom: custom),
                                    help: extra.isEmpty ? hex(code) : "\(extra) · \(hex(code))")
            }
        }

        var result: [KeycodeCategory] = []

        var basic: [UInt16] = [0x29]
        basic += range(0x3A, 0x45)
        basic.append(0x35)
        basic += range(0x1E, 0x27)
        basic += [0x2D, 0x2E, 0x2A, 0x2B]
        basic += range(0x04, 0x1D)
        basic += [0x2F, 0x30, 0x31, 0x39, 0x33, 0x34, 0x28, 0x36, 0x37, 0x38, 0x2C, 0x32, 0x64]
        result.append(KeycodeCategory(name: "Basic", entries: entries(basic)))

        var navigation: [UInt16] = range(0xE0, 0xE7)
        navigation += [0x52, 0x51, 0x50, 0x4F, 0x4A, 0x4D, 0x4B, 0x4E, 0x49, 0x4C, 0x46, 0x47, 0x48, 0x65]
        result.append(KeycodeCategory(name: "Mods & Nav", entries: entries(
            navigation,
            help: { code in
                switch code {
                case 0xE2, 0xE6: return "Option / Alt"
                case 0xE3, 0xE7: return "Command / Win"
                default: return ""
                }
            }
        )))

        var media: [UInt16] = [0xA8, 0xAA, 0xA9, 0xAC, 0xAE, 0xAB, 0xAD, 0xBD, 0xBE, 0xC1, 0xC2, 0xB2, 0xB4, 0xA6]
        media += range(0x68, 0x73)
        result.append(KeycodeCategory(name: "Media & Mac", entries: entries(
            media,
            help: { code in
                switch code {
                case 0xBD, 0xBE: return "Screen brightness"
                case 0xC1: return "Mission Control"
                case 0xC2: return "Launchpad"
                default: return ""
                }
            }
        )))

        let layerKinds: [(String, Int, String)] = [
            ("MO", 0x5220, "Hold for layer"), ("TG", 0x5260, "Toggle layer"), ("TO", 0x5200, "Switch to layer"),
            ("TT", 0x52C0, "Hold, or tap 5× to toggle"), ("OSL", 0x5280, "Next key on layer"), ("DF", 0x5240, "Set default layer"),
        ]
        var layerEntries: [KeycodeEntry] = []
        for (_, base, help) in layerKinds {
            layerEntries += entries((0..<max(layers, 1)).map { UInt16(base + $0) }, help: { _ in help })
        }
        result.append(KeycodeCategory(name: "Layers", entries: layerEntries))

        var lighting = entries(range(0x7820, 0x782A), help: { _ in "Classic RGB code (what Keychron's firmware uses)" })
        lighting += entries(range(0x7840, 0x784C), help: { _ in "Newer QMK RGB Matrix code" })
        result.append(KeycodeCategory(name: "Lighting", entries: lighting))

        if !custom.isEmpty {
            result.append(KeycodeCategory(name: "Keychron", entries: entries(
                (0..<min(custom.count, 64)).map { UInt16(0x7E00 + $0) },
                help: { code in
                    let index = Int(code) - 0x7E00
                    return index < custom.count ? custom[index].name : ""
                }
            )))
        }

        if macroCount > 0 {
            result.append(KeycodeCategory(name: "Macros", entries: entries(
                (0..<min(macroCount, 128)).map { UInt16(0x7700 + $0) },
                help: { _ in "Edit in the Macros tab" }
            )))
        }

        var numpad: [UInt16] = [0x53, 0x54, 0x55, 0x56, 0x57, 0x58]
        numpad += range(0x59, 0x63)
        numpad.append(0x67)
        result.append(KeycodeCategory(name: "Numpad", entries: entries(numpad)))

        var special: [UInt16] = [0x0000, 0x0001, 0x7C00, 0x7C01, 0x7C03]
        special += range(0xCD, 0xD3)
        special += range(0x7A, 0x7E)
        result.append(KeycodeCategory(name: "Special", entries: entries(
            special,
            help: { code in
                switch code {
                case 0x0000: return "Do nothing"
                case 0x0001: return "Transparent: use the key from the layer below"
                case 0x7C00: return "Jump to bootloader (for flashing firmware)"
                case 0x7C03: return "Wipe saved settings"
                default: return ""
                }
            }
        )))

        return result.filter { !$0.entries.isEmpty }
    }
}

// MARK: - Composite keycodes

/// Modifier bits as QMK packs them into composite keycodes (5 bits: Ctrl, Shift, Alt/Option, GUI/Command, right-hand flag).
struct ModifierSet: OptionSet, Hashable {
    let rawValue: Int

    static let control = ModifierSet(rawValue: 0x01)
    static let shift = ModifierSet(rawValue: 0x02)
    static let option = ModifierSet(rawValue: 0x04)
    static let command = ModifierSet(rawValue: 0x08)
    /// When set, the modifiers above mean the right-hand keys.
    static let right = ModifierSet(rawValue: 0x10)

    static let all: [(ModifierSet, String, String)] = [
        (.control, "⌃", "Control"), (.option, "⌥", "Option"), (.shift, "⇧", "Shift"), (.command, "⌘", "Command"),
    ]

    var hasAnyKey: Bool { !subtracting(.right).isEmpty }
}

/// A keycode broken into the parts a person thinks in: a base key plus what holding or combining does.
struct KeycodeComposition: Hashable {
    enum Behavior: String, CaseIterable, Identifiable, Hashable {
        /// Sends the base key with modifiers held, like ⌘C.
        case combo
        /// Tap for the base key, hold for the modifiers (QMK mod-tap).
        case modTap
        /// Tap for the base key, hold for a layer (QMK layer-tap).
        case layerTap

        var id: Self { self }
    }

    var behavior: Behavior = .combo
    var base: UInt8 = 0x04
    var modifiers: ModifierSet = []
    var layer = 1

    /// Layer-tap can only address layers 0–15.
    static let layerTapRange = 0...15

    var keycode: UInt16? {
        let mods = modifiers.rawValue & 0x1F
        switch behavior {
        case .combo:
            guard modifiers.hasAnyKey else { return UInt16(base) }
            return UInt16(mods << 8 | Int(base))
        case .modTap:
            guard modifiers.hasAnyKey else { return nil }
            return UInt16(0x2000 | mods << 8 | Int(base))
        case .layerTap:
            guard Self.layerTapRange.contains(layer) else { return nil }
            return UInt16(0x4000 | layer << 8 | Int(base))
        }
    }

    init(behavior: Behavior = .combo, base: UInt8 = 0x04, modifiers: ModifierSet = [], layer: Int = 1) {
        self.behavior = behavior
        self.base = base
        self.modifiers = modifiers
        self.layer = layer
    }

    /// Splits an existing keycode, or returns nil if it isn't a basic key or one of the composites above.
    init?(keycode: UInt16) {
        let value = Int(keycode)
        switch value {
        case 0x0000...0x00FF:
            self.init(base: UInt8(value))
        case 0x0100...0x1FFF:
            self.init(behavior: .combo, base: UInt8(value & 0xFF), modifiers: ModifierSet(rawValue: (value >> 8) & 0x1F))
        case 0x2000...0x3FFF:
            self.init(behavior: .modTap, base: UInt8(value & 0xFF), modifiers: ModifierSet(rawValue: (value >> 8) & 0x1F))
        case 0x4000...0x4FFF:
            self.init(behavior: .layerTap, base: UInt8(value & 0xFF), layer: (value >> 8) & 0x0F)
        default:
            return nil
        }
    }
}

extension Keycodes {
    /// KC_TRNS: the key does whatever the layer below it does.
    static let transparent: UInt16 = 0x0001
}
