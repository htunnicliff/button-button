import AppKit
import XCTest
@testable import KeyTuner

final class MacroRecorderTests: XCTestCase {
    private func key(_ usage: UInt8, _ characters: String?, _ modifiers: NSEvent.ModifierFlags = [],
                     phase: CapturedKey.Phase = .down, isModifier: Bool = false) -> CapturedKey {
        CapturedKey(usage: usage, phase: phase, modifiers: modifiers, characters: characters, isModifier: isModifier)
    }

    func testPlainTyping() {
        XCTAssertEqual(MacroRecorder.text(for: key(0x04, "a")), "a")
        XCTAssertEqual(MacroRecorder.text(for: key(0x04, "a", .shift)), "A")
        XCTAssertEqual(MacroRecorder.text(for: key(0x1E, "1", .shift)), "!")
        XCTAssertEqual(MacroRecorder.text(for: key(0x2F, "[", .shift)), "{{")
    }

    func testSpecialKeysBecomeTokens() {
        XCTAssertEqual(MacroRecorder.text(for: key(0x28, "\r")), "{tap Enter}")
        XCTAssertEqual(MacroRecorder.text(for: key(0x50, nil)), "{tap ←}")
        XCTAssertEqual(MacroRecorder.text(for: key(0x3A, nil)), "{tap F1}")
    }

    func testChordsWrapModifiers() {
        XCTAssertEqual(MacroRecorder.text(for: key(0x06, "c", .command)), "{down LCmd}{tap C}{up LCmd}")
        XCTAssertEqual(MacroRecorder.text(for: key(0x21, "4", [.command, .shift])),
                       "{down LSft}{down LCmd}{tap 4}{up LCmd}{up LSft}")
    }

    func testIgnoresReleasesAndBareModifiers() {
        XCTAssertNil(MacroRecorder.text(for: key(0x04, "a", phase: .up)))
        XCTAssertNil(MacroRecorder.text(for: key(0xE3, nil, isModifier: true)))
    }

    func testRecordedTextEncodes() throws {
        let text = ["{down LCmd}{tap Space}{up LCmd}", "term", "{tap Enter}"].joined()
        XCTAssertNoThrow(try MacroCodec.encode(text))
    }
}
