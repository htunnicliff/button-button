import SwiftUI

/// Builds composite keycodes (⌘C, tap Esc / hold Control, tap Space / hold layer 1) from parts,
/// so nobody has to know QMK's hex encoding.
struct KeycodeBuilder: View {
    @Environment(KeyboardStore.self) private var store
    @Environment(\.undoManager) private var undoManager

    @State private var composition = KeycodeComposition()
    @State private var keyText = "A"
    @State private var isCapturingKey = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                behaviorSection
                if composition.behavior != .oneShot && composition.behavior != .layerMod {
                    keySection
                }
                if composition.behavior == .layerTap || composition.behavior == .layerMod {
                    layerSection
                }
                if composition.behavior != .layerTap {
                    modifierSection
                }
                preview
            }
            .padding(16)
        }
        .onAppear(perform: loadFromSelection)
        .onChange(of: store.selection) { _, _ in loadFromSelection() }
        .onChange(of: store.selectedLayer) { _, _ in loadFromSelection() }
        .captureKeys(isActive: isCapturingKey) { key in
            guard key.phase == .down else { return true }
            composition.base = key.usage
            keyText = Keycodes.basicLabels[UInt16(key.usage)] ?? String(format: "0x%02X", key.usage)
            isCapturingKey = false
            return true
        }
    }

    // MARK: Sections

    private var behaviorSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Behavior")
            Picker("Behavior", selection: $composition.behavior) {
                Text("Combo (key with modifiers)").tag(KeycodeComposition.Behavior.combo)
                if store.keycodeDialect == .current {
                    Text("Tap for key, hold for modifiers").tag(KeycodeComposition.Behavior.modTap)
                }
                Text("Tap for key, hold for layer").tag(KeycodeComposition.Behavior.layerTap)
                if store.keycodeDialect == .current {
                    Divider()
                    Text("One-shot modifiers").tag(KeycodeComposition.Behavior.oneShot)
                    Text("Layer with modifiers").tag(KeycodeComposition.Behavior.layerMod)
                }
            }
            .labelsHidden()
            Text(behaviorExplanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var keySection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(composition.behavior == .combo ? "Key" : "Key when tapped")
            HStack(spacing: 8) {
                TextField("Key name, e.g. A, Esc, Space", text: $keyText)
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: keyText) { _, text in
                        if let code = Keycodes.parseKeycode(text), code <= 0xFF { composition.base = UInt8(code) }
                    }
                Button {
                    isCapturingKey.toggle()
                } label: {
                    Label(isCapturingKey ? "Press a key…" : "Capture", systemImage: "keyboard")
                }
                .help("Press the key on your keyboard instead of typing its name")
                .tint(isCapturingKey ? .accentColor : nil)
                .buttonStyle(.bordered)
            }
            if !keyTextIsValid {
                Text("Type a basic key name like A, 1, Enter, Space, F5, Left or 0x2C.")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }

    private var modifierSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle(
                composition.behavior == .combo
                    ? "Hold with"
                    : composition.behavior == .oneShot ? "Modifiers for the next key" : "Modifiers when held")
            HStack(spacing: 6) {
                ForEach(ModifierSet.all, id: \.1) { flag, symbol, name in
                    ModifierChip(symbol: symbol, name: name, isOn: composition.modifiers.contains(flag)) {
                        if composition.modifiers.contains(flag) {
                            composition.modifiers.remove(flag)
                        } else {
                            composition.modifiers.insert(flag)
                        }
                    }
                }
            }
            Picker(
                "Side",
                selection: Binding(
                    get: { composition.modifiers.contains(.right) },
                    set: { right in
                        if right { composition.modifiers.insert(.right) } else { composition.modifiers.remove(.right) }
                    }
                )
            ) {
                Text("Left-hand keys").tag(false)
                Text("Right-hand keys").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .help("QMK can only mix modifiers from one side of the keyboard in a single keycode")
        }
    }

    private var layerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("Layer when held")
            Picker("Layer", selection: $composition.layer) {
                ForEach(0..<min(max(store.layerCount, 1), 16), id: \.self) { layer in
                    Text(store.layerName(layer)).tag(layer)
                }
            }
            .labelsHidden()
        }
    }

    private var preview: some View {
        let needsKey = composition.behavior != .oneShot && composition.behavior != .layerMod
        let code = keyTextIsValid || !needsKey ? composition.keycode : nil
        return HStack(spacing: 14) {
            KeyCapView(
                label: code.map { store.label(for: $0) } ?? "?",
                kind: code.map(KeycodeKind.init) ?? .empty,
                fontSize: 13
            )
            .frame(width: 76, height: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text(code.map(summary) ?? "Pick at least one modifier")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                if let code {
                    Text(Keycodes.hex(code)).font(.caption.monospaced()).foregroundStyle(.secondary)
                }
                Button("Assign to \(store.selection.map(store.slotName) ?? "Key")") {
                    if let code { store.assign(code, undoManager: undoManager) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(code == nil || store.busy || code == store.selectedCode)
                .padding(.top, 4)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 12))
    }

    // MARK: Helpers

    private var keyTextIsValid: Bool {
        guard let code = Keycodes.parseKeycode(keyText) else { return false }
        return code <= 0xFF
    }

    private var behaviorExplanation: String {
        switch composition.behavior {
        case .combo: "Sends a key with modifiers held, like ⌘C or ⌃⇧Tab."
        case .modTap: "Tapping sends the key. Holding it acts as the modifiers instead. Esc on tap, Control on hold is a classic."
        case .layerTap: "Tapping sends the key. Holding it switches to a layer until you let go."
        case .oneShot: "Tap it, and the modifiers apply to the next key you press. Handy for Shift without holding it."
        case .layerMod: "Holding it switches to a layer and holds modifiers at the same time."
        }
    }

    private func summary(_ code: UInt16) -> String {
        let key = Keycodes.basicLabels[UInt16(composition.base)] ?? String(format: "0x%02X", composition.base)
        let mods = ModifierSet.all.filter { composition.modifiers.contains($0.0) }.map(\.2)
        let side = composition.modifiers.contains(.right) ? "right " : ""
        switch composition.behavior {
        case .combo:
            return mods.isEmpty ? "Sends \(key)" : "Sends \(key) with \(side)\(mods.joined(separator: " + "))"
        case .modTap:
            return "Tap: \(key). Hold: \(side)\(mods.joined(separator: " + "))"
        case .layerTap:
            return "Tap: \(key). Hold: \(store.layerName(composition.layer))"
        case .oneShot:
            return "\(side.capitalized)\(mods.joined(separator: " + ")) for the next key"
        case .layerMod:
            return "Hold: \(store.layerName(composition.layer)) with \(side)\(mods.joined(separator: " + "))"
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.subheadline.weight(.semibold))
    }

    private func loadFromSelection() {
        isCapturingKey = false
        guard let code = store.selectedCode, let existing = KeycodeComposition(keycode: code) else { return }
        composition = existing
        keyText = Keycodes.basicLabels[UInt16(existing.base)] ?? String(format: "0x%02X", existing.base)
    }
}

private struct ModifierChip: View {
    let symbol: String
    let name: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text(symbol).font(.system(size: 17, weight: .semibold))
                Text(name).font(.caption2)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .background(isOn ? Color.accentColor : Color.primary.opacity(0.06), in: .rect(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(isOn ? 0 : 0.1)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.15), value: isOn)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}
