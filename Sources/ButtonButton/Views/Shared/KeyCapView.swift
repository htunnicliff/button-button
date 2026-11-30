import SwiftUI

/// Broad groups of keycodes.
enum KeycodeKind {
    case empty, basic, modifier, layer, media, lighting, macro, custom, system

    init(_ code: UInt16) {
        switch Int(code) {
        case 0x0000, 0x0001: self = .empty
        case 0x00E0...0x00E7, 0x0100...0x3FFF, 0x52A0...0x52BF: self = .modifier
        case 0x4000...0x4FFF, 0x5000...0x529F, 0x52C0...0x52FF, 0x5600...0x56FF, 0x7C77, 0x7C78, 0x7C7B: self = .layer
        case 0x00A5...0x00C2, 0x007F...0x0081, 0x7480...0x74BF: self = .media
        case 0x7800...0x78FF: self = .lighting
        case 0x7700...0x777F, 0x5700...0x57FF: self = .macro
        case 0x7E00...0x7E7F: self = .custom
        case 0x7C00...0x7CFF, 0x7000...0x70FF, 0x7780...0x77FF: self = .system
        default: self = .basic
        }
    }
}

/// A keycap: a raised top face over a darker skirt.
struct KeyCapView: View {
    let label: String
    var kind: KeycodeKind = .basic
    var isSelected = false
    var fontSize: CGFloat = 11
    /// The key is transparent and `label` comes from a lower layer.
    var isInherited = false
    /// Something is being dragged over the key.
    var isDropTarget = false
    /// Changes when the key has just been written, to play a short pulse.
    var flashID: UUID?

    @State private var isHovered = false
    /// The keycap's shorter side, so the skirt and corners keep their proportions at any size.
    @State private var side: CGFloat = KeyCapView.referenceSide

    /// The size the keycap's insets and radii are drawn for; other sizes scale from it.
    private static let referenceSide: CGFloat = 50

    var body: some View {
        let scale = min(max(side / Self.referenceSide, 0.4), 1.4)
        let shape = RoundedRectangle(cornerRadius: 7 * scale, style: .continuous)
        let topShape = RoundedRectangle(cornerRadius: 5 * scale, style: .continuous)
        let lifted = isDropTarget || (isHovered && !isSelected)

        ZStack {
            shape.fill(Color(nsColor: .separatorColor).opacity(isInherited ? 0.45 : 0.9))
            topShape
                .fill(
                    LinearGradient(
                        colors: [Color(nsColor: .controlBackgroundColor), Color(nsColor: .controlBackgroundColor).opacity(0.85)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .opacity(isInherited ? 0.55 : 1)
                .padding(.horizontal, 3 * scale)
                .padding(.top, 2 * scale)
                .padding(.bottom, 5 * scale)

            Text(label)
                .font(.system(size: fontSize, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.5)
                .foregroundStyle(kind == .empty || isInherited ? Color.secondary : Color.primary)
                .opacity(isInherited ? 0.7 : 1)
                .padding(.horizontal, 5 * scale)
                .padding(.bottom, 3 * scale)

            if isInherited {
                Text("▽")
                    .font(.system(size: max(7, fontSize * 0.7)))
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 3 * scale)
                    .padding(.trailing, 5 * scale)
                    .accessibilityHidden(true)
            }
        }
        .onGeometryChange(for: CGFloat.self) {
            min($0.size.width, $0.size.height)
        } action: {
            side = $0
        }
        .overlay {
            if isDropTarget {
                shape.strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2.5, dash: [5, 3]))
            } else {
                shape.strokeBorder(
                    isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.3 : 0.1),
                    lineWidth: isSelected ? max(1.5, 2.5 * scale) : 1)
            }
        }
        .shadow(
            color: isSelected || isDropTarget ? Color.accentColor.opacity(0.45) : .black.opacity(0.12),
            radius: isSelected || isDropTarget ? 6 : 1.5, y: isSelected ? 0 : 1
        )
        .keyframeAnimator(initialValue: FlashFrame(), trigger: flashID) { content, frame in
            content
                .scaleEffect(frame.scale)
                .overlay(shape.fill(Color.accentColor.opacity(frame.glow)).allowsHitTesting(false))
        } keyframes: { _ in
            KeyframeTrack(\.scale) {
                SpringKeyframe(1.14, duration: 0.14)
                SpringKeyframe(1.0, duration: 0.35, spring: .bouncy)
            }
            KeyframeTrack(\.glow) {
                LinearKeyframe(0.35, duration: 0.1)
                LinearKeyframe(0, duration: 0.5)
            }
        }
        .scaleEffect(lifted ? 1.05 : 1)
        .animation(.snappy(duration: 0.15), value: lifted)
        .animation(.snappy(duration: 0.2), value: isSelected)
        .onHover { isHovered = $0 }
    }
}

private struct FlashFrame {
    var scale = 1.0
    var glow = 0.0
}

/// An inline callout for warnings that don't block the user.
struct NoticeBanner: View {
    let text: String
    var systemImage = "exclamationmark.triangle.fill"
    var tint: Color = .orange

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: systemImage).foregroundStyle(tint)
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.1), in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(tint.opacity(0.25)))
    }
}

#Preview("Keycaps") {
    HStack(spacing: 8) {
        KeyCapView(label: "A")
        KeyCapView(label: "LCmd", kind: .modifier)
        KeyCapView(label: "MO(1)", kind: .layer, isSelected: true)
        KeyCapView(label: "Vol+", kind: .media, isDropTarget: true)
        KeyCapView(label: "Esc", isInherited: true)
        KeyCapView(label: "M0", kind: .macro)
    }
    .frame(height: 56)
    .padding()
}

#Preview("Notice") {
    NoticeBanner(text: "Showing a plain grid because ButtonButton has no layout for this keyboard.")
        .padding()
        .frame(width: 480)
}
