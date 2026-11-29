import XCTest
@testable import KeyTuner

final class KeycodesTests: XCTestCase {
    func testBasicLabels() {
        XCTAssertEqual(Keycodes.label(for: 0x04), "A")
        XCTAssertEqual(Keycodes.label(for: 0x28), "Enter")
        XCTAssertEqual(Keycodes.label(for: 0x0001), "▽")
    }

    func testCompositeLabels() {
        XCTAssertEqual(Keycodes.label(for: 0x0804), "LCmd(A)")
        XCTAssertEqual(Keycodes.label(for: 0x1104), "RCtl(A)")
        XCTAssertEqual(Keycodes.label(for: 0x5221), "MO(1)")
        XCTAssertEqual(Keycodes.label(for: 0x5262), "TG(2)")
        XCTAssertEqual(Keycodes.label(for: 0x7703), "M3")
        XCTAssertEqual(Keycodes.label(for: 0x412C), "Space\n/L1")
    }

    func testCustomKeycodeLabels() {
        let custom = [CustomKeycode(name: "Mission Control", shortName: "MCtl"), CustomKeycode(name: "Siri", shortName: nil)]
        XCTAssertEqual(Keycodes.label(for: 0x7E00, custom: custom), "MCtl")
        XCTAssertEqual(Keycodes.label(for: 0x7E01, custom: custom), "Siri")
        XCTAssertEqual(Keycodes.label(for: 0x7E02, custom: custom), "KB2")
    }

    func testParseKeycode() {
        XCTAssertEqual(Keycodes.parseKeycode("0x2104"), 0x2104)
        XCTAssertEqual(Keycodes.parseKeycode("KC_A"), 0x04)
        XCTAssertEqual(Keycodes.parseKeycode("enter"), 0x28)
        XCTAssertEqual(Keycodes.parseKeycode(" LCmd "), 0xE3)
        XCTAssertNil(Keycodes.parseKeycode("0x"))
        XCTAssertNil(Keycodes.parseKeycode("0x10000"))
        XCTAssertNil(Keycodes.parseKeycode("nonsense"))
    }

    func testCategoriesIncludeOptionalSections() {
        let names = Keycodes.categories(layers: 4, macroCount: 2, custom: [CustomKeycode(name: "X", shortName: nil)]).map(\.name)
        XCTAssertTrue(names.contains("Keychron"))
        XCTAssertTrue(names.contains("Macros"))
        XCTAssertFalse(Keycodes.categories(layers: 4, macroCount: 0, custom: []).map(\.name).contains("Macros"))
    }
}
