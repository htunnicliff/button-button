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

/// Where a keyboard's layout definition came from.
enum DefinitionSource: Equatable {
    /// A VIA JSON the person loaded.
    case file
    /// Downloaded from VIA's keyboard library.
    case viaLibrary
    /// Read from the keyboard's own firmware (Vial).
    case firmware

    var tag: String {
        switch self {
        case .file: "file"
        case .viaLibrary: "via"
        case .firmware: "firmware"
        }
    }

    init(tag: String?) {
        switch tag {
        case "via": self = .viaLibrary
        case "firmware": self = .firmware
        default: self = .file
        }
    }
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
    /// Manufacturer extras the firmware offers beyond VIA, if any.
    private(set) var vendor: (any VendorExtension)?
    /// Set when the firmware is Vial: its extra features and their current values.
    var vial: VialState?
    /// Shows the "hold these keys to unlock" sheet.
    var isUnlockSheetPresented = false
    /// Polls left until unlocked, and how many there were when unlocking started.
    var unlockProgress: (remaining: Int, total: Int)?
    @ObservationIgnored var actionAfterUnlock: (() -> Void)?
    private(set) var protocolVersion: Int?

    // MARK: Keymap

    private(set) var layerCount = 0
    private(set) var keymap: [UInt16] = []
    var selectedLayer = 0
    var selection: Selection?
    private(set) var definition: KeyboardDefinition?
    private(set) var layoutChoices: [Int] = []
    /// Where the current definition came from, for the sidebar.
    private(set) var definitionSource: DefinitionSource?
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

    private(set) var status = String(localized: "Looking for keyboards…")
    private(set) var busy = false
    var errorMessage: String?
    var fileDialog: FileDialog?
    var isExportingBackup = false
    var isConfirmingReset = false
    var toast: Toast?
    /// The slot written most recently, so the canvas can briefly highlight it.
    private(set) var flash: FlashTarget?

    // MARK: Private state

    @ObservationIgnored private let hid: HIDManager?
    @ObservationIgnored private var handles: [UInt64: HIDDeviceHandle] = [:]
    @ObservationIgnored private(set) var client: VIAClient?
    @ObservationIgnored private var userDisconnected = false
    @ObservationIgnored private var connecting = false
    @ObservationIgnored private var userChoseDevice = false
    @ObservationIgnored private var autoConnectTask: Task<Void, Never>?

    @ObservationIgnored private let library: DefinitionLibrary

    /// - Parameters:
    ///   - library: Where layouts are remembered.
    ///   - watchesDevices: Whether to look for real keyboards (tests connect to simulated ones instead).
    init(library: DefinitionLibrary = .standard, watchesDevices: Bool = true) {
        self.library = library
        self.hid = watchesDevices ? HIDManager() : nil
        hid?.onDevicesChanged = { [weak self] list in
            self?.devicesChanged(list)
        }
        hid?.onError = { [weak self] message in
            self?.errorMessage = message
            self?.status = String(localized: "No access to HID devices")
        }
        library.migrateLegacyDefinition()
        hid?.start()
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
                keys.append(
                    PlacedKey(
                        id: row * gridCols + col, row: row, col: col, w: 1, h: 1, r: 0,
                        cx: Double(col) + 0.5, cy: Double(row) + 0.5))
            }
        }
        return keys
    }

    var paletteCategories: [KeycodeCategory] {
        Keycodes.categories(
            layers: layerCount, macroCount: macros.count, custom: customKeycodes,
            tapDanceCount: tapDanceCount, dialect: keycodeDialect)
    }

    /// Controls to ask the keyboard about: the definition's menus, or (without menus) every stock VIA menu.
    private var lightingCandidates: [MenuControl] {
        if let definition {
            guard definition.hasLighting else { return [] }
            if !definition.menuControls.isEmpty { return definition.menuControls }
        }
        return MenuParser.probeOrder.flatMap { MenuParser.builtin(named: $0) }
    }

    /// Lighting controls the keyboard answered, minus those hidden by their `showIf` condition.
    var lightingControls: [MenuControl] {
        let values = lightingIntValues
        return lightingCandidates.filter { control in
            guard lightingValues[control.id] != nil else { return false }
            guard let condition = control.showIf else { return true }
            return ShowIfCondition.evaluate(condition, values: values)
        }
    }

    /// Current values by menu identifier, for `showIf` conditions.
    private var lightingIntValues: [String: Int] {
        var values: [String: Int] = [:]
        for control in lightingCandidates where !control.identifier.isEmpty {
            guard let bytes = lightingValues[control.id], let first = bytes.first else { continue }
            values[control.identifier] = control.byteCount == 2 && bytes.count >= 2 ? Int(first) << 8 | Int(bytes[1]) : Int(first)
        }
        return values
    }

    /// False when the definition says there is no lighting, so the section can be hidden.
    var mayHaveLighting: Bool { definition?.hasLighting ?? true }

    var lightingSections: [String] {
        var seen = Set<String>()
        return lightingControls.map(\.section).filter { seen.insert($0).inserted }
    }

    var warning: String? {
        if let version = protocolVersion, version < 12 {
            return
                "This keyboard's firmware is older (VIA protocol \(version)) and numbers most special keys differently. ButtonButton only shows and assigns keys it can read safely: letters, numbers, modifiers, modifier combos and layer-taps. Others appear as hex codes."
        }
        guard let connected else { return nil }
        guard let definition else {
            return
                "Showing a plain grid because ButtonButton has no layout for this keyboard. Load its VIA JSON (usually on the maker's website) to see the real layout."
        }
        if let vendor = definition.vendorID, let product = definition.productID,
            vendor != connected.vendorID || product != connected.productID
        {
            return String(
                format: String(
                    localized:
                        "The loaded layout is for %04lX:%04lX, but the connected keyboard is %@. Load the JSON that matches your board."),
                vendor, product, connected.vidPid)
        }
        return nil
    }

    var hasUnsavedMacros: Bool { macros != savedMacros }

    /// The keycode numbering the connected firmware uses.
    var keycodeDialect: Keycodes.Dialect {
        // Vial firmware reports VIA protocol 9 but has used QMK's current keycodes since Vial protocol 6.
        if let vial { return vial.protocolVersion >= 6 ? .current : .legacy }
        return Keycodes.Dialect(protocolVersion: protocolVersion)
    }

    /// How the firmware stores macro delays.
    var macroFormat: MacroCodec.Format { vial == nil ? .via : .vial }

    /// Tap dance slots the firmware offers (Vial only; zero on VIA).
    var tapDanceCount: Int { vial?.tapDances.count ?? 0 }

    func layerName(_ layer: Int) -> String {
        // Keychron's QMK keymaps use: 0 Mac, 1 Mac Fn, 2 Windows, 3 Windows Fn.
        let name: String
        if connected?.vendorID == 0x3434, layerCount == 4, (0..<4).contains(layer) {
            name =
                [String(localized: "Mac"), String(localized: "Mac Fn"), String(localized: "Windows"), String(localized: "Win Fn")][layer]
        } else {
            name = String(localized: "Layer \(layer)")
        }
        // Mark the base layer the keyboard is on (e.g. its Mac/Windows switch), when the firmware says.
        return vendor?.activeBaseLayer == layer ? "\(name) •" : name
    }

    func label(for code: UInt16) -> String {
        Keycodes.label(for: code, custom: customKeycodes, dialect: keycodeDialect)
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
            return String(localized: "Nothing selected")
        case .key(let row, let col)?:
            return String(localized: "Key \(row), \(col)")
        case .encoder(let id, let clockwise)?:
            let knob = encoderCount > 1 ? String(localized: "Knob \(id + 1)") : String(localized: "Knob")
            let direction = clockwise ? String(localized: "Turn Right") : String(localized: "Turn Left")
            return "\(knob) · \(direction)"
        }
    }

    /// Bytes used by the macro buffer, or nil if a macro can't be encoded.
    var macroBytesUsed: Int? {
        var used = 0
        for macro in macros {
            guard let encoded = try? MacroCodec.encode(macro, format: macroFormat) else { return nil }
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
            status = String(localized: "Keyboard disconnected")
        }
        // Until the user picks a keyboard, keep choosing the best match as interfaces appear.
        if !userChoseDevice || selectedDeviceID.map({ handles[$0] == nil }) ?? true {
            let preferred = preferredDevice()?.id
            if preferred != selectedDeviceID { selectedDeviceID = preferred }
        }
        if devices.isEmpty {
            status = String(localized: "No VIA keyboard found")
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

    /// A keyboard ButtonButton has a layout for, else a keyboard that isn't a wireless receiver, else anything.
    /// Wireless receivers (such as Keychron's Link dongle) expose a VIA interface too but rarely answer it.
    private func preferredDevice() -> HIDDeviceInfo? {
        if let known = devices.first(where: { library.contains(vendorID: $0.vendorID, productID: $0.productID) }) {
            return known
        }
        let receiverWords = ["link", "receiver", "dongle", "2.4g"]
        let keyboards = devices.filter { device in
            !receiverWords.contains { device.name.localizedCaseInsensitiveContains($0) }
        }
        return keyboards.first ?? devices.first
    }

    func connect() async {
        guard !connecting, let id = selectedDeviceID, let handle = handles[id] else { return }
        await connect(to: handle, info: handle.info)
    }

    /// Connects to any VIA transport: a real keyboard, or a simulated one in tests.
    func connect(to transport: any VIATransport, info: HIDDeviceInfo, lookUpLayouts: Bool? = nil) async {
        guard !connecting else { return }
        connecting = true
        defer { connecting = false }
        disconnect()
        let client = VIAClient(transport: transport)
        self.client = client
        connected = info
        userDisconnected = false

        let vialVersion = await VialClient(client: client).protocolVersion()
        if let vialVersion {
            vial = VialState(protocolVersion: vialVersion)
            Log.extensions.info("Vial firmware detected (protocol \(vialVersion, privacy: .public))")
        }

        loadStoredDefinition(for: info)
        if definition == nil, vialVersion != nil {
            await loadDefinitionFromFirmware()
        }
        if definition == nil, lookUpLayouts ?? downloadsLayouts {
            await lookUpDefinitionInVIALibrary()
        }

        Log.keyboard.info("Connecting to \(info.displayName, privacy: .public) (\(info.vidPid, privacy: .public))")
        let succeeded = await perform("Reading \(info.name)…") {
            self.protocolVersion = try await client.protocolVersion()
            self.layerCount = try await client.layerCount()
            self.vendor = await VendorExtensions.detect(client: client, store: self)
            await self.readLayoutOptions()
            self.selectedLayer = min(self.selectedLayer, max(0, self.layerCount - 1))
            try await self.readKeymap()
            await self.readEncoders()
            await self.readLighting()
            await self.readMacros()
            await self.readVial()
        }
        if succeeded {
            Log.keyboard.info(
                "Connected: VIA protocol \(self.protocolVersion ?? 0, privacy: .public), \(self.layerCount, privacy: .public) layers, \(self.rows, privacy: .public)×\(self.cols, privacy: .public) matrix, layout \(self.definition?.name ?? "none", privacy: .public)"
            )
        }
        if !succeeded {
            Log.keyboard.error("Couldn't read \(info.displayName, privacy: .public)")
            // Leave the half-read keyboard so the UI doesn't show an empty, "connected" board.
            disconnect()
            status = String(localized: "Couldn't read \(info.name)")
        } else if let selected = selectedDeviceID, selected != info.id, handles[selected] != nil {
            // The selection changed while this keyboard was being read; switch to the new one
            // once this call has finished (a nested call would be refused while `connecting` is set).
            Task { await self.connect() }
        }
    }

    func disconnect(userInitiated: Bool = false) {
        client = nil
        vendor = nil
        vial = nil
        isUnlockSheetPresented = false
        unlockProgress = nil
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
            status = String(localized: "Disconnected")
        }
    }

    @discardableResult
    func perform(_ message: String, _ work: () async throws -> Void) async -> Bool {
        busy = true
        status = message
        defer { busy = false }
        do {
            try await work()
            status = String(localized: "Ready")
            return true
        } catch {
            Log.keyboard.error("\(message, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            status = String(localized: "Something went wrong")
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
                            try await encoderKeycode(client, layer: layer, id: id, clockwise: clockwise)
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

    /// Vial firmware has its own knob commands; VIA firmware uses VIA's.
    private func encoderKeycode(_ client: VIAClient, layer: Int, id: Int, clockwise: Bool) async throws -> UInt16 {
        if vial != nil {
            let pair = try await VialClient(client: client).encoder(layer: layer, id: id)
            return clockwise ? pair.clockwise : pair.counterclockwise
        }
        return try await client.encoderKeycode(layer: layer, id: id, clockwise: clockwise)
    }

    private func setEncoderKeycode(_ client: VIAClient, layer: Int, id: Int, clockwise: Bool, keycode: UInt16) async throws {
        if vial != nil {
            try await VialClient(client: client).setEncoder(layer: layer, id: id, clockwise: clockwise, keycode: keycode)
        } else {
            try await client.setEncoderKeycode(layer: layer, id: id, clockwise: clockwise, keycode: keycode)
        }
    }

    private func readLighting() async {
        guard let client else { return }
        var values: [String: [UInt8]] = [:]
        for control in lightingCandidates {
            if let value = try? await client.customGet(
                channel: control.channel, valueID: control.valueID,
                extra: control.extra, length: control.byteCount)
            {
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
            let format = macroFormat
            macros = MacroCodec.split(buffer, count: count, format: format).map { MacroCodec.decode($0, format: format) }
        } catch {
            macros = []
            macroBufferSize = 0
        }
        savedMacros = macros
    }

    func reloadAll() async {
        guard client != nil else { return }
        await perform("Reloading…") {
            await self.vendor?.refresh()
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
                    try await self.setEncoderKeycode(client, layer: layer, id: id, clockwise: clockwise, keycode: code)
                    self.encoderCodes[EncoderSlot(layer: layer, id: id, clockwise: clockwise)] = code
                }
                self.flash = FlashTarget(layer: layer, target: target)
                self.showToast(
                    "\(self.slotName(target)) is now \(self.label(for: code).replacingOccurrences(of: "\n", with: " "))",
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
        case .key(let row, let col): String(localized: "Key \(row), \(col)")
        case .encoder(_, let clockwise): clockwise ? String(localized: "Knob right") : String(localized: "Knob left")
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
        // Vial refuses macro changes until the keyboard is unlocked.
        if let vial, !vial.isUnlocked {
            requestUnlock { [weak self] in self?.saveMacros() }
            return
        }
        do {
            let buffer = try MacroCodec.buildBuffer(macros, size: macroBufferSize, format: macroFormat)
            Task {
                await self.perform("Saving macros…") {
                    try await client.writeMacroBuffer(buffer)
                    await self.readMacros()
                    self.showToast(String(localized: "Macros saved to the keyboard"), systemImage: "checkmark.circle.fill")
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

    /// Loads the layout ButtonButton remembers for a keyboard, if any.
    private func loadStoredDefinition(for device: HIDDeviceInfo) {
        guard let data = library.load(vendorID: device.vendorID, productID: device.productID),
            let parsed = try? KeyboardDefinition.parse(data)
        else {
            definition = nil
            definitionSource = nil
            layoutChoices = []
            return
        }
        let source = DefinitionSource(tag: library.source(vendorID: device.vendorID, productID: device.productID))
        Log.layouts.info("Using saved layout \(parsed.name, privacy: .public) for \(device.vidPid, privacy: .public)")
        apply(parsed, source: source)
    }

    /// Whether to look up unknown keyboards in VIA's library (Settings ▸ Download layouts from VIA).
    private var downloadsLayouts: Bool {
        UserDefaults.standard.object(forKey: SettingsKey.downloadLayoutsFromVIA) as? Bool ?? true
    }

    private(set) var isLookingUpLayout = false

    /// Downloads the keyboard's layout from VIA's library and remembers it. Returns whether one was found.
    @discardableResult
    func lookUpDefinitionInVIALibrary(userInitiated: Bool = false) async -> Bool {
        guard let device = connected, !isLookingUpLayout else { return false }
        isLookingUpLayout = true
        defer { isLookingUpLayout = false }
        let previousStatus = status
        status = String(localized: "Looking up \(device.name) in VIA's library…")
        do {
            let data = try await VIALibrary.definition(vendorID: device.vendorID, productID: device.productID)
            let parsed = try KeyboardDefinition.parse(data)
            Log.layouts.info("Downloaded \(parsed.name, privacy: .public) from VIA's library")
            try library.save(data, vendorID: device.vendorID, productID: device.productID)
            library.setSource(DefinitionSource.viaLibrary.tag, vendorID: device.vendorID, productID: device.productID)
            guard connected?.id == device.id else { return false }
            apply(parsed, source: .viaLibrary)
            status = previousStatus
            showToast(String(localized: "Found \(parsed.name) in VIA's library"), systemImage: "arrow.down.circle.fill")
            return true
        } catch {
            status = previousStatus
            Log.layouts.info("VIA library lookup for \(device.vidPid, privacy: .public): \(error.localizedDescription, privacy: .public)")
            if userInitiated { errorMessage = error.localizedDescription }
            return false
        }
    }

    /// Uses a VIA JSON the person picked. It is remembered for the keyboard it describes
    /// (or, if it names none, for the connected keyboard).
    func loadDefinition(from url: URL) {
        do {
            let data = try Self.readFile(url)
            let parsed = try KeyboardDefinition.parse(data)
            if let vendor = parsed.vendorID ?? connected?.vendorID, let product = parsed.productID ?? connected?.productID {
                try library.save(data, vendorID: vendor, productID: product)
                library.setSource(DefinitionSource.file.tag, vendorID: vendor, productID: product)
            }
            apply(parsed, source: .file)
            if client != nil {
                Task {
                    await self.readLayoutOptions()
                    await self.reloadAll()
                }
            }
        } catch {
            errorMessage = String(localized: "Couldn't use that file: \(error.localizedDescription)")
        }
    }

    func clearDefinition() {
        if let connected {
            library.remove(vendorID: connected.vendorID, productID: connected.productID)
        }
        if let vendor = definition?.vendorID, let product = definition?.productID {
            library.remove(vendorID: vendor, productID: product)
        }
        definition = nil
        definitionSource = nil
        layoutChoices = []
        selection = nil
        if client != nil { Task { await self.reloadAll() } }
    }

    func applyDefinition(_ parsed: KeyboardDefinition, source: DefinitionSource) {
        apply(parsed, source: source)
    }

    var definitionLibrary: DefinitionLibrary { library }

    private func apply(_ parsed: KeyboardDefinition, source: DefinitionSource) {
        definition = parsed
        definitionSource = source
        layoutChoices = savedLayoutChoices(for: parsed) ?? Array(repeating: 0, count: parsed.layoutOptions.count)
        selection = nil
    }

    // MARK: - Layout options

    private var layoutChoicesKey: String? {
        connected.map { SettingsKey.layoutChoices(keyboard: DefinitionLibrary.key(vendorID: $0.vendorID, productID: $0.productID)) }
    }

    private func savedLayoutChoices(for definition: KeyboardDefinition) -> [Int]? {
        guard let key = layoutChoicesKey,
            let saved = UserDefaults.standard.array(forKey: key) as? [Int],
            saved.count == definition.layoutOptions.count
        else { return nil }
        return saved
    }

    /// Reads the layout options the keyboard stores (VIA keeps them on the board, so they follow it between computers).
    private func readLayoutOptions() async {
        guard let client, let definition, !definition.layoutOptions.isEmpty,
            let packed = try? await client.layoutOptions()
        else { return }
        let counts = definition.layoutOptions.map(\.choices.count)
        let choices = LayoutOptionPacking.unpack(packed, counts: counts)
        if zip(choices, counts).allSatisfy({ $0 < $1 }) {
            layoutChoices = choices
        }
    }

    /// Changes one layout option, remembers it, and stores it on the keyboard.
    func setLayoutChoice(_ choice: Int, forOption option: Int) {
        guard option < layoutChoices.count, let definition else { return }
        layoutChoices[option] = choice
        if let key = layoutChoicesKey { UserDefaults.standard.set(layoutChoices, forKey: key) }
        guard let client else { return }
        let packed = LayoutOptionPacking.pack(layoutChoices, counts: definition.layoutOptions.map(\.choices.count))
        Task {
            do {
                try await client.setLayoutOptions(packed)
            } catch {
                self.status = String(localized: "The keyboard didn't store the layout option")
            }
        }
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
        return KeymapBackupDocument(
            backup: KeymapBackup(
                keyboard: connected.name, vendorID: connected.vendorID, productID: connected.productID,
                rows: rows, cols: cols, layers: layers, encoders: encoders))
    }

    func backupExported(_ result: Result<URL, Error>) {
        switch result {
        case .success:
            status = String(localized: "Backup saved")
            showToast(String(localized: "Keymap backup saved"), systemImage: "externaldrive.fill.badge.checkmark")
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
                    let code = Keycodes.parseKeycode(value)
                else { continue }
                encoderWrites.append((EncoderSlot(layer: layer, id: id, clockwise: parts[2] == "cw"), code))
            }
            let keycodes = codes
            let encoders = encoderWrites
            Task {
                await self.perform("Restoring backup…") {
                    try await client.writeKeymap(keycodes)
                    for (slot, code) in encoders {
                        try await self.setEncoderKeycode(client, layer: slot.layer, id: slot.id, clockwise: slot.clockwise, keycode: code)
                    }
                    try await self.readKeymap()
                    await self.readEncoders()
                    self.showToast(String(localized: "Backup restored"), systemImage: "checkmark.circle.fill")
                }
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
