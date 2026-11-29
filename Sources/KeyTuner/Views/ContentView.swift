import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        VStack(spacing: 0) {
            HeaderBar()
            Divider()
            if store.isConnected {
                TabView {
                    KeymapTab()
                        .padding()
                        .tabItem { Text("Keymap") }
                    LightingTab()
                        .padding()
                        .tabItem { Text("Lighting") }
                    MacrosTab()
                        .padding()
                        .tabItem { Text("Macros") }
                }
                .padding(.top, 8)
            } else {
                ConnectPrompt()
            }
            Divider()
            StatusBar()
        }
        .frame(minWidth: 1080, minHeight: 760)
        .alert("Something went wrong",
               isPresented: Binding(get: { store.errorMessage != nil },
                                    set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }
}

struct HeaderBar: View {
    @EnvironmentObject private var store: KeyboardStore
    @State private var confirmReset = false

    var body: some View {
        HStack(spacing: 12) {
            Picker("Keyboard", selection: $store.selectedDeviceID) {
                if store.devices.isEmpty {
                    Text("No keyboards found").tag(UInt64?.none)
                }
                ForEach(store.devices) { device in
                    Text("\(device.displayName) (\(device.vidPid))").tag(UInt64?.some(device.id))
                }
            }
            .frame(maxWidth: 380)

            if store.isConnected {
                Button("Disconnect") { store.disconnect(userInitiated: true) }
            } else {
                Button("Connect") { Task { await store.connect() } }
                    .disabled(store.selectedDeviceID == nil || store.busy)
            }

            Divider().frame(height: 20)

            Button("Load VIA JSON…") { store.chooseDefinition() }
            if let definition = store.definition {
                Text(definition.name)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Button {
                    store.clearDefinition()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .help("Forget this layout")
            }

            Spacer()

            Menu("Keymap") {
                Button("Export Backup…") { store.exportKeymap() }
                Button("Import Backup…") { store.importKeymap() }
                Divider()
                Button("Reset to Factory Keymap…", role: .destructive) { confirmReset = true }
            }
            .fixedSize()
            .disabled(!store.isConnected)
        }
        .padding(10)
        .confirmationDialog("Reset the keymap to the firmware default?", isPresented: $confirmReset) {
            Button("Reset Keymap", role: .destructive) { store.resetKeymap() }
        } message: {
            Text("Every layer goes back to Keychron's defaults. Export a backup first if you want to keep your changes.")
        }
    }
}

struct ConnectPrompt: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "keyboard")
                .font(.system(size: 54))
                .foregroundStyle(.secondary)
            Text(store.devices.isEmpty ? "Waiting for your keyboard" : "Ready to connect")
                .font(.title2.bold())
            VStack(alignment: .leading, spacing: 6) {
                Text("1. Plug the V10 Max in with the USB-C cable.")
                Text("2. Slide the mode switch on the back to Cable. VIA doesn't work over Bluetooth.")
                Text("3. Close Keychron Launcher or VIA if either is open in a browser.")
                Text("4. For the real Alice layout, click Load VIA JSON… and pick the V10 Max JSON from Keychron's website.")
            }
            .foregroundStyle(.secondary)
            if !store.devices.isEmpty {
                Button("Connect") { Task { await store.connect() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(store.busy)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

struct StatusBar: View {
    @EnvironmentObject private var store: KeyboardStore

    var body: some View {
        HStack(spacing: 8) {
            if store.busy {
                ProgressView().controlSize(.small)
            }
            Text(store.status)
            Spacer()
            if let version = store.protocolVersion {
                Text("VIA protocol \(version) · \(store.layerCount) layers · \(store.rows)×\(store.cols) matrix")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }
}
