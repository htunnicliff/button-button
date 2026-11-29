import SwiftUI

struct Sidebar: View {
    @Environment(KeyboardStore.self) private var store
    @Binding var section: AppSection

    var body: some View {
        List(selection: Binding(get: { section }, set: { if let value = $0 { section = value } })) {
            Section {
                DeviceCard()
                    .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 10, trailing: 4))
                    .selectionDisabled()
            }

            Section("Configure") {
                ForEach(AppSection.allCases.filter { $0 != .lighting || store.mayHaveLighting }) { item in
                    Label(item.title, systemImage: item.systemImage)
                        .badge(badge(for: item))
                        .tag(item)
                }
            }
            .disabled(!store.isConnected)

            Section("Layout") {
                LayoutCard()
                    .selectionDisabled()
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            StatusFooter()
        }
    }

    private func badge(for item: AppSection) -> Text? {
        switch item {
        case .keymap where store.layerCount > 0: Text("\(store.layerCount)")
        case .macros where store.hasUnsavedMacros: Text("Edited")
        default: nil
        }
    }
}

/// The connected keyboard, its connection state, and a picker when several are plugged in.
private struct DeviceCard: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        @Bindable var store = store

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "keyboard.fill")
                    .font(.title2)
                    .foregroundStyle(store.isConnected ? Color.accentColor : .secondary)
                    .frame(width: 36, height: 36)
                    .background(.quaternary, in: .rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.connected?.name ?? deviceHeadline)
                        .font(.headline)
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Circle()
                            .fill(store.isConnected ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 7, height: 7)
                        Text(store.isConnected ? "Connected" : "Not connected")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if store.devices.count > 1 {
                Picker("Keyboard", selection: Binding(get: { store.selectedDeviceID }, set: { store.chooseDevice($0) })) {
                    ForEach(store.devices) { device in
                        Text(device.displayName).tag(UInt64?.some(device.id))
                    }
                }
                .labelsHidden()
                .disabled(store.busy)
            }

            if let connected = store.connected {
                Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 3) {
                    detailRow("ID", connected.vidPid)
                    if let version = store.protocolVersion { detailRow("VIA", "Protocol \(version)") }
                    detailRow("Matrix", "\(store.rows) × \(store.cols)")
                }
                .font(.caption)
            }

            if store.isConnected {
                Button("Disconnect") { store.disconnect(userInitiated: true) }
                    .controlSize(.small)
            } else if !store.devices.isEmpty {
                Button("Connect") { Task { await store.connect() } }
                    .controlSize(.small)
                    .buttonStyle(.borderedProminent)
                    .disabled(store.selectedDeviceID == nil || store.busy)
            }
        }
    }

    private var deviceHeadline: String {
        store.devices.first(where: { $0.id == store.selectedDeviceID })?.name ?? "No keyboard"
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(value).monospacedDigit()
        }
    }
}

/// The loaded VIA JSON, with buttons to change or forget it.
private struct LayoutCard: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let definition = store.definition {
                Label(definition.name, systemImage: "doc.text")
                    .lineLimit(1)
                if let source = store.definitionSource {
                    Text(source.caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Change…") { store.fileDialog = .loadDefinition }
                    Button("Forget", role: .destructive) { store.clearDefinition() }
                }
                .controlSize(.small)
            } else {
                Label("No layout for this keyboard", systemImage: "doc.badge.plus")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Load VIA JSON…") { store.fileDialog = .loadDefinition }
                    if store.isConnected {
                        Button {
                            Task { await store.lookUpDefinitionInVIALibrary(userInitiated: true) }
                        } label: {
                            if store.isLookingUpLayout {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text("Search VIA")
                            }
                        }
                        .help("Look for this keyboard in VIA's online library")
                        .disabled(store.isLookingUpLayout)
                    }
                }
                .controlSize(.small)
            }
        }
    }
}

private struct StatusFooter: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        HStack(spacing: 8) {
            if store.busy {
                ProgressView().controlSize(.mini)
            } else {
                Image(systemName: store.isConnected ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(store.isConnected ? Color.green : Color.secondary)
            }
            Text(store.status)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

private extension DefinitionSource {
    var caption: String {
        switch self {
        case .file: "Loaded from a VIA JSON file"
        case .viaLibrary: "From VIA's keyboard library"
        case .firmware: "Read from the keyboard (Vial)"
        }
    }
}
