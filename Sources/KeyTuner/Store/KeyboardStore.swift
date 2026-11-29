import Foundation
import Observation

enum Selection: Hashable {
    case key(row: Int, col: Int)
    case encoder(id: Int, clockwise: Bool)
}

struct EncoderSlot: Hashable {
    let layer: Int
    let id: Int
    let clockwise: Bool
}

/// The file dialogs the app can show. Menu commands and views set `KeyboardStore.fileDialog` to open one.
struct Toast: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let systemImage: String
}

struct FlashTarget: Equatable {
    let id = UUID()
    let layer: Int
    let target: Selection
}

enum FileDialog: Identifiable {
    case loadDefinition
    case importBackup

    var id: Self { self }
}

@MainActor
@Observable
final class KeyboardStore {
    // MARK: Devices and connection

    private(set) var devices: [HIDDeviceInfo] = []
    var selectedDeviceID: UInt64? {
        didSet {
            // Picking another keyboard while connected switches to it.
            if selectedDeviceID != oldValue, let connected, connected.id != selectedDeviceID {
                Task { await connect() }
            }
        }
    }
    private(set) var connected: HIDDeviceInfo?
    private(set) var protocolVersion: Int?

    // MARK: Keymap

    private(set) var layerCount = 0
    private(set) var keymap: [UInt16] = []
    var selectedLayer = 0
    var selection: Selection?
    private(set) var definition: KeyboardDefinition?
    var layoutChoices: [Int] = [] {
        didSet { UserDefaults.standard.set(layoutChoices, forKey: Self.layoutChoicesKey) }
    }
    var gridRows = 6 {
        didSet { if gridRows != oldValue { Task { await reloadAll() } } }
    }
    var gridCols = 16 {
        didSet { if gridCols != oldValue { Task { await reloadAll() } } }
    }

    // MARK: Knob

    private(set) var encoderCodes: [EncoderSlot: UInt16] = [:]
    private(set) var encoderCount = 0

    // MARK: Lighting

    private(set) var lightingValues: [String: [UInt8]] = [:]
    private(set) var lightingAvailable = false

    // MARK: Macros

    var macros: [String] = []
    private(set) var savedMacros: [String] = []
    private(set) var macroBufferSize = 0

    // MARK: Status and presentation

    private(set) var status = "Looking for keyboards…"
    private(set) var busy = false
    var errorMessage: String?
    var fileDialog: FileDialog?
    var isExportingBackup = false
    var isConfirmingReset = false
    var toast: Toast?
    /// The slot written most recently, so the canvas can briefly highlight it.
    private(set) var flash: FlashTarget?

    // MARK: Private state

    @ObservationIgnored private let hid = HIDManager()
    @ObservationIgnored private var handles: [UInt64: HIDDeviceHandle] = [:]
    @ObservationIgnored private var client: VIAClient?
    @ObservationIgnored private var userDisconnected = false
    @ObservationIgnored private var connecting = false
    @ObservationIgnored private var userChoseDevice = false
    @ObservationIgnored private var autoConnectTask: Task<Void, Never>?

    private static let layoutChoicesKey = "layoutChoices"

    init() {
        hid.onDevicesChanged = { [weak self] list in
            self?.devicesChanged(list)
        }
        hid.onError = { [weak self] message in
            self?.errorMessage = message
            self?.status = "No access to HID devices"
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

    var hasUnsavedMacros: Bool { macros != savedMacros }

    func layerName(_ layer: Int) -> String {
        // Keychron's V Max keymaps use: 0 Mac, 1 Mac Fn, 2 Windows, 3 Windows Fn.
        if layerCount == 4, (0..<4).contains(layer) {
            return ["Mac", "Mac Fn", "Windows", "Win Fn"][layer]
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

    /// The keycode currently assigned to the selected key or knob direction.
    var selectedCode: UInt16? {
        switch selection {
        case .none: return nil
        case .key(let row, let col)?: return keycode(row: row, col: col)
        case .encoder(let id, let clockwise)?: return encoderCode(id: id, clockwise: clockwise)
        }
    }

    var selectionTitle: String {
        switch selection {
        case .none:
            return "Nothing selected"
        case .key(let row, let col)?:
            return "Key \(row), \(col)"
        case .encoder(let id, let clockwise)?:
            let knob = encoderCount > 1 ? "Knob \(id + 1)" : "Knob"
            return "\(knob) · \(clockwise ? "Turn Right" : "Turn Left")"
        }
    }

    /// Bytes used by the macro buffer, or nil if a macro can't be encoded.
    var macroBytesUsed: Int? {
        var used = 0
        for macro in macros {
            guard let encoded = try? MacroCodec.encode(macro) else { return nil }
            used += encoded.count + 1
        }
        return used
    }

    // MARK: - Devices

    private func devicesChanged(_ list: [HIDDeviceHandle]) {
        handles = Dictionary(list.map { ($0.info.id, $0) }, uniquingKeysWith: { first, _ in first })
        devices = list.map(\.info)

        if let connected, handles[connected.id] == nil {
            disconnect()
            status = "Keyboard disconnected"
        }
        // Until the user picks a keyboard, keep choosing the best match as interfaces appear.
        if !userChoseDevice || selectedDeviceID.map({ handles[$0] == nil }) ?? true {
            let preferred = preferredDevice()?.id
            if preferred != selectedDeviceID { selectedDeviceID = preferred }
        }
        if devices.isEmpty {
            status = "No VIA keyboard found"
        } else if connected == nil, !userDisconnected {
            scheduleAutoConnect()
        }
    }

    /// USB interfaces show up one at a time, so wait a moment for the rest before connecting to the best one.
    private func scheduleAutoConnect() {
        autoConnectTask?.cancel()
        autoConnectTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, connected == nil, !busy, !userDisconnected else { return }
            await connect()
        }
    }

    /// Selects a keyboard on the user's behalf; automatic selection stops overriding it.
    func chooseDevice(_ id: UInt64?) {
        userChoseDevice = true
        selectedDeviceID = id
    }

    /// The keyboard the loaded VIA JSON describes, else a Keychron board, else anything.
    /// Keychron's 2.4 GHz Link dongle also exposes a VIA interface, so a plain vendor match isn't enough.
    private func preferredDevice() -> HIDDeviceInfo? {
        if let definition, let vendor = definition.vendorID, let product = definition.productID,
           let match = devices.first(where: { $0.vendorID == vendor && $0.productID == product }) {
            return match
        }
        let keychron = devices.filter { $0.vendorID == 0x3434 }
        return keychron.first(where: { !$0.name.localizedCaseInsensitiveContains("link") }) ?? keychron.first ?? devices.first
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

        let succeeded = await perform("Reading \(handle.info.name)…") {
            self.protocolVersion = try await client.protocolVersion()
            self.layerCount = try await client.layerCount()
            self.selectedLayer = min(self.selectedLayer, max(0, self.layerCount - 1))
            try await self.readKeymap()
            await self.readEncoders()
            await self.readLighting()
            await self.readMacros()
        }
        if !succeeded {
            // Leave the half-read keyboard so the UI doesn't show an empty, "connected" board.
            disconnect()
            status = "Couldn't read \(handle.info.name)"
        } else if let selected = selectedDeviceID, selected != handle.info.id, handles[selected] != nil {
            // The selection changed while this keyboard was being read; switch to the new one
            // once this call has finished (a nested call would be refused while `connecting` is set).
            Task { await self.connect() }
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
        savedMacros = []
        macroBufferSize = 0
        if userInitiated {
            userDisconnected = true
            status = "Disconnected"
        }
    }

    @discardableResult
    private func perform(_ message: String, _ work: () async throws -> Void) async -> Bool {
        busy = true
        status = message
        defer { busy = false }
        do {
            try await work()
            status = "Ready"
            return true
        } catch {
            status = "Something went wrong"
            errorMessage = error.localizedDescription
            return false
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
        savedMacros = macros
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

    func revertMacros() {
        macros = savedMacros
    }

    // MARK: - Writing

    /// Writes `code` to the current selection on the current layer.
    func assign(_ code: UInt16, undoManager: UndoManager? = nil) {
        guard let selection else { return }
        assign(code, to: selection, layer: selectedLayer, undoManager: undoManager)
    }

    /// Writes `code` to a key or knob direction. The change is undoable through `undoManager` (Edit ▸ Undo).
    func assign(_ code: UInt16, to target: Selection, layer: Int, undoManager: UndoManager?) {
        guard let client, !busy else { return }
        let previous = storedCode(target, layer: layer)
        guard previous != code else { return }
        let rows = self.rows
        let cols = self.cols
        Task {
            do {
                switch target {
                case .key(let row, let col):
                    try await client.setKeycode(layer: layer, row: row, col: col, keycode: code)
                    let index = (layer * rows + row) * cols + col
                    if index < self.keymap.count { self.keymap[index] = code }
                case .encoder(let id, let clockwise):
                    try await client.setEncoderKeycode(layer: layer, id: id, clockwise: clockwise, keycode: code)
                    self.encoderCodes[EncoderSlot(layer: layer, id: id, clockwise: clockwise)] = code
                }
                self.flash = FlashTarget(layer: layer, target: target)
                self.showToast("\(self.slotName(target)) is now \(self.label(for: code).replacingOccurrences(of: "\n", with: " "))",
                               systemImage: "checkmark.circle.fill")
                if let previous, let undoManager {
                    undoManager.registerUndo(withTarget: self) { store in
                        MainActor.assumeIsolated {
                            store.selectedLayer = layer
                            store.selection = target
                            store.assign(previous, to: target, layer: layer, undoManager: undoManager)
                        }
                    }
                    undoManager.setActionName("Assign \(self.label(for: code).replacingOccurrences(of: "\n", with: " "))")
                }
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func storedCode(_ target: Selection, layer: Int) -> UInt16? {
        switch target {
        case .key(let row, let col): keycode(row: row, col: col, layer: layer)
        case .encoder(let id, let clockwise): encoderCodes[EncoderSlot(layer: layer, id: id, clockwise: clockwise)]
        }
    }

    func slotName(_ target: Selection) -> String {
        switch target {
        case .key(let row, let col): "Key \(row), \(col)"
        case .encoder(_, let clockwise): clockwise ? "Knob right" : "Knob left"
        }
    }

    /// What a key really does on the current layer: transparent keys fall through to the nearest lower layer.
    func effectiveCode(for target: Selection) -> (code: UInt16, layer: Int)? {
        var layer = selectedLayer
        while layer >= 0 {
            guard let code = storedCode(target, layer: layer) else { return nil }
            if code != Keycodes.transparent || layer == 0 { return (code, layer) }
            layer -= 1
        }
        return nil
    }

    /// The key on the current layer that sends `usage`, for "press a key to find it".
    func findKey(sending usage: UInt8) -> Selection? {
        var partial: Selection?
        for key in placedKeys {
            let target = Selection.key(row: key.row, col: key.col)
            guard let code = effectiveCode(for: target)?.code else { continue }
            if code == UInt16(usage) { return target }
            if partial == nil, let composition = KeycodeComposition(keycode: code), composition.base == usage {
                partial = target
            }
        }
        return partial
    }

    func showToast(_ message: String, systemImage: String) {
        toast = Toast(message: message, systemImage: systemImage)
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
                    self.showToast("Macros saved to the keyboard", systemImage: "checkmark.circle.fill")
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

    func loadDefinition(from url: URL) {
        do {
            let data = try Self.readFile(url)
            try applyDefinition(data, restoringChoices: false)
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

    private func applyDefinition(_ data: Data, restoringChoices: Bool) throws {
        let parsed = try KeyboardDefinition.parse(data)
        definition = parsed
        let saved = restoringChoices ? (UserDefaults.standard.array(forKey: Self.layoutChoicesKey) as? [Int]) : nil
        if let saved, saved.count == parsed.layoutOptions.count {
            layoutChoices = saved
        } else {
            layoutChoices = Array(repeating: 0, count: parsed.layoutOptions.count)
        }
        selection = nil
    }

    private func loadSavedDefinition() {
        guard let url = definitionFileURL, let data = try? Data(contentsOf: url) else { return }
        try? applyDefinition(data, restoringChoices: true)
    }

    /// Reads a file picked in a SwiftUI file dialog, which may hand back a security-scoped URL.
    private static func readFile(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    // MARK: - Backup and restore

    var backupFileName: String {
        "\(connected?.name ?? "Keyboard") keymap"
    }

    func makeBackup() -> KeymapBackupDocument? {
        guard let connected, layerCount > 0 else { return nil }
        let perLayer = rows * cols
        guard keymap.count >= layerCount * perLayer else { return nil }
        let layers = (0..<layerCount).map { layer in
            keymap[(layer * perLayer)..<((layer + 1) * perLayer)].map { Keycodes.hex($0) }
        }
        var encoders: [String: String] = [:]
        for (slot, code) in encoderCodes {
            encoders["\(slot.layer).\(slot.id).\(slot.clockwise ? "cw" : "ccw")"] = Keycodes.hex(code)
        }
        return KeymapBackupDocument(backup: KeymapBackup(
            keyboard: connected.name, vendorID: connected.vendorID, productID: connected.productID,
            rows: rows, cols: cols, layers: layers, encoders: encoders))
    }

    func backupExported(_ result: Result<URL, Error>) {
        switch result {
        case .success:
            status = "Backup saved"
            showToast("Keymap backup saved", systemImage: "externaldrive.fill.badge.checkmark")
        case .failure(let error): errorMessage = error.localizedDescription
        }
    }

    func restoreBackup(from url: URL) {
        guard let client else { return }
        do {
            let backup = try JSONDecoder().decode(KeymapBackup.self, from: Self.readFile(url))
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
                    for (slot, code) in encoders {
                        try await client.setEncoderKeycode(layer: slot.layer, id: slot.id, clockwise: slot.clockwise, keycode: code)
                    }
                    try await self.readKeymap()
                    await self.readEncoders()
                    self.showToast("Backup restored", systemImage: "checkmark.circle.fill")
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
