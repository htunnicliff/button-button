// Renders KeyTuner's app icon to a 1024×1024 PNG.
// Usage: swift Scripts/render-icon.swift <output.png>
//        swift Scripts/render-icon.swift --layers <folder>
// Scripts/make-icon.sh turns the PNG into Resources/AppIcon.icns, and the layers into
// Resources/AppIcon.icon (Icon Composer's format, which macOS 26 renders with Liquid Glass).

import AppKit
import SwiftUI

/// Follows the macOS icon grid: an 824-point rounded square centred on a 1024-point canvas.
struct AppIcon: View {
    /// Which part to draw: the whole flat icon, or one Icon Composer layer (no background tile).
    enum Part { case full, keycap, dial }

    var part: Part = .full
    private let canvas: CGFloat = 1024
    private let tile: CGFloat = 824

    var body: some View {
        switch part {
        case .full: fullIcon
        case .keycap: layer { placedKeycap }
        case .dial: layer { placedDial }
        }
    }

    /// Icon Composer layers fill the whole 1024 canvas (the system masks it), so scale the tile's artwork up to it.
    private func layer(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack { content() }
            .frame(width: tile, height: tile)
            .scaleEffect(canvas / tile)
            .frame(width: canvas, height: canvas)
    }

    private var placedKeycap: some View {
        keycap
            .frame(width: 440, height: 418)
            .rotationEffect(.degrees(-9))
            .offset(x: -78, y: -70)
    }

    private var placedDial: some View {
        dial
            .frame(width: 356, height: 356)
            .offset(x: 148, y: 150)
    }

    private var fullIcon: some View {
        ZStack {
            tileShape
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.30, green: 0.32, blue: 0.93),
                            Color(red: 0.11, green: 0.09, blue: 0.36),
                        ],
                        startPoint: .top, endPoint: .bottom)
                )
                .overlay {
                    tileShape.fill(
                        RadialGradient(
                            colors: [.white.opacity(0.28), .clear],
                            center: UnitPoint(x: 0.3, y: 0.1), startRadius: 0, endRadius: 560))
                }
                .overlay { tileShape.strokeBorder(.white.opacity(0.18), lineWidth: 3) }
                .frame(width: tile, height: tile)
                .shadow(color: .black.opacity(0.35), radius: 24, y: 14)

            placedKeycap
            placedDial
        }
        .frame(width: canvas, height: canvas)
    }

    private var tileShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 185, style: .continuous)
    }

    // A keycap seen from above: a darker skirt and a dished top face.
    private var keycap: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 64, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.80), Color(white: 0.58)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.45), radius: 30, y: 26)
            RoundedRectangle(cornerRadius: 46, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(white: 0.90)], startPoint: .top, endPoint: .bottom))
                .overlay {
                    RoundedRectangle(cornerRadius: 46, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [.black.opacity(0.07), .clear], center: .center,
                                startRadius: 0, endRadius: 170))
                }
                .padding(.horizontal, 34)
                .padding(.top, 22)
                .padding(.bottom, 62)
            // The legend: a row of tuning sliders.
            HStack(alignment: .bottom, spacing: 30) {
                slider(height: 150, knob: 0.35)
                slider(height: 150, knob: 0.75)
                slider(height: 150, knob: 0.5)
            }
            .offset(y: -20)
        }
    }

    private func slider(height: CGFloat, knob: CGFloat) -> some View {
        ZStack(alignment: .top) {
            Capsule()
                .fill(Color(red: 0.22, green: 0.22, blue: 0.45).opacity(0.85))
                .frame(width: 14, height: height)
            Circle()
                .fill(Color(red: 0.30, green: 0.32, blue: 0.93))
                .frame(width: 42, height: 42)
                .overlay(Circle().strokeBorder(.white, lineWidth: 6))
                .offset(y: height * (1 - knob) - 21)
        }
        .frame(height: height)
    }

    // The knob: a knurled metal dial ringed by the lighting colours.
    private var dial: some View {
        ZStack {
            Circle()
                .trim(from: 0.06, to: 0.82)
                .stroke(
                    AngularGradient(
                        colors: [.cyan, .blue, .purple, .pink, .orange, .yellow, .green, .cyan],
                        center: .center),
                    style: StrokeStyle(lineWidth: 30, lineCap: .round)
                )
                .rotationEffect(.degrees(110))
                .shadow(color: .cyan.opacity(0.6), radius: 18)
            Group {
                Circle()
                    .fill(
                        AngularGradient(
                            colors: [
                                Color(white: 0.55), .white, Color(white: 0.5), Color(white: 0.92),
                                Color(white: 0.55),
                            ], center: .center)
                    )
                    .shadow(color: .black.opacity(0.5), radius: 20, y: 14)
                ForEach(0..<40, id: \.self) { index in
                    Capsule()
                        .fill(.black.opacity(0.22))
                        .frame(width: 5, height: 22)
                        .offset(y: -110)
                        .rotationEffect(.degrees(Double(index) * 9))
                }
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.white, Color(white: 0.72)], center: UnitPoint(x: 0.38, y: 0.32),
                            startRadius: 4, endRadius: 120)
                    )
                    .padding(40)
                Capsule()
                    .fill(Color(red: 0.30, green: 0.32, blue: 0.93))
                    .frame(width: 14, height: 46)
                    .offset(y: -62)
                    .rotationEffect(.degrees(35))
            }
            .padding(44)
        }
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
        try render(.keycap, to: arguments[1] + "/keycap.png")
        try render(.dial, to: arguments[1] + "/dial.png")
    } else {
        try render(to: arguments.first ?? "AppIcon.png")
    }
}
print("Wrote \(arguments.joined(separator: " "))")
