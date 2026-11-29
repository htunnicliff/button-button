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
           let identifier = content.first as? String, identifier.hasPrefix("id_") {
            if let control = makeControl(type: type, label: label, section: section, content: content, options: dict["options"]) {
                controls.append(control)
            }
            return
        }
        if let content = dict["content"] {
            walk(content, section: label.isEmpty ? section : label, into: &controls)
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
        return MenuControl(section: section, label: label.isEmpty ? "Value \(valueID)" : label,
                           kind: kind, channel: channel, valueID: valueID, extra: Array(extra))
    }

    /// VIA's stock menus, used when a definition names them ("qmk_rgb_matrix") or has none at all.
    static func builtin(named name: String) -> [MenuControl] {
        switch name {
        case "qmk_rgb_matrix":
            return rgbControls(channel: 3, section: "RGB Matrix", effects: rgbMatrixEffects)
        case "qmk_rgblight":
            return rgbControls(channel: 2, section: "Underglow", effects: (0..<45).map { "Effect \($0)" })
        case "qmk_backlight":
            return [
                MenuControl(section: "Backlight", label: "Brightness", kind: .range(min: 0, max: 255), channel: 1, valueID: 1, extra: []),
                MenuControl(section: "Backlight", label: "Breathing", kind: .toggle(off: 0, on: 1), channel: 1, valueID: 2, extra: []),
            ]
        default:
            return []
        }
    }

    private static func rgbControls(channel: UInt8, section: String, effects: [String]) -> [MenuControl] {
        [
            MenuControl(section: section, label: "Brightness", kind: .range(min: 0, max: 255), channel: channel, valueID: 1, extra: []),
            MenuControl(section: section, label: "Effect",
                        kind: .dropdown(effects.enumerated().map { MenuOption(label: $0.element, value: $0.offset) }),
                        channel: channel, valueID: 2, extra: []),
            MenuControl(section: section, label: "Effect Speed", kind: .range(min: 0, max: 255), channel: channel, valueID: 3, extra: []),
            MenuControl(section: section, label: "Color", kind: .color, channel: channel, valueID: 4, extra: []),
        ]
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
