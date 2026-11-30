// Renders ButtonButton's app icon: a "B" keycap seen at an angle, its letter engraved, ringed at the base
// by a thin rainbow underglow.
// Usage: swift Scripts/render-icon.swift <output.png>
//        swift Scripts/render-icon.swift --layers <folder>
// Scripts/make-icon.sh turns the PNG into Resources/AppIcon.icns, and the layers into
// Resources/AppIcon.icon (Icon Composer's format, which macOS 26 renders with Liquid Glass).
//
// The keycap is real geometry: a rounded base and a smaller, raised top face, projected through a simple
// perspective camera above and in front of the key. The letter is a font outline laid on the top face and
// projected the same way.

import AppKit
import CoreImage
import CoreText

// MARK: - Geometry

struct Point3 {
    var x: Double, y: Double, z: Double
}

/// A camera above and in front of the key, looking down at `elevation` degrees, with mild perspective.
struct Camera {
    var elevation = 60.0
    var focal = 4.2
    /// Pixels per model unit and the screen position of the model origin.
    var scale = 1.0
    var origin = CGPoint.zero

    func project(_ p: Point3) -> CGPoint {
        let a = elevation * .pi / 180
        // y points toward the viewer, z up. Screen y grows downward.
        let screenY = p.y * sin(a) - p.z * cos(a)
        let depth = p.y * cos(a) + p.z * sin(a)  // toward the camera
        let perspective = focal / (focal - depth)
        return CGPoint(x: origin.x + p.x * perspective * scale, y: origin.y + screenY * perspective * scale)
    }
}

/// A rounded rectangle's outline in the plane z = `z`, centred at (cx, cy).
func roundedOutline(
    width: Double, depth: Double, radius: Double, z: Double, cx: Double = 0, cy: Double = 0, steps: Int = 14
) -> [Point3] {
    let r = min(radius, width / 2, depth / 2)
    let corners: [(Double, Double, Double)] = [
        (cx + width / 2 - r, cy - depth / 2 + r, -90), (cx + width / 2 - r, cy + depth / 2 - r, 0),
        (cx - width / 2 + r, cy + depth / 2 - r, 90), (cx - width / 2 + r, cy - depth / 2 + r, 180),
    ]
    var points: [Point3] = []
    for (x, y, start) in corners {
        for step in 0...steps {
            let angle = (start + 90 * Double(step) / Double(steps)) * .pi / 180
            points.append(Point3(x: x + r * cos(angle), y: y + r * sin(angle), z: z))
        }
    }
    return points
}

func polygon(_ points: [CGPoint]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points)
    path.closeSubpath()
    return path
}

/// Convex hull (monotone chain), for the keycap's silhouette.
func convexHull(_ points: [CGPoint]) -> [CGPoint] {
    let sorted = points.sorted { $0.x != $1.x ? $0.x < $1.x : $0.y < $1.y }
    func cross(_ o: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
    }
    var lower: [CGPoint] = []
    for p in sorted {
        while lower.count >= 2 && cross(lower[lower.count - 2], lower[lower.count - 1], p) <= 0 { lower.removeLast() }
        lower.append(p)
    }
    var upper: [CGPoint] = []
    for p in sorted.reversed() {
        while upper.count >= 2 && cross(upper[upper.count - 2], upper[upper.count - 1], p) <= 0 { upper.removeLast() }
        upper.append(p)
    }
    return Array(lower.dropLast() + upper.dropLast())
}

// MARK: - The key

/// Keycap proportions in model units (the base is 1 × 1).
enum Key {
    static let baseRadius = 0.16
    static let topWidth = 0.76
    static let topDepth = 0.70
    static let topRadius = 0.13
    static let topShiftBack = -0.05  // sculpted caps lean back: the top sits nearer the far edge
    static let height = 0.34
}

let rainbow: [CGColor] = [
    CGColor(red: 1.00, green: 0.23, blue: 0.36, alpha: 1), CGColor(red: 1.00, green: 0.58, blue: 0.13, alpha: 1),
    CGColor(red: 1.00, green: 0.86, blue: 0.20, alpha: 1), CGColor(red: 0.25, green: 0.90, blue: 0.45, alpha: 1),
    CGColor(red: 0.16, green: 0.78, blue: 1.00, alpha: 1), CGColor(red: 0.36, green: 0.42, blue: 1.00, alpha: 1),
    CGColor(red: 0.78, green: 0.34, blue: 1.00, alpha: 1),
]

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.displayP3), colors: colors as CFArray, locations: nil)!
}

func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> CGColor { CGColor(gray: white, alpha: alpha) }

/// Warm beige keycap plastic, from its lightest (top face) to its darkest (shaded skirt).
func beige(_ lightness: CGFloat) -> CGColor {
    CGColor(red: min(1, lightness * 1.04), green: lightness * 0.97, blue: lightness * 0.86, alpha: 1)
}

/// Everything the icon draws, positioned for a square of `size` pixels.
struct Scene {
    let size: CGFloat
    let camera: Camera
    let base: [CGPoint]
    let top: [CGPoint]
    let silhouette: [CGPoint]

    init(size: CGFloat) {
        self.size = size
        var camera = Camera()
        camera.scale = Double(size) * 0.68
        camera.origin = CGPoint(x: size / 2, y: size * 0.51)
        self.camera = camera
        base = roundedOutline(width: 1, depth: 1, radius: Key.baseRadius, z: 0).map(camera.project)
        top = roundedOutline(
            width: Key.topWidth, depth: Key.topDepth, radius: Key.topRadius, z: Key.height, cy: Key.topShiftBack
        ).map(camera.project)
        silhouette = convexHull(base + top)
    }

    var bounds: CGRect { polygon(silhouette).boundingBoxOfPath }

    /// Maps a point on the top face (u, v in -0.5...0.5 across its width and depth) to the screen.
    func onTop(_ u: Double, _ v: Double, inset: Double = 0) -> CGPoint {
        camera.project(Point3(x: u * Key.topWidth, y: Key.topShiftBack + v * Key.topDepth, z: Key.height - inset))
    }
}

// MARK: - Drawing

/// The thin rainbow rim where the key meets the surface: about 2% of the icon's width.
func drawRim(_ context: CGContext, _ scene: Scene) {
    let width = scene.size * 0.02
    let stroked = polygon(scene.base).copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4)
    let rect = scene.bounds
    context.saveGState()
    context.addPath(stroked)
    context.clip()
    context.drawLinearGradient(
        gradient(rainbow), start: CGPoint(x: rect.minX, y: 0), end: CGPoint(x: rect.maxX, y: 0), options: [])
    context.restoreGState()
}

/// The rim, softened slightly with a Gaussian blur so it reads as light rather than paint, plus a tight bloom.
func drawGlow(_ context: CGContext, _ scene: Scene) {
    let size = Int(scene.size)
    let space = CGColorSpace(name: CGColorSpace.displayP3)!
    let layer = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    layer.translateBy(x: 0, y: scene.size)
    layer.scaleBy(x: 1, y: -1)
    drawRim(layer, scene)
    let sharp = CIImage(cgImage: layer.makeImage()!)
    let ciContext = CIContext()
    let rect = CGRect(x: 0, y: 0, width: scene.size, height: scene.size)
    func blurred(_ radius: CGFloat) -> CGImage {
        ciContext.createCGImage(sharp.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: rect), from: rect)!
    }
    context.saveGState()
    // Images draw bottom-up; undo the flip for them.
    context.translateBy(x: 0, y: scene.size)
    context.scaleBy(x: 1, y: -1)
    context.setAlpha(0.8)
    context.draw(blurred(scene.size * 0.01), in: rect)  // bloom, hugging the rim
    context.setAlpha(1)
    context.draw(blurred(scene.size * 0.002), in: rect)  // the rim itself
    context.restoreGState()
}

func drawKeycap(_ context: CGContext, _ scene: Scene) {
    let bounds = scene.bounds
    let silhouette = polygon(scene.silhouette)

    // Contact shadow under the key.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: scene.size * 0.012), blur: scene.size * 0.03, color: gray(0, 0.6))
    context.addPath(silhouette)
    context.setFillColor(beige(0.5))
    context.fillPath()
    context.restoreGState()

    // Skirt: the visible sides, lighter near the top edge, darker toward the base.
    context.saveGState()
    context.addPath(silhouette)
    context.clip()
    context.drawLinearGradient(
        gradient([beige(0.86), beige(0.70), beige(0.54)]), start: CGPoint(x: 0, y: bounds.minY),
        end: CGPoint(x: 0, y: bounds.maxY), options: [])
    // The front wall faces the camera more squarely: a little darker, with its own falloff.
    let front = polygon(frontWall(scene))
    let frontBox = front.boundingBoxOfPath
    context.addPath(front)
    context.clip()
    context.drawLinearGradient(
        gradient([beige(0.76), beige(0.57)]), start: CGPoint(x: 0, y: frontBox.minY), end: CGPoint(x: 0, y: frontBox.maxY),
        options: [])
    context.restoreGState()

    // The underglow catches the bottom of the skirt.
    context.saveGState()
    context.addPath(silhouette)
    context.clip()
    context.setBlendMode(.plusLighter)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    context.drawLinearGradient(
        gradient(rainbow), start: CGPoint(x: bounds.minX, y: 0), end: CGPoint(x: bounds.maxX, y: 0), options: [])
    // Fade it in toward the base: draw the fade as a mask with destinationIn.
    context.setBlendMode(.destinationIn)
    context.drawLinearGradient(
        gradient([gray(0, 0), gray(0, 0), gray(0, 0), gray(0, 0.02), gray(0, 0.28)]), start: CGPoint(x: 0, y: bounds.minY),
        end: CGPoint(x: 0, y: bounds.maxY), options: [])
    context.endTransparencyLayer()
    context.restoreGState()

    // Silhouette edge.
    context.addPath(silhouette)
    context.setStrokeColor(gray(0, 0.35))
    context.setLineWidth(scene.size * 0.002)
    context.strokePath()

    // Top face: a light, slightly dished surface.
    let topPath = polygon(scene.top)
    let topBox = topPath.boundingBoxOfPath
    context.saveGState()
    context.addPath(topPath)
    context.clip()
    context.drawLinearGradient(
        gradient([beige(0.97), beige(0.90)]), start: CGPoint(x: topBox.minX, y: topBox.minY),
        end: CGPoint(x: topBox.maxX, y: topBox.maxY), options: [])
    let dishCentre = scene.onTop(0, 0.05)
    context.drawRadialGradient(
        gradient([gray(0, 0.08), gray(0, 0)]), startCenter: dishCentre, startRadius: 0, endCenter: dishCentre,
        endRadius: topBox.width * 0.5, options: [])
    context.restoreGState()
    context.addPath(topPath)
    context.setStrokeColor(CGColor(red: 1, green: 0.99, blue: 0.95, alpha: 0.9))
    context.setLineWidth(scene.size * 0.004)
    context.strokePath()

    drawEngravedLetter(context, scene)
}

/// The front wall: between the near part of the base outline and the near part of the top outline.
func frontWall(_ scene: Scene) -> [CGPoint] {
    let baseFront = roundedOutline(width: 1, depth: 1, radius: Key.baseRadius, z: 0)
        .filter { $0.y > 0.2 }.map(scene.camera.project)
    let topFront = roundedOutline(
        width: Key.topWidth, depth: Key.topDepth, radius: Key.topRadius, z: Key.height, cy: Key.topShiftBack
    ).filter { $0.y > Key.topShiftBack + 0.15 }.map(scene.camera.project)
    return baseFront.sorted { $0.x < $1.x } + topFront.sorted { $0.x > $1.x }
}

/// A "B" in Courier New Bold (a monospaced font that ships with macOS), cut into the top face: the glyph outline projected onto
/// the face, the cut filled dark, with a shadow cast by the far wall inside the cut. The letter's counters
/// stay part of the surface (glyph outlines use non-zero winding).
func drawEngravedLetter(_ context: CGContext, _ scene: Scene) {
    // ICON_FONT (a PostScript name) tries another font; the default is Courier New Bold, falling back to
    // the system's monospaced font if it's missing.
    let font =
        ProcessInfo.processInfo.environment["ICON_FONT"].flatMap { NSFont(name: $0, size: 1000) }
        ?? NSFont(name: "CourierNewPS-BoldMT", size: 1000)
        ?? NSFont.monospacedSystemFont(ofSize: 1000, weight: .bold)
    var glyph = CGGlyph()
    var character = UniChar(("B" as Character).asciiValue!)
    CTFontGetGlyphsForCharacters(font, &character, &glyph, 1)
    guard let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { return }
    let box = outline.boundingBoxOfPath

    // Fit the letter to ~58% of the top face's depth, centred. Glyph y points up; the face's v points at the viewer.
    let letterHeight = 0.58
    let unitsPerFace = Double(box.height) / letterHeight
    func map(_ p: CGPoint, inset: Double) -> CGPoint {
        let u = (Double(p.x) - Double(box.midX)) / unitsPerFace * (Key.topDepth / Key.topWidth)
        let v = -(Double(p.y) - Double(box.midY)) / unitsPerFace
        return scene.onTop(u, v, inset: inset)
    }
    func projected(inset: Double) -> CGPath {
        let path = CGMutablePath()
        outline.applyWithBlock { element in
            let e = element.pointee
            switch e.type {
            case .moveToPoint: path.move(to: map(e.points[0], inset: inset))
            case .addLineToPoint: path.addLine(to: map(e.points[0], inset: inset))
            case .addQuadCurveToPoint:
                path.addQuadCurve(to: map(e.points[1], inset: inset), control: map(e.points[0], inset: inset))
            case .addCurveToPoint:
                path.addCurve(
                    to: map(e.points[2], inset: inset), control1: map(e.points[0], inset: inset),
                    control2: map(e.points[1], inset: inset))
            case .closeSubpath: path.closeSubpath()
            @unknown default: break
            }
        }
        return path
    }

    let mouth = projected(inset: 0)  // where the cut meets the surface
    let floor = projected(inset: 0.05)  // the bottom of the cut: seen lower, so the far wall shows above it
    let edge = scene.size * 0.003

    context.saveGState()
    // The far wall, facing the viewer and the light: a mid tone filling the whole opening...
    context.addPath(mouth)
    context.setFillColor(CGColor(red: 0.60, green: 0.55, blue: 0.47, alpha: 1))
    context.fillPath()
    // ...with the darker floor showing where the opening and the floor overlap.
    context.addPath(mouth)
    context.clip()
    context.addPath(floor)
    context.setFillColor(CGColor(red: 0.27, green: 0.23, blue: 0.19, alpha: 1))
    context.fillPath()
    // A soft shadow along the cut's upper edges, cast by the surface's lip. (Shadow offsets are in device
    // space, which is y-up: a negative height moves the shadow down the screen, into the cut.)
    context.setShadow(offset: CGSize(width: 0, height: -edge * 2), blur: edge * 2, color: gray(0, 0.7))
    let surround = CGMutablePath()
    surround.addRect(mouth.boundingBoxOfPath.insetBy(dx: -100, dy: -100))
    surround.addPath(mouth)
    context.addPath(surround)
    context.setFillColor(gray(0, 1))
    context.fillPath(using: .evenOdd)
    context.restoreGState()

    // A crisp, slightly darker edge where the cut meets the face.
    context.addPath(mouth)
    context.setStrokeColor(gray(0, 0.25))
    context.setLineWidth(edge * 0.5)
    context.strokePath()
}

// MARK: - Rendering

enum Part { case full, glow, keycap }

/// The tile is 824 of 1024 pixels; Icon Composer layers fill the whole canvas, so they draw the scene larger.
func render(_ part: Part, size: CGFloat = 1024) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.displayP3)!
    let context = CGContext(
        data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Work with a top-left origin, like the geometry.
    context.translateBy(x: 0, y: size)
    context.scaleBy(x: 1, y: -1)

    let tile: CGFloat = 824
    let inset = (size - tile) / 2
    switch part {
    case .full:
        let tileRect = CGRect(x: inset, y: inset, width: tile, height: tile)
        let tilePath = CGPath(roundedRect: tileRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 14), blur: 24, color: gray(0, 0.35))
        context.addPath(tilePath)
        context.setFillColor(gray(0))
        context.fillPath()
        context.restoreGState()
        context.saveGState()
        context.addPath(tilePath)
        context.clip()
        context.drawLinearGradient(
            gradient([
                CGColor(red: 0.985, green: 0.985, blue: 0.99, alpha: 1), CGColor(red: 0.91, green: 0.91, blue: 0.94, alpha: 1),
            ]), start: CGPoint(x: 0, y: tileRect.minY), end: CGPoint(x: 0, y: tileRect.maxY), options: [])
        context.translateBy(x: inset, y: inset)
        let scene = Scene(size: tile)
        drawGlow(context, scene)
        drawKeycap(context, scene)
        context.restoreGState()
        context.addPath(tilePath)
        context.setStrokeColor(gray(0, 0.08))
        context.setLineWidth(3)
        context.strokePath()
    case .glow:
        drawGlow(context, Scene(size: size))
    case .keycap:
        drawKeycap(context, Scene(size: size))
    }
    return context.makeImage()!
}

func write(_ image: CGImage, to path: String) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: URL(fileURLWithPath: path))
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == "--layers", arguments.count > 1 {
    try write(render(.glow), to: arguments[1] + "/glow.png")
    try write(render(.keycap), to: arguments[1] + "/keycap.png")
} else {
    try write(render(.full), to: arguments.first ?? "AppIcon.png")
}
print("Wrote \(arguments.joined(separator: " "))")
