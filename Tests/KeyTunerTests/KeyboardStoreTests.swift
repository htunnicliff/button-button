import XCTest
@testable import KeyTuner

/// Whole-flow tests against a simulated keyboard.
@MainActor
final class KeyboardStoreTests: XCTestCase {
    private var directory: URL!
    private var library: DefinitionLibrary!
    private let info = HIDDeviceInfo(id: 1, name: "Sim", manufacturer: "Test", vendorID: 0xFEED, productID: 0x0001)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        library = DefinitionLibrary(directory: directory.appendingPathComponent("Definitions"))
        UserDefaults.standard.removeObject(forKey: SettingsKey.layoutChoices(keyboard: "FEED-0001"))
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
        UserDefaults.standard.removeObject(forKey: SettingsKey.layoutChoices(keyboard: "FEED-0001"))
    }

    private func saveDefinition(_ json: String) throws {
        try library.save(Data(json.utf8), vendorID: 0xFEED, productID: 0x0001)
    }

    private let twoByThree = """
    {"name": "Sim", "vendorId": "0xFEED", "productId": "0x0001", "matrix": {"rows": 2, "cols": 3},
     "layouts": {"labels": [["Bottom", "A", "B", "C"]],
                 "keymap": [["0,0", "0,1", "0,2"], ["1,0\\n\\n\\n0,0", "1,1\\n\\n\\n0,1", "1,2\\n\\n\\n0,2"]]}}
    """

    private func connectedStore(_ keyboard: SimulatedKeyboard) async -> KeyboardStore {
        let store = KeyboardStore(library: library, watchesDevices: false)
        await store.connect(to: keyboard, info: info, lookUpLayouts: false)
        return store
    }

    /// Waits for work started in an unstructured task (writes are fire-and-forget from the UI).
    private func eventually(_ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition never became true", file: file, line: line)
    }

    func testConnectReadsTheKeyboard() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        XCTAssertTrue(store.isConnected)
        XCTAssertEqual(store.layerCount, 2)
        XCTAssertEqual(store.protocolVersion, 12)
        XCTAssertEqual(store.keycode(row: 1, col: 2, layer: 1), keyboard.code(layer: 1, row: 1, col: 2))
        XCTAssertEqual(store.definitionSource, .file)
        XCTAssertEqual(store.encoderCount, 1, "no knob declared, but the keyboard answers one")
    }

    func testAssignWritesAndUndoRestores() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        let undo = UndoManager()
        let before = keyboard.code(layer: 0, row: 0, col: 1)
        store.selection = .key(row: 0, col: 1)
        store.assign(0x0029, undoManager: undo)
        await eventually { keyboard.code(layer: 0, row: 0, col: 1) == 0x0029 }
        XCTAssertEqual(store.keycode(row: 0, col: 1), 0x0029)
        XCTAssertTrue(undo.canUndo)
        undo.undo()
        await eventually { keyboard.code(layer: 0, row: 0, col: 1) == before }
        XCTAssertEqual(store.keycode(row: 0, col: 1), before)
    }

    func testLayoutOptionsLiveOnTheKeyboard() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        keyboard.layoutOptions = 2 // "C"
        let store = await connectedStore(keyboard)
        XCTAssertEqual(store.layoutChoices, [2])
        store.setLayoutChoice(1, forOption: 0)
        await eventually { keyboard.layoutOptions == 1 }
    }

    func testLightingShowsOnlyWhatTheKeyboardAnswers() async throws {
        try saveDefinition(twoByThree) // no menus: KeyTuner probes the stock ones
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        XCTAssertEqual(Set(store.lightingControls.map(\.channel)), [3])
        XCTAssertTrue(store.lightingControls.contains { $0.label == "Effect Speed" })

        // Effect 0 (off) hides speed and colour, as VIA's menus specify.
        let effect = try XCTUnwrap(store.lightingControls.first { $0.identifier == "id_qmk_rgb_matrix_effect" })
        store.updateLighting(effect, [0], send: true)
        XCTAssertFalse(store.lightingControls.contains { $0.label == "Effect Speed" })
        await eventually { keyboard.customValues["3.2"] == [0] && keyboard.saves.contains(3) }
    }

    func testNoLightingDefinitionHidesTheSection() async throws {
        try saveDefinition(twoByThree.replacingOccurrences(of: #""matrix""#, with: #""lighting": "none", "matrix""#))
        let store = await connectedStore(SimulatedKeyboard())
        XCTAssertFalse(store.mayHaveLighting)
        XCTAssertTrue(store.lightingControls.isEmpty)
    }

    func testMacrosRoundTrip() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        XCTAssertEqual(store.macros.count, 4)
        store.macros[1] = "hi{tap Enter}"
        XCTAssertTrue(store.hasUnsavedMacros)
        store.saveMacros()
        await eventually { !store.hasUnsavedMacros && store.macros[1] == "hi{tap Enter}" }
        XCTAssertEqual(Array(keyboard.macroBuffer.prefix(7)), [0x00, 0x68, 0x69, 0x01, 0x01, 0x28, 0x00])
    }

    func testBackupRestores() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        let backup = try XCTUnwrap(store.makeBackup()).backup

        keyboard.keymap = keyboard.keymap.map { _ in 0x0000 }
        let file = directory.appendingPathComponent("backup.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(backup).write(to: file)
        store.restoreBackup(from: file)
        await eventually { keyboard.code(layer: 1, row: 1, col: 2) != 0x0000 }
        XCTAssertEqual(store.keycode(row: 1, col: 2, layer: 1), keyboard.code(layer: 1, row: 1, col: 2))
    }

    func testOlderFirmwareUsesTheSafeDialect() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        keyboard.protocolVersion = 9
        let store = await connectedStore(keyboard)
        XCTAssertEqual(store.keycodeDialect, .legacy)
        XCTAssertNotNil(store.warning)
        XCTAssertFalse(store.paletteCategories.map(\.name).contains("Macros"))
    }

    func testKeychronExtrasAreDetectedByAskingTheFirmware() async throws {
        try saveDefinition(twoByThree)
        let plain = await connectedStore(SimulatedKeyboard())
        XCTAssertNil(plain.vendor, "VIA firmware without Keychron's commands has no extension")

        let keyboard = SimulatedKeyboard(layers: 4)
        keyboard.keychronFirmware = "v1.1.2 2026-04-16-16:27:39"
        let store = await connectedStore(keyboard)
        let keychron = try XCTUnwrap(store.vendor as? KeychronExtension)
        XCTAssertEqual(keychron.details.first?.value, "v1.1.2")
        XCTAssertTrue(keychron.capabilities.contains("Per-key RGB"))
        XCTAssertEqual(keychron.activeBaseLayer, 2)
        XCTAssertTrue(store.layerName(2).hasSuffix("•"))
        XCTAssertEqual(keychron.debounceMode, 4)

        try await keychron.setDebounce(mode: 2, time: 8)
        XCTAssertEqual(keyboard.keychronDebounce.mode, 2)
        XCTAssertEqual(keyboard.keychronDebounce.time, 8)
    }

    func testPlainGridWithoutALayout() async throws {
        let store = await connectedStore(SimulatedKeyboard(rows: 6, cols: 16))
        XCTAssertNil(store.definition)
        XCTAssertEqual(store.placedKeys.count, 6 * 16)
        XCTAssertNotNil(store.warning)
    }
}
