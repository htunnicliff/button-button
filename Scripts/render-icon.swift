// Renders ButtonButton's app icon: a "K" keycap lit from beneath by a rainbow underglow.
// Usage: swift Scripts/render-icon.swift <output.png>
//        swift Scripts/render-icon.swift --layers <folder>
// Scripts/make-icon.sh turns the PNG into Resources/AppIcon.icns, and the layers into
// Resources/AppIcon.icon (Icon Composer's format, which macOS 26 renders with Liquid Glass).

import AppKit
import SwiftUI

/// Follows the macOS icon grid: an 824-point rounded square centred on a 1024-point canvas.
struct AppIcon: View {
    /// Which part to draw: the whole flat icon, or one Icon Composer layer (no background tile).
    enum Part { case full, glow, keycap }

    var part: Part = .full
    private let canvas: CGFloat = 1024
    private let tile: CGFloat = 824

    /// The keycap's footprint on the tile, and where it sits.
    private let capSize = CGSize(width: 470, height: 440)
    private let capOffset = CGSize(width: 0, height: -28)

    private static let rainbow: [Color] = [
        Color(red: 1.00, green: 0.23, blue: 0.36), Color(red: 1.00, green: 0.58, blue: 0.13),
        Color(red: 1.00, green: 0.86, blue: 0.20), Color(red: 0.25, green: 0.90, blue: 0.45),
        Color(red: 0.16, green: 0.78, blue: 1.00), Color(red: 0.36, green: 0.42, blue: 1.00),
        Color(red: 0.78, green: 0.34, blue: 1.00),
    ]

    var body: some View {
        switch part {
        case .full: fullIcon
        case .glow: layer { glow }
        case .keycap: layer { keycap }
        }
    }

    /// Icon Composer layers fill the whole 1024 canvas (the system masks it), so scale the tile's artwork up to it.
    private func layer(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack { content() }
            .frame(width: tile, height: tile)
            .scaleEffect(canvas / tile)
            .frame(width: canvas, height: canvas)
    }

    private var fullIcon: some View {
        ZStack {
            tileShape
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.11, green: 0.10, blue: 0.24), Color(red: 0.03, green: 0.03, blue: 0.08)],
                        startPoint: .top, endPoint: .bottom)
                )
                .overlay { tileShape.strokeBorder(.white.opacity(0.12), lineWidth: 3) }
                .frame(width: tile, height: tile)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 14)

            ZStack {
                glow
                keycap
            }
            .frame(width: tile, height: tile)
            .clipShape(tileShape)
        }
        .frame(width: canvas, height: canvas)
    }

    private var tileShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 185, style: .continuous)
    }

    // MARK: Underglow

    /// Light spilling out from under the keycap onto the surface, like an LED strip under a key: a wide soft
    /// pool on the surface below, a brighter band right under the cap's base, and a hot rim along the bottom
    /// edge. The rainbow runs left to right, and little light reaches above the cap.
    private var glow: some View {
        let rainbow = LinearGradient(colors: Self.rainbow, startPoint: .leading, endPoint: .trailing)
        return ZStack {
            Ellipse()
                .fill(rainbow)
                .frame(width: capSize.width * 1.45, height: capSize.height * 0.7)
                .blur(radius: 80)
                .opacity(0.75)
                .offset(y: 200)
            RoundedRectangle(cornerRadius: 96, style: .continuous)
                .fill(rainbow)
                .frame(width: capSize.width * 1.1, height: capSize.height * 0.9)
                .blur(radius: 40)
                .offset(y: 70)
            Capsule()
                .fill(rainbow)
                .frame(width: capSize.width * 0.98, height: 60)
                .blur(radius: 14)
                .offset(y: capSize.height / 2 + 4)
        }
        .offset(capOffset)
    }

    // MARK: Keycap

    /// A sculpted keycap seen slightly from above: a skirt that widens toward the bottom, a dished top
    /// face, and a "K" legend.
    private var keycap: some View {
        ZStack {
            // Skirt (the sides), darker at the bottom where the glow meets it.
            RoundedRectangle(cornerRadius: 86, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.86), Color(white: 0.66), Color(white: 0.50)],
                        startPoint: .top, endPoint: .bottom)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 86, style: .continuous)
                        .strokeBorder(Color.black.opacity(0.25), lineWidth: 2)
                }
                .overlay {
                    // The underglow catches the lower sides of the cap.
                    RoundedRectangle(cornerRadius: 86, style: .continuous)
                        .fill(LinearGradient(colors: Self.rainbow, startPoint: .leading, endPoint: .trailing))
                        .mask(
                            LinearGradient(
                                colors: [.clear, .clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        .blendMode(.plusLighter)
                }
                .shadow(color: .black.opacity(0.55), radius: 18, y: 16)

            // Top face, set in from the skirt and higher up, as on a real keycap.
            RoundedRectangle(cornerRadius: 64, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 1.0), Color(white: 0.93)],
                        startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .overlay {
                    // The dish: slightly darker in the middle.
                    RoundedRectangle(cornerRadius: 64, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [Color.black.opacity(0.07), .clear], center: .center, startRadius: 0,
                                endRadius: 190))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 64, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.9), lineWidth: 3)
                }
                .padding(.horizontal, 46)
                .padding(.top, 26)
                .padding(.bottom, 84)

            Text("K")
                .font(.system(size: 230, weight: .heavy, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [Color(red: 0.20, green: 0.20, blue: 0.28), Color(red: 0.12, green: 0.12, blue: 0.18)],
                        startPoint: .top, endPoint: .bottom)
                )
                .offset(y: -30)
        }
        .frame(width: capSize.width, height: capSize.height)
        .offset(capOffset)
    }
}

@MainActor
func render(_ part: AppIcon.Part = .full, to path: String) throws {
    let renderer = ImageRenderer(content: AppIcon(part: part))
    renderer.scale = 1
    renderer.isOpaque = false
    guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
    let bitmap = NSBitmapImageRep(cgImage: image)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: URL(fileURLWithPath: path))
}

let arguments = Array(CommandLine.arguments.dropFirst())
try MainActor.assumeIsolated {
    if arguments.first == "--layers", arguments.count > 1 {
        try render(.glow, to: arguments[1] + "/glow.png")
        try render(.keycap, to: arguments[1] + "/keycap.png")
    } else {
        try render(to: arguments.first ?? "AppIcon.png")
    }
}
print("Wrote \(arguments.joined(separator: " "))")
