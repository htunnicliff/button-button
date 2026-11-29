import SwiftUI

/// Draws the physical layout from the VIA JSON, including the Alice layout's rotated halves.
/// The drawing scales to the available width, up to `maxUnit` points per key unit.
struct KeyboardCanvas: View {
    @Environment(KeyboardStore.self) private var store
    private let maxUnit: CGFloat = 64
    private let gap: CGFloat = 3

    var body: some View {
        let keys = store.placedKeys
        let bounds = LayoutBounds(keys)

        GeometryReader { geometry in
            let unit = geometry.size.width / bounds.width
            ZStack(alignment: .topLeading) {
                ForEach(keys) { key in
                    keyButton(key, unit: unit)
                        .frame(width: CGFloat(key.w) * unit - gap, height: CGFloat(key.h) * unit - gap)
                        .rotationEffect(.degrees(key.r))
                        .position(x: CGFloat(key.cx - bounds.minX) * unit, y: CGFloat(key.cy - bounds.minY) * unit)
                }
            }
        }
        .aspectRatio(bounds.width / bounds.height, contentMode: .fit)
        .frame(maxWidth: CGFloat(bounds.width) * maxUnit)
        .frame(maxWidth: .infinity)
    }

    private func keyButton(_ key: PlacedKey, unit: CGFloat) -> some View {
        let code = store.keycode(row: key.row, col: key.col)
        let label = code.map { store.label(for: $0) } ?? "\(key.row),\(key.col)"
        let selection = Selection.key(row: key.row, col: key.col)

        return Button {
            store.selection = selection
        } label: {
            KeyCapView(label: label,
                       kind: code.map(KeycodeKind.init) ?? .empty,
                       isSelected: store.selection == selection,
                       fontSize: max(8, unit * 0.2))
        }
        .buttonStyle(.plain)
        .help(code.map { "Row \(key.row), column \(key.col) · \(Keycodes.hex($0))" } ?? "Row \(key.row), column \(key.col)")
        .accessibilityLabel("Key row \(key.row), column \(key.col)")
        .accessibilityValue(label.replacingOccurrences(of: "\n", with: " "))
        .accessibilityAddTraits(store.selection == selection ? .isSelected : [])
    }
}

/// The bounding box of a set of keys after rotation, in key units.
private struct LayoutBounds {
    var minX = 0.0
    var minY = 0.0
    var width = 1.0
    var height = 1.0

    init(_ keys: [PlacedKey]) {
        guard !keys.isEmpty else { return }
        var minX = Double.infinity, minY = Double.infinity
        var maxX = -Double.infinity, maxY = -Double.infinity
        for key in keys {
            for (cornerX, cornerY) in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)] {
                let point = rotatePoint(key.cx + cornerX * key.w, key.cy + cornerY * key.h,
                                        originX: key.cx, originY: key.cy, degrees: key.r)
                minX = min(minX, point.0)
                minY = min(minY, point.1)
                maxX = max(maxX, point.0)
                maxY = max(maxY, point.1)
            }
        }
        self.minX = minX
        self.minY = minY
        width = max(maxX - minX, 1)
        height = max(maxY - minY, 1)
    }
}
