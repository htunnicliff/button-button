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

enum DefinitionError: LocalizedError {
    case notJSON
    case missingMatrix
    case matrixTooLarge(Int, Int)
    case missingLayout
    case noKeys

    var errorDescription: String? {
        switch self {
        case .notJSON: return "That file isn't a VIA keyboard definition (expected a JSON object)."
        case .missingMatrix: return "The definition has no \"matrix\" with rows and cols."
        case .missingLayout: return "The definition has no \"layouts.keymap\"."
        case .matrixTooLarge(let rows, let cols):
            return "The matrix (\(rows)×\(cols)) is larger than VIA supports."
        case .noKeys: return "No keys with \"row,col\" labels were found in the layout."
        }
    }
}

/// A VIA (v2/v3) keyboard definition, such as the JSON Keychron publishes for the V10 Max.
struct KeyboardDefinition {
    var name: String
    var vendorID: Int?
    var productID: Int?
    var rows: Int
    var cols: Int
    var keys: [LayoutKey]
    var layoutOptions: [LayoutOption]
    var encoderCount: Int
    var menuControls: [MenuControl]
    var customKeycodes: [CustomKeycode]

    static func parse(_ data: Data) throws -> KeyboardDefinition {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw DefinitionError.notJSON
        }
        guard let matrix = root["matrix"] as? [String: Any],
              let rows = jsonInt(matrix["rows"]),
              let cols = jsonInt(matrix["cols"]) else {
            throw DefinitionError.missingMatrix
        }
        // VIA addresses rows and columns with one byte each.
        guard (1...255).contains(rows), (1...255).contains(cols) else {
            throw DefinitionError.matrixTooLarge(rows, cols)
        }
        guard let layouts = root["layouts"] as? [String: Any],
              let keymap = layouts["keymap"] as? [Any] else {
            throw DefinitionError.missingLayout
        }

        var parsed = KLEParser.parse(keymap)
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

        return KeyboardDefinition(
            name: root["name"] as? String ?? "Keyboard",
            vendorID: jsonInt(root["vendorId"]),
            productID: jsonInt(root["productId"]),
            rows: rows,
            cols: cols,
            keys: parsed.keys,
            layoutOptions: options,
            encoderCount: parsed.encoderCount,
            menuControls: MenuParser.parse(root["menus"]),
            customKeycodes: custom
        )
    }

    /// Keys to draw for the chosen layout options, with alternative options moved onto the default spot.
    func placedKeys(choices: [Int]) -> [PlacedKey] {
        func choice(for group: Int) -> Int { group < choices.count ? choices[group] : 0 }

        var offsets: [Int: (Double, Double)] = [:]
        for group in layoutOptions.indices {
            let selected = choice(for: group)
            guard selected != 0 else { continue }
            let base = keys.filter { $0.optionGroup == group && $0.optionChoice == 0 }
            let chosen = keys.filter { $0.optionGroup == group && $0.optionChoice == selected }
            guard let baseX = base.map(\.x).min(), let baseY = base.map(\.y).min(),
                  let chosenX = chosen.map(\.x).min(), let chosenY = chosen.map(\.y).min() else { continue }
            offsets[group] = (baseX - chosenX, baseY - chosenY)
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
            let centre = rotatePoint(key.x + dx + key.w / 2, key.y + dy + key.h / 2,
                                     originX: key.rx + dx, originY: key.ry + dy, degrees: key.r)
            return PlacedKey(id: key.id, row: key.row, col: key.col, w: key.w, h: key.h, r: key.r, cx: centre.0, cy: centre.1)
        }
    }
}

