import Foundation
import Testing

@testable import ButtonButton

/// Whole-flow tests against a simulated keyboard. Serialized: they share a UserDefaults key.
@MainActor
@Suite(.serialized)
final class KeyboardStoreTests {
    private let directory: URL
    private let library: DefinitionLibrary
    private let info = HIDDeviceInfo(id: 1, name: "Sim", manufacturer: "Test", vendorID: 0xFEED, productID: 0x0001)

    init() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        library = DefinitionLibrary(directory: directory.appendingPathComponent("Definitions"))
        UserDefaults.standard.removeObject(forKey: SettingsKey.layoutChoices(keyboard: "FEED-0001"))
    }

    deinit {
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
    private func eventually(_ condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
        for _ in 0..<200 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Condition never became true", sourceLocation: sourceLocation)
    }

    @Test func connectReadsTheKeyboard() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        #expect(store.isConnected)
        #expect(store.layerCount == 2)
        #expect(store.protocolVersion == 12)
        #expect(store.keycode(row: 1, col: 2, layer: 1) == keyboard.code(layer: 1, row: 1, col: 2))
        #expect(store.definitionSource == .file)
        #expect(store.encoderCount == 1, "no knob declared, but the keyboard answers one")
    }

    @Test func assignWritesAndUndoRestores() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        let undo = UndoManager()
        let before = keyboard.code(layer: 0, row: 0, col: 1)
        store.selection = .key(row: 0, col: 1)
        store.assign(0x0029, undoManager: undo)
        await eventually { keyboard.code(layer: 0, row: 0, col: 1) == 0x0029 }
        #expect(store.keycode(row: 0, col: 1) == 0x0029)
        #expect(undo.canUndo)
        undo.undo()
        await eventually { keyboard.code(layer: 0, row: 0, col: 1) == before }
        #expect(store.keycode(row: 0, col: 1) == before)
    }

    @Test func layoutOptionsLiveOnTheKeyboard() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        keyboard.layoutOptions = 2  // "C"
        let store = await connectedStore(keyboard)
        #expect(store.layoutChoices == [2])
        store.setLayoutChoice(1, forOption: 0)
        await eventually { keyboard.layoutOptions == 1 }
    }

    @Test func lightingShowsOnlyWhatTheKeyboardAnswers() async throws {
        try saveDefinition(twoByThree)  // no menus: ButtonButton probes the stock ones
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        #expect(Set(store.lightingControls.map(\.channel)) == [3])
        #expect(store.lightingControls.contains { $0.label == "Effect Speed" })

        // Effect 0 (off) hides speed and colour, as VIA's menus specify.
        let effect = try #require(store.lightingControls.first { $0.identifier == "id_qmk_rgb_matrix_effect" })
        store.updateLighting(effect, [0], send: true)
        #expect(!(store.lightingControls.contains { $0.label == "Effect Speed" }))
        await eventually { keyboard.customValues["3.2"] == [0] && keyboard.saves.contains(3) }
    }

    @Test func noLightingDefinitionHidesTheSection() async throws {
        try saveDefinition(twoByThree.replacingOccurrences(of: #""matrix""#, with: #""lighting": "none", "matrix""#))
        let store = await connectedStore(SimulatedKeyboard())
        #expect(!store.mayHaveLighting)
        #expect(store.lightingControls.isEmpty)
    }

    @Test func macrosRoundTrip() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        #expect(store.macros.count == 4)
        store.macros[1] = "hi{tap Enter}"
        #expect(store.hasUnsavedMacros)
        store.saveMacros()
        await eventually { !store.hasUnsavedMacros && store.macros[1] == "hi{tap Enter}" }
        #expect(Array(keyboard.macroBuffer.prefix(7)) == [0x00, 0x68, 0x69, 0x01, 0x01, 0x28, 0x00])
    }

    @Test func backupRestores() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        let store = await connectedStore(keyboard)
        let backup = try #require(store.makeBackup()).backup

        keyboard.keymap = keyboard.keymap.map { _ in 0x0000 }
        let file = directory.appendingPathComponent("backup.json")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(backup).write(to: file)
        store.restoreBackup(from: file)
        await eventually { keyboard.code(layer: 1, row: 1, col: 2) != 0x0000 }
        #expect(store.keycode(row: 1, col: 2, layer: 1) == keyboard.code(layer: 1, row: 1, col: 2))
    }

    @Test func olderFirmwareUsesTheSafeDialect() async throws {
        try saveDefinition(twoByThree)
        let keyboard = SimulatedKeyboard()
        keyboard.protocolVersion = 9
        let store = await connectedStore(keyboard)
        #expect(store.keycodeDialect == .legacy)
        #expect(store.warning != nil)
        #expect(!store.paletteCategories.map(\.name).contains("Macros"))
    }

    @Test func keychronExtrasAreDetectedByAskingTheFirmware() async throws {
        try saveDefinition(twoByThree)
        let plain = await connectedStore(SimulatedKeyboard())
        #expect(plain.vendor == nil, "VIA firmware without Keychron's commands has no extension")

        let keyboard = SimulatedKeyboard(layers: 4)
        keyboard.keychronFirmware = "v1.1.2 2026-04-16-16:27:39"
        let store = await connectedStore(keyboard)
        let keychron = try #require(store.vendor as? KeychronExtension)
        #expect((keychron.details.first?.value) == "v1.1.2")
        #expect(keychron.capabilities.contains("Per-key RGB"))
        #expect(keychron.activeBaseLayer == 2)
        #expect(store.layerName(2).hasSuffix("•"))
        #expect(keychron.debounceMode == 4)

        try await keychron.setDebounce(mode: 2, time: 8)
        #expect(keyboard.keychronDebounce.mode == 2)
        #expect(keyboard.keychronDebounce.time == 8)
    }

    @Test func plainGridWithoutALayout() async throws {
        let store = await connectedStore(SimulatedKeyboard(rows: 6, cols: 16))
        #expect(store.definition == nil)
        #expect(store.placedKeys.count == (6 * 16))
        #expect(store.warning != nil)
    }
}
