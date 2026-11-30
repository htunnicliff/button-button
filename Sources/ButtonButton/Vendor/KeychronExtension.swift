import Observation
import SwiftUI

/// Keychron's firmware extensions (the commands Keychron Launcher uses), from Keychron's open-source
/// QMK fork: keyboards/keychron/common/keychron_raw_hid.h.
@MainActor
@Observable
final class KeychronExtension: VendorExtension {
    private enum Command {
        static let protocolVersion: UInt8 = 0xA0
        static let firmwareVersion: UInt8 = 0xA1
        static let supportedFeatures: UInt8 = 0xA2
        static let defaultLayer: UInt8 = 0xA3
        static let misc: UInt8 = 0xA7
    }

    private enum Misc {
        static let protocolVersion: UInt8 = 0x01
        static let debounceGet: UInt8 = 0x05
        static let debounceSet: UInt8 = 0x06
    }

    /// Feature bits from 0xA2 (first byte).
    struct Features: OptionSet {
        let rawValue: UInt16
        static let defaultLayer = Features(rawValue: 1 << 0)
        static let bluetooth = Features(rawValue: 1 << 1)
        static let twoPointFourGHz = Features(rawValue: 1 << 2)
        static let analogMatrix = Features(rawValue: 1 << 3)
        static let stateNotify = Features(rawValue: 1 << 4)
        static let dynamicDebounce = Features(rawValue: 1 << 5)
        static let snapClick = Features(rawValue: 1 << 6)
        static let keychronRGB = Features(rawValue: 1 << 7)
        static let quickStart = Features(rawValue: 1 << 8)
        static let nkro = Features(rawValue: 1 << 9)
    }

    /// Debounce algorithms, in the firmware's order.
    static let debounceModes = [
        String(localized: "Symmetric defer (global)"), String(localized: "Symmetric defer (per row)"),
        String(localized: "Symmetric defer (per key)"),
        String(localized: "Symmetric eager (per row)"), String(localized: "Eager per key"),
        String(localized: "Asymmetric eager/defer (per key)"), String(localized: "Off"),
    ]

    let vendorName = "Keychron"
    private(set) var firmwareVersion: String?
    private(set) var features: Features = []
    private(set) var activeBaseLayer: Int?
    private(set) var debounceMode: Int?
    private(set) var debounceTime: Int?

    private let client: VIAClient
    private weak var store: KeyboardStore?

    private init(client: VIAClient, store: KeyboardStore) {
        self.client = client
        self.store = store
    }

    /// Asks the firmware for Keychron's protocol version; other firmware answers "unhandled".
    static func detect(client: VIAClient, store: KeyboardStore) async -> KeychronExtension? {
        guard let reply = try? await client.send([Command.protocolVersion]), reply.count > 1, reply[1] >= 1 else { return nil }
        let extension_ = KeychronExtension(client: client, store: store)
        await extension_.refresh()
        return extension_
    }

    func refresh() async {
        if let reply = try? await client.send([Command.firmwareVersion]) {
            let bytes = reply.dropFirst().prefix { $0 != 0 }
            firmwareVersion = String(decoding: bytes, as: UTF8.self).trimmingCharacters(in: .whitespaces)
        }
        if let reply = try? await client.send([Command.supportedFeatures]), reply.count > 3 {
            features = Features(rawValue: UInt16(reply[2]) | UInt16(reply[3]) << 8)
        }
        if features.contains(.defaultLayer), let reply = try? await client.send([Command.defaultLayer]), reply.count > 1 {
            activeBaseLayer = Int(reply[1])
        }
        if features.contains(.dynamicDebounce),
            let reply = try? await client.send([Command.misc, Misc.debounceGet], echo: 2), reply.count > 5, reply[2] == 0
        {
            debounceMode = Int(reply[4])
            debounceTime = Int(reply[5])
        }
    }

    var details: [(label: String, value: String)] {
        guard let firmwareVersion else { return [] }
        // "v1.1.2 2026-04-16-16:27:39" → version and build date.
        let parts = firmwareVersion.split(separator: " ", maxSplits: 1)
        var rows = [(label: "Firmware", value: String(parts.first ?? ""))]
        if parts.count > 1 { rows.append((label: "Built", value: String(parts[1].prefix(10)))) }
        return rows
    }

    var capabilities: [String] {
        var tags: [String] = []
        if features.contains(.bluetooth) { tags.append("Bluetooth") }
        if features.contains(.twoPointFourGHz) { tags.append("2.4 GHz") }
        if features.contains(.keychronRGB) { tags.append("Per-key RGB") }
        if features.contains(.dynamicDebounce) { tags.append("Debounce") }
        if features.contains(.snapClick) { tags.append("Snap Click") }
        if features.contains(.analogMatrix) { tags.append("Hall effect") }
        return tags
    }

    var hasSettings: Bool { debounceMode != nil }

    func settingsView() -> AnyView {
        AnyView(KeychronSettingsView(keychron: self))
    }

    /// Changes the debounce algorithm and time (milliseconds); the keyboard saves it.
    func setDebounce(mode: Int, time: Int) async throws {
        let reply = try await client.send([Command.misc, Misc.debounceSet, UInt8(clamping: mode), UInt8(clamping: time)], echo: 2)
        guard reply.count > 2, reply[2] == 0 else { throw KeychronError.rejected }
        debounceMode = mode
        debounceTime = time
        store?.showToast(String(localized: "Debounce saved to the keyboard"), systemImage: "checkmark.circle.fill")
    }

    enum KeychronError: LocalizedError {
        case rejected
        var errorDescription: String? { "The keyboard didn't accept that setting." }
    }
}

private struct KeychronSettingsView: View {
    let keychron: KeychronExtension
    @Environment(KeyboardStore.self) private var store
    @State private var mode = 4
    @State private var time = 5.0

    var body: some View {
        Form {
            Section {
                Picker("Mode", selection: $mode) {
                    ForEach(KeychronExtension.debounceModes.indices, id: \.self) { index in
                        Text(KeychronExtension.debounceModes[index]).tag(index)
                    }
                }
                LabeledContent("Time") {
                    HStack {
                        // The firmware stores one byte; the asymmetric mode caps it at 127 ms.
                        Slider(value: $time, in: 0...Double(max(100, keychron.debounceTime ?? 0)), step: 1)
                            .disabled(mode == 6)
                        Text("\(Int(time)) ms")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 48, alignment: .trailing)
                    }
                    .frame(maxWidth: 360)
                }
                HStack {
                    Spacer()
                    Button("Save to Keyboard") {
                        Task {
                            do {
                                try await keychron.setDebounce(mode: mode, time: Int(time))
                            } catch {
                                store.errorMessage = error.localizedDescription
                            }
                        }
                    }
                    .disabled(mode == keychron.debounceMode && Int(time) == keychron.debounceTime)
                }
            } header: {
                Text("Debounce")
            } footer: {
                Text(
                    "Debounce filters out switch chatter. If keys register twice, raise the time; \"Eager per key\" reacts fastest. Changes are saved on the keyboard."
                )
                .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .onAppear {
            mode = keychron.debounceMode ?? 4
            time = Double(keychron.debounceTime ?? 5)
        }
    }
}
