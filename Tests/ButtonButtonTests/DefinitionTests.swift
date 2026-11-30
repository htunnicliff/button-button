import Foundation
import Testing

@testable import ButtonButton

struct DefinitionTests {
    private func definition(_ json: String) throws -> KeyboardDefinition {
        try KeyboardDefinition.parse(Data(json.utf8))
    }

    @Test func parsesMatrixAndKeys() throws {
        let def = try definition(
            """
            {"name": "Test", "vendorId": "0x3434", "productId": "0x0AA1",
             "matrix": {"rows": 2, "cols": 2},
             "layouts": {"keymap": [["0,0", "0,1"], [{"w": 2}, "1,0"]]}}
            """)
        #expect(def.name == "Test")
        #expect(def.vendorID == 0x3434)
        #expect(def.productID == 0x0AA1)
        #expect(def.keys.count == 3)
        let wide = try #require(def.keys.first { $0.row == 1 })
        #expect(wide.w == 2)
        #expect(wide.y == 1)
        #expect(def.keys[1].x == 1)
    }

    @Test func dropsKeysOutsideMatrix() throws {
        let def = try definition(
            """
            {"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0", "0,5", "300,0"]]}}
            """)
        #expect(def.keys.map(\.col) == [0])
    }

    @Test func rejectsOversizedMatrix() {
        #expect(throws: (any Error).self) {
            try definition(
                """
                {"matrix": {"rows": 300, "cols": 1}, "layouts": {"keymap": [["0,0"]]}}
                """)
        }
    }

    @Test func rejectsMissingPieces() {
        #expect(throws: (any Error).self) { try definition("[]") }
        #expect(throws: (any Error).self) { try definition(#"{"layouts": {"keymap": []}}"#) }
        #expect(throws: (any Error).self) { try definition(#"{"matrix": {"rows": 1, "cols": 1}}"#) }
    }

    @Test func encoderMarkersAreNotKeys() throws {
        // VIA marks knobs with "e<index>" in the centre legend (index 4 with the default alignment).
        let def = try definition(
            """
            {"matrix": {"rows": 1, "cols": 2},
             "layouts": {"keymap": [["0,0", "0,0\\n\\n\\n\\n\\n\\n\\n\\n\\ne0", "\\n\\n\\n\\n\\n\\n\\n\\n\\ne1", "0,1"]]}}
            """)
        // "e0" with a row,col is the knob's press key; "e1" without one is only a marker.
        #expect(def.keys.count == 3)
        #expect((def.keys.filter { $0.encoderIndex == 0 }.count) == 1)
        #expect(def.encoderCount == 2)
    }

    @Test func rotationMovesKeyCentre() throws {
        let def = try definition(
            """
            {"matrix": {"rows": 1, "cols": 1},
             "layouts": {"keymap": [[{"r": 90, "rx": 0, "ry": 0}, "0,0"]]}}
            """)
        let key = try #require(def.placedKeys(choices: []).first)
        // The unrotated centre (0.5, 0.5) turns 90° clockwise about the origin to (-0.5, 0.5).
        #expect(abs(key.cx - (-0.5)) < 1e-9)
        #expect(abs(key.cy - (0.5)) < 1e-9)
    }

    @Test func layoutOptionsSelectAlternatives() throws {
        let def = try definition(
            """
            {"matrix": {"rows": 1, "cols": 2},
             "layouts": {"labels": ["Split Space"],
                         "keymap": [["0,0\\n\\n\\n0,0", "0,1\\n\\n\\n0,1"]]}}
            """)
        #expect((def.layoutOptions.first?.label) == ("Split Space"))
        #expect(def.placedKeys(choices: [0]).map(\.col) == [0])
        #expect(def.placedKeys(choices: [1]).map(\.col) == [1])
    }

    @Test func menusParseIntoControls() throws {
        let def = try definition(
            """
            {"matrix": {"rows": 1, "cols": 1}, "layouts": {"keymap": [["0,0"]]},
             "menus": [{"label": "Lighting", "content": [{"label": "Backlight", "content": [
                {"label": "Brightness", "type": "range", "options": [0, 255], "content": ["id_qmk_rgb_matrix_brightness", 3, 1]},
                {"label": "Effect", "type": "dropdown", "options": [["Off", 0], ["Solid", 1]], "content": ["id_qmk_rgb_matrix_effect", 3, 2]}
             ]}]}]}
            """)
        #expect(def.menuControls.map(\.label) == ["Brightness", "Effect"])
        #expect((def.menuControls.first?.section) == "Backlight")
        #expect((def.menuControls.first?.channel) == 3)
    }
}
