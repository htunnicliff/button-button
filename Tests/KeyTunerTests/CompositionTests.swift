import XCTest
@testable import KeyTuner

final class CompositionTests: XCTestCase {
    func testComboEncodes() {
        XCTAssertEqual(KeycodeComposition(behavior: .combo, base: 0x04, modifiers: [.command]).keycode, 0x0804)
        XCTAssertEqual(KeycodeComposition(behavior: .combo, base: 0x21, modifiers: [.command, .shift]).keycode, 0x0A21)
        XCTAssertEqual(KeycodeComposition(behavior: .combo, base: 0x04, modifiers: [.right, .control]).keycode, 0x1104)
        // No modifiers is just the basic key.
        XCTAssertEqual(KeycodeComposition(behavior: .combo, base: 0x04).keycode, 0x0004)
    }

    func testTapHoldEncodes() {
        XCTAssertEqual(KeycodeComposition(behavior: .modTap, base: 0x29, modifiers: [.control]).keycode, 0x2129)
        XCTAssertNil(KeycodeComposition(behavior: .modTap, base: 0x29).keycode)
        XCTAssertEqual(KeycodeComposition(behavior: .layerTap, base: 0x2C, layer: 1).keycode, 0x412C)
        XCTAssertNil(KeycodeComposition(behavior: .layerTap, base: 0x2C, layer: 16).keycode)
    }

    func testOneShotAndLayerMod() {
        XCTAssertEqual(KeycodeComposition(behavior: .oneShot, modifiers: [.shift]).keycode, 0x52A2)
        XCTAssertNil(KeycodeComposition(behavior: .oneShot).keycode)
        XCTAssertEqual(KeycodeComposition(behavior: .layerMod, modifiers: [.command], layer: 2).keycode, 0x5048)
        XCTAssertEqual(Keycodes.label(for: 0x5048), "LM2(LCmd)")
    }

    func testLegacyDialectHidesRenumberedKeys() {
        XCTAssertEqual(Keycodes.label(for: 0x5221, dialect: .legacy), "0x5221")
        XCTAssertEqual(Keycodes.label(for: 0x0804, dialect: .legacy), "LCmd(A)")
        let names = Keycodes.categories(layers: 4, macroCount: 4, custom: [], dialect: .legacy).map(\.name)
        XCTAssertFalse(names.contains("Macros"))
        XCTAssertFalse(names.contains("Lighting"))
        XCTAssertTrue(names.contains("Basic"))
    }

    func testDecodesBackToTheSameKeycode() {
        for code: UInt16 in [0x0004, 0x0804, 0x1104, 0x2129, 0x412C, 0x52A2, 0x5048] {
            XCTAssertEqual(KeycodeComposition(keycode: code)?.keycode, code, Keycodes.hex(code))
        }
        XCTAssertNil(KeycodeComposition(keycode: 0x5221))
    }
}
