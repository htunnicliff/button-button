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

/// QMK keycode values (keycodes v1, used by VIA protocol 12 and later).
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
            (0xD1, "Click1"), (0xD2, "Click2"), (0xD3, "Click3"), (0xD4, "Click4"), (0xD5, "Click5"),
            (0xD6, "Click6"), (0xD7, "Click7"), (0xD8, "Click8"),
            (0xD9, "Wheel↑"), (0xDA, "Wheel↓"), (0xDB, "Wheel←"), (0xDC, "Wheel→"),
            (0xDD, "Accel0"), (0xDE, "Accel1"), (0xDF, "Accel2"),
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
        let legacyRGB = [
            "RGB Tog", "RGB Mode+", "RGB Mode-", "RGB Hue+", "RGB Hue-", "RGB Sat+",
            "RGB Sat-", "RGB Val+", "RGB Val-", "RGB Spd+", "RGB Spd-",
        ]
        for (index, label) in legacyRGB.enumerated() { map[UInt16(0x7820 + index)] = label }
        let matrixRGB = [
            "RM On", "RM Off", "RM Tog", "RM Next", "RM Prev", "RM Hue+", "RM Hue-",
            "RM Sat+", "RM Sat-", "RM Val+", "RM Val-", "RM Spd+", "RM Spd-",
        ]
        for (index, label) in matrixRGB.enumerated() { map[UInt16(0x7840 + index)] = label }
        let matrixExtras = ["RM Flag+", "RM Flag-"]
        for (index, label) in matrixExtras.enumerated() { map[UInt16(0x784D + index)] = label }
        let backlight = ["BL On", "BL Off", "BL Tog", "BL-", "BL+", "BL Step", "BL Breath"]
        for (index, label) in backlight.enumerated() { map[UInt16(0x7800 + index)] = label }
        let ledMatrix = [
            "LM On", "LM Off", "LM Tog", "LM Next", "LM Prev", "LM Bri+", "LM Bri-",
            "LM Spd+", "LM Spd-", "LM Flag+", "LM Flag-",
        ]
        for (index, label) in ledMatrix.enumerated() { map[UInt16(0x7810 + index)] = label }
        let rgbModes = [
            "RGB Plain", "RGB Breathe", "RGB Rainbow", "RGB Swirl", "RGB Snake", "RGB Knight",
            "RGB Xmas", "RGB Gradient", "RGB Test", "RGB Twinkle",
        ]
        for (index, label) in rgbModes.enumerated() { map[UInt16(0x782B + index)] = label }

        let quantum: [(UInt16, String)] = [
            (0x7C00, "Boot"), (0x7C01, "Reboot"), (0x7C02, "Debug"), (0x7C03, "Clear EEPROM"),
            (0x7C10, "AS Down"), (0x7C11, "AS Up"), (0x7C12, "AS Report"), (0x7C13, "AS On"), (0x7C14, "AS Off"),
            (0x7C15, "AS Tog"), (0x7C16, "Esc\n/`"), (0x7C18, "LCtl\n/("), (0x7C19, "RCtl\n/)"),
            (0x7C1A, "LSft\n/("), (0x7C1B, "RSft\n/)"), (0x7C1C, "LOpt\n/("), (0x7C1D, "ROpt\n/)"),
            (0x7C1E, "RSft\n/Enter"),
            (0x7C50, "Combo On"), (0x7C51, "Combo Off"), (0x7C52, "Combo Tog"),
            (0x7C53, "DM Rec1"), (0x7C54, "DM Rec2"), (0x7C55, "DM Stop"), (0x7C56, "DM Play1"), (0x7C57, "DM Play2"),
            (0x7C58, "Leader"), (0x7C59, "Lock"), (0x7C5A, "OS On"), (0x7C5B, "OS Off"), (0x7C5C, "OS Tog"),
            (0x7C5D, "KO Tog"), (0x7C5E, "KO On"), (0x7C5F, "KO Off"),
            (0x7C73, "Caps\nWord"), (0x7C74, "AC On"), (0x7C75, "AC Off"), (0x7C76, "AC Tog"),
            (0x7C77, "Lower"), (0x7C78, "Upper"), (0x7C79, "Repeat"), (0x7C7A, "Alt\nRepeat"), (0x7C7B, "Layer\nLock"),
        ]
        for (code, label) in quantum { map[code] = label }

        let magic: [(UInt16, String)] = [
            (0x7000, "Ctl⇄Caps"), (0x7001, "Ctl⇄Caps Off"), (0x7002, "Ctl⇄Caps Tog"), (0x7003, "Caps≠Ctl"),
            (0x7004, "Caps=Ctl"), (0x7005, "LOpt⇄LCmd"), (0x7006, "LOpt⇄LCmd Off"), (0x7007, "ROpt⇄RCmd"),
            (0x7008, "ROpt⇄RCmd Off"), (0x7009, "Cmd On"), (0x700A, "Cmd Off"), (0x700B, "Cmd Tog"),
            (0x700C, "`⇄Esc"), (0x700D, "`⇄Esc Off"), (0x700E, "\\⇄Bksp"), (0x700F, "\\⇄Bksp Off"),
            (0x7010, "\\⇄Bksp Tog"), (0x7011, "NKRO On"), (0x7012, "NKRO Off"), (0x7013, "NKRO Tog"),
            (0x7014, "Opt⇄Cmd"), (0x7015, "Opt⇄Cmd Off"), (0x7016, "Opt⇄Cmd Tog"), (0x7017, "LCtl⇄LCmd"),
            (0x7018, "LCtl⇄LCmd Off"), (0x7019, "RCtl⇄RCmd"), (0x701A, "RCtl⇄RCmd Off"), (0x701B, "Ctl⇄Cmd"),
            (0x701C, "Ctl⇄Cmd Off"), (0x701D, "Ctl⇄Cmd Tog"), (0x701E, "Hands L"), (0x701F, "Hands R"),
            (0x7020, "Esc⇄Caps"), (0x7021, "Esc⇄Caps Off"), (0x7022, "Esc⇄Caps Tog"),
        ]
        for (code, label) in magic { map[code] = label }

        let audio: [(UInt16, String)] = [
            (0x7480, "Audio On"), (0x7481, "Audio Off"), (0x7482, "Audio Tog"), (0x748A, "Click Tog"),
            (0x748B, "Click On"), (0x748C, "Click Off"), (0x748D, "Click+"), (0x748E, "Click-"), (0x748F, "Click Reset"),
            (0x7490, "Music On"), (0x7491, "Music Off"), (0x7492, "Music Tog"), (0x7493, "Music Mode"),
            (0x7494, "Voice+"), (0x7495, "Voice-"),
        ]
        for (code, label) in audio { map[code] = label }

        let swap: [(UInt16, String)] = [
            (0x56F0, "Swap Tog"), (0x56F1, "Swap TT"), (0x56F2, "Swap Hold"), (0x56F3, "Swap Release"),
            (0x56F4, "Unswap"), (0x56F5, "Swap"), (0x56F6, "Swap OS"),
        ]
        for (code, label) in swap { map[code] = label }

        let connection: [(UInt16, String)] = [
            (0x7780, "Out Auto"), (0x7781, "Out Next"), (0x7782, "Out Prev"), (0x7783, "Out None"),
            (0x7784, "USB"), (0x7785, "2.4G"), (0x7786, "BT"), (0x7790, "BT Next"), (0x7791, "BT Prev"),
            (0x7792, "BT Unpair"), (0x7793, "BT 1"), (0x7794, "BT 2"), (0x7795, "BT 3"), (0x7796, "BT 4"), (0x7797, "BT 5"),
        ]
        for (code, label) in connection { map[code] = label }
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

    /// Which keycode numbering the firmware uses.
    enum Dialect: Equatable {
        /// QMK's current numbering (VIA protocol 12 and later).
        case current
        /// Older firmware (VIA protocol 11 and earlier) numbers everything past basic keys,
        /// modifiers and layer-tap differently, so ButtonButton only names and offers those.
        case legacy

        init(protocolVersion: Int?) {
            self = (protocolVersion ?? 12) < 12 ? .legacy : .current
        }

        /// Whether ButtonButton knows what `code` means in this numbering.
        func understands(_ code: UInt16) -> Bool {
            switch self {
            case .current: true
            case .legacy:
                code <= 0x00A4 || (0x00E0...0x00E7).contains(code) || (0x0100...0x1FFF).contains(code)
                    || (0x4000...0x4FFF).contains(code)
            }
        }
    }

    /// Short label for a keycap.
    static func label(for code: UInt16, custom: [CustomKeycode] = [], dialect: Dialect = .current) -> String {
        guard dialect.understands(code) else { return hex(code) }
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
        case 0x52E0...0x52FF:
            return "PDF(\(value & 0x1F))"
        case 0x5600...0x56EF:
            return "\(basicName(value))\n/Swap"
        case 0x5700...0x57FF:
            return "TD(\(value & 0xFF))"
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

    static func categories(
        layers: Int, macroCount: Int, custom: [CustomKeycode],
        tapDanceCount: Int = 0, dialect: Dialect = .current
    ) -> [KeycodeCategory] {
        func entries(_ codes: [UInt16], help: (UInt16) -> String = { _ in "" }) -> [KeycodeEntry] {
            codes.filter(dialect.understands).map { code in
                let extra = help(code)
                return KeycodeEntry(
                    code: code, label: label(for: code, custom: custom, dialect: dialect),
                    help: extra.isEmpty ? hex(code) : "\(extra) · \(hex(code))")
            }
        }
        func category(_ name: String, _ codes: [UInt16], help: [UInt16: String] = [:]) -> KeycodeCategory {
            KeycodeCategory(name: name, entries: entries(codes, help: { help[$0] ?? "" }))
        }

        var result: [KeycodeCategory] = []

        var basic: [UInt16] = [0x29]
        basic += range(0x3A, 0x45)
        basic.append(0x35)
        basic += range(0x1E, 0x27)
        basic += [0x2D, 0x2E, 0x2A, 0x2B]
        basic += range(0x04, 0x1D)
        basic += [0x2F, 0x30, 0x31, 0x39, 0x33, 0x34, 0x28, 0x36, 0x37, 0x38, 0x2C]
        result.append(category("Basic", basic))

        var navigation: [UInt16] = range(0xE0, 0xE7)
        navigation += [0x52, 0x51, 0x50, 0x4F, 0x4A, 0x4D, 0x4B, 0x4E, 0x49, 0x4C, 0x46, 0x47, 0x48, 0x65]
        result.append(
            category(
                "Mods & Nav", navigation,
                help: [
                    0xE2: "Option / Alt", 0xE6: "Option / Alt", 0xE3: "Command / Win", 0xE7: "Command / Win",
                ]))

        var media: [UInt16] = [0xA8, 0xAA, 0xA9, 0xAC, 0xAE, 0xAB, 0xAD, 0xBD, 0xBE, 0xC1, 0xC2, 0xB2, 0xB4, 0xA6]
        media += range(0x68, 0x73)
        result.append(
            category(
                "Media & Mac", media,
                help: [
                    0xBD: "Screen brightness", 0xBE: "Screen brightness", 0xC1: "Mission Control", 0xC2: "Launchpad",
                ]))

        var international: [UInt16] = [0x32, 0x64]
        international += range(0x87, 0x8F) + range(0x90, 0x98)
        result.append(
            category(
                "International", international,
                help: [
                    0x32: "ISO # and ~ (next to Enter)", 0x64: "ISO \\ and | (next to left Shift)",
                    0x87: "JIS Ro", 0x88: "JIS Katakana/Hiragana", 0x89: "JIS Yen", 0x8A: "JIS Henkan", 0x8B: "JIS Muhenkan",
                    0x90: "Korean Hangul / Japanese Kana", 0x91: "Korean Hanja / Japanese Eisu",
                ]))

        let layerKinds: [(Int, String)] = [
            (0x5220, "Hold for layer"), (0x5260, "Toggle layer"), (0x5200, "Switch to layer"),
            (0x52C0, "Hold, or tap 5× to toggle"), (0x5280, "Next key on layer"), (0x5240, "Set default layer"),
        ]
        var layerEntries: [KeycodeEntry] = []
        for (base, help) in layerKinds {
            layerEntries += entries((0..<max(layers, 1)).map { UInt16(base + $0) }, help: { _ in help })
        }
        layerEntries += entries(
            [0x7C7B, 0x7C77, 0x7C78],
            help: { code in
                [
                    0x7C7B: "Keep the current layer on until pressed again", 0x7C77: "Tri-layer: lower",
                    0x7C78: "Tri-layer: upper",
                ][code] ?? ""
            })
        result.append(KeycodeCategory(name: "Layers", entries: layerEntries))

        result.append(
            category(
                "Quantum",
                [
                    0x7C16, 0x7C73, 0x7C79, 0x7C7A, 0x7C58, 0x7C59, 0x7C18, 0x7C19, 0x7C1A,
                    0x7C1B, 0x7C1C, 0x7C1D, 0x7C1E, 0x7C13, 0x7C14, 0x7C15, 0x7C5A, 0x7C5B,
                    0x7C5C, 0x7C50, 0x7C51, 0x7C52, 0x7C5D, 0x7C76, 0x7C53, 0x7C54, 0x7C55,
                    0x7C56, 0x7C57,
                ],
                help: [
                    0x7C16: "Grave Escape: Esc, or ` with Shift or Command", 0x7C73: "Caps Word: capitalise the next word",
                    0x7C79: "Repeat the last key", 0x7C7A: "Repeat the last key's opposite (e.g. ↑ after ↓)",
                    0x7C58: "Leader key: start a leader sequence", 0x7C59: "Lock: keep the next key held",
                    0x7C18: "Space Cadet: Control when held, ( when tapped", 0x7C1A: "Space Cadet: Shift when held, ( when tapped",
                    0x7C1E: "Space Cadet: Shift when held, Enter when tapped",
                    0x7C13: "Auto Shift on", 0x7C14: "Auto Shift off", 0x7C15: "Auto Shift toggle",
                    0x7C5C: "One-shot keys toggle", 0x7C52: "Combos toggle", 0x7C5D: "Key overrides toggle",
                    0x7C76: "Autocorrect toggle", 0x7C53: "Dynamic macro: record 1", 0x7C56: "Dynamic macro: play 1",
                ]))

        result.append(
            category(
                "Mouse", range(0xCD, 0xDF),
                help: [
                    0xD1: "Left click", 0xD2: "Right click", 0xD3: "Middle click", 0xDD: "Slow cursor", 0xDF: "Fast cursor",
                ]))

        var lighting = entries(range(0x7820, 0x782A), help: { _ in "RGB Light (underglow)" })
        lighting += entries(range(0x782B, 0x7834), help: { _ in "RGB Light mode" })
        lighting += entries(range(0x7840, 0x784E), help: { _ in "RGB Matrix (per-key lighting)" })
        lighting += entries(range(0x7800, 0x7806), help: { _ in "Single-colour backlight" })
        lighting += entries(range(0x7810, 0x781A), help: { _ in "LED Matrix (single-colour per-key lighting)" })
        result.append(KeycodeCategory(name: "Lighting", entries: lighting))

        if !custom.isEmpty {
            result.append(
                KeycodeCategory(
                    name: "Keyboard",
                    entries: entries(
                        (0..<min(custom.count, 64)).map { UInt16(0x7E00 + $0) },
                        help: { code in
                            let index = Int(code) - 0x7E00
                            return index < custom.count ? custom[index].name : ""
                        }
                    )))
        }

        if macroCount > 0 {
            result.append(
                KeycodeCategory(
                    name: "Macros",
                    entries: entries(
                        (0..<min(macroCount, 128)).map { UInt16(0x7700 + $0) },
                        help: { _ in "Edit in the Macros tab" }
                    )))
        }

        if tapDanceCount > 0 {
            result.append(
                KeycodeCategory(
                    name: "Tap Dance",
                    entries: entries(
                        (0..<min(tapDanceCount, 256)).map { UInt16(0x5700 + $0) },
                        help: { _ in "Edit in the Tap Dance tab" }
                    )))
        }

        result.append(
            category(
                "Magic", range(0x7000, 0x7022),
                help: [
                    0x7000: "Swap Caps Lock and left Control", 0x7013: "Toggle N-key rollover",
                    0x7014: "Swap Option and Command", 0x7020: "Swap Escape and Caps Lock",
                ]))

        result.append(
            category(
                "Wireless", range(0x7780, 0x7786) + range(0x7790, 0x7797),
                help: [
                    0x7780: "Choose USB or wireless automatically", 0x7792: "Forget the current Bluetooth host",
                ]))

        result.append(category("Audio", range(0x7480, 0x7482) + range(0x748A, 0x7495)))
        result.append(category("Swap Hands", range(0x56F0, 0x56F6), help: [0x56F0: "Mirror the keyboard left to right"]))

        var numpad: [UInt16] = [0x53, 0x54, 0x55, 0x56, 0x57, 0x58]
        numpad += range(0x59, 0x63)
        numpad.append(0x67)
        result.append(category("Numpad", numpad))

        var special: [UInt16] = [0x0000, 0x0001, 0x7C00, 0x7C01, 0x7C02, 0x7C03]
        special += range(0x7A, 0x7E)
        special += [0x74, 0x75, 0x76, 0x77, 0x78, 0x79, 0x7F, 0x80, 0x81, 0xA5, 0xA7]
        result.append(
            category(
                "Special", special,
                help: [
                    0x0000: "Do nothing", 0x0001: "Transparent: use the key from the layer below",
                    0x7C00: "Jump to bootloader (for flashing firmware)", 0x7C03: "Wipe saved settings",
                    0x7C02: "Toggle QMK debug output",
                ]))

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
        /// The modifiers apply to the next key pressed (QMK one-shot mod).
        case oneShot
        /// Hold for a layer with modifiers held too (QMK layer-mod).
        case layerMod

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
        case .oneShot:
            guard modifiers.hasAnyKey else { return nil }
            return UInt16(0x52A0 | mods)
        case .layerMod:
            guard modifiers.hasAnyKey, Self.layerTapRange.contains(layer) else { return nil }
            return UInt16(0x5000 | layer << 5 | mods)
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
        case 0x5000...0x51FF:
            self.init(behavior: .layerMod, modifiers: ModifierSet(rawValue: value & 0x1F), layer: (value >> 5) & 0x0F)
        case 0x52A0...0x52BF:
            self.init(behavior: .oneShot, modifiers: ModifierSet(rawValue: value & 0x1F))
        default:
            return nil
        }
    }
}

extension Keycodes {
    /// KC_TRNS: the key does whatever the layer below it does.
    static let transparent: UInt16 = 0x0001
}
