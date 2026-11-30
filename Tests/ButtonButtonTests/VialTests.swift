import Foundation
import Testing

@testable import ButtonButton

@MainActor
final class VialTests {
    /// A layout compressed by Python's lzma module, the way vial-qmk builds compress keyboard definitions.
    private let pythonXZ = Data(
        base64Encoded:
            "/Td6WFoAAATm1rRGAgAhARYAAAB0L+Wj4ABuAF1dAD2IicZUNsMXT+Tn68zRx861B7UijWcf3PokJZljIs397pbtgGYJ6jHbWwwMWuUPTeG7Dwkv3uBoEVy2vu7fLDXzV1t5bbM/K9GklgmVbkKuNP4Zmoc+xJwc7IciAAAAAADxdNOVDh/TPwABeW9dC3YDH7bzfQEAAAAABFla"
    )!

    private let directory: URL
    private let library: DefinitionLibrary
    private let info = HIDDeviceInfo(id: 9, name: "Vial Sim", manufacturer: "Test", vendorID: 0x5649, productID: 0x0007)

    init() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        library = DefinitionLibrary(directory: directory.appendingPathComponent("Definitions"))
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    private func vialKeyboard() -> SimulatedKeyboard {
        let keyboard = SimulatedKeyboard()
        keyboard.vialDefinition = pythonXZ
        keyboard.tapDances[1] = [0x04, 0, 0x05, 0, 0, 0, 0, 0, 0xC8, 0]
        return keyboard
    }

    private func connect(_ keyboard: SimulatedKeyboard) async -> KeyboardStore {
        let store = KeyboardStore(library: library, watchesDevices: false)
        await store.connect(to: keyboard, info: info, lookUpLayouts: false)
        return store
    }

    private func eventually(_ condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
        for _ in 0..<300 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        Issue.record("Condition never became true", sourceLocation: sourceLocation)
    }

    @Test func appleDecompressesVialsXZ() throws {
        let json = try (pythonXZ as NSData).decompressed(using: .lzma) as Data
        #expect((try KeyboardDefinition.parse(json).name) == ("Vial Sim"))
    }

    @Test func connectReadsTheLayoutFromFirmware() async throws {
        let keyboard = vialKeyboard()
        let store = await connect(keyboard)
        #expect((store.definition?.name) == ("Vial Sim"))
        #expect(store.definitionSource == .firmware)
        #expect(library.contains(vendorID: 0x5649, productID: 0x0007), "remembered for next time")
        #expect((store.vial?.protocolVersion) == 6)
        #expect(store.keycodeDialect == .current, "Vial reports VIA 9 but uses current keycodes")
        #expect(store.macroFormat == .vial)
        #expect((store.vial?.tapDances.count) == 4)
        #expect((store.vial?.tapDances[1].onTap) == 0x0004)
        #expect((store.vial?.tapDances[1].tappingTerm) == 200)
        #expect((store.vial?.settings.map(\.id).sorted()) == [6, 7, 22])
        #expect((store.vial?.settingValues[6]) == 5000)
        #expect(store.paletteCategories.map(\.name).contains("Tap Dance"))
        #expect(store.encoderCode(id: 0, clockwise: true) == 0x00A9, "knobs read through Vial's commands")
    }

    @Test func editsReachTheKeyboard() async throws {
        let keyboard = vialKeyboard()
        let store = await connect(keyboard)

        await store.saveTapDance(0, VialTapDance(onTap: 0x29, onHold: 0xE0, tappingTerm: 180))
        #expect(keyboard.tapDances[0] == [0x29, 0, 0xE0, 0, 0, 0, 0, 0, 180, 0])

        await store.saveCombo(2, VialCombo(keys: [0x07, 0x09, 0, 0], output: 0x29))
        #expect(keyboard.combos[2] == [0x07, 0, 0x09, 0, 0, 0, 0, 0, 0x29, 0])

        var override = VialKeyOverride(trigger: 0x2A, replacement: 0x4C, layers: 0x0003, triggerMods: 0x02)
        override.isEnabled = true
        await store.saveKeyOverride(1, override)
        #expect(keyboard.keyOverrides[1] == [0x2A, 0, 0x4C, 0, 0x03, 0, 0x02, 0, 0, 0x80])

        let term = try #require(store.vial?.settings.first { $0.id == 7 })
        await store.saveSetting(term, value: 250)
        #expect(keyboard.vialSettings[7] == [250, 0])

        store.selection = .encoder(id: 0, clockwise: false)
        store.assign(0x0052)
        await eventually { keyboard.vialEncoders["0.0.0"] == 0x0052 }
    }

    @Test func savingMacrosAsksToUnlockFirst() async throws {
        let keyboard = vialKeyboard()
        let store = await connect(keyboard)
        #expect((store.vial?.isUnlocked) == false)
        #expect((store.vial?.unlock?.keys) == ([.init(row: 0, col: 0), .init(row: 1, col: 2)]))

        store.macros[0] = "ok{delay 300}"
        store.saveMacros()
        #expect(store.isUnlockSheetPresented, "a locked Vial board needs unlocking before macros save")

        await store.runUnlock()  // the simulator unlocks after three polls
        #expect(!store.isUnlockSheetPresented)
        #expect((store.vial?.isUnlocked) == true)
        await eventually { keyboard.macroBuffer.starts(with: [0x6F, 0x6B, 0x01, 0x04, 46, 2, 0x00]) }
    }

    @Test func plainVIAKeyboardsAreNotVial() async throws {
        let store = await connect(SimulatedKeyboard())
        #expect(store.vial == nil)
        #expect(store.macroFormat == .via)
    }
}
