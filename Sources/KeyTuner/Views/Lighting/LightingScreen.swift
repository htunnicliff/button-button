import SwiftUI

struct LightingScreen: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        Group {
            if store.lightingAvailable {
                Form {
                    ForEach(store.lightingSections, id: \.self) { section in
                        Section(section) {
                            ForEach(store.lightingControls.filter { $0.section == section }) { control in
                                LightingRow(control: control)
                            }
                        }
                    }
                    Section {
                        Label("Changes are sent to the keyboard and saved as you make them. Effect names come from the VIA JSON when it has them; otherwise they're QMK's defaults and may not match your firmware exactly.",
                              systemImage: "info.circle")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .formStyle(.grouped)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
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

private struct LightingRow: View {
    @Environment(KeyboardStore.self) private var store
    let control: MenuControl

    private var bytes: [UInt8] { store.lightingValues[control.id] ?? [] }

    private var intValue: Int {
        if control.byteCount == 2, bytes.count >= 2 { return Int(bytes[0]) << 8 | Int(bytes[1]) }
        return Int(bytes.first ?? 0)
    }

    private func encode(_ value: Int) -> [UInt8] {
        if control.byteCount == 2 {
            return [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)]
        }
        return [UInt8(clamping: value)]
    }

    var body: some View {
        switch control.kind {
        case .range(let low, let high):
            LabeledContent(control.label) {
                HStack(spacing: 10) {
                    Slider(
                        value: Binding(
                            get: { Double(intValue) },
                            set: { store.updateLighting(control, encode(Int($0.rounded())), send: false) }
                        ),
                        in: Double(low)...Double(max(high, low + 1)),
                        onEditingChanged: { editing in
                            if !editing { store.commitLighting(control) }
                        }
                    )
                    Text(percentText(low: low, high: high))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
                .frame(maxWidth: 360)
            }

        case .dropdown(let options):
            Picker(control.label, selection: Binding(
                get: { intValue },
                set: { store.updateLighting(control, encode($0), send: true) }
            )) {
                ForEach(options, id: \.self) { option in
                    Text(option.label).tag(option.value)
                }
            }

        case .toggle(let off, let on):
            Toggle(control.label, isOn: Binding(
                get: { intValue == on },
                set: { store.updateLighting(control, encode($0 ? on : off), send: true) }
            ))

        case .color:
            ColorRow(control: control, bytes: bytes)
        }
    }

    private func percentText(low: Int, high: Int) -> String {
        let span = max(high - low, 1)
        return "\(Int((Double(intValue - low) / Double(span) * 100).rounded()))%"
    }
}

/// Hue and saturation, as VIA stores them (0–255 each), with a live swatch.
private struct ColorRow: View {
    @Environment(KeyboardStore.self) private var store
    let control: MenuControl
    let bytes: [UInt8]

    private var hue: Double { Double(bytes.first ?? 0) }
    private var saturation: Double { Double(bytes.count > 1 ? bytes[1] : 0) }

    var body: some View {
        LabeledContent(control.label) {
            HStack(spacing: 16) {
                VStack(spacing: 10) {
                    channel("Hue", value: hue, gradient: Gradient(colors: (0...6).map {
                        Color(hue: Double($0) / 6, saturation: 1, brightness: 1)
                    })) { newHue in
                        [UInt8(clamping: Int(newHue.rounded())), UInt8(clamping: Int(saturation))]
                    }
                    channel("Saturation", value: saturation, gradient: Gradient(colors: [
                        .white, Color(hue: hue / 255, saturation: 1, brightness: 1),
                    ])) { newSaturation in
                        [UInt8(clamping: Int(hue)), UInt8(clamping: Int(newSaturation.rounded()))]
                    }
                }
                .frame(maxWidth: 300)

                Circle()
                    .fill(Color(hue: hue / 255, saturation: saturation / 255, brightness: 1))
                    .frame(width: 40, height: 40)
                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                    .shadow(color: Color(hue: hue / 255, saturation: saturation / 255, brightness: 1).opacity(0.6), radius: 8)
                    .accessibilityHidden(true)
            }
        }
    }

    private func channel(_ title: String, value: Double, gradient: Gradient,
                         makeBytes: @escaping (Double) -> [UInt8]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Slider(
                value: Binding(get: { value }, set: { store.updateLighting(control, makeBytes($0), send: false) }),
                in: 0...255,
                onEditingChanged: { editing in
                    if !editing { store.commitLighting(control) }
                }
            ) {
                Text(title)
            }
            .labelsHidden()
            Capsule()
                .fill(LinearGradient(gradient: gradient, startPoint: .leading, endPoint: .trailing))
                .frame(height: 4)
                .padding(.horizontal, 2)
                .accessibilityHidden(true)
        }
        .help(title)
    }
}
