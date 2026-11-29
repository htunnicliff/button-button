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

    func testDecodesBackToTheSameKeycode() {
        for code: UInt16 in [0x0004, 0x0804, 0x1104, 0x2129, 0x412C] {
            XCTAssertEqual(KeycodeComposition(keycode: code)?.keycode, code, Keycodes.hex(code))
        }
        XCTAssertNil(KeycodeComposition(keycode: 0x5221))
    }
}
