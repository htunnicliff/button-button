import SwiftUI

/// Shown until a keyboard is connected.
struct ConnectView: View {
    @Environment(KeyboardStore.self) private var store

    var body: some View {
        ContentUnavailableView {
            Label(
                store.devices.isEmpty ? "Waiting for Your Keyboard" : "Ready to Connect",
                systemImage: store.devices.isEmpty ? "cable.connector" : "keyboard")
        } description: {
            VStack(alignment: .leading, spacing: 10) {
                step(1, "Plug the keyboard in with a USB cable. Most wireless keyboards can only be configured over the cable.")
                step(2, "ButtonButton works with keyboards running **VIA** or **Vial** firmware (most QMK keyboards).")
                step(3, "Quit other keyboard apps, such as VIA, Vial, or your keyboard maker's configurator.")
                step(4, "If ButtonButton can't find your keyboard's layout, load its VIA JSON from the maker's website.")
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

#Preview("Waiting for a keyboard") {
    ConnectView()
        .environment(
            KeyboardStore(library: DefinitionLibrary(directory: URL(fileURLWithPath: NSTemporaryDirectory())), watchesDevices: false)
        )
        .frame(width: 720, height: 520)
}
