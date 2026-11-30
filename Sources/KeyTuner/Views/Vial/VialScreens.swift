import SwiftUI

// MARK: - Tap dance

/// Each tap dance key does up to four things depending on how it's pressed.
struct TapDanceScreen: View {
    @Environment(KeyboardStore.self) private var store
    @State private var selected: Int? = 0

    var body: some View {
        let entries = store.vial?.tapDances ?? []
        HStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(entries.indices, id: \.self) { index in
                    EntryRow(title: "TD\(index)", summary: summary(entries[index]), isEmpty: entries[index].isEmpty)
                        .tag(index)
                }
            }
            .listStyle(.inset)
            .frame(width: 240)
            Divider()
            if let index = selected, index < entries.count {
                TapDanceEditor(index: index, original: entries[index])
                    .id(index)
            } else {
                ContentUnavailableView("Select a Tap Dance", systemImage: "hand.tap")
            }
        }
    }

    private func summary(_ entry: VialTapDance) -> String {
        entry.isEmpty
            ? "Empty"
            : [entry.onTap, entry.onHold, entry.onDoubleTap, entry.onTapHold]
                .filter { $0 != 0 }.map { store.label(for: $0).replacingOccurrences(of: "\n", with: " ") }.joined(separator: " · ")
    }
}

private struct TapDanceEditor: View {
    @Environment(KeyboardStore.self) private var store
    let index: Int
    let original: VialTapDance
    @State private var entry = VialTapDance()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Header(
                    title: "Tap Dance TD\(index)",
                    detail: "Assign TD\(index) to a key on the Keymap (Tap Dance category), then decide what each kind of press does.")
                HStack(spacing: 18) {
                    KeycodeSlot(title: "Tap", code: $entry.onTap)
                    KeycodeSlot(title: "Hold", code: $entry.onHold)
                    KeycodeSlot(title: "Double tap", code: $entry.onDoubleTap)
                    KeycodeSlot(title: "Tap, then hold", code: $entry.onTapHold)
                }
                LabeledContent("Tapping term") {
                    HStack {
                        Slider(
                            value: Binding(get: { Double(entry.tappingTerm) }, set: { entry.tappingTerm = UInt16($0) }),
                            in: 50...1000, step: 10)
                        Text("\(entry.tappingTerm) ms").monospacedDigit().foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
                    }
                    .frame(maxWidth: 360)
                }
                .help("How long to wait for a second tap, or to count a press as a hold")
                SaveBar(isChanged: entry != original, revert: { entry = original }) {
                    await store.saveTapDance(index, entry)
                }
            }
            .padding(24)
        }
        .onAppear { entry = original }
    }
}

// MARK: - Combos

/// Pressing several keys together sends something else.
struct CombosScreen: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        let combos = store.vial?.combos ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Header(
                    title: "Combos", detail: "Press the keys on the left together to send the key on the right. Unused slots stay empty.")
                ForEach(combos.indices, id: \.self) { index in
                    ComboRow(index: index, original: combos[index])
                }
            }
            .padding(24)
        }
    }
}

private struct ComboRow: View {
    @Environment(KeyboardStore.self) private var store
    let index: Int
    let original: VialCombo
    @State private var combo = VialCombo()

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("\(index + 1)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 24)
            ForEach(0..<4, id: \.self) { slot in
                KeycodeSlot(title: "Key \(slot + 1)", code: $combo.keys[slot])
                if slot < 3 { Image(systemName: "plus").foregroundStyle(.tertiary) }
            }
            Image(systemName: "arrow.right").font(.title3).foregroundStyle(.secondary)
            KeycodeSlot(title: "Sends", code: $combo.output)
            Spacer(minLength: 8)
            SaveButtons(isChanged: combo != original, revert: { combo = original }) {
                await store.saveCombo(index, combo)
            }
        }
        .padding(12)
        .background(.background.secondary, in: .rect(cornerRadius: 12))
        .opacity(combo.isEmpty && combo == original ? 0.7 : 1)
        .onAppear { combo = original }
        .onChange(of: original) { _, value in combo = value }
    }
}

// MARK: - Key overrides

/// Replace a key (with modifiers) by another, e.g. Shift + Backspace → Delete.
struct KeyOverridesScreen: View {
    @Environment(KeyboardStore.self) private var store
    @State private var selected: Int? = 0

    var body: some View {
        let entries = store.vial?.keyOverrides ?? []
        HStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(entries.indices, id: \.self) { index in
                    let entry = entries[index]
                    EntryRow(
                        title: "\(index + 1)",
                        summary: entry.isEmpty
                            ? "Empty"
                            : "\(store.label(for: entry.trigger)) → \(store.label(for: entry.replacement))".replacingOccurrences(
                                of: "\n", with: " "),
                        isEmpty: entry.isEmpty || !entry.isEnabled
                    )
                    .tag(index)
                }
            }
            .listStyle(.inset)
            .frame(width: 240)
            Divider()
            if let index = selected, index < entries.count {
                KeyOverrideEditor(index: index, original: entries[index])
                    .id(index)
            } else {
                ContentUnavailableView("Select an Override", systemImage: "arrow.triangle.swap")
            }
        }
    }
}

private struct KeyOverrideEditor: View {
    @Environment(KeyboardStore.self) private var store
    let index: Int
    let original: VialKeyOverride
    @State private var entry = VialKeyOverride()
    @State private var showsAdvanced = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Header(
                    title: "Key Override \(index + 1)",
                    detail: "When the trigger key is pressed with the trigger modifiers held, send the replacement instead.")
                Toggle("Enabled", isOn: $entry.isEnabled)
                    .toggleStyle(.switch)

                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Trigger modifiers").font(.caption).foregroundStyle(.secondary)
                        ModifierMaskPicker(mask: $entry.triggerMods)
                    }
                    Image(systemName: "plus").foregroundStyle(.tertiary)
                    KeycodeSlot(title: "Trigger", code: $entry.trigger)
                    Image(systemName: "arrow.right").font(.title3).foregroundStyle(.secondary)
                    KeycodeSlot(title: "Replacement", code: $entry.replacement)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Active on layers").font(.subheadline.weight(.semibold))
                    LayerMaskPicker(mask: $entry.layers, layerCount: max(store.layerCount, 1))
                }

                DisclosureGroup("More options", isExpanded: $showsAdvanced) {
                    VStack(alignment: .leading, spacing: 10) {
                        optionToggle("Activate when the trigger key goes down", VialKeyOverride.activationTriggerDown)
                        optionToggle("Activate when a trigger modifier goes down", VialKeyOverride.activationRequiredModDown)
                        optionToggle("Activate when a negative modifier is released", VialKeyOverride.activationNegativeModUp)
                        optionToggle("Any one trigger modifier is enough", VialKeyOverride.oneMod)
                        LabeledContent("Negative modifiers") { ModifierMaskPicker(mask: $entry.negativeMods) }
                            .help("The override doesn't apply while any of these are held")
                        LabeledContent("Suppressed modifiers") { ModifierMaskPicker(mask: $entry.suppressedMods) }
                            .help("These are released while the replacement is sent")
                    }
                    .padding(.top, 8)
                }

                SaveBar(isChanged: entry != original, revert: { entry = original }) {
                    await store.saveKeyOverride(index, entry)
                }
            }
            .padding(24)
        }
        .onAppear { entry = original }
    }

    private func optionToggle(_ title: String, _ bit: UInt8) -> some View {
        Toggle(
            title,
            isOn: Binding(
                get: { entry.options & bit != 0 },
                set: { entry.options = $0 ? entry.options | bit : entry.options & ~bit }
            ))
    }
}

/// Eight modifier bits as Vial stores them: left Ctrl, Shift, Alt, GUI, then the right-hand ones.
private struct ModifierMaskPicker: View {
    @Binding var mask: UInt8
    @State private var right = false

    private let names: [(String, String)] = [("⌃", "Control"), ("⇧", "Shift"), ("⌥", "Option"), ("⌘", "Command")]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<8, id: \.self) { bit in
                let isOn = mask & (1 << bit) != 0
                Button {
                    mask ^= (1 << UInt8(bit))
                } label: {
                    Text((bit < 4 ? "L" : "R") + names[bit % 4].0)
                        .font(.caption.weight(.semibold))
                        .frame(width: 30, height: 24)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Color.accentColor : Color.primary.opacity(0.07), in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                .help("\(bit < 4 ? "Left" : "Right") \(names[bit % 4].1)")
                .accessibilityLabel("\(bit < 4 ? "Left" : "Right") \(names[bit % 4].1)")
                .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

private struct LayerMaskPicker: View {
    @Environment(KeyboardStore.self) private var store
    @Binding var mask: UInt16
    let layerCount: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<min(layerCount, 16), id: \.self) { layer in
                let isOn = mask & (1 << layer) != 0
                Button(store.layerName(layer)) { mask ^= (1 << UInt16(layer)) }
                    .buttonStyle(.bordered)
                    .tint(isOn ? .accentColor : nil)
                    .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
            }
            Button("All") { mask = 0xFFFF }.buttonStyle(.borderless)
        }
    }
}

// MARK: - QMK settings

struct QMKSettingsScreen: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        let settings = store.vial?.settings ?? []
        let sections = settings.map(\.section).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        Form {
            ForEach(sections, id: \.self) { section in
                Section(section) {
                    ForEach(settings.filter { $0.section == section }) { setting in
                        SettingRow(setting: setting, stored: store.vial?.settingValues[setting.id] ?? 0)
                    }
                }
            }
            Section {
                Label("Changes are saved on the keyboard as you make them.", systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity)
    }
}

private struct SettingRow: View {
    @Environment(KeyboardStore.self) private var store
    let setting: VialSetting
    let stored: Int
    @State private var value: Double = 0

    var body: some View {
        Group {
            switch setting.kind {
            case .toggle:
                Toggle(
                    setting.label,
                    isOn: Binding(
                        get: { stored != 0 },
                        set: { on in Task { await store.saveSetting(setting, value: on ? 1 : 0) } }
                    )
                )
                .toggleStyle(.switch)
            case .milliseconds(let range), .count(let range):
                LabeledContent(setting.label) {
                    HStack {
                        Slider(value: $value, in: Double(range.lowerBound)...Double(range.upperBound), step: 1) { editing in
                            if !editing, Int(value) != stored {
                                Task { await store.saveSetting(setting, value: Int(value)) }
                            }
                        }
                        Text(unit(Int(value))).monospacedDigit().foregroundStyle(.secondary).frame(width: 72, alignment: .trailing)
                    }
                    .frame(maxWidth: 340)
                }
            }
        }
        .help(setting.help)
        .onAppear { value = Double(stored) }
        .onChange(of: stored) { _, newValue in value = Double(newValue) }
    }

    private func unit(_ number: Int) -> String {
        if case .milliseconds = setting.kind { return "\(number) ms" }
        return "\(number)"
    }
}

// MARK: - Shared pieces

private struct Header: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.bold())
            Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct EntryRow: View {
    let title: String
    let summary: String
    let isEmpty: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .frame(width: 40, alignment: .leading)
            Text(summary)
                .lineLimit(1)
                .foregroundStyle(isEmpty ? .tertiary : .secondary)
        }
        .padding(.vertical, 2)
    }
}

private struct SaveButtons: View {
    @Environment(KeyboardStore.self) private var store
    let isChanged: Bool
    let revert: () -> Void
    let save: () async -> Void

    var body: some View {
        HStack {
            Button("Revert", action: revert).disabled(!isChanged)
            Button("Save") { Task { await save() } }
                .buttonStyle(.borderedProminent)
                .disabled(!isChanged || store.busy)
        }
    }
}

private struct SaveBar: View {
    let isChanged: Bool
    let revert: () -> Void
    let save: () async -> Void

    var body: some View {
        HStack {
            Spacer()
            SaveButtons(isChanged: isChanged, revert: revert, save: save)
        }
    }
}
