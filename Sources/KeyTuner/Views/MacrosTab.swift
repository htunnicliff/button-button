import SwiftUI

struct MacrosTab: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Macros").font(.headline)
                Text(store.macroUsageText).foregroundStyle(.secondary)
                Spacer()
                Button("Revert") { Task { await store.reloadMacros() } }
                    .disabled(store.busy)
                Button("Save to Keyboard") { store.saveMacros() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s")
                    .disabled(store.busy || store.macros.isEmpty)
            }

            Text("Type text as-is (US layout). Tokens: {tap Enter}, {down LCmd}, {up LCmd}, {delay 100}, or hex like {tap 0x04}. Type {{ for a literal {. To use a macro, assign M0, M1… from the Macros category on the Keymap tab.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if store.macros.isEmpty {
                Text("This firmware doesn't expose any macro slots.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(store.macros.indices, id: \.self) { index in
                            HStack(alignment: .top, spacing: 10) {
                                Text("M\(index)")
                                    .font(.system(.body, design: .monospaced))
                                    .frame(width: 40, alignment: .leading)
                                    .padding(.top, 4)
                                TextEditor(text: macroBinding(index))
                                    .font(.system(.body, design: .monospaced))
                                    .frame(height: 56)
                                    .overlay(RoundedRectangle(cornerRadius: 4)
                                        .strokeBorder(isValid(index) ? Color.primary.opacity(0.15) : Color.red))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private func macroBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { index < store.macros.count ? store.macros[index] : "" },
            set: { value in
                if index < store.macros.count { store.macros[index] = value }
            }
        )
    }

    private func isValid(_ index: Int) -> Bool {
        guard index < store.macros.count else { return true }
        return (try? MacroCodec.encode(store.macros[index])) != nil
    }
}
