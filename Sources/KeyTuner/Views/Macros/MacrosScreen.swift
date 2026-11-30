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
        let isValid = (try? MacroCodec.encode(text, format: store.macroFormat)) != nil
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

    @State private var selection: TextSelection?
    @State private var isRecording = false

    private let tokens: [(String, String)] = [
        ("Tap Enter", "{tap Enter}"), ("Tap Tab", "{tap Tab}"), ("Hold ⌘", "{down LCmd}"), ("Release ⌘", "{up LCmd}"),
        ("Hold ⇧", "{down LSft}"), ("Release ⇧", "{up LSft}"), ("Delay 100 ms", "{delay 100}"), ("Literal {", "{{"),
    ]

    var body: some View {
        let error = validationError

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("Macro M\(index)").font(.title3.bold())
                Spacer()
                RecordButton(isRecording: $isRecording)
                Menu("Insert", systemImage: "curlybraces") {
                    ForEach(tokens, id: \.1) { title, token in
                        Button(title) { insert(token) }
                    }
                }
                .fixedSize()
                .disabled(isRecording)
                .help("Insert a token at the cursor")
            }

            TextEditor(text: text, selection: $selection)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(.background, in: .rect(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(borderColor(error: error), lineWidth: error == nil && !isRecording ? 1 : 2)
                }
                .overlay(alignment: .topTrailing) {
                    if isRecording {
                        Label("Recording · Esc to stop", systemImage: "record.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .symbolEffect(.pulse, isActive: true)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.red, in: .capsule)
                            .padding(10)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(minHeight: 160)
                .animation(.snappy, value: isRecording)

            if let error {
                NoticeBanner(text: error, systemImage: "xmark.octagon.fill", tint: .red)
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Press **Record** and type: text stays text, shortcuts like ⌘Space become tokens. Or write tokens yourself:")
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 4) {
                        help("{tap Enter}", "press and release a key")
                        help("{down LCmd} … {up LCmd}", "hold a key while the rest types")
                        help("{delay 100}", "wait, in milliseconds")
                        help("{tap 0x04}", "any basic keycode by number")
                        help("{{", "a literal {")
                    }
                    Text("Text is typed on a US layout. To use a macro, assign M\(index) from the Macros category on the Keymap.")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            } label: {
                Label("How macros work", systemImage: "questionmark.circle")
            }

            Spacer(minLength: 0)
        }
        .padding(20)
        .onChange(of: index) { _, _ in
            isRecording = false
            selection = nil
        }
        .captureKeys(isActive: isRecording) { key in
            if key.usage == 0x29, key.phase == .down, key.modifiers.isEmpty {
                isRecording = false
                return true
            }
            if let recorded = MacroRecorder.text(for: key) { insert(recorded) }
            return true
        }
    }

    private var text: Binding<String> {
        Binding(
            get: { index < store.macros.count ? store.macros[index] : "" },
            set: { if index < store.macros.count { store.macros[index] = $0 } }
        )
    }

    private func borderColor(error: String?) -> Color {
        if isRecording { return .red }
        return error == nil ? Color.primary.opacity(0.12) : .red
    }

    /// Inserts at the cursor (replacing any selected text), or at the end if the editor has no cursor.
    private func insert(_ token: String) {
        guard index < store.macros.count else { return }
        var current = store.macros[index]
        var range = current.endIndex..<current.endIndex
        if case .selection(let selected)? = selection?.indices,
           selected.lowerBound >= current.startIndex, selected.upperBound <= current.endIndex {
            range = selected
        }
        let offset = current.distance(from: current.startIndex, to: range.lowerBound) + token.count
        current.replaceSubrange(range, with: token)
        store.macros[index] = current
        let caret = current.index(current.startIndex, offsetBy: offset)
        selection = TextSelection(insertionPoint: caret)
    }

    private var validationError: String? {
        guard index < store.macros.count else { return nil }
        do {
            _ = try MacroCodec.encode(store.macros[index], format: store.macroFormat)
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

/// A record button that glows red while capturing keystrokes.
private struct RecordButton: View {
    @Binding var isRecording: Bool

    var body: some View {
        Button {
            isRecording.toggle()
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(Color.red)
                    .frame(width: 9, height: 9)
                    .opacity(isRecording ? 1 : 0.8)
                    .shadow(color: .red.opacity(isRecording ? 0.8 : 0), radius: 4)
                Text(isRecording ? "Stop" : "Record")
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(.bordered)
        .tint(isRecording ? .red : nil)
        .help(isRecording ? "Stop recording (Esc)" : "Type on your keyboard to record into this macro at the cursor")
    }
}
