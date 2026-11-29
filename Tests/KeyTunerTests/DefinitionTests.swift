import XCTest
@testable import KeyTuner

final class DefinitionTests: XCTestCase {
    private func definition(_ json: String) throws -> KeyboardDefinition {
        try KeyboardDefinition.parse(Data(json.utf8))
    }

    func testParsesMatrixAndKeys() throws {
        let def = try definition("""
        {"name": "Test", "vendorId": "0x3434", "productId": "0x0AA1",
         "matrix": {"rows": 2, "cols": 2},
         "layouts": {"keymap": [["0,0", "0,1"], [{"w": 2}, "1,0"]]}}
        """)
        XCTAssertEqual(def.name, "Test")
        XCTAssertEqual(def.vendorID, 0x3434)
        XCTAssertEqual(def.productID, 0x0AA1)
        XCTAssertEqual(def.keys.count, 3)
        let wide = try XCTUnwrap(def.keys.first { $0.row == 1 })
        XCTAssertEqual(wide.w, 2)
        XCTAssertEqual(wide.y, 1)
        XCTAssertEqual(def.keys[1].x, 1)
    }

    func testDropsKeysOutsideMatrix() throws {
        let def = try definition("""
        {"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0", "0,5", "300,0"]]}}
        """)
        XCTAssertEqual(def.keys.map(\.col), [0])
    }

    func testRejectsOversizedMatrix() {
        XCTAssertThrowsError(try definition("""
        {"matrix": {"rows": 300, "cols": 1}, "layouts": {"keymap": [["0,0"]]}}
        """))
    }

    func testRejectsMissingPieces() {
        XCTAssertThrowsError(try definition("[]"))
        XCTAssertThrowsError(try definition(#"{"layouts": {"keymap": []}}"#))
        XCTAssertThrowsError(try definition(#"{"matrix": {"rows": 1, "cols": 1}}"#))
    }

    func testEncoderMarkersAreNotKeys() throws {
        // VIA marks knobs with "e<index>" in the centre legend (index 4 with the default alignment).
        let def = try definition("""
        {"matrix": {"rows": 1, "cols": 2},
         "layouts": {"keymap": [["0,0", "0,0\\n\\n\\n\\n\\n\\n\\n\\n\\ne0", "\\n\\n\\n\\n\\n\\n\\n\\n\\ne1", "0,1"]]}}
        """)
        // "e0" with a row,col is the knob's press key; "e1" without one is only a marker.
        XCTAssertEqual(def.keys.count, 3)
        XCTAssertEqual(def.keys.filter { $0.encoderIndex == 0 }.count, 1)
        XCTAssertEqual(def.encoderCount, 2)
    }

    func testRotationMovesKeyCentre() throws {
        let def = try definition("""
        {"matrix": {"rows": 1, "cols": 1},
         "layouts": {"keymap": [[{"r": 90, "rx": 0, "ry": 0}, "0,0"]]}}
        """)
        let key = try XCTUnwrap(def.placedKeys(choices: []).first)
        // The unrotated centre (0.5, 0.5) turns 90° clockwise about the origin to (-0.5, 0.5).
        XCTAssertEqual(key.cx, -0.5, accuracy: 1e-9)
        XCTAssertEqual(key.cy, 0.5, accuracy: 1e-9)
    }

    func testLayoutOptionsSelectAlternatives() throws {
        let def = try definition("""
        {"matrix": {"rows": 1, "cols": 2},
         "layouts": {"labels": ["Split Space"],
                     "keymap": [["0,0\\n\\n\\n0,0", "0,1\\n\\n\\n0,1"]]}}
        """)
        XCTAssertEqual(def.layoutOptions.first?.label, "Split Space")
        XCTAssertEqual(def.placedKeys(choices: [0]).map(\.col), [0])
        XCTAssertEqual(def.placedKeys(choices: [1]).map(\.col), [1])
    }

    func testMenusParseIntoControls() throws {
        let def = try definition("""
        {"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]},
         "menus": [{"label": "Lighting", "content": [{"label": "Backlight", "content": [
            {"label": "Brightness", "type": "range", "options": [0, 255], "content": ["id_qmk_rgb_matrix_brightness", 3, 1]},
            {"label": "Effect", "type": "dropdown", "options": [["Off", 0], ["Solid", 1]], "content": ["id_qmk_rgb_matrix_effect", 3, 2]}
         ]}]}]}
        """)
        XCTAssertEqual(def.menuControls.map(\.label), ["Brightness", "Effect"])
        XCTAssertEqual(def.menuControls.first?.section, "Backlight")
        XCTAssertEqual(def.menuControls.first?.channel, 3)
    }
}
