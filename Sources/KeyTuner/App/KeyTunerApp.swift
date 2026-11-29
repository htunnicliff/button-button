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
struct KeyTunerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = KeyboardStore()

    var body: some Scene {
        Window("KeyTuner", id: "main") {
            RootView()
                .environment(store)
        }
        .defaultSize(width: 1280, height: 820)
        .windowToolbarStyle(.unified)
        .commands {
            KeyboardCommands(store: store)
        }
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
