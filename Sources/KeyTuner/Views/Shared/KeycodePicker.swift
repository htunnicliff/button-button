import SwiftUI

/// Every keycode, searchable and grouped by category. Click to pick; drag onto a key to assign.
struct KeycodePicker: View {
    @Environment(KeyboardStore.self) private var store
    /// Highlighted as the current choice.
    var current: UInt16?
    var onPick: (UInt16) -> Void

    @State private var categoryName = "Basic"
    @State private var search = ""

    private let columns = [GridItem(.adaptive(minimum: 58, maximum: 80), spacing: 6)]

    var body: some View {
        let categories = store.paletteCategories
        let query = search.trimmingCharacters(in: .whitespaces)
        let shown: [KeycodeCategory] =
            query.isEmpty
            ? categories.filter { $0.name == categoryName }.ifEmpty(categories.prefix(1).map { $0 })
            : categories.compactMap { category in
                let matches = category.entries.filter {
                    $0.label.localizedCaseInsensitiveContains(query) || $0.help.localizedCaseInsensitiveContains(query)
                }
                return matches.isEmpty ? nil : KeycodeCategory(name: category.name, entries: matches)
            }

        VStack(spacing: 10) {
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
                                PaletteKey(entry: entry, isCurrent: entry.code == current) { onPick(entry.code) }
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

/// A keycap-shaped button showing a keycode. Click to choose another from a popover, or drop one on it.
struct KeycodeSlot: View {
    @Environment(KeyboardStore.self) private var store
    let title: String
    @Binding var code: UInt16

    @State private var isPicking = false
    @State private var isTargeted = false

    var body: some View {
        VStack(spacing: 4) {
            Button {
                isPicking = true
            } label: {
                KeyCapView(
                    label: code == 0 ? "—" : store.label(for: code),
                    kind: code == 0 ? .empty : KeycodeKind(code),
                    isSelected: isPicking, fontSize: 12, isDropTarget: isTargeted
                )
                .frame(width: 64, height: 56)
            }
            .buttonStyle(.plain)
            .dropDestination(for: KeycodeDrag.self) { items, _ in
                guard let dropped = items.first?.code else { return false }
                code = dropped
                return true
            } isTargeted: {
                isTargeted = $0
            }
            .popover(isPresented: $isPicking, arrowEdge: .bottom) {
                VStack(spacing: 0) {
                    KeycodePicker(current: code) { picked in
                        code = picked
                        isPicking = false
                    }
                    Divider()
                    HStack {
                        Button("Clear") {
                            code = 0
                            isPicking = false
                        }
                        Spacer()
                        Text(Keycodes.hex(code)).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    .padding(10)
                }
                .frame(width: 380, height: 420)
            }
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(title)
        .accessibilityValue(code == 0 ? "None" : store.label(for: code))
    }
}

extension Array {
    func ifEmpty(_ fallback: @autoclosure () -> [Element]) -> [Element] {
        isEmpty ? fallback() : self
    }
}
