import SwiftUI

/// Vial asks for a key combination to be held before risky changes. This sheet shows which keys,
/// on a drawing of the keyboard, and fills a ring while they're held.
struct UnlockSheet: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        let keys = Set(store.vial?.unlock?.keys ?? [])
        let progress = store.unlockProgress.map { 1 - Double($0.remaining) / Double($0.total) } ?? 0

        VStack(spacing: 18) {
            HStack(alignment: .center, spacing: 16) {
                ZStack {
                    Circle().stroke(Color.primary.opacity(0.1), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.1), value: progress)
                    Image(systemName: progress > 0 ? "lock.open" : "lock")
                        .font(.title2)
                        .foregroundStyle(progress > 0 ? Color.accentColor : .secondary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 56, height: 56)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Unlock Your Keyboard").font(.title3.bold())
                    Text(
                        keys.isEmpty
                            ? "Waiting for the keyboard…"
                            : "Hold down the highlighted \(keys.count == 1 ? "key" : "keys") until the ring fills. This protects macros and other powerful settings from being changed without you at the keyboard."
                    )
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            UnlockKeyboardView(placedKeys: store.placedKeys, highlighted: keys)
                .frame(height: 220)
                .padding(14)
                .background(.background.secondary, in: .rect(cornerRadius: 14))

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { store.cancelUnlock() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(24)
        .frame(width: 620)
        .task { await store.runUnlock() }
    }
}

/// A static drawing of the layout with some keys highlighted.
private struct UnlockKeyboardView: View {
    let placedKeys: [PlacedKey]
    let highlighted: Set<VialClient.MatrixPosition>

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                guard !placedKeys.isEmpty else { return }
                let minX = placedKeys.map { $0.cx - max($0.w, $0.h) / 2 }.min() ?? 0
                let maxX = placedKeys.map { $0.cx + max($0.w, $0.h) / 2 }.max() ?? 1
                let minY = placedKeys.map { $0.cy - max($0.w, $0.h) / 2 }.min() ?? 0
                let maxY = placedKeys.map { $0.cy + max($0.w, $0.h) / 2 }.max() ?? 1
                let unit = min(size.width / (maxX - minX), size.height / (maxY - minY))
                let offsetX = (size.width - (maxX - minX) * unit) / 2
                let offsetY = (size.height - (maxY - minY) * unit) / 2
                let pulse = 0.65 + 0.35 * (sin(timeline.date.timeIntervalSinceReferenceDate * 4) + 1) / 2

                for key in placedKeys {
                    let isTarget = highlighted.contains(VialClient.MatrixPosition(row: key.row, col: key.col))
                    let rect = CGRect(
                        x: -key.w * unit / 2 + 1.5, y: -key.h * unit / 2 + 1.5,
                        width: key.w * unit - 3, height: key.h * unit - 3)
                    var keyContext = context
                    keyContext.translateBy(x: offsetX + (key.cx - minX) * unit, y: offsetY + (key.cy - minY) * unit)
                    keyContext.rotate(by: .degrees(key.r))
                    let path = Path(roundedRect: rect, cornerRadius: 4)
                    keyContext.fill(path, with: .color(isTarget ? Color.accentColor.opacity(pulse) : Color.primary.opacity(0.08)))
                    keyContext.stroke(path, with: .color(isTarget ? Color.accentColor : Color.primary.opacity(0.15)), lineWidth: 1)
                }
            }
        }
        .accessibilityLabel("Keys to hold: \(highlighted.map { "row \($0.row), column \($0.col)" }.joined(separator: "; "))")
    }
}
