import SwiftUI

/// The knob's two actions around a knurled dial. Click a side, or grab the dial and turn it,
/// to choose which direction to edit; drop a keycode on either side to assign it.
struct KnobDial: View {
    @Environment(KeyboardStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    let id: Int

    @State private var dragRotation: Double = 0
    @State private var dropTarget: Bool?

    private let dialSize: CGFloat = 92

    var body: some View {
        HStack(spacing: 14) {
            sideKey(clockwise: false)
            dial
            sideKey(clockwise: true)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(.background.secondary, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }

    private var selectedSide: Bool? {
        if case .encoder(id, let clockwise)? = store.selection { return clockwise }
        return nil
    }

    private var restingRotation: Double {
        switch selectedSide {
        case true?: 28
        case false?: -28
        case nil: 0
        }
    }

    private var dial: some View {
        ZStack {
            DirectionArc(clockwise: false)
                .stroke(arcColor(clockwise: false), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            DirectionArc(clockwise: true)
                .stroke(arcColor(clockwise: true), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            KnurledKnob()
                .frame(width: dialSize - 26, height: dialSize - 26)
                .rotationEffect(.degrees(restingRotation + dragRotation))
                .animation(.spring(duration: 0.45, bounce: 0.35), value: restingRotation)
        }
        .frame(width: dialSize, height: dialSize)
        .contentShape(Circle())
        .gesture(turnGesture)
        .simultaneousGesture(
            SpatialTapGesture().onEnded { value in
                select(clockwise: value.location.x > dialSize / 2)
            }
        )
        .help("Click a side, or drag to turn the knob, to choose a direction")
        .accessibilityElement()
        .accessibilityLabel(store.encoderCount > 1 ? "Knob \(id + 1)" : "Knob")
        .accessibilityAdjustableAction { direction in
            select(clockwise: direction == .increment)
        }
    }

    /// Dragging turns the dial; letting go selects the direction it was turned.
    private var turnGesture: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                dragRotation = max(-50, min(50, value.translation.width * 0.8))
            }
            .onEnded { value in
                let turned = value.translation.width
                withAnimation(.spring(duration: 0.45, bounce: 0.35)) { dragRotation = 0 }
                if abs(turned) > 8 { select(clockwise: turned > 0) }
            }
    }

    private func arcColor(clockwise: Bool) -> Color {
        if dropTarget == clockwise || selectedSide == clockwise { return .accentColor }
        return Color.primary.opacity(0.15)
    }

    private func select(clockwise: Bool) {
        store.selection = .encoder(id: id, clockwise: clockwise)
    }

    private func sideKey(clockwise: Bool) -> some View {
        let target = Selection.encoder(id: id, clockwise: clockwise)
        let code = store.encoderCode(id: id, clockwise: clockwise)
        let flash = store.flash.flatMap { $0.target == target && $0.layer == store.selectedLayer ? $0.id : nil }
        return Button {
            select(clockwise: clockwise)
        } label: {
            VStack(spacing: 6) {
                KeyCapView(
                    label: code.map { store.label(for: $0) } ?? "–",
                    kind: code.map(KeycodeKind.init) ?? .empty,
                    isSelected: selectedSide == clockwise,
                    fontSize: 12,
                    isDropTarget: dropTarget == clockwise,
                    flashID: flash
                )
                .frame(width: 64, height: 56)
                Label(
                    clockwise ? "Turn right" : "Turn left",
                    systemImage: clockwise ? "arrow.clockwise" : "arrow.counterclockwise"
                )
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .foregroundStyle(selectedSide == clockwise ? Color.accentColor : .secondary)
            }
        }
        .buttonStyle(.plain)
        .dropDestination(for: KeycodeDrag.self) { items, _ in
            guard let code = items.first?.code else { return false }
            store.selection = target
            store.assign(code, to: target, layer: store.selectedLayer, undoManager: undoManager)
            return true
        } isTargeted: { targeted in
            if targeted { dropTarget = clockwise } else if dropTarget == clockwise { dropTarget = nil }
        }
        .accessibilityLabel("Knob turn \(clockwise ? "right" : "left")")
        .accessibilityValue(code.map { store.label(for: $0) } ?? "Unknown")
    }
}

/// A 100° arc on one side of the dial with an arrowhead pointing the way it turns.
private struct DirectionArc: Shape {
    let clockwise: Bool

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2 - 2
        // Angles in screen space (0° = right, increasing clockwise because y points down).
        let start: Double = clockwise ? -50 : 230
        let end: Double = clockwise ? 50 : 130
        var path = Path()
        path.addArc(
            center: center, radius: radius,
            startAngle: .degrees(start), endAngle: .degrees(end), clockwise: !clockwise)

        // Arrowhead at the end of the arc, pointing along the direction of travel.
        let tip = CGPoint(x: center.x + radius * cos(end * .pi / 180), y: center.y + radius * sin(end * .pi / 180))
        let tangent = (end + (clockwise ? 90 : -90)) * .pi / 180
        let size: CGFloat = 7
        for spread in [-0.6, 0.6] {
            let angle = tangent + .pi + spread
            path.move(to: tip)
            path.addLine(to: CGPoint(x: tip.x + size * cos(angle), y: tip.y + size * sin(angle)))
        }
        return path
    }
}

/// A metal knob with a knurled edge and an indicator line.
private struct KnurledKnob: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            .gray.opacity(0.55), .white.opacity(0.9), .gray.opacity(0.5),
                            .white.opacity(0.8), .gray.opacity(0.55),
                        ],
                        center: .center)
                )
                .overlay(Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)

            // Knurling
            ForEach(0..<36, id: \.self) { index in
                Capsule()
                    .fill(Color.black.opacity(0.18))
                    .frame(width: 1.2, height: 6)
                    .offset(y: -30)
                    .rotationEffect(.degrees(Double(index) * 10))
            }

            Circle()
                .fill(
                    RadialGradient(
                        colors: [.white.opacity(0.95), .gray.opacity(0.35)],
                        center: .init(x: 0.4, y: 0.35), startRadius: 2, endRadius: 40)
                )
                .padding(12)

            Capsule()
                .fill(Color.accentColor)
                .frame(width: 3, height: 12)
                .offset(y: -17)
        }
        .accessibilityHidden(true)
    }
}
