import AppKit
import SwiftUI

struct KeymapTab: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Picker("Layer", selection: $store.selectedLayer) {
                    ForEach(0..<max(store.layerCount, 1), id: \.self) { layer in
                        Text(store.layerName(layer)).tag(layer)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)

                Spacer()

                if let definition = store.definition {
                    ForEach(definition.layoutOptions.indices, id: \.self) { group in
                        LayoutOptionPicker(option: definition.layoutOptions[group], group: group)
                    }
                } else {
                    Stepper("Rows: \(store.gridRows)", value: $store.gridRows, in: 1...12)
                    Stepper("Cols: \(store.gridCols)", value: $store.gridCols, in: 1...24)
                }

                Button {
                    Task { await store.reloadAll() }
                } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .disabled(store.busy)
            }

            if let warning = store.warning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .foregroundStyle(.orange)
            }

            ScrollView([.horizontal, .vertical]) {
                KeyboardCanvas()
                    .padding(16)
            }
            .frame(minHeight: 300)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .underPageBackgroundColor)))

            if store.encoderCount > 0 {
                EncoderStrip()
            }

            Divider()

            KeyPalette()
        }
        .onChange(of: store.gridRows) { _ in Task { await store.reloadAll() } }
        .onChange(of: store.gridCols) { _ in Task { await store.reloadAll() } }
    }
}

private struct LayoutOptionPicker: View {
    @EnvironmentObject private var store: KeyboardStore
    let option: LayoutOption
    let group: Int

    var body: some View {
        Picker(option.label, selection: Binding(
            get: { group < store.layoutChoices.count ? store.layoutChoices[group] : 0 },
            set: { value in
                if group < store.layoutChoices.count { store.layoutChoices[group] = value }
            }
        )) {
            ForEach(option.choices.indices, id: \.self) { choice in
                Text(option.choices[choice]).tag(choice)
            }
        }
        .frame(maxWidth: 240)
    }
}

/// Draws the physical layout from the VIA JSON, including the Alice layout's rotated halves.
struct KeyboardCanvas: View {
    @EnvironmentObject private var store: KeyboardStore
    private let unit: CGFloat = 54

    var body: some View {
        let keys = store.placedKeys
        let bounds = Self.bounds(of: keys)
        ZStack(alignment: .topLeading) {
            ForEach(keys) { key in
                let code = store.keycode(row: key.row, col: key.col)
                KeyCap(
                    label: code.map { store.label(for: $0) } ?? "\(key.row),\(key.col)",
                    isSelected: store.selection == .key(row: key.row, col: key.col),
                    isDimmed: code == 0x0001 || code == 0x0000
                )
                .frame(width: CGFloat(key.w) * unit - 4, height: CGFloat(key.h) * unit - 4)
                .contentShape(Rectangle())
                .onTapGesture { store.selection = .key(row: key.row, col: key.col) }
                .help(code.map { "Row \(key.row), col \(key.col) · \(Keycodes.hex($0))" } ?? "Row \(key.row), col \(key.col)")
                .rotationEffect(.degrees(key.r))
                .position(x: CGFloat(key.cx - bounds.minX) * unit, y: CGFloat(key.cy - bounds.minY) * unit)
            }
        }
        .frame(width: CGFloat(bounds.width) * unit, height: CGFloat(bounds.height) * unit)
    }

    private struct Bounds {
        var minX: Double
        var minY: Double
        var width: Double
        var height: Double
    }

    private static func bounds(of keys: [PlacedKey]) -> Bounds {
        guard !keys.isEmpty else { return Bounds(minX: 0, minY: 0, width: 1, height: 1) }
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
        return Bounds(minX: minX, minY: minY, width: maxX - minX, height: maxY - minY)
    }
}

struct KeyCap: View {
    let label: String
    let isSelected: Bool
    let isDimmed: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(Color.primary.opacity(isSelected ? 0.4 : 0.18))
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.5)
                .padding(3)
                .foregroundStyle(isSelected ? Color.white : (isDimmed ? Color.secondary : Color.primary))
        }
        .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
    }
}

struct EncoderStrip: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "dial.min")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("Knob").font(.headline)
            ForEach(0..<store.encoderCount, id: \.self) { id in
                if store.encoderCount > 1 {
                    Text("#\(id)").foregroundStyle(.secondary)
                }
                directionButton(id: id, clockwise: false, title: "Turn left")
                directionButton(id: id, clockwise: true, title: "Turn right")
            }
            Text("Pressing the knob is a normal key in the layout above.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func directionButton(id: Int, clockwise: Bool, title: String) -> some View {
        let isSelected = store.selection == .encoder(id: id, clockwise: clockwise)
        let label = store.encoderCode(id: id, clockwise: clockwise).map { store.label(for: $0) } ?? "–"
        return Button {
            store.selection = .encoder(id: id, clockwise: clockwise)
        } label: {
            VStack(spacing: 2) {
                Text(title).font(.caption2).foregroundStyle(isSelected ? Color.white : Color.secondary)
                Text(label).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
            }
            .frame(minWidth: 90, minHeight: 36)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor : Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.18)))
        }
        .buttonStyle(.plain)
    }
}

struct KeyPalette: View {
    @EnvironmentObject private var store: KeyboardStore
    @State private var categoryName = "Basic"
    @State private var customCode = ""

    var body: some View {
        let categories = store.paletteCategories
        let current = categories.first(where: { $0.name == categoryName }) ?? categories.first

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(store.selectionDescription)
                    .font(.callout)
                    .lineLimit(1)
                Spacer()
                TextField("Any keycode, e.g. 0x2104 or Enter", text: $customCode)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 240)
                    .onSubmit(applyCustom)
                Button("Assign", action: applyCustom)
                    .disabled(Keycodes.parseKeycode(customCode) == nil)
            }

            Picker("Category", selection: $categoryName) {
                ForEach(categories) { category in
                    Text(category.name).tag(category.name)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 66), spacing: 6)], spacing: 6) {
                    ForEach(current?.entries ?? []) { entry in
                        Button {
                            store.assign(entry.code)
                        } label: {
                            Text(entry.label)
                                .font(.system(size: 11, weight: .medium))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.bordered)
                        .help(entry.help)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(height: 190)
        }
        .disabled(store.selection == nil || store.busy)
    }

    private func applyCustom() {
        guard let code = Keycodes.parseKeycode(customCode) else { return }
        store.assign(code)
        customCode = ""
    }
}
