import SwiftUI

struct MacrosScreen: View {
    @Environment(KeyboardStore.self) private var store
    @State private var selected: Int? = 0

    var body: some View {
        Group {
            if store.macros.isEmpty {
                ContentUnavailableView("No Macro Slots",
                                       systemImage: "text.badge.xmark",
                                       description: Text("This firmware doesn't expose any macros."))
            } else {
                HStack(spacing: 0) {
                    MacroList(selected: $selected)
                        .frame(width: 240)
                    Divider()
                    if let index = selected, index < store.macros.count {
                        MacroEditor(index: index)
                    } else {
                        ContentUnavailableView("Select a Macro", systemImage: "text.cursor")
                    }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Revert", systemImage: "arrow.uturn.backward") { store.revertMacros() }
                    .help("Discard edits that haven't been saved to the keyboard")
                    .disabled(store.busy || !store.hasUnsavedMacros)
                Button("Save to Keyboard", systemImage: "square.and.arrow.down.on.square") { store.saveMacros() }
                    .help("Write all macros to the keyboard")
                    .keyboardShortcut("s")
                    .disabled(store.busy || store.macros.isEmpty || store.macroBytesUsed == nil)
            }
        }
    }
}

private struct MacroList: View {
    @Environment(KeyboardStore.self) private var store
    @Binding var selected: Int?

    var body: some View {
        VStack(spacing: 0) {
            List(selection: $selected) {
                ForEach(store.macros.indices, id: \.self) { index in
                    MacroRow(index: index)
                        .tag(index)
                }
            }
            .listStyle(.inset)

            Divider()
            UsageGauge()
                .padding(12)
        }
    }
}

private struct MacroRow: View {
    @Environment(KeyboardStore.self) private var store
    let index: Int

    var body: some View {
        let text = index < store.macros.count ? store.macros[index] : ""
        let isValid = (try? MacroCodec.encode(text)) != nil
        let isEdited = index < store.savedMacros.count && store.savedMacros[index] != text

        HStack(spacing: 10) {
            Text("M\(index)")
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .frame(width: 34, alignment: .leading)
            Text(text.isEmpty ? "Empty" : text.replacingOccurrences(of: "\n", with: "⏎"))
                .lineLimit(1)
                .foregroundStyle(text.isEmpty ? .tertiary : .secondary)
            Spacer(minLength: 0)
            if !isValid {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    .help("This macro has a typo in a {token}")
            } else if isEdited {
                Circle().fill(Color.accentColor).frame(width: 7, height: 7)
                    .help("Not saved to the keyboard yet")
            }
        }
        .padding(.vertical, 2)
    }
}

private struct UsageGauge: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        let size = max(store.macroBufferSize, 1)
        let used = store.macroBytesUsed
        VStack(alignment: .leading, spacing: 4) {
            Gauge(value: Double(min(used ?? 0, size)), in: 0...Double(size)) {
                EmptyView()
            }
            .gaugeStyle(.accessoryLinearCapacity)
            .tint((used ?? 0) > store.macroBufferSize ? .red : .accentColor)
            Text(used.map { "\($0) of \(store.macroBufferSize) bytes" } ?? "Fix the macro with a typo to see usage")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct MacroEditor: View {
    @Environment(KeyboardStore.self) private var store
    let index: Int

    private let tokens: [(String, String)] = [
        ("Tap Enter", "{tap Enter}"), ("Tap Tab", "{tap Tab}"), ("Hold ⌘", "{down LCmd}"), ("Release ⌘", "{up LCmd}"),
        ("Hold ⇧", "{down LSft}"), ("Release ⇧", "{up LSft}"), ("Delay 100 ms", "{delay 100}"), ("Literal {", "{{"),
    ]

    var body: some View {
        @Bindable var store = store
        let error = validationError

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Macro M\(index)").font(.title3.bold())
                Spacer()
                Menu("Insert Token", systemImage: "curlybraces") {
                    ForEach(tokens, id: \.1) { title, token in
                        Button(title) { store.macros[index] += token }
                    }
                }
                .fixedSize()
            }

            TextEditor(text: $store.macros[index])
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.background, in: .rect(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(error == nil ? Color.primary.opacity(0.12) : Color.red, lineWidth: error == nil ? 1 : 1.5)
                }
                .frame(minHeight: 160)

            if let error {
                NoticeBanner(text: error, systemImage: "xmark.octagon.fill", tint: .red)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Text is typed as-is on a US layout. Use tokens for everything else:")
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                        help("{tap Enter}", "press and release a key")
                        help("{down LCmd} … {up LCmd}", "hold a key while the rest types")
                        help("{delay 100}", "wait, in milliseconds")
                        help("{tap 0x04}", "any basic keycode by number")
                        help("{{", "a literal {")
                    }
                    Text("To use a macro, assign M\(index) from the Macros category on the Keymap.")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            } label: {
                Label("Syntax", systemImage: "questionmark.circle")
            }

            Spacer(minLength: 0)
        }
        .padding(20)
    }

    private var validationError: String? {
        guard index < store.macros.count else { return nil }
        do {
            _ = try MacroCodec.encode(store.macros[index])
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    private func help(_ token: String, _ meaning: String) -> some View {
        GridRow {
            Text(token).font(.system(.callout, design: .monospaced))
            Text(meaning).foregroundStyle(.secondary)
        }
    }
}
