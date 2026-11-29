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
    @State private var categoryName = "Basic"
    @State private var search = ""
    @State private var customCode = ""

    private let columns = [GridItem(.adaptive(minimum: 58, maximum: 80), spacing: 6)]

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
                    ContentUnavailableView("Select a Key",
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
            store.showToast("Select a key first, or drag this onto one", systemImage: "hand.tap")
            return
        }
        store.assign(code, undoManager: undoManager)
    }

    private var palette: some View {
        let categories = store.paletteCategories
        let query = search.trimmingCharacters(in: .whitespaces)
        let shown: [KeycodeCategory] = query.isEmpty
            ? categories.filter { $0.name == categoryName }.ifEmpty(categories.prefix(1).map { $0 })
            : categories.compactMap { category in
                let matches = category.entries.filter {
                    $0.label.localizedCaseInsensitiveContains(query) || $0.help.localizedCaseInsensitiveContains(query)
                }
                return matches.isEmpty ? nil : KeycodeCategory(name: category.name, entries: matches)
            }

        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Search keycodes", text: $search)
                    .textFieldStyle(.roundedBorder)
                if query.isEmpty {
                    Picker("Category", selection: $categoryName) {
                        ForEach(categories) { Text($0.name).tag($0.name) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
            }
            .padding([.horizontal, .top], 12)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 6, pinnedViews: .sectionHeaders) {
                    ForEach(shown) { category in
                        Section {
                            ForEach(category.entries) { entry in
                                PaletteKey(entry: entry, isCurrent: entry.code == store.selectedCode) {
                                    assign(entry.code)
                                }
                            }
                        } header: {
                            if !query.isEmpty {
                                Text(category.name)
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 4)
                                    .background(.background)
                            }
                        }
                    }
                }
                .padding(12)

                if shown.isEmpty {
                    Text("No keycodes match “\(query)”.")
                        .foregroundStyle(.secondary)
                        .padding()
                }
            }
            .frame(minHeight: 0, maxHeight: .infinity)
        }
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
            KeyCapView(label: code.map { store.label(for: $0) } ?? "",
                       kind: code.map(KeycodeKind.init) ?? .empty,
                       fontSize: 14)
                .frame(width: 64, height: 58)
                .opacity(store.selection == nil ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(store.selection == nil ? "No key selected" : store.selectionTitle)
                    .font(.headline)
                Text(store.selection == nil
                     ? "Click a key to edit it, or drag a keycode onto the keyboard."
                     : store.layerName(store.selectedLayer))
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

private struct PaletteKey: View {
    let entry: KeycodeEntry
    let isCurrent: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            KeyCapView(label: entry.label, kind: KeycodeKind(entry.code), isSelected: isCurrent, fontSize: 11)
                .frame(height: 46)
        }
        .buttonStyle(.plain)
        .draggable(KeycodeDrag(code: entry.code)) {
            KeyCapView(label: entry.label, kind: KeycodeKind(entry.code), fontSize: 12)
                .frame(width: 58, height: 50)
        }
        .help(entry.help)
        .accessibilityLabel(entry.label.replacingOccurrences(of: "\n", with: " "))
        .accessibilityHint(entry.help)
    }
}

private extension Array {
    func ifEmpty(_ fallback: @autoclosure () -> [Element]) -> [Element] {
        isEmpty ? fallback() : self
    }
}
