import SwiftUI

/// Draws the physical layout from the VIA JSON, including the Alice layout's rotated halves.
/// The drawing scales to the available width, up to `maxUnit` points per key unit.
struct KeyboardCanvas: View {
    @Environment(KeyboardStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @State private var dropTarget: Selection?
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
        let target = Selection.key(row: key.row, col: key.col)
        let stored = store.keycode(row: key.row, col: key.col)
        let effective = store.effectiveCode(for: target)
        let isInherited = stored == Keycodes.transparent && (effective?.layer ?? store.selectedLayer) != store.selectedLayer
        let shown = effective?.code ?? stored
        let label = shown.map { store.label(for: $0) } ?? "\(key.row),\(key.col)"
        let flash = store.flash.flatMap { $0.target == target && $0.layer == store.selectedLayer ? $0.id : nil }

        return Button {
            store.selection = target
        } label: {
            KeyCapView(label: label,
                       kind: shown.map(KeycodeKind.init) ?? .empty,
                       isSelected: store.selection == target,
                       fontSize: max(8, unit * 0.2),
                       isInherited: isInherited,
                       isDropTarget: dropTarget == target,
                       flashID: flash)
        }
        .buttonStyle(.plain)
        .help(helpText(key: key, stored: stored, effective: effective, isInherited: isInherited))
        .draggable(KeycodeDrag(code: stored ?? 0)) {
            KeyCapView(label: label, kind: shown.map(KeycodeKind.init) ?? .empty)
                .frame(width: 54, height: 50)
        }
        .dropDestination(for: KeycodeDrag.self) { items, _ in
            guard let code = items.first?.code else { return false }
            store.selection = target
            store.assign(code, to: target, layer: store.selectedLayer, undoManager: undoManager)
            return true
        } isTargeted: { targeted in
            if targeted { dropTarget = target } else if dropTarget == target { dropTarget = nil }
        }
        .accessibilityLabel("Key row \(key.row), column \(key.col)")
        .accessibilityValue(isInherited ? "Same as layer below: \(label)" : label.replacingOccurrences(of: "\n", with: " "))
        .accessibilityAddTraits(store.selection == target ? .isSelected : [])
    }

    private func helpText(key: PlacedKey, stored: UInt16?, effective: (code: UInt16, layer: Int)?, isInherited: Bool) -> String {
        let position = "Row \(key.row), column \(key.col)"
        guard let stored else { return position }
        if isInherited, let effective {
            return "\(position) · transparent, so it does what \(store.layerName(effective.layer)) does"
        }
        return "\(position) · \(Keycodes.hex(stored)) · drag onto another key to copy it"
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
