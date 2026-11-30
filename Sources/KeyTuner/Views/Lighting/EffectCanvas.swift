import SwiftUI

/// A stylised keyboard lit by an effect. Used for the large preview and the gallery thumbnails.
struct EffectCanvas: View {
    let effect: LightingEffect
    var hue = 0.0
    var saturation = 1.0
    /// Overall brightness, 0…1.
    var brightness = 1.0
    /// Effect speed, 0…1.
    var speed = 0.5
    var isAnimating = true
    var keyGap: CGFloat = 5
    var cornerRadius: CGFloat = 4

    /// Keys per row of a compact 70% board; the bottom row has a wide space bar.
    private static let rows = [14, 14, 13, 12, 9]

    /// Effect time used when not animating: just after a simulated key press, so reactive effects
    /// show something and every still frame is representative.
    private static let posterTime = 2.25

    var body: some View {
        let animated = isAnimating && effect.isAnimated
        TimelineView(.animation(paused: !animated)) { timeline in
            Canvas { context, size in
                let time =
                    animated
                    ? timeline.date.timeIntervalSinceReferenceDate * (0.4 + speed * 1.8)
                    : Self.posterTime
                draw(&context, size: size, time: time)
            }
        }
    }

    /// `time` is effect time, already scaled by speed.
    private func draw(_ context: inout GraphicsContext, size: CGSize, time scaledTime: TimeInterval) {
        let renderer = EffectRenderer(effect: effect, hue: hue, saturation: saturation)
        let rows = Self.rows
        let rowHeight = (size.height - keyGap * CGFloat(rows.count - 1)) / CGFloat(rows.count)

        for (row, count) in rows.enumerated() {
            let widths = Self.widths(row: row, count: count)
            let unit = (size.width - keyGap * CGFloat(count - 1)) / widths.reduce(0, +)
            var x: CGFloat = 0
            for column in 0..<count {
                let width = widths[column] * unit
                let rect = CGRect(x: x, y: CGFloat(row) * (rowHeight + keyGap), width: width, height: rowHeight)
                let light = renderer.light(
                    x: Double(rect.midX / size.width), y: Double(rect.midY / size.height),
                    row: row, column: column,
                    isModifier: Self.isModifier(row: row, column: column, count: count),
                    time: scaledTime)
                let level = light.brightness * (0.15 + 0.85 * brightness)
                let path = Path(roundedRect: rect, cornerRadius: cornerRadius)
                context.fill(
                    path,
                    with: .color(
                        Color(hue: light.hue, saturation: light.saturation, brightness: 1)
                            .opacity(0.06 + 0.94 * level)))
                context.stroke(path, with: .color(.white.opacity(0.08)), lineWidth: 0.5)
                x += width + keyGap
            }
        }
    }

    /// Relative key widths, so the board reads as a keyboard (wide Tab/Caps/Shift and space bar).
    private static func widths(row: Int, count: Int) -> [CGFloat] {
        var widths = [CGFloat](repeating: 1, count: count)
        switch row {
        case 1:
            widths[0] = 1.5
            widths[count - 1] = 1.5
        case 2:
            widths[0] = 1.75
            widths[count - 1] = 2.25
        case 3:
            widths[0] = 2.25
            widths[count - 1] = 2.75
        case 4: widths[4] = 6.25
        default: break
        }
        return widths
    }

    private static func isModifier(row: Int, column: Int, count: Int) -> Bool {
        if row == 4 { return column != 4 }
        return column == 0 || column == count - 1
    }
}

#Preview("Effects") {
    let names = ["Solid Color", "Breathing", "Band Spiral Val", "Cycle Left Right", "Reactive Multinexus", "Splash"]
    VStack(alignment: .leading, spacing: 12) {
        ForEach(names, id: \.self) { name in
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.caption)
                EffectCanvas(effect: LightingEffect(name: name), hue: 0.55, saturation: 1, keyGap: 2, cornerRadius: 2)
                    .frame(width: 260, height: 70)
                    .padding(6)
                    .background(Color.black.opacity(0.85), in: .rect(cornerRadius: 8))
            }
        }
    }
    .padding()
}
