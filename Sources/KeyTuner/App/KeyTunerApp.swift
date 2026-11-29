import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when launched with `swift run` (no .app bundle) so the window comes to the front.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct KeyTunerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = KeyboardStore()

    var body: some Scene {
        WindowGroup("KeyTuner") {
            ContentView()
                .environmentObject(store)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Keyboard") {
                Button("Load VIA JSON…") { store.chooseDefinition() }
                    .keyboardShortcut("o")
                Button("Reload from Keyboard") { Task { await store.reloadAll() } }
                    .keyboardShortcut("r")
                    .disabled(!store.isConnected)
                Divider()
                Button("Export Keymap Backup…") { store.exportKeymap() }
                    .keyboardShortcut("e")
                    .disabled(!store.isConnected)
                Button("Import Keymap Backup…") { store.importKeymap() }
                    .disabled(!store.isConnected)
            }
        }
    }
}
