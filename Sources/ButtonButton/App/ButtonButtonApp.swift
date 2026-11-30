import AppIntents
import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched with `swift run` (no .app bundle) so the window comes to the front.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct ButtonButtonApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store: KeyboardStore

    init() {
        RenameMigration.run()
        let store = KeyboardStore()
        _store = State(initialValue: store)
        // Shortcuts actions run in this process and act on the same keyboard connection.
        AppDependencyManager.shared.add(dependency: store)
    }

    var body: some Scene {
        Window("ButtonButton", id: "main") {
            RootView()
                .environment(store)
        }
        .defaultSize(width: 1280, height: 820)
        .windowToolbarStyle(.unified)
        .commands {
            KeyboardCommands(store: store)
        }

        Settings {
            SettingsView()
        }
    }
}

private struct SettingsView: View {
    @AppStorage(SettingsKey.downloadLayoutsFromVIA) private var downloadLayouts = true

    var body: some View {
        Form {
            Toggle("Download layouts from VIA's library", isOn: $downloadLayouts)
            Text(
                "When a keyboard connects and ButtonButton has no layout for it, look it up in VIA's public library at usevia.app. Only the keyboard's vendor and product IDs are sent."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize()
    }
}

private struct KeyboardCommands: Commands {
    let store: KeyboardStore

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandMenu("Keyboard") {
            Button("Load VIA JSON…") { store.fileDialog = .loadDefinition }
                .keyboardShortcut("o")
            Button("Reload from Keyboard") { Task { await store.reloadAll() } }
                .keyboardShortcut("r")
                .disabled(!store.isConnected || store.busy)
            Divider()
            Button("Export Keymap Backup…") { store.isExportingBackup = true }
                .keyboardShortcut("e")
                .disabled(!store.isConnected)
            Button("Import Keymap Backup…") { store.fileDialog = .importBackup }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(!store.isConnected)
            Divider()
            Button("Reset to Factory Keymap…") { store.isConfirmingReset = true }
                .disabled(!store.isConnected)
        }
    }
}
