import XCTest
@testable import KeyTuner

final class DefinitionFormatTests: XCTestCase {
    private func parse(_ json: String) throws -> KeyboardDefinition {
        try KeyboardDefinition.parse(Data(json.utf8))
    }

    func testCompiledLayoutFromVIALibrary() throws {
        let definition = try parse("""
        {"name": "Compiled", "vendorProductId": 875825568, "matrix": {"rows": 1, "cols": 3},
         "layouts": {"labels": ["Split"],
                     "keys": [{"row": 0, "col": 0, "x": 0, "y": 0, "w": 1, "h": 1, "r": 0, "rx": 0, "ry": 0},
                              {"row": 0, "col": 9, "x": 5, "y": 0, "ei": 0},
                              {"row": 0, "col": 1, "x": 1, "y": 0, "d": true}],
                     "optionKeys": {"0": {"0": [{"row": 0, "col": 1, "x": 1, "y": 0, "w": 2}],
                                          "1": [{"row": 0, "col": 1, "x": 1, "y": 2}, {"row": 0, "col": 2, "x": 2, "y": 2}]}}},
         "menus": ["qmk_rgblight"]}
        """)
        XCTAssertEqual(definition.vendorID, 0x3434)
        XCTAssertEqual(definition.productID, 0x09A0)
        XCTAssertEqual(definition.encoderCount, 1, "ei marks a knob, not a key")
        XCTAssertEqual(definition.placedKeys(choices: [0]).map(\.col), [0, 1], "decals are skipped")
        XCTAssertEqual(definition.placedKeys(choices: [1]).map(\.col), [0, 1, 2])
        XCTAssertEqual(definition.menuControls.first?.section, "Underglow")
    }

    func testLegacyLightingField() throws {
        let none = try parse(#"{"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]}, "lighting": "none"}"#)
        XCTAssertFalse(none.hasLighting)
        XCTAssertTrue(none.menuControls.isEmpty)

        let backlight = try parse(#"{"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]}, "lighting": "qmk_backlight_rgblight"}"#)
        XCTAssertEqual(Set(backlight.menuControls.map(\.channel)), [1, 2])

        let custom = try parse("""
        {"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]},
         "lighting": {"extends": "qmk_rgblight", "effects": [["Off", 0], ["Solid", 1], ["Party", 3]]}}
        """)
        guard case .dropdown(let options)? = custom.menuControls.first(where: { $0.valueID == 2 })?.kind else {
            return XCTFail("expected an effect dropdown")
        }
        XCTAssertEqual(options.map(\.label), ["Off", "Solid", "Party"])
    }

    func testUnknownLightingStaysProbeable() throws {
        let definition = try parse(#"{"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]}}"#)
        XCTAssertTrue(definition.hasLighting)
        XCTAssertTrue(definition.menuControls.isEmpty)
    }

    func testShowIfConditions() {
        let values = ["id_effect": 35, "id_on": 1]
        XCTAssertFalse(ShowIfCondition.evaluate("{id_effect} != 0 && {id_effect} != 35", values: values))
        XCTAssertTrue(ShowIfCondition.evaluate("{id_effect} == 35 || {id_on} == 0", values: values))
        XCTAssertTrue(ShowIfCondition.evaluate("!({id_on} == 0)", values: values))
        XCTAssertTrue(ShowIfCondition.evaluate("{id_effect} >= 0x20", values: values))
        XCTAssertTrue(ShowIfCondition.evaluate("this is not valid {", values: values), "unparseable shows the control")
    }

    func testLayoutOptionPackingMatchesVIA() {
        // VIA: options [2 choices, 4 choices, 2 choices] with picks [1, 2, 1] → bits 1 | 10 | 1 = 0b1101.
        let counts = [2, 4, 2]
        XCTAssertEqual(LayoutOptionPacking.pack([1, 2, 1], counts: counts), 0b1101)
        XCTAssertEqual(LayoutOptionPacking.unpack(0b1101, counts: counts), [1, 2, 1])
        XCTAssertEqual(LayoutOptionPacking.bits(forChoices: 5), 3)
    }

    func testLibraryRemembersOneDefinitionPerKeyboard() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let library = DefinitionLibrary(directory: directory.appendingPathComponent("Definitions"))
        try library.save(Data("a".utf8), vendorID: 0x3434, productID: 0x09A0)
        try library.save(Data("b".utf8), vendorID: 0xFEED, productID: 0x0001)
        XCTAssertEqual(library.load(vendorID: 0x3434, productID: 0x09A0), Data("a".utf8))
        XCTAssertTrue(library.contains(vendorID: 0xFEED, productID: 0x0001))
        library.remove(vendorID: 0xFEED, productID: 0x0001)
        XCTAssertNil(library.load(vendorID: 0xFEED, productID: 0x0001))

        // The single definition.json from earlier versions moves into the library.
        let legacy = #"{"vendorId": "0x1234", "productId": "0x0005", "matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]}}"#
        try Data(legacy.utf8).write(to: directory.appendingPathComponent("definition.json"))
        library.migrateLegacyDefinition()
        XCTAssertTrue(library.contains(vendorID: 0x1234, productID: 0x0005))
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.appendingPathComponent("definition.json").path))
    }
}
