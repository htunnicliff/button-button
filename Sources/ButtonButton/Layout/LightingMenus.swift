import Foundation

struct MenuOption: Hashable {
    let label: String
    let value: Int
}

/// One control from a VIA "menus" block (or a built-in fallback), bound to a custom channel/value.
struct MenuControl: Identifiable, Hashable {
    enum Kind: Hashable {
        case range(min: Int, max: Int)
        case dropdown([MenuOption])
        case toggle(off: Int, on: Int)
        case color
    }

    let section: String
    let label: String
    let kind: Kind
    let channel: UInt8
    let valueID: UInt8
    let extra: [UInt8]
    /// The menu's name for this value, such as "id_qmk_rgblight_effect", used by `showIf` conditions.
    var identifier: String = ""
    /// A VIA condition such as "{id_qmk_rgblight_effect} != 0"; the control is hidden while it is false.
    var showIf: String?

    var id: String { "\(channel)-\(valueID)-" + extra.map { String($0) }.joined(separator: ".") }

    var byteCount: Int {
        switch kind {
        case .range(_, let max): return max > 255 ? 2 : 1
        case .color: return 2
        default: return 1
        }
    }
}

enum MenuParser {
    static func parse(_ menus: Any?) -> [MenuControl] {
        guard let list = menus as? [Any] else { return [] }
        var controls: [MenuControl] = []
        for menu in list {
            if let name = menu as? String {
                controls += builtin(named: name)
            } else {
                walk(menu, section: "Lighting", into: &controls)
            }
        }
        var seen = Set<String>()
        return controls.filter { seen.insert($0.id).inserted }
    }

    private static func walk(_ node: Any, section: String, into controls: inout [MenuControl]) {
        if let list = node as? [Any] {
            for child in list { walk(child, section: section, into: &controls) }
            return
        }
        guard let dict = node as? [String: Any] else { return }
        let label = dict["label"] as? String ?? ""

        if let type = dict["type"] as? String,
            let content = dict["content"] as? [Any],
            let identifier = content.first as? String, identifier.hasPrefix("id_")
        {
            if var control = makeControl(type: type, label: label, section: section, content: content, options: dict["options"]) {
                control.identifier = identifier
                control.showIf = dict["showIf"] as? String
                controls.append(control)
            }
            return
        }
        if let content = dict["content"] {
            // A whole group can be conditional too; pass its condition down to its controls.
            var nested: [MenuControl] = []
            walk(content, section: label.isEmpty ? section : label, into: &nested)
            if let condition = dict["showIf"] as? String {
                nested = nested.map { control in
                    var control = control
                    control.showIf = control.showIf.map { "(\(condition)) && (\($0))" } ?? condition
                    return control
                }
            }
            controls += nested
        }
    }

    private static func makeControl(type: String, label: String, section: String, content: [Any], options: Any?) -> MenuControl? {
        let numbers = content.dropFirst().compactMap { jsonInt($0) }
        guard numbers.count >= 2 else { return nil }
        let channel = UInt8(truncatingIfNeeded: numbers[0])
        let valueID = UInt8(truncatingIfNeeded: numbers[1])
        let extra = numbers.dropFirst(2).map { UInt8(truncatingIfNeeded: $0) }
        let optionList = options as? [Any] ?? []

        let kind: MenuControl.Kind
        switch type {
        case "range":
            let bounds = optionList.compactMap { jsonInt($0) }
            kind = .range(min: bounds.first ?? 0, max: bounds.count > 1 ? bounds[1] : 255)
        case "dropdown":
            var choices: [MenuOption] = []
            for (index, option) in optionList.enumerated() {
                if let text = option as? String {
                    choices.append(MenuOption(label: text, value: index))
                } else if let pair = option as? [Any], let text = pair.first as? String {
                    let value = pair.count > 1 ? (jsonInt(pair[1]) ?? index) : index
                    choices.append(MenuOption(label: text, value: value))
                }
            }
            guard !choices.isEmpty else { return nil }
            kind = .dropdown(choices)
        case "toggle":
            let values = optionList.compactMap { jsonInt($0) }
            kind = .toggle(off: values.first ?? 0, on: values.count > 1 ? values[1] : 1)
        case "color":
            kind = .color
        default:
            return nil
        }
        return MenuControl(
            section: section, label: label.isEmpty ? "Value \(valueID)" : label,
            kind: kind, channel: channel, valueID: valueID, extra: Array(extra))
    }

    /// VIA's stock menus, used when a definition names them ("qmk_rgb_matrix") or has none at all.
    /// Channels: 1 backlight, 2 underglow (RGB Light), 3 RGB Matrix, 4 audio.
    static func builtin(named name: String) -> [MenuControl] {
        switch name {
        case "qmk_rgb_matrix":
            return rgbControls(channel: 3, prefix: "id_qmk_rgb_matrix", section: String(localized: "RGB Matrix"), effects: rgbMatrixEffects)
        case "qmk_rgblight":
            return rgbControls(channel: 2, prefix: "id_qmk_rgblight", section: String(localized: "Underglow"), effects: rgbLightEffects)
        case "qmk_backlight":
            return backlightControls
        case "qmk_backlight_rgblight":
            return backlightControls
                + rgbControls(channel: 2, prefix: "id_qmk_rgblight", section: String(localized: "Underglow"), effects: rgbLightEffects)
        case "qmk_audio":
            return [
                MenuControl(
                    section: String(localized: "Audio"), label: String(localized: "Audio"), kind: .toggle(off: 0, on: 1), channel: 4,
                    valueID: 1, extra: [],
                    identifier: "id_qmk_audio_enable"),
                MenuControl(
                    section: String(localized: "Audio"), label: String(localized: "Clicky Sounds"), kind: .toggle(off: 0, on: 1),
                    channel: 4, valueID: 2, extra: [],
                    identifier: "id_qmk_audio_clicky_enable"),
            ]
        default:
            return []
        }
    }

    /// Every stock menu, for probing a keyboard that has no definition.
    static let probeOrder = ["qmk_rgb_matrix", "qmk_rgblight", "qmk_backlight", "qmk_audio"]

    private static let backlightControls = [
        MenuControl(
            section: String(localized: "Backlight"), label: String(localized: "Brightness"), kind: .range(min: 0, max: 255), channel: 1,
            valueID: 1, extra: [],
            identifier: "id_qmk_backlight_brightness"),
        MenuControl(
            section: String(localized: "Backlight"), label: String(localized: "Effect"),
            kind: .dropdown([
                MenuOption(label: String(localized: "Off"), value: 0), MenuOption(label: String(localized: "Breathing"), value: 1),
            ]),
            channel: 1, valueID: 2, extra: [], identifier: "id_qmk_backlight_effect"),
    ]

    static func rgbControls(channel: UInt8, prefix: String, section: String, effects: [String]) -> [MenuControl] {
        let effectID = "\(prefix)_effect"
        return [
            MenuControl(
                section: section, label: String(localized: "Brightness"), kind: .range(min: 0, max: 255), channel: channel, valueID: 1,
                extra: [],
                identifier: "\(prefix)_brightness"),
            MenuControl(
                section: section, label: String(localized: "Effect"),
                kind: .dropdown(effects.enumerated().map { MenuOption(label: $0.element, value: $0.offset) }),
                channel: channel, valueID: 2, extra: [], identifier: effectID),
            MenuControl(
                section: section, label: String(localized: "Effect Speed"), kind: .range(min: 0, max: 255), channel: channel, valueID: 3,
                extra: [],
                identifier: "\(prefix)_effect_speed", showIf: "{\(effectID)} != 0"),
            MenuControl(
                section: section, label: String(localized: "Color"), kind: .color, channel: channel, valueID: 4, extra: [],
                identifier: "\(prefix)_color", showIf: "{\(effectID)} != 0"),
        ]
    }

    /// QMK's RGB Light (underglow) modes, in firmware order.
    static let rgbLightEffects = [
        "All Off", "Solid Color", "Breathing 1", "Breathing 2", "Breathing 3", "Breathing 4",
        "Rainbow Mood 1", "Rainbow Mood 2", "Rainbow Mood 3",
        "Rainbow Swirl 1", "Rainbow Swirl 2", "Rainbow Swirl 3", "Rainbow Swirl 4", "Rainbow Swirl 5", "Rainbow Swirl 6",
        "Snake 1", "Snake 2", "Snake 3", "Snake 4", "Snake 5", "Snake 6", "Knight 1", "Knight 2", "Knight 3", "Christmas",
        "Gradient 1", "Gradient 2", "Gradient 3", "Gradient 4", "Gradient 5", "Gradient 6", "Gradient 7", "Gradient 8",
        "Gradient 9", "Gradient 10", "RGB Test", "Alternating",
        "Twinkle 1", "Twinkle 2", "Twinkle 3", "Twinkle 4", "Twinkle 5", "Twinkle 6",
    ]

    /// Parses the older (VIA v2) "lighting" field: a stock menu name, "none", or an object that
    /// extends a stock menu with the firmware's own effect list.
    static func parseLegacyLighting(_ value: Any?) -> [MenuControl]? {
        if let name = value as? String {
            return name == "none" ? [] : builtin(named: name)
        }
        guard let object = value as? [String: Any], let base = object["extends"] as? String else { return nil }
        var controls = builtin(named: base)
        func names(_ key: String) -> [String]? {
            guard let list = object[key] as? [Any] else { return nil }
            return list.compactMap { ($0 as? [Any])?.first as? String ?? $0 as? String }
        }
        func replaceEffects(channel: UInt8, with effects: [String]) {
            controls = controls.map { control in
                guard control.channel == channel, control.valueID == 2, case .dropdown = control.kind else { return control }
                var updated = control
                updated = MenuControl(
                    section: control.section, label: control.label,
                    kind: .dropdown(effects.enumerated().map { MenuOption(label: $0.element, value: $0.offset) }),
                    channel: control.channel, valueID: control.valueID, extra: control.extra,
                    identifier: control.identifier, showIf: control.showIf)
                return updated
            }
        }
        if let effects = names("effects") {
            replaceEffects(channel: base == "qmk_backlight_rgblight" ? 2 : (base == "qmk_rgb_matrix" ? 3 : 2), with: effects)
        }
        if let underglow = names("underglowEffects") { replaceEffects(channel: 2, with: underglow) }
        return controls
    }

    /// VIA's default RGB Matrix effect names. The real list depends on which effects the firmware enables.
    static let rgbMatrixEffects = [
        "All Off", "Solid Color", "Alphas Mods", "Gradient Up/Down", "Gradient Left/Right", "Breathing",
        "Band Sat.", "Band Val.", "Pinwheel Sat.", "Pinwheel Val.", "Spiral Sat.", "Spiral Val.",
        "Cycle All", "Cycle Left/Right", "Cycle Up/Down", "Rainbow Moving Chevron", "Cycle Out/In",
        "Cycle Out/In Dual", "Cycle Pinwheel", "Cycle Spiral", "Dual Beacon", "Rainbow Beacon",
        "Rainbow Pinwheels", "Raindrops", "Jellybean Raindrops", "Hue Breathing", "Hue Pendulum",
        "Hue Wave", "Typing Heatmap", "Digital Rain", "Solid Reactive Simple", "Solid Reactive",
        "Solid Reactive Wide", "Solid Reactive Multi Wide", "Solid Reactive Cross",
        "Solid Reactive Multi Cross", "Solid Reactive Nexus", "Solid Reactive Multi Nexus", "Splash",
        "Multi Splash", "Solid Splash", "Solid Multi Splash",
    ]
}

/// Evaluates VIA's `showIf` conditions, such as "{id_qmk_rgblight_effect} != 0 && {id_x} != 35".
/// Supports integer comparisons (==, !=, <, <=, >, >=), &&, ||, ! and parentheses.
/// Anything it can't parse counts as true, so a control is never hidden by mistake.
enum ShowIfCondition {
    static func evaluate(_ expression: String, values: [String: Int]) -> Bool {
        var parser = Parser(tokens: tokenize(expression), values: values)
        guard let result = parser.parseOr(), parser.isAtEnd else { return true }
        return result != 0
    }

    private enum Token: Equatable {
        case number(Int)
        case identifier(String)
        case op(String)
        case open, close
    }

    private static func tokenize(_ text: String) -> [Token]? {
        var tokens: [Token] = []
        let chars = Array(text)
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if char.isWhitespace {
                index += 1
                continue
            }
            if char == "{" {
                guard let close = chars[index...].firstIndex(of: "}") else { return nil }
                tokens.append(.identifier(String(chars[(index + 1)..<close]).trimmingCharacters(in: .whitespaces)))
                index = close + 1
            } else if char.isNumber {
                var end = index
                while end < chars.count, chars[end].isNumber || chars[end] == "x" || chars[end].isHexDigit { end += 1 }
                let literal = String(chars[index..<end])
                guard let value = literal.hasPrefix("0x") ? Int(literal.dropFirst(2), radix: 16) : Int(literal) else { return nil }
                tokens.append(.number(value))
                index = end
            } else if char == "(" {
                tokens.append(.open)
                index += 1
            } else if char == ")" {
                tokens.append(.close)
                index += 1
            } else {
                let two = index + 1 < chars.count ? String(chars[index...index + 1]) : ""
                if ["==", "!=", "<=", ">=", "&&", "||"].contains(two) {
                    tokens.append(.op(two))
                    index += 2
                } else if ["<", ">", "!"].contains(String(char)) {
                    tokens.append(.op(String(char)))
                    index += 1
                } else {
                    return nil
                }
            }
        }
        return tokens
    }

    private struct Parser {
        var tokens: [Token]
        let values: [String: Int]
        var position = 0

        init(tokens: [Token]?, values: [String: Int]) {
            self.tokens = tokens ?? [.op("?")]
            self.values = values
        }

        var isAtEnd: Bool { position == tokens.count }

        private mutating func next() -> Token? {
            guard position < tokens.count else { return nil }
            defer { position += 1 }
            return tokens[position]
        }

        private func peek() -> Token? { position < tokens.count ? tokens[position] : nil }

        mutating func parseOr() -> Int? {
            guard var left = parseAnd() else { return nil }
            while peek() == .op("||") {
                _ = next()
                guard let right = parseAnd() else { return nil }
                left = (left != 0 || right != 0) ? 1 : 0
            }
            return left
        }

        mutating func parseAnd() -> Int? {
            guard var left = parseComparison() else { return nil }
            while peek() == .op("&&") {
                _ = next()
                guard let right = parseComparison() else { return nil }
                left = (left != 0 && right != 0) ? 1 : 0
            }
            return left
        }

        mutating func parseComparison() -> Int? {
            guard let left = parseUnary() else { return nil }
            guard case .op(let op)? = peek(), ["==", "!=", "<", "<=", ">", ">="].contains(op) else { return left }
            _ = next()
            guard let right = parseUnary() else { return nil }
            let result: Bool
            switch op {
            case "==": result = left == right
            case "!=": result = left != right
            case "<": result = left < right
            case "<=": result = left <= right
            case ">": result = left > right
            default: result = left >= right
            }
            return result ? 1 : 0
        }

        mutating func parseUnary() -> Int? {
            if peek() == .op("!") {
                _ = next()
                return parseUnary().map { $0 == 0 ? 1 : 0 }
            }
            switch next() {
            case .number(let value)?: return value
            case .identifier(let name)?: return values[name] ?? 0
            case .open?:
                let value = parseOr()
                guard next() == .close else { return nil }
                return value
            default: return nil
            }
        }
    }
}
