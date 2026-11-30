import Foundation

/// Parses the KLE (keyboard-layout-editor.com) format used in VIA's "layouts.keymap".
///
/// The position-tracking rules and `labelMap` follow kle-serial
/// (https://github.com/ijprest/kle-serial), Copyright (c) 2013-2019 Ian Prest, MIT License.
/// See THIRD_PARTY_NOTICES.md.
enum KLEParser {
    /// Maps serialized legend index → legend position, per KLE alignment flag.
    private static let labelMap: [[Int]] = [
        [0, 6, 2, 8, 9, 11, 3, 5, 1, 4, 7, 10],
        [1, 7, -1, -1, 9, 11, 4, -1, -1, -1, -1, 10],
        [3, -1, 5, -1, 9, 11, -1, -1, 4, -1, -1, 10],
        [4, -1, -1, -1, 9, 11, -1, -1, -1, -1, -1, 10],
        [0, 6, 2, 8, 10, -1, 3, 5, 1, 4, 7, -1],
        [1, 7, -1, -1, 10, -1, 4, -1, -1, -1, -1, -1],
        [3, -1, 5, -1, 10, -1, -1, -1, 4, -1, -1, -1],
        [4, -1, -1, -1, 10, -1, -1, -1, -1, -1, -1, -1],
    ]

    struct Result {
        var keys: [LayoutKey]
        var encoderCount: Int
        var maxGroup: Int
        /// Knob placeholders inside layout options: never drawn, but they anchor their option like VIA does.
        var anchors: [LayoutKey] = []
    }

    static func parse(_ rows: [Any]) -> Result {
        var keys: [LayoutKey] = []
        var anchors: [LayoutKey] = []
        var maxEncoder = -1
        var maxGroup = -1

        var x = 0.0
        var y = 0.0
        var w = 1.0
        var h = 1.0
        var x2 = 0.0
        var y2 = 0.0
        var r = 0.0
        var rx = 0.0
        var ry = 0.0
        var clusterX = 0.0
        var clusterY = 0.0
        var align = 4
        var decal = false

        for rowValue in rows {
            guard let row = rowValue as? [Any] else { continue }
            for item in row {
                if let props = item as? [String: Any] {
                    if let value = jsonDouble(props["r"]) { r = value }
                    if let value = jsonDouble(props["rx"]) {
                        rx = value
                        clusterX = value
                        x = clusterX
                        y = clusterY
                    }
                    if let value = jsonDouble(props["ry"]) {
                        ry = value
                        clusterY = value
                        x = clusterX
                        y = clusterY
                    }
                    if let value = jsonInt(props["a"]) { align = value }
                    if let value = jsonDouble(props["x"]) { x += value }
                    if let value = jsonDouble(props["y"]) { y += value }
                    if let value = jsonDouble(props["w"]) { w = value }
                    if let value = jsonDouble(props["h"]) { h = value }
                    if let value = jsonDouble(props["x2"]) { x2 = value }
                    if let value = jsonDouble(props["y2"]) { y2 = value }
                    if (props["d"] as? Bool) == true { decal = true }
                    continue
                }
                guard let text = item as? String else { continue }

                let keyX = x
                let keyY = y
                let keyW = w
                let keyH = h
                let isDecal = decal
                let keyX2 = x2
                let keyY2 = y2
                x += w
                w = 1
                h = 1
                x2 = 0
                y2 = 0
                decal = false
                if isDecal { continue }

                let serialized = text.components(separatedBy: "\n")
                let labels = positionalLabels(serialized, align: align)

                // Like VIA: "e0", "E1"… in the centre legend marks a knob. With a row,col it is also a key
                // (pressing the knob); without one it is only a placeholder, which still anchors layout options.
                let centre = labels[4].trimmingCharacters(in: .whitespaces)
                var encoder: Int?
                if centre.count > 1, centre.first == "e" || centre.first == "E", let index = Int(centre.dropFirst()) {
                    encoder = index
                    maxEncoder = max(maxEncoder, index)
                }
                let option = numberPair(labels[8])
                if let option { maxGroup = max(maxGroup, option.0) }

                guard let matrix = numberPair(labels[0]) ?? (encoder == nil ? numberPair(serialized.first ?? "") : nil) else {
                    if encoder != nil, let option {
                        anchors.append(
                            LayoutKey(
                                id: -1, row: -1, col: -1, x: keyX, y: keyY, w: keyW, h: keyH,
                                r: r, rx: rx, ry: ry, optionGroup: option.0, optionChoice: option.1))
                    }
                    continue
                }

                keys.append(
                    LayoutKey(
                        id: keys.count,
                        row: matrix.0,
                        col: matrix.1,
                        x: keyX, y: keyY, w: keyW, h: keyH,
                        r: r, rx: rx, ry: ry,
                        optionGroup: option?.0,
                        optionChoice: option?.1 ?? 0,
                        x2: keyX2, y2: keyY2,
                        encoderIndex: encoder
                    ))
            }
            y += 1
            x = rx
        }
        return Result(keys: keys, encoderCount: maxEncoder + 1, maxGroup: maxGroup, anchors: anchors)
    }

    private static func positionalLabels(_ serialized: [String], align: Int) -> [String] {
        var labels = [String](repeating: "", count: 12)
        let map = (0..<labelMap.count).contains(align) ? labelMap[align] : labelMap[4]
        for (index, label) in serialized.prefix(12).enumerated() {
            let position = map[index]
            if position >= 0 { labels[position] = label }
        }
        return labels
    }

    /// Parses "3,12" into (3, 12).
    private static func numberPair(_ text: String) -> (Int, Int)? {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == "，" }).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let a = Int(parts[0]), let b = Int(parts[1]) else { return nil }
        return (a, b)
    }
}
