import XCTest
@testable import KeyTuner

@MainActor
final class VialTests: XCTestCase {
    /// A layout compressed by Python's lzma module, the way vial-qmk builds compress keyboard definitions.
    private let pythonXZ = Data(base64Encoded: "/Td6WFoAAATm1rRGAgAhARYAAAB0L+Wj4ABuAF1dAD2IicZUNsMXT+Tn68zRx861B7UijWcf3PokJZljIs397pbtgGYJ6jHbWwwMWuUPTeG7Dwkv3uBoEVy2vu7fLDXzV1t5bbM/K9GklgmVbkKuNP4Zmoc+xJwc7IciAAAAAADxdNOVDh/TPwABeW9dC3YDH7bzfQEAAAAABFla")!

    private var directory: URL!
    private var library: DefinitionLibrary!
    private let info = HIDDeviceInfo(id: 9, name: "Vial Sim", manufacturer: "Test", vendorID: 0x5649, productID: 0x0007)

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        library = DefinitionLibrary(directory: directory.appendingPathComponent("Definitions"))
    }

    override func tearDown() async throws {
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

    private func eventually(_ condition: @MainActor () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        for _ in 0..<300 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Condition never became true", file: file, line: line)
    }

    func testAppleDecompressesVialsXZ() throws {
        let json = try (pythonXZ as NSData).decompressed(using: .lzma) as Data
        XCTAssertEqual(try KeyboardDefinition.parse(json).name, "Vial Sim")
    }

    func testConnectReadsTheLayoutFromFirmware() async throws {
        let keyboard = vialKeyboard()
        let store = await connect(keyboard)
        XCTAssertEqual(store.definition?.name, "Vial Sim")
        XCTAssertEqual(store.definitionSource, .firmware)
        XCTAssertTrue(library.contains(vendorID: 0x5649, productID: 0x0007), "remembered for next time")
        XCTAssertEqual(store.vial?.protocolVersion, 6)
        XCTAssertEqual(store.keycodeDialect, .current, "Vial reports VIA 9 but uses current keycodes")
        XCTAssertEqual(store.macroFormat, .vial)
        XCTAssertEqual(store.vial?.tapDances.count, 4)
        XCTAssertEqual(store.vial?.tapDances[1].onTap, 0x0004)
        XCTAssertEqual(store.vial?.tapDances[1].tappingTerm, 200)
        XCTAssertEqual(store.vial?.settings.map(\.id).sorted(), [6, 7, 22])
        XCTAssertEqual(store.vial?.settingValues[6], 5000)
        XCTAssertTrue(store.paletteCategories.map(\.name).contains("Tap Dance"))
        XCTAssertEqual(store.encoderCode(id: 0, clockwise: true), 0x00A9, "knobs read through Vial's commands")
    }

    func testEditsReachTheKeyboard() async throws {
        let keyboard = vialKeyboard()
        let store = await connect(keyboard)

        await store.saveTapDance(0, VialTapDance(onTap: 0x29, onHold: 0xE0, tappingTerm: 180))
        XCTAssertEqual(keyboard.tapDances[0], [0x29, 0, 0xE0, 0, 0, 0, 0, 0, 180, 0])

        await store.saveCombo(2, VialCombo(keys: [0x07, 0x09, 0, 0], output: 0x29))
        XCTAssertEqual(keyboard.combos[2], [0x07, 0, 0x09, 0, 0, 0, 0, 0, 0x29, 0])

        var override = VialKeyOverride(trigger: 0x2A, replacement: 0x4C, layers: 0x0003, triggerMods: 0x02)
        override.isEnabled = true
        await store.saveKeyOverride(1, override)
        XCTAssertEqual(keyboard.keyOverrides[1], [0x2A, 0, 0x4C, 0, 0x03, 0, 0x02, 0, 0, 0x80])

        let term = try XCTUnwrap(store.vial?.settings.first { $0.id == 7 })
        await store.saveSetting(term, value: 250)
        XCTAssertEqual(keyboard.vialSettings[7], [250, 0])

        store.selection = .encoder(id: 0, clockwise: false)
        store.assign(0x0052)
        await eventually { keyboard.vialEncoders["0.0.0"] == 0x0052 }
    }

    func testSavingMacrosAsksToUnlockFirst() async throws {
        let keyboard = vialKeyboard()
        let store = await connect(keyboard)
        XCTAssertEqual(store.vial?.isUnlocked, false)
        XCTAssertEqual(store.vial?.unlock?.keys, [.init(row: 0, col: 0), .init(row: 1, col: 2)])

        store.macros[0] = "ok{delay 300}"
        store.saveMacros()
        XCTAssertTrue(store.isUnlockSheetPresented, "a locked Vial board needs unlocking before macros save")

        await store.runUnlock() // the simulator unlocks after three polls
        XCTAssertFalse(store.isUnlockSheetPresented)
        XCTAssertEqual(store.vial?.isUnlocked, true)
        await eventually { keyboard.macroBuffer.starts(with: [0x6F, 0x6B, 0x01, 0x04, 46, 2, 0x00]) }
    }

    func testPlainVIAKeyboardsAreNotVial() async throws {
        let store = await connect(SimulatedKeyboard())
        XCTAssertNil(store.vial)
        XCTAssertEqual(store.macroFormat, .via)
    }
}
