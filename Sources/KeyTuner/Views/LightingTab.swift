import SwiftUI

struct LightingTab: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        if store.lightingAvailable {
            Form {
                ForEach(store.lightingSections, id: \.self) { section in
                    Section(section) {
                        ForEach(store.lightingControls.filter { $0.section == section }) { control in
                            LightingRow(control: control)
                        }
                    }
                }
                Text("Changes are sent to the keyboard and saved as you make them. Effect names come from the loaded VIA JSON when it has them; otherwise they're QMK's defaults and may not match your firmware exactly.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "lightbulb.slash")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
                Text("The keyboard didn't answer any lighting requests.")
                Text("Load the V10 Max VIA JSON so KeyTuner knows which lighting controls your firmware has, then press Reload.")
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct LightingRow: View {
    @EnvironmentObject private var store: KeyboardStore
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
            HStack {
                Text(control.label)
                    .frame(width: 150, alignment: .leading)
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
                Text("\(intValue)")
                    .monospacedDigit()
                    .frame(width: 44, alignment: .trailing)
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
}

private struct ColorRow: View {
    @EnvironmentObject private var store: KeyboardStore
    let control: MenuControl
    let bytes: [UInt8]

    private var hue: Double { Double(bytes.first ?? 0) }
    private var saturation: Double { Double(bytes.count > 1 ? bytes[1] : 0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(control.label)
                Spacer()
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(hue: hue / 255, saturation: saturation / 255, brightness: 1))
                    .frame(width: 48, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.primary.opacity(0.2)))
            }
            HStack {
                Text("Hue").frame(width: 80, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { hue },
                        set: { store.updateLighting(control, [UInt8(clamping: Int($0.rounded())), UInt8(clamping: Int(saturation))], send: false) }
                    ),
                    in: 0...255,
                    onEditingChanged: { editing in
                        if !editing { store.commitLighting(control) }
                    }
                )
            }
            HStack {
                Text("Saturation").frame(width: 80, alignment: .leading)
                Slider(
                    value: Binding(
                        get: { saturation },
                        set: { store.updateLighting(control, [UInt8(clamping: Int(hue)), UInt8(clamping: Int($0.rounded()))], send: false) }
                    ),
                    in: 0...255,
                    onEditingChanged: { editing in
                        if !editing { store.commitLighting(control) }
                    }
                )
            }
        }
    }
}
