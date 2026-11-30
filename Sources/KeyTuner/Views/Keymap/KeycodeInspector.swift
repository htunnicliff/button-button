import SwiftUI

/// The trailing inspector: what the selection does now, and every keycode it could do instead.
struct KeycodeInspector: View {
    enum Mode: String, CaseIterable, Identifiable {
        case keys = "Keys"
        case combine = "Combine"
        var id: Self { self }
    }

    @Environment(KeyboardStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @State private var mode = Mode.keys
    @State private var customCode = ""

    var body: some View {
        VStack(spacing: 0) {
            SelectionHeader()
                .padding(16)

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            switch mode {
            case .keys:
                palette
                Divider()
                customEntry
                    .padding(12)
            case .combine:
                if store.selection == nil {
                    ContentUnavailableView(
                        "Select a Key",
                        systemImage: "hand.tap",
                        description: Text("Pick a key or knob direction to build a combo or tap/hold key for it."))
                } else {
                    KeycodeBuilder()
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func assign(_ code: UInt16) {
        guard store.selection != nil else {
            store.showToast(String(localized: "Select a key first, or drag this onto one"), systemImage: "hand.tap")
            return
        }
        store.assign(code, undoManager: undoManager)
    }

    private var palette: some View {
        KeycodePicker(current: store.selectedCode, onPick: assign)
            .disabled(store.busy)
    }

    private var customEntry: some View {
        HStack(spacing: 8) {
            TextField("Any keycode: 0x2104, KC_A, Enter…", text: $customCode)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .onSubmit(applyCustom)
            Button("Assign", action: applyCustom)
                .disabled(Keycodes.parseKeycode(customCode) == nil || store.busy || store.selection == nil)
        }
    }

    private func applyCustom() {
        guard let code = Keycodes.parseKeycode(customCode) else { return }
        assign(code)
        customCode = ""
    }
}

private struct SelectionHeader: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        HStack(spacing: 14) {
            let code = store.selectedCode
            KeyCapView(
                label: code.map { store.label(for: $0) } ?? "",
                kind: code.map(KeycodeKind.init) ?? .empty,
                fontSize: 14
            )
            .frame(width: 64, height: 58)
            .opacity(store.selection == nil ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.selection == nil ? "No key selected" : store.selectionTitle)
                    .font(.headline)
                Text(
                    store.selection == nil
                        ? "Click a key to edit it, or drag a keycode onto the keyboard."
                        : store.layerName(store.selectedLayer)
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                if let code {
                    Text(Keycodes.hex(code))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            Spacer(minLength: 0)
        }
    }
}
