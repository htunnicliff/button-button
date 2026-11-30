import SwiftUI
import UniformTypeIdentifiers

enum AppSection: String, CaseIterable, Identifiable {
    case keymap
    case lighting
    case macros
    case settings
    case tapDance
    case combos
    case keyOverrides
    case qmkSettings

    /// Sections only Vial firmware offers.
    static let vialSections: [AppSection] = [.tapDance, .combos, .keyOverrides, .qmkSettings]

    var id: Self { self }

    var title: String {
        switch self {
        case .keymap: String(localized: "Keymap")
        case .lighting: String(localized: "Lighting")
        case .macros: String(localized: "Macros")
        case .settings: String(localized: "Keyboard Settings")
        case .tapDance: String(localized: "Tap Dance")
        case .combos: String(localized: "Combos")
        case .keyOverrides: String(localized: "Key Overrides")
        case .qmkSettings: String(localized: "QMK Settings")
        }
    }

    var systemImage: String {
        switch self {
        case .keymap: "keyboard.fill"
        case .lighting: "lightbulb.fill"
        case .macros: "list.bullet"
        case .settings: "gearshape.fill"
        case .tapDance: "hand.tap.fill"
        case .combos: "rectangle.3.group.fill"
        case .keyOverrides: "arrow.triangle.swap"
        case .qmkSettings: "slider.horizontal.3"
        }
    }

    /// The fill of the sidebar's icon tile.
    var tint: Color {
        switch self {
        case .keymap: .blue
        case .lighting: .orange
        case .macros: .purple
        case .settings: .gray
        case .tapDance: .pink
        case .combos: .teal
        case .keyOverrides: .indigo
        case .qmkSettings: .brown
        }
    }
}

struct RootView: View {
    @Environment(KeyboardStore.self) private var store
    @State private var section: AppSection = .keymap
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        @Bindable var store = store

        NavigationSplitView(columnVisibility: $columnVisibility) {
            Sidebar(section: $section)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            Group {
                if store.isConnected {
                    switch section {
                    case .keymap: KeymapScreen()
                    case .lighting: LightingScreen()
                    case .macros: MacrosScreen()
                    case .settings:
                        if let vendor = store.vendor, vendor.hasSettings {
                            vendor.settingsView()
                        } else {
                            ContentUnavailableView(
                                "No Keyboard Settings", systemImage: "gearshape",
                                description: Text("This keyboard's firmware has no extra settings ButtonButton knows about."))
                        }
                    case .tapDance: TapDanceScreen()
                    case .combos: CombosScreen()
                    case .keyOverrides: KeyOverridesScreen()
                    case .qmkSettings: QMKSettingsScreen()
                    }
                } else {
                    ConnectView()
                }
            }
            .toastHost()
            .navigationTitle(store.isConnected ? section.title : "ButtonButton")
            .navigationSubtitle(store.connected?.displayName ?? "")
        }
        .frame(minWidth: 960, minHeight: 640)
        .sheet(isPresented: $store.isUnlockSheetPresented) {
            UnlockSheet()
                .environment(store)
        }
        .onChange(of: store.isConnected) { _, connected in
            if !connected { section = .keymap }
        }
        .fileImporter(
            isPresented: Binding(get: { store.fileDialog != nil }, set: { if !$0 { store.fileDialog = nil } }),
            allowedContentTypes: [.json]
        ) { result in
            let dialog = store.fileDialog
            store.fileDialog = nil
            guard case .success(let url) = result else { return }
            switch dialog {
            case .loadDefinition: store.loadDefinition(from: url)
            case .importBackup: store.restoreBackup(from: url)
            case nil: break
            }
        }
        .fileDialogMessage(
            store.fileDialog == .importBackup
                ? "Choose a keymap backup exported by ButtonButton."
                : "Choose the VIA JSON for your keyboard. Keyboard makers usually publish one on their website."
        )
        .fileExporter(
            isPresented: $store.isExportingBackup,
            document: store.makeBackup(),
            contentType: .json,
            defaultFilename: store.backupFileName
        ) { result in
            store.backupExported(result)
        }
        .confirmationDialog("Reset the keymap to the firmware default?", isPresented: $store.isConfirmingReset) {
            Button("Reset Keymap", role: .destructive) { store.resetKeymap() }
        } message: {
            Text("Every layer goes back to the factory keymap. Export a backup first if you want to keep your changes.")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { store.errorMessage != nil }, set: { if !$0 { store.errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}
