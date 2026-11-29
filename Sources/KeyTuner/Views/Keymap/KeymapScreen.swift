import SwiftUI

struct KeymapScreen: View {
    @Environment(KeyboardStore.self) private var store
    @State private var showInspector = true

    var body: some View {
        @Bindable var store = store

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let warning = store.warning {
                    NoticeBanner(text: warning)
                }

                KeyboardDeck()

                HStack(alignment: .top, spacing: 18) {
                    if store.encoderCount > 0 {
                        KnobPanel()
                    }
                    LayoutPanel()
                    Spacer(minLength: 0)
                }

                KeyLegend()
            }
            .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .contentShape(Rectangle())
        .onTapGesture { store.selection = nil }
        .inspector(isPresented: $showInspector) {
            KeycodeInspector()
                .inspectorColumnWidth(min: 300, ideal: 340, max: 440)
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Layer", selection: $store.selectedLayer) {
                    ForEach(0..<max(store.layerCount, 1), id: \.self) { layer in
                        Text(store.layerName(layer)).tag(layer)
                    }
                }
                .pickerStyle(.segmented)
                .help("Layer to edit")
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    Task { await store.reloadAll() }
                } label: {
                    Label("Reload", systemImage: "arrow.clockwise")
                }
                .help("Read everything from the keyboard again")
                .disabled(store.busy)

                Menu {
                    Button("Export Backup…", systemImage: "square.and.arrow.up") { store.isExportingBackup = true }
                    Button("Import Backup…", systemImage: "square.and.arrow.down") { store.fileDialog = .importBackup }
                    Divider()
                    Button("Reset to Factory Keymap…", systemImage: "arrow.counterclockwise", role: .destructive) {
                        store.isConfirmingReset = true
                    }
                } label: {
                    Label("Backup", systemImage: "externaldrive")
                }
                .help("Back up, restore or reset the keymap")

                Button {
                    showInspector.toggle()
                } label: {
                    Label("Keycodes", systemImage: "sidebar.trailing")
                }
                .help(showInspector ? "Hide keycodes" : "Show keycodes")
            }
        }
        .onChange(of: store.selection) { _, selection in
            if selection != nil { showInspector = true }
        }
    }
}

/// The keyboard drawn on a raised "case", scaled to fit the available width.
private struct KeyboardDeck: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        KeyboardCanvas()
            .padding(18)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(.background.secondary)
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08))
                    }
                    .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
            }
            .frame(maxWidth: .infinity)
            .animation(.smooth, value: store.selectedLayer)
    }
}

/// The knob's turn-left and turn-right actions on the current layer.
private struct KnobPanel: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        GroupBox {
            HStack(spacing: 14) {
                ForEach(0..<store.encoderCount, id: \.self) { id in
                    HStack(spacing: 8) {
                        direction(id: id, clockwise: false)
                        Image(systemName: "dial.medium")
                            .font(.system(size: 26, weight: .light))
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        direction(id: id, clockwise: true)
                    }
                }
            }
            .padding(6)
        } label: {
            Label(store.encoderCount > 1 ? "Knobs" : "Knob", systemImage: "dial.low")
                .help("Pressing the knob is a normal key in the layout above.")
        }
    }

    private func direction(id: Int, clockwise: Bool) -> some View {
        let selection = Selection.encoder(id: id, clockwise: clockwise)
        let code = store.encoderCode(id: id, clockwise: clockwise)
        return Button {
            store.selection = selection
        } label: {
            VStack(spacing: 4) {
                KeyCapView(label: code.map { store.label(for: $0) } ?? "–",
                           kind: code.map(KeycodeKind.init) ?? .empty,
                           isSelected: store.selection == selection)
                    .frame(width: 58, height: 50)
                Label(clockwise ? "Right" : "Left",
                      systemImage: clockwise ? "arrow.clockwise" : "arrow.counterclockwise")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Knob turn \(clockwise ? "right" : "left")")
        .accessibilityValue(code.map { store.label(for: $0) } ?? "Unknown")
    }
}

/// Layout options from the VIA JSON, or the grid size when no JSON is loaded.
private struct LayoutPanel: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        @Bindable var store = store

        if let definition = store.definition {
            if !definition.layoutOptions.isEmpty {
                GroupBox {
                    Form {
                        ForEach(definition.layoutOptions.indices, id: \.self) { group in
                            let option = definition.layoutOptions[group]
                            Picker(option.label, selection: choiceBinding(group)) {
                                ForEach(option.choices.indices, id: \.self) { choice in
                                    Text(option.choices[choice]).tag(choice)
                                }
                            }
                        }
                    }
                    .padding(6)
                } label: {
                    Label("Layout Options", systemImage: "square.grid.3x1.below.line.grid.1x2")
                }
                .frame(maxWidth: 360)
            }
        } else {
            GroupBox {
                Form {
                    Stepper("Rows: \(store.gridRows)", value: $store.gridRows, in: 1...12)
                    Stepper("Columns: \(store.gridCols)", value: $store.gridCols, in: 1...24)
                }
                .padding(6)
            } label: {
                Label("Matrix", systemImage: "square.grid.3x3")
            }
        }
    }

    private func choiceBinding(_ group: Int) -> Binding<Int> {
        Binding(
            get: { group < store.layoutChoices.count ? store.layoutChoices[group] : 0 },
            set: { value in
                if group < store.layoutChoices.count { store.layoutChoices[group] = value }
            }
        )
    }
}

/// Explains the keycap tints.
private struct KeyLegend: View {
    private let items: [(String, KeycodeKind)] = [
        ("Modifier", .modifier), ("Layer", .layer), ("Media", .media),
        ("Lighting", .lighting), ("Macro", .macro), ("Keyboard", .custom), ("System", .system),
    ]

    var body: some View {
        HStack(spacing: 14) {
            ForEach(items, id: \.0) { name, kind in
                HStack(spacing: 5) {
                    Circle().fill(kind.tint ?? .gray).frame(width: 8, height: 8)
                    Text(name)
                }
            }
            Spacer()
            Text("▽ = transparent (uses the layer below)")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}
