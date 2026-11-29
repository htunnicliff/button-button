import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum Selection: Hashable {
    case key(row: Int, col: Int)
    case encoder(id: Int, clockwise: Bool)
}

struct EncoderSlot: Hashable {
    let layer: Int
    let id: Int
    let clockwise: Bool
}

@MainActor
final class KeyboardStore: ObservableObject {
    // Devices and connection
    @Published private(set) var devices: [HIDDeviceInfo] = []
    @Published var selectedDeviceID: UInt64?
    @Published private(set) var connected: HIDDeviceInfo?
    @Published private(set) var protocolVersion: Int?

    // Keymap
    @Published private(set) var layerCount = 0
    @Published private(set) var keymap: [UInt16] = []
    @Published var selectedLayer = 0
    @Published var selection: Selection?
    @Published private(set) var definition: KeyboardDefinition?
    @Published var layoutChoices: [Int] = []
    @Published var gridRows = 6
    @Published var gridCols = 16

    // Knob
    @Published private(set) var encoderCodes: [EncoderSlot: UInt16] = [:]
    @Published private(set) var encoderCount = 0

    // Lighting
    @Published private(set) var lightingValues: [String: [UInt8]] = [:]
    @Published private(set) var lightingAvailable = false

    // Macros
    @Published var macros: [String] = []
    @Published private(set) var macroBufferSize = 0

    // Status
    @Published private(set) var status = "Looking for keyboards…"
    @Published private(set) var busy = false
    @Published var errorMessage: String?

    private let hid = HIDManager()
    private var handles: [UInt64: HIDDeviceHandle] = [:]
    private var client: VIAClient?
    private var userDisconnected = false
    private var connecting = false

    init() {
        hid.onDevicesChanged = { [weak self] list in
            Task { @MainActor in self?.devicesChanged(list) }
        }
        hid.onError = { [weak self] message in
            Task { @MainActor in
                self?.errorMessage = message
                self?.status = "No access to HID devices"
            }
        }
        hid.start()
        loadSavedDefinition()
    }

    // MARK: - Derived values

    var rows: Int { definition?.rows ?? gridRows }
    var cols: Int { definition?.cols ?? gridCols }
    var isConnected: Bool { connected != nil }

    var customKeycodes: [CustomKeycode] { definition?.customKeycodes ?? [] }

    var placedKeys: [PlacedKey] {
        if let definition { return definition.placedKeys(choices: layoutChoices) }
        var keys: [PlacedKey] = []
        for row in 0..<gridRows {
            for col in 0..<gridCols {
                keys.append(PlacedKey(id: row * gridCols + col, row: row, col: col, w: 1, h: 1, r: 0,
                                      cx: Double(col) + 0.5, cy: Double(row) + 0.5))
            }
        }
        return keys
    }

    var paletteCategories: [KeycodeCategory] {
        Keycodes.categories(layers: layerCount, macroCount: macros.count, custom: customKeycodes)
    }

    var lightingControls: [MenuControl] {
        let controls = definition?.menuControls ?? []
        return controls.isEmpty ? MenuParser.builtin(named: "qmk_rgb_matrix") : controls
    }

    var lightingSections: [String] {
        var seen = Set<String>()
        return lightingControls.map(\.section).filter { seen.insert($0).inserted }
    }

    var warning: String? {
        if let version = protocolVersion, version < 12 {
            return "This firmware speaks VIA protocol \(version). KeyTuner uses the newer (v12+) keycodes, so some key names may be wrong."
        }
        guard let connected else { return nil }
        guard let definition else {
            return "Showing a plain grid. Load the V10 Max VIA JSON from Keychron's website to see the real Alice layout."
        }
        if let vendor = definition.vendorID, let product = definition.productID,
           vendor != connected.vendorID || product != connected.productID {
            return String(format: "The loaded layout is for %04lX:%04lX, but the connected keyboard is %@. Load the JSON that matches your board.",
                          vendor, product, connected.vidPid)
        }
        return nil
    }

    func layerName(_ layer: Int) -> String {
        // Keychron's V Max keymaps use: 0 Mac, 1 Mac Fn, 2 Windows, 3 Windows Fn.
        if layerCount == 4 {
            return ["0 · Mac", "1 · Mac Fn", "2 · Windows", "3 · Win Fn"][layer]
        }
        return "Layer \(layer)"
    }

    func label(for code: UInt16) -> String {
        Keycodes.label(for: code, custom: customKeycodes)
    }

    func keycode(row: Int, col: Int, layer: Int? = nil) -> UInt16? {
        let layer = layer ?? selectedLayer
        guard row >= 0, row < rows, col >= 0, col < cols else { return nil }
        let index = (layer * rows + row) * cols + col
        guard index >= 0, index < keymap.count else { return nil }
        return keymap[index]
    }

    func encoderCode(id: Int, clockwise: Bool) -> UInt16? {
        encoderCodes[EncoderSlot(layer: selectedLayer, id: id, clockwise: clockwise)]
    }

    var selectionDescription: String {
        switch selection {
        case .none:
            return "Click a key or a knob direction, then pick what it should do."
        case .key(let row, let col)?:
            let code = keycode(row: row, col: col)
            let current = code.map { "\(label(for: $0).replacingOccurrences(of: "\n", with: " ")) (\(Keycodes.hex($0)))" } ?? "unknown"
            return "Key \(row),\(col) on layer \(selectedLayer): \(current)"
        case .encoder(let id, let clockwise)?:
            let code = encoderCode(id: id, clockwise: clockwise)
            let current = code.map { "\(label(for: $0)) (\(Keycodes.hex($0)))" } ?? "unknown"
            return "Knob \(clockwise ? "turn right" : "turn left") on layer \(selectedLayer): \(current)"
        }
    }

    var macroUsageText: String {
        guard macroBufferSize > 0 else { return "" }
        var used = 0
        for (index, macro) in macros.enumerated() {
            guard let encoded = try? MacroCodec.encode(macro) else { return "M\(index) has a typo in a {token}" }
            used += encoded.count + 1
        }
        return "\(used) of \(macroBufferSize) bytes used"
    }

    // MARK: - Devices

    private func devicesChanged(_ list: [HIDDeviceHandle]) {
        handles = Dictionary(list.map { ($0.info.id, $0) }, uniquingKeysWith: { first, _ in first })
        devices = list.map(\.info)

        if let connected, handles[connected.id] == nil {
            disconnect()
            status = "Keyboard disconnected"
        }
        if selectedDeviceID.map({ handles[$0] == nil }) ?? true {
            selectedDeviceID = (devices.first(where: { $0.vendorID == 0x3434 }) ?? devices.first)?.id
        }
        if devices.isEmpty {
            status = "No VIA keyboard found. Plug in the USB-C cable and set the switch to Cable."
        } else if connected == nil, !userDisconnected, !busy, selectedDeviceID != nil {
            Task { await self.connect() }
        }
    }

    func connect() async {
        guard !connecting, let id = selectedDeviceID, let handle = handles[id] else { return }
        connecting = true
        defer { connecting = false }
        disconnect()
        let client = VIAClient(handle: handle)
        self.client = client
        connected = handle.info
        userDisconnected = false

        await perform("Reading \(handle.info.name)…") {
            self.protocolVersion = try await client.protocolVersion()
            self.layerCount = try await client.layerCount()
            self.selectedLayer = min(self.selectedLayer, max(0, self.layerCount - 1))
            try await self.readKeymap()
            await self.readEncoders()
            await self.readLighting()
            await self.readMacros()
        }
    }

    func disconnect(userInitiated: Bool = false) {
        client = nil
        connected = nil
        protocolVersion = nil
        layerCount = 0
        keymap = []
        selection = nil
        encoderCodes = [:]
        encoderCount = 0
        lightingValues = [:]
        lightingAvailable = false
        macros = []
        macroBufferSize = 0
        if userInitiated {
            userDisconnected = true
            status = "Disconnected"
        }
    }

    private func perform(_ message: String, _ work: () async throws -> Void) async {
        busy = true
        status = message
        defer { busy = false }
        do {
            try await work()
            status = "Ready"
        } catch {
            status = "Something went wrong"
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Reading

    private func readKeymap() async throws {
        guard let client, layerCount > 0 else { return }
        keymap = try await client.readKeymap(layers: layerCount, rows: rows, cols: cols)
    }

    private func readEncoders() async {
        guard let client, layerCount > 0 else { return }
        let declared = definition?.encoderCount ?? 0
        let count = max(declared, 1)
        var codes: [EncoderSlot: UInt16] = [:]
        do {
            for layer in 0..<layerCount {
                for id in 0..<count {
                    for clockwise in [false, true] {
                        codes[EncoderSlot(layer: layer, id: id, clockwise: clockwise)] =
                            try await client.encoderKeycode(layer: layer, id: id, clockwise: clockwise)
                    }
                }
            }
        } catch {
            encoderCodes = [:]
            encoderCount = 0
            return
        }
        // A layout without a knob that answers all-zero probably has no encoder.
        if declared == 0 && definition != nil && codes.values.allSatisfy({ $0 == 0 }) {
            encoderCodes = [:]
            encoderCount = 0
            return
        }
        encoderCodes = codes
        encoderCount = count
    }

    private func readLighting() async {
        guard let client else { return }
        var values: [String: [UInt8]] = [:]
        for control in lightingControls {
            if let value = try? await client.customGet(channel: control.channel, valueID: control.valueID,
                                                        extra: control.extra, length: control.byteCount) {
                values[control.id] = value
            }
        }
        lightingValues = values
        lightingAvailable = !values.isEmpty
    }

    private func readMacros() async {
        guard let client else { return }
        do {
            let count = try await client.macroCount()
            let size = try await client.macroBufferSize()
            var buffer: [UInt8] = []
            if size > 0 {
                buffer = try await client.readMacroBuffer(size: size)
            }
            macroBufferSize = size
            macros = MacroCodec.split(buffer, count: count).map { MacroCodec.decode($0) }
        } catch {
            macros = []
            macroBufferSize = 0
        }
    }

    func reloadAll() async {
        guard client != nil else { return }
        await perform("Reloading…") {
            try await self.readKeymap()
            await self.readEncoders()
            await self.readLighting()
            await self.readMacros()
        }
    }

    func reloadMacros() async {
        await perform("Reloading macros…") { await self.readMacros() }
    }

    // MARK: - Writing

    func assign(_ code: UInt16) {
        guard let client, let selection, !busy else { return }
        let layer = selectedLayer
        let rows = self.rows
        let cols = self.cols
        Task {
            do {
                switch selection {
                case .key(let row, let col):
                    try await client.setKeycode(layer: layer, row: row, col: col, keycode: code)
                    let index = (layer * rows + row) * cols + col
                    if index < self.keymap.count { self.keymap[index] = code }
                case .encoder(let id, let clockwise):
                    try await client.setEncoderKeycode(layer: layer, id: id, clockwise: clockwise, keycode: code)
                    self.encoderCodes[EncoderSlot(layer: layer, id: id, clockwise: clockwise)] = code
                }
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func updateLighting(_ control: MenuControl, _ bytes: [UInt8], send: Bool) {
        lightingValues[control.id] = bytes
        if send { commitLighting(control) }
    }

    func commitLighting(_ control: MenuControl) {
        guard let client, let bytes = lightingValues[control.id] else { return }
        Task {
            do {
                try await client.customSet(channel: control.channel, valueID: control.valueID, extra: control.extra, data: bytes)
                try await client.customSave(channel: control.channel)
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    func saveMacros() {
        guard let client else { return }
        do {
            let buffer = try MacroCodec.buildBuffer(macros, size: macroBufferSize)
            Task {
                await self.perform("Saving macros…") {
                    try await client.writeMacroBuffer(buffer)
                    await self.readMacros()
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func resetKeymap() {
        guard let client else { return }
        Task {
            await self.perform("Resetting keymap…") {
                try await client.resetKeymap()
                try await self.readKeymap()
                await self.readEncoders()
            }
        }
    }

    // MARK: - Layout definition (VIA JSON)

    private var definitionFileURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KeyTuner", isDirectory: true)
            .appendingPathComponent("definition.json")
    }

    func chooseDefinition() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.message = "Choose the VIA JSON for your keyboard (Keychron publishes one for the V10 Max)."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        loadDefinition(from: url)
    }

    func loadDefinition(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            try applyDefinition(data)
            if let destination = definitionFileURL {
                try? FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? data.write(to: destination)
            }
            if client != nil {
                Task { await self.reloadAll() }
            }
        } catch {
            errorMessage = "Couldn't use that file: \(error.localizedDescription)"
        }
    }

    func clearDefinition() {
        definition = nil
        layoutChoices = []
        selection = nil
        if let url = definitionFileURL { try? FileManager.default.removeItem(at: url) }
        if client != nil { Task { await self.reloadAll() } }
    }

    private func applyDefinition(_ data: Data) throws {
        let parsed = try KeyboardDefinition.parse(data)
        definition = parsed
        layoutChoices = Array(repeating: 0, count: parsed.layoutOptions.count)
        selection = nil
    }

    private func loadSavedDefinition() {
        guard let url = definitionFileURL, let data = try? Data(contentsOf: url) else { return }
        try? applyDefinition(data)
    }

    // MARK: - Backup and restore

    func exportKeymap() {
        guard let connected, layerCount > 0 else { return }
        let perLayer = rows * cols
        guard keymap.count >= layerCount * perLayer else { return }
        let layers = (0..<layerCount).map { layer in
            keymap[(layer * perLayer)..<((layer + 1) * perLayer)].map { Keycodes.hex($0) }
        }
        var encoders: [String: String] = [:]
        for (slot, code) in encoderCodes {
            encoders["\(slot.layer).\(slot.id).\(slot.clockwise ? "cw" : "ccw")"] = Keycodes.hex(code)
        }
        let backup = KeymapBackup(keyboard: connected.name, vendorID: connected.vendorID, productID: connected.productID,
                                  rows: rows, cols: cols, layers: layers, encoders: encoders)

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "\(connected.name) keymap.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(backup).write(to: url)
            status = "Backup saved"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importKeymap() {
        guard let client else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let backup = try JSONDecoder().decode(KeymapBackup.self, from: Data(contentsOf: url))
            guard backup.rows == rows, backup.cols == cols else {
                throw StoreError.backup("That backup is for a \(backup.rows)×\(backup.cols) matrix, but this keyboard is \(rows)×\(cols).")
            }
            var codes: [UInt16] = []
            for layer in backup.layers.prefix(layerCount) {
                let parsed = layer.compactMap { Keycodes.parseKeycode($0) }
                guard parsed.count == rows * cols, layer.count == rows * cols else {
                    throw StoreError.backup("The backup file is damaged (wrong number of keys in a layer).")
                }
                codes += parsed
            }
            var encoderWrites: [(EncoderSlot, UInt16)] = []
            for (key, value) in backup.encoders ?? [:] {
                let parts = key.split(separator: ".")
                guard parts.count == 3, let layer = Int(parts[0]), let id = Int(parts[1]),
                      layer < layerCount, id < encoderCount,
                      let code = Keycodes.parseKeycode(value) else { continue }
                encoderWrites.append((EncoderSlot(layer: layer, id: id, clockwise: parts[2] == "cw"), code))
            }
            let keycodes = codes
            let encoders = encoderWrites
            Task {
                await self.perform("Restoring backup…") {
                    try await client.writeKeymap(keycodes)
                    if self.encoderCount > 0 {
                        for (slot, code) in encoders {
                            try await client.setEncoderKeycode(layer: slot.layer, id: slot.id, clockwise: slot.clockwise, keycode: code)
                        }
                    }
                    try await self.readKeymap()
                    await self.readEncoders()
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
