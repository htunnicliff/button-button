import SwiftUI

struct Sidebar: View {
    @Environment(KeyboardStore.self) private var store
    @Binding var section: AppSection

    var body: some View {
        List(selection: Binding(get: { section }, set: { if let value = $0 { section = value } })) {
            Section {
                DeviceCard()
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 10, trailing: 0))
                    .selectionDisabled()
            }

            Section("Configure") {
                ForEach(visibleSections.filter { !AppSection.vialSections.contains($0) }) { item in
                    SectionLabel(section: item)
                        .badge(badge(for: item))
                        .tag(item)
                }
            }
            .disabled(!store.isConnected)

            let vialItems = visibleSections.filter { AppSection.vialSections.contains($0) }
            if !vialItems.isEmpty {
                Section("Vial") {
                    ForEach(vialItems) { item in
                        SectionLabel(section: item)
                            .badge(badge(for: item))
                            .tag(item)
                    }
                }
            }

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

    private var visibleSections: [AppSection] {
        AppSection.allCases.filter { section in
            switch section {
            case .lighting: store.mayHaveLighting
            case .settings: store.vendor?.hasSettings ?? false
            case .tapDance: !(store.vial?.tapDances.isEmpty ?? true)
            case .combos: !(store.vial?.combos.isEmpty ?? true)
            case .keyOverrides: !(store.vial?.keyOverrides.isEmpty ?? true)
            case .qmkSettings: !(store.vial?.settings.isEmpty ?? true)
            default: true
            }
        }
    }

    private func badge(for item: AppSection) -> Text? {
        switch item {
        case .keymap where store.layerCount > 0: Text("\(store.layerCount)")
        case .macros where store.hasUnsavedMacros: Text("Edited")
        case .tapDance: store.vial.map { Text("\($0.tapDances.filter { !$0.isEmpty }.count)") }
        case .combos: store.vial.map { Text("\($0.combos.filter { !$0.isEmpty }.count)") }
        case .keyOverrides: store.vial.map { Text("\($0.keyOverrides.filter { !$0.isEmpty && $0.isEnabled }.count)") }
        default: nil
        }
    }
}

/// A sidebar row's title beside a colored tile, so every symbol, wide or tall, sits in the same
/// footprint.
private struct SectionLabel: View {
    let section: AppSection

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: section.systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(section.tint.opacity(0.7), in: .rect(cornerRadius: 6))
            Text(section.title)
        }
        .padding(.vertical, 3)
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
                    if let vendor = store.vendor {
                        ForEach(vendor.details, id: \.label) { detail in
                            detailRow(detail.label, detail.value)
                        }
                    }
                }
                .font(.caption)

                if let capabilities = store.vendor?.capabilities, !capabilities.isEmpty {
                    FlowTags(tags: capabilities)
                }
            }

            if let vial = store.vial, let unlock = vial.unlock, !unlock.keys.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: vial.isUnlocked ? "lock.open.fill" : "lock.fill")
                        .foregroundStyle(vial.isUnlocked ? Color.orange : .secondary)
                    Text(vial.isUnlocked ? "Unlocked" : "Locked")
                        .font(.caption)
                    Spacer()
                    Button(vial.isUnlocked ? "Lock" : "Unlock…") {
                        if vial.isUnlocked {
                            Task { await store.lockKeyboard() }
                        } else {
                            store.requestUnlock()
                        }
                    }
                    .controlSize(.small)
                }
                .help(
                    "Vial keyboards stay locked against changes to macros and other powerful settings until you hold an unlock combination")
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
                LayoutTitle(Text(definition.name), systemImage: "doc.text")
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
                LayoutTitle(Text("No layout for this keyboard"), systemImage: "doc.badge.plus")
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

/// An icon and title whose icon sits flush with the card's leading edge, unlike `Label`,
/// which centers its icon in a wider column and pushes it inward.
private struct LayoutTitle: View {
    let title: Text
    let systemImage: String

    init(_ title: Text, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
            title.lineLimit(1)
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
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}

extension DefinitionSource {
    fileprivate var caption: String {
        switch self {
        case .file: String(localized: "Loaded from a VIA JSON file")
        case .viaLibrary: String(localized: "From VIA's keyboard library")
        case .firmware: String(localized: "Read from the keyboard (Vial)")
        }
    }
}

/// Small capability tags that wrap onto new lines.
private struct FlowTags: View {
    let tags: [String]

    var body: some View {
        FlowLayout(spacing: 4) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption2.weight(.medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.quaternary, in: .capsule)
            }
        }
    }
}

private struct FlowLayout: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            maxWidth = max(maxWidth, x - spacing)
        }
        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
