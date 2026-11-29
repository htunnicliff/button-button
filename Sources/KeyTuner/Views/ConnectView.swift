import SwiftUI

/// Shown until a keyboard is connected.
struct ConnectView: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        ContentUnavailableView {
            Label(store.devices.isEmpty ? "Waiting for Your Keyboard" : "Ready to Connect",
                  systemImage: store.devices.isEmpty ? "cable.connector" : "keyboard")
        } description: {
            VStack(alignment: .leading, spacing: 10) {
                step(1, "Plug the keyboard in with a USB-C cable.")
                step(2, "Set the mode switch on the back to **Cable**. VIA doesn't work over Bluetooth or 2.4 GHz.")
                step(3, "Quit Keychron Launcher or VIA if either is open in a browser.")
                step(4, "For the real layout, load the keyboard's VIA JSON from the manufacturer's website.")
            }
            .frame(maxWidth: 440, alignment: .leading)
            .padding(.top, 6)
        } actions: {
            HStack {
                if !store.devices.isEmpty {
                    Button("Connect") { Task { await store.connect() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(store.busy)
                }
                Button("Load VIA JSON…") { store.fileDialog = .loadDefinition }
            }
            .controlSize(.large)
        }
    }

    private func step(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.accentColor, in: .circle)
            Text(text)
                .multilineTextAlignment(.leading)
        }
    }
}
