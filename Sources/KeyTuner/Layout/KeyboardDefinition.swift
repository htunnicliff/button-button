import Foundation

struct CustomKeycode: Hashable {
    let name: String
    let shortName: String?
    var display: String { shortName ?? name }
}

/// A key as written in the VIA JSON (KLE units).
struct LayoutKey: Identifiable {
    let id: Int
    let row: Int
    let col: Int
    let x: Double
    let y: Double
    let w: Double
    let h: Double
    let r: Double
    let rx: Double
    let ry: Double
    let optionGroup: Int?
    let optionChoice: Int
    /// Offset of the second rectangle of L-shaped keys (ISO Enter, big-ass Enter); 0 for ordinary keys.
    var x2: Double = 0
    var y2: Double = 0
    /// Set when the key is also a knob (pressing the knob).
    var encoderIndex: Int?

    /// The point VIA lines alternative layout options up by: the top-left of the key's upper rectangle.
    var pivot: (x: Double, y: Double) {
        let secondRectFirst = y2 == 0 ? x > x + x2 : y2 < 0
        return secondRectFirst ? (x + x2, y + y2) : (x, y)
    }
}

/// A key ready to draw: centre point after rotation, in KLE units.
struct PlacedKey: Identifiable {
    let id: Int
    let row: Int
    let col: Int
    let w: Double
    let h: Double
    let r: Double
    let cx: Double
    let cy: Double
}

struct LayoutOption: Hashable {
    let label: String
    var choices: [String]
}

/// Packs layout choices into the 32-bit value VIA stores on the keyboard, and back.
/// Each option takes the fewest bits that fit its choice count (at least one); the first option is most significant.
enum LayoutOptionPacking {
    static func bits(forChoices count: Int) -> Int {
        var bits = 1
        while (1 << bits) < count && bits < 32 { bits += 1 }
        return bits
    }

    static func pack(_ choices: [Int], counts: [Int]) -> UInt32 {
        zip(choices, counts).reduce(UInt32(0)) { packed, pair in
            let width = bits(forChoices: pair.1)
            return (packed << UInt32(width)) | (UInt32(max(0, pair.0)) & ((1 << UInt32(width)) - 1))
        }
    }

    static func unpack(_ packed: UInt32, counts: [Int]) -> [Int] {
        var remaining = packed
        var result: [Int] = []
        for count in counts.reversed() {
            let width = bits(forChoices: count)
            result.insert(Int(remaining & ((1 << UInt32(width)) - 1)), at: 0)
            remaining >>= UInt32(width)
        }
        return result
    }
}

enum DefinitionError: LocalizedError {
    case notJSON
    case missingMatrix
    case matrixTooLarge(Int, Int)
    case missingLayout
    case noKeys

    var errorDescription: String? {
        switch self {
        case .notJSON: return String(localized: "That file isn't a VIA keyboard definition (expected a JSON object).")
        case .missingMatrix: return String(localized: "The definition has no \"matrix\" with rows and cols.")
        case .missingLayout: return String(localized: "The definition has no \"layouts.keymap\" or \"layouts.keys\".")
        case .matrixTooLarge(let rows, let cols):
            return String(localized: "The matrix (\(rows)×\(cols)) is larger than VIA supports.")
        case .noKeys: return String(localized: "No keys with \"row,col\" labels were found in the layout.")
        }
    }
}

/// A VIA keyboard definition. Accepts both the source format manufacturers publish (a KLE layout in
/// `layouts.keymap`) and the compiled format VIA's library serves (pre-parsed `layouts.keys`/`optionKeys`),
/// with either `menus` (VIA v3) or the older `lighting` field (VIA v2).
struct KeyboardDefinition {
    var name: String
    var vendorID: Int?
    var productID: Int?
    var rows: Int
    var cols: Int
    var keys: [LayoutKey]
    /// Knob placeholders that only anchor layout options.
    var anchorKeys: [LayoutKey] = []
    var layoutOptions: [LayoutOption]
    var encoderCount: Int
    var menuControls: [MenuControl]
    /// False when the definition says the board has no configurable lighting.
    var hasLighting: Bool
    var customKeycodes: [CustomKeycode]

    static func parse(_ data: Data) throws -> KeyboardDefinition {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DefinitionError.notJSON
        }
        guard let matrix = root["matrix"] as? [String: Any],
            let rows = jsonInt(matrix["rows"]),
            let cols = jsonInt(matrix["cols"])
        else {
            throw DefinitionError.missingMatrix
        }
        // VIA addresses rows and columns with one byte each.
        guard (1...255).contains(rows), (1...255).contains(cols) else {
            throw DefinitionError.matrixTooLarge(rows, cols)
        }
        guard let layouts = root["layouts"] as? [String: Any] else { throw DefinitionError.missingLayout }
        var parsed: KLEParser.Result
        if let keymap = layouts["keymap"] as? [Any] {
            parsed = KLEParser.parse(keymap)
        } else if let keys = layouts["keys"] as? [Any] {
            parsed = CompiledLayoutParser.parse(keys: keys, optionKeys: layouts["optionKeys"])
        } else {
            throw DefinitionError.missingLayout
        }
        // Keys outside the matrix can't be addressed, so drop them rather than send bad requests.
        parsed.keys.removeAll { !(0..<rows).contains($0.row) || !(0..<cols).contains($0.col) }
        guard !parsed.keys.isEmpty else { throw DefinitionError.noKeys }

        var options: [LayoutOption] = []
        if let labels = layouts["labels"] as? [Any] {
            for entry in labels {
                if let label = entry as? String {
                    options.append(LayoutOption(label: label, choices: ["Off", "On"]))
                } else if let list = entry as? [Any], let label = list.first as? String {
                    options.append(LayoutOption(label: label, choices: list.dropFirst().compactMap { $0 as? String }))
                }
            }
        }
        while options.count <= parsed.maxGroup {
            options.append(LayoutOption(label: "Option \(options.count + 1)", choices: []))
        }
        for group in options.indices {
            let highest = parsed.keys.filter { $0.optionGroup == group }.map(\.optionChoice).max() ?? 1
            while options[group].choices.count <= highest {
                options[group].choices.append("Choice \(options[group].choices.count + 1)")
            }
        }

        var custom: [CustomKeycode] = []
        if let list = root["customKeycodes"] as? [[String: Any]] {
            for item in list {
                let name = (item["name"] as? String) ?? (item["title"] as? String) ?? "Custom \(custom.count)"
                custom.append(CustomKeycode(name: name, shortName: item["shortName"] as? String))
            }
        }

        // Lighting: v3 "menus" win; otherwise the v2 "lighting" field; otherwise unknown (probe the board).
        var menus = MenuParser.parse(root["menus"])
        var hasLighting = true
        if root["menus"] == nil, let legacy = MenuParser.parseLegacyLighting(root["lighting"]) {
            menus = legacy
            hasLighting = !legacy.isEmpty
        } else if let list = root["menus"] as? [Any], list.isEmpty {
            hasLighting = false
        }

        // Compiled definitions carry a combined id instead of separate vendor and product ids.
        var vendorID = jsonInt(root["vendorId"])
        var productID = jsonInt(root["productId"])
        if vendorID == nil, let combined = jsonInt(root["vendorProductId"]) {
            vendorID = (combined >> 16) & 0xFFFF
            productID = combined & 0xFFFF
        }

        return KeyboardDefinition(
            name: root["name"] as? String ?? "Keyboard",
            vendorID: vendorID,
            productID: productID,
            rows: rows,
            cols: cols,
            keys: parsed.keys,
            anchorKeys: parsed.anchors,
            layoutOptions: options,
            encoderCount: parsed.encoderCount,
            menuControls: menus,
            hasLighting: hasLighting,
            customKeycodes: custom
        )
    }

    /// Keys to draw for the chosen layout options, with alternative options moved onto the default spot.
    func placedKeys(choices: [Int]) -> [PlacedKey] {
        func choice(for group: Int) -> Int { group < choices.count ? choices[group] : 0 }

        // Like VIA: move each chosen option so its top-most (then left-most) key lands where the default
        // option's does. Only x and y move; rotated keys keep their rotation origin.
        func anchor(_ keys: [LayoutKey]) -> (x: Double, y: Double)? {
            keys.min { $0.y != $1.y ? $0.y < $1.y : $0.x < $1.x }?.pivot
        }
        var offsets: [Int: (Double, Double)] = [:]
        for group in layoutOptions.indices {
            let selected = choice(for: group)
            let all = keys + anchorKeys
            guard selected != 0,
                let base = anchor(all.filter { $0.optionGroup == group && $0.optionChoice == 0 }),
                let chosen = anchor(all.filter { $0.optionGroup == group && $0.optionChoice == selected })
            else { continue }
            offsets[group] = (base.x - chosen.x, base.y - chosen.y)
        }

        return keys.compactMap { key -> PlacedKey? in
            var dx = 0.0
            var dy = 0.0
            if let group = key.optionGroup {
                guard key.optionChoice == choice(for: group) else { return nil }
                if let offset = offsets[group] {
                    dx = offset.0
                    dy = offset.1
                }
            }
            let centre = rotatePoint(
                key.x + dx + key.w / 2, key.y + dy + key.h / 2,
                originX: key.rx, originY: key.ry, degrees: key.r)
            return PlacedKey(id: key.id, row: key.row, col: key.col, w: key.w, h: key.h, r: key.r, cx: centre.0, cy: centre.1)
        }
    }
}

/// Reads VIA's compiled layout format: keys are objects with row, col, x, y, w, h, r, rx, ry already resolved.
/// Knob positions carry "ei" (encoder index) and decals "d"; option keys are grouped by option and choice.
enum CompiledLayoutParser {
    static func parse(keys: [Any], optionKeys: Any?) -> KLEParser.Result {
        var result = KLEParser.Result(keys: [], encoderCount: 0, maxGroup: -1)
        var maxEncoder = -1

        func add(_ value: Any, group: Int?, choice: Int) {
            guard let key = value as? [String: Any] else { return }
            if (key["d"] as? Bool) == true { return }
            let encoder = jsonInt(key["ei"])
            if let encoder { maxEncoder = max(maxEncoder, encoder) }
            let row = jsonInt(key["row"]) ?? -1
            let col = jsonInt(key["col"]) ?? -1
            let isKey = row >= 0 && col >= 0
            guard isKey || (encoder != nil && group != nil) else { return }
            let layoutKey = LayoutKey(
                id: result.keys.count, row: row, col: col,
                x: jsonDouble(key["x"]) ?? 0, y: jsonDouble(key["y"]) ?? 0,
                w: jsonDouble(key["w"]) ?? 1, h: jsonDouble(key["h"]) ?? 1,
                r: jsonDouble(key["r"]) ?? 0, rx: jsonDouble(key["rx"]) ?? 0, ry: jsonDouble(key["ry"]) ?? 0,
                optionGroup: group, optionChoice: choice,
                x2: jsonDouble(key["x2"]) ?? 0, y2: jsonDouble(key["y2"]) ?? 0, encoderIndex: encoder)
            if isKey { result.keys.append(layoutKey) } else { result.anchors.append(layoutKey) }
        }

        for key in keys { add(key, group: nil, choice: 0) }
        if let groups = optionKeys as? [String: Any] {
            for (groupKey, choices) in groups.sorted(by: { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }) {
                guard let group = Int(groupKey), let choices = choices as? [String: Any] else { continue }
                result.maxGroup = max(result.maxGroup, group)
                for (choiceKey, list) in choices.sorted(by: { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }) {
                    guard let choice = Int(choiceKey), let list = list as? [Any] else { continue }
                    for key in list { add(key, group: group, choice: choice) }
                }
            }
        }
        result.encoderCount = maxEncoder + 1
        return result
    }
}
