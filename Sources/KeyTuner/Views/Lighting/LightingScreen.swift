import SwiftUI

struct LightingScreen: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        Group {
            if store.lightingAvailable {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        LightingPreview(model: LightingModel(store: store))
                        ForEach(store.lightingSections, id: \.self) { section in
                            LightingSection(title: section,
                                            controls: store.lightingControls.filter { $0.section == section })
                        }
                        Label("Changes are sent to the keyboard and saved as you make them. Effect names come from the VIA JSON when it has them; otherwise they're QMK's defaults and may not match your firmware exactly.",
                              systemImage: "info.circle")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .frame(maxWidth: 880)
                    .frame(maxWidth: .infinity)
                }
            } else {
                ContentUnavailableView {
                    Label("No Lighting Controls", systemImage: "lightbulb.slash")
                } description: {
                    Text("The keyboard didn't answer any lighting requests. Load the keyboard's VIA JSON so KeyTuner knows which lighting controls the firmware has, then reload.")
                } actions: {
                    Button("Load VIA JSON…") { store.fileDialog = .loadDefinition }
                    Button("Reload") { Task { await store.reloadAll() } }
                        .disabled(store.busy)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await store.reloadAll() }
                } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .disabled(store.busy)
            }
        }
    }
}

// MARK: - Reading and writing one control

/// Reads and writes a control's value in the store, hiding the byte encoding.
@MainActor
struct ControlValue {
    let store: KeyboardStore
    let control: MenuControl

    var bytes: [UInt8] { store.lightingValues[control.id] ?? [] }

    var int: Int {
        if control.byteCount == 2, bytes.count >= 2 { return Int(bytes[0]) << 8 | Int(bytes[1]) }
        return Int(bytes.first ?? 0)
    }

    func set(_ value: Int, send: Bool) {
        let encoded: [UInt8] = control.byteCount == 2
            ? [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)]
            : [UInt8(clamping: value)]
        store.updateLighting(control, encoded, send: send)
    }

    func commit() { store.commitLighting(control) }

    /// Hue and saturation as 0…1, for color controls.
    var hueSaturation: (Double, Double) {
        (Double(bytes.first ?? 0) / 255, Double(bytes.count > 1 ? bytes[1] : 0) / 255)
    }

    func setHueSaturation(_ hue: Double, _ saturation: Double, send: Bool) {
        let bytes = [UInt8(clamping: Int((hue * 255).rounded()) % 256), UInt8(clamping: Int((saturation * 255).rounded()))]
        store.updateLighting(control, bytes, send: send)
    }
}

/// The values the preview needs, picked out of whatever controls the definition has.
@MainActor
struct LightingModel {
    var hue = 0.0
    var saturation = 0.0
    var brightness = 1.0
    var speed = 0.5
    var effectName = ""

    init(store: KeyboardStore) {
        var foundColor = false
        for control in store.lightingControls {
            let value = ControlValue(store: store, control: control)
            let label = control.label.lowercased()
            switch control.kind {
            case .color where !foundColor:
                (hue, saturation) = value.hueSaturation
                foundColor = true
            case .range(let low, let high) where label.contains("bright"):
                brightness = Double(value.int - low) / Double(max(high - low, 1))
            case .range(let low, let high) where label.contains("speed"):
                speed = Double(value.int - low) / Double(max(high - low, 1))
            case .dropdown(let options) where effectName.isEmpty && options.count > 8:
                effectName = options.first(where: { $0.value == value.int })?.label ?? ""
            default:
                break
            }
        }
    }
}

// MARK: - Live preview

/// A small keyboard that imitates the current effect, color, brightness and speed.
private struct LightingPreview: View {
    let model: LightingModel

    private let rows = [14, 14, 13, 12, 9]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.effectName.isEmpty ? "Lighting" : model.effectName)
                        .font(.title2.bold())
                    Text("Brightness \(Int((model.brightness * 100).rounded()))% · Speed \(Int((model.speed * 100).rounded()))%")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("Preview")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.quaternary, in: .capsule)
            }

            TimelineView(.animation(paused: style == .off || style == .solid)) { timeline in
                Canvas { context, size in
                    draw(in: &context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
                }
            }
            .frame(height: 150)
            .padding(14)
            .background(Color.black.opacity(0.85), in: .rect(cornerRadius: 14, style: .continuous))
            .accessibilityLabel("Lighting preview")
        }
        .padding(18)
        .background(.background.secondary, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }

    private enum Style { case off, solid, breathing, rainbow, wave, rain, reactive }

    private var style: Style {
        let name = model.effectName.lowercased()
        if name.contains("off") || model.brightness == 0 { return .off }
        if name.contains("breath") { return .breathing }
        if name.contains("cycle") || name.contains("rainbow") || name.contains("pinwheel") || name.contains("spiral") { return .rainbow }
        if name.contains("wave") || name.contains("band") || name.contains("beacon") || name.contains("pendulum") { return .wave }
        if name.contains("rain") { return .rain }
        if name.contains("reactive") || name.contains("splash") || name.contains("heatmap") { return .reactive }
        return .solid
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let gap: CGFloat = 5
        let rowHeight = (size.height - gap * CGFloat(rows.count - 1)) / CGFloat(rows.count)
        let rate = 0.3 + model.speed * 2.2
        for (rowIndex, count) in rows.enumerated() {
            let width = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            for col in 0..<count {
                let x = CGFloat(col) * (width + gap)
                let y = CGFloat(rowIndex) * (rowHeight + gap)
                let position = Double(col) / Double(max(count - 1, 1))
                let color = keyColor(position: position, row: rowIndex, col: col, time: time * rate)
                let rect = CGRect(x: x, y: y, width: width, height: rowHeight)
                let path = Path(roundedRect: rect, cornerRadius: 4)
                context.fill(path, with: .color(color))
                context.stroke(path, with: .color(.white.opacity(0.08)), lineWidth: 0.5)
            }
        }
    }

    /// A stable pseudo-random 0…1 per key, so rain and reactive effects don't line up in rows or columns.
    private static func scatter(_ a: Int, _ b: Int) -> Double {
        var hash = UInt32(truncatingIfNeeded: a &* 73_856_093 ^ b &* 19_349_663)
        hash ^= hash >> 13
        hash = hash &* 0x5BD1_E995
        hash ^= hash >> 15
        return Double(hash % 1000) / 1000
    }

    private func keyColor(position: Double, row: Int, col: Int, time: Double) -> Color {
        let base = model.brightness
        let hue = model.hue
        let saturation = model.saturation
        switch style {
        case .off:
            return Color.white.opacity(0.06)
        case .solid:
            return Color(hue: hue, saturation: saturation, brightness: 1).opacity(0.15 + 0.85 * base)
        case .breathing:
            let level = (sin(time * 2) + 1) / 2
            return Color(hue: hue, saturation: saturation, brightness: 1).opacity(0.1 + 0.9 * base * level)
        case .rainbow:
            let shifted = (position + Double(row) * 0.05 + time * 0.15).truncatingRemainder(dividingBy: 1)
            return Color(hue: shifted, saturation: 0.85, brightness: 1).opacity(0.15 + 0.85 * base)
        case .wave:
            let level = (sin(position * 6 - time * 3) + 1) / 2
            return Color(hue: hue, saturation: saturation, brightness: 1).opacity(0.1 + 0.9 * base * level)
        case .rain:
            let seed = Self.scatter(row, col)
            let level = max(0, sin(time * 1.5 + seed * 12) - 0.6) / 0.4
            return Color(hue: (hue + seed * 0.3).truncatingRemainder(dividingBy: 1), saturation: max(saturation, 0.6), brightness: 1)
                .opacity(0.08 + 0.92 * base * level)
        case .reactive:
            let seed = Self.scatter(col, row)
            let level = max(0, sin(time * 2.2 + seed * 20) - 0.85) / 0.15
            return Color(hue: hue, saturation: saturation, brightness: 1).opacity(0.08 + 0.92 * base * level)
        }
    }
}

// MARK: - Sections

private struct LightingSection: View {
    @Environment(KeyboardStore.self) private var store
    let title: String
    let controls: [MenuControl]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title3.bold())

            ForEach(controls.filter(\.isColor)) { control in
                ColorCard(value: ControlValue(store: store, control: control))
            }
            ForEach(controls.filter(\.isLargeDropdown)) { control in
                EffectGallery(value: ControlValue(store: store, control: control))
            }

            let simple = controls.filter { !$0.isColor && !$0.isLargeDropdown }
            if !simple.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(simple.enumerated()), id: \.element.id) { index, control in
                        if index > 0 { Divider().padding(.leading, 14) }
                        SimpleControlRow(value: ControlValue(store: store, control: control))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                }
                .background(.background.secondary, in: .rect(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
            }
        }
    }
}

private extension MenuControl {
    var isColor: Bool {
        if case .color = kind { return true }
        return false
    }

    var isLargeDropdown: Bool {
        if case .dropdown(let options) = kind { return options.count > 8 }
        return false
    }
}

/// Sliders, small dropdowns and toggles, with icons that say what the ends mean.
private struct SimpleControlRow: View {
    let value: ControlValue

    var body: some View {
        let control = value.control
        switch control.kind {
        case .range(let low, let high):
            let (lowIcon, highIcon) = icons(for: control.label)
            LabeledContent(control.label) {
                HStack(spacing: 10) {
                    Image(systemName: lowIcon).foregroundStyle(.secondary).frame(width: 18)
                    Slider(
                        value: Binding(get: { Double(value.int) }, set: { value.set(Int($0.rounded()), send: false) }),
                        in: Double(low)...Double(max(high, low + 1)),
                        onEditingChanged: { editing in if !editing { value.commit() } }
                    )
                    Image(systemName: highIcon).foregroundStyle(.secondary).frame(width: 18)
                    Text("\(Int((Double(value.int - low) / Double(max(high - low, 1)) * 100).rounded()))%")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
                .frame(maxWidth: 440)
            }
        case .dropdown(let options):
            Picker(control.label, selection: Binding(get: { value.int }, set: { value.set($0, send: true) })) {
                ForEach(options, id: \.self) { Text($0.label).tag($0.value) }
            }
        case .toggle(let off, let on):
            Toggle(control.label, isOn: Binding(get: { value.int == on }, set: { value.set($0 ? on : off, send: true) }))
                .toggleStyle(.switch)
        case .color:
            EmptyView()
        }
    }

    private func icons(for label: String) -> (String, String) {
        let label = label.lowercased()
        if label.contains("bright") { return ("sun.min", "sun.max.fill") }
        if label.contains("speed") { return ("tortoise", "hare") }
        return ("minus", "plus")
    }
}

// MARK: - Color

private struct ColorCard: View {
    let value: ControlValue

    private static let swatches: [(String, Double, Double)] = [
        ("Red", 0, 1), ("Orange", 0.08, 1), ("Yellow", 0.165, 1), ("Green", 0.33, 1), ("Cyan", 0.5, 1),
        ("Blue", 0.66, 1), ("Purple", 0.75, 1), ("Pink", 0.9, 0.7), ("White", 0, 0),
    ]

    var body: some View {
        let (hue, saturation) = value.hueSaturation
        HStack(alignment: .center, spacing: 28) {
            HueSaturationWheel(hue: hue, saturation: saturation) { newHue, newSaturation in
                value.setHueSaturation(newHue, newSaturation, send: false)
            } onCommit: {
                value.commit()
            }
            .frame(width: 180, height: 180)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(hue: hue, saturation: saturation, brightness: 1))
                        .frame(width: 52, height: 52)
                        .shadow(color: Color(hue: hue, saturation: saturation, brightness: 1).opacity(0.6), radius: 10)
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(value.control.label).font(.headline)
                        Text("Hue \(Int((hue * 360).rounded()))° · Saturation \(Int((saturation * 100).rounded()))%")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }

                Text("Drag on the wheel, or pick a color:")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach(Self.swatches, id: \.0) { name, swatchHue, swatchSaturation in
                        Button {
                            value.setHueSaturation(swatchHue, swatchSaturation, send: true)
                        } label: {
                            Circle()
                                .fill(Color(hue: swatchHue, saturation: swatchSaturation, brightness: 1))
                                .frame(width: 24, height: 24)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(0.2)))
                        }
                        .buttonStyle(.plain)
                        .help(name)
                        .accessibilityLabel(name)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(.background.secondary, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

/// A color wheel for VIA's hue/saturation pair: angle is hue, distance from the centre is saturation.
/// VIA keeps brightness separate, so the wheel is always drawn at full brightness.
struct HueSaturationWheel: View {
    let hue: Double
    let saturation: Double
    let onChange: (Double, Double) -> Void
    let onCommit: () -> Void

    @State private var isDragging = false

    var body: some View {
        GeometryReader { geometry in
            let size = min(geometry.size.width, geometry.size.height)
            let radius = size / 2
            let angle = hue * 2 * .pi
            let thumb = CGPoint(x: radius + cos(angle) * saturation * radius,
                                y: radius + sin(angle) * saturation * radius)

            ZStack {
                Circle()
                    .fill(AngularGradient(colors: (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) },
                                          center: .center))
                Circle()
                    .fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center,
                                         startRadius: 0, endRadius: radius))
                Circle().strokeBorder(Color.primary.opacity(0.12))

                Circle()
                    .fill(Color(hue: hue, saturation: saturation, brightness: 1))
                    .frame(width: isDragging ? 30 : 22, height: isDragging ? 30 : 22)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(thumb)
                    .animation(.snappy(duration: 0.15), value: isDragging)
            }
            .frame(width: size, height: size)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        isDragging = true
                        let dx = drag.location.x - radius
                        let dy = drag.location.y - radius
                        var newHue = atan2(dy, dx) / (2 * .pi)
                        if newHue < 0 { newHue += 1 }
                        onChange(newHue, min(1, hypot(dx, dy) / radius))
                    }
                    .onEnded { _ in
                        isDragging = false
                        onCommit()
                    }
            )
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Color")
        .accessibilityValue("Hue \(Int((hue * 360).rounded())) degrees, saturation \(Int((saturation * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 1.0 / 36 : -1.0 / 36
            onChange((hue + step + 1).truncatingRemainder(dividingBy: 1), saturation)
            onCommit()
        }
    }
}

// MARK: - Effects

/// Every effect as a tile, so they can be scanned and compared instead of scrolled through in a menu.
private struct EffectGallery: View {
    let value: ControlValue
    @State private var search = ""

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 8)]

    private var options: [MenuOption] {
        if case .dropdown(let options) = value.control.kind { return options }
        return []
    }

    var body: some View {
        let query = search.trimmingCharacters(in: .whitespaces)
        let shown = query.isEmpty ? options : options.filter { $0.label.localizedCaseInsensitiveContains(query) }
        let current = value.int

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(value.control.label).font(.headline)
                Spacer()
                TextField("Search effects", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(shown, id: \.self) { option in
                    EffectTile(name: option.label, isSelected: option.value == current) {
                        value.set(option.value, send: true)
                    }
                }
            }
            if shown.isEmpty {
                Text("No effects match “\(query)”.").foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(.background.secondary, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

private struct EffectTile: View {
    let name: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: Self.symbol(for: name))
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 22)
                    .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                Text(name)
                    .font(.callout)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isSelected ? Color.accentColor : Color.primary.opacity(isHovered ? 0.08 : 0.04),
                        in: .rect(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.snappy(duration: 0.15), value: isSelected)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    static func symbol(for name: String) -> String {
        let name = name.lowercased()
        let table: [(String, String)] = [
            ("off", "power"), ("none", "power"), ("heatmap", "flame"), ("digital rain", "text.alignleft"), ("rain", "cloud.rain"),
            ("splash", "drop"), ("reactive", "hand.tap"), ("breath", "wind"), ("beacon", "dot.radiowaves.left.and.right"),
            ("pinwheel", "fanblades"), ("spiral", "hurricane"), ("chevron", "chevron.right.2"), ("wave", "water.waves"),
            ("band", "water.waves"), ("pendulum", "metronome"), ("cycle", "arrow.triangle.2.circlepath"),
            ("rainbow", "rainbow"), ("gradient", "circle.lefthalf.filled"), ("alphas", "character"),
            ("solid", "circle.fill"), ("jellybean", "circle.grid.3x3.fill"),
        ]
        return table.first { name.contains($0.0) }?.1 ?? "sparkles"
    }
}
