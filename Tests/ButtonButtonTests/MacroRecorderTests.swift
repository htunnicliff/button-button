import AppKit
import Foundation
import Testing

@testable import ButtonButton

struct MacroRecorderTests {
    private func key(
        _ usage: UInt8, _ characters: String?, _ modifiers: NSEvent.ModifierFlags = [],
        phase: CapturedKey.Phase = .down, isModifier: Bool = false
    ) -> CapturedKey {
        CapturedKey(usage: usage, phase: phase, modifiers: modifiers, characters: characters, isModifier: isModifier)
    }

    @Test func plainTyping() {
        #expect(MacroRecorder.text(for: key(0x04, "a")) == "a")
        #expect(MacroRecorder.text(for: key(0x04, "a", .shift)) == "A")
        #expect(MacroRecorder.text(for: key(0x1E, "1", .shift)) == ("!"))
        #expect(MacroRecorder.text(for: key(0x2F, "[", .shift)) == ("{{"))
    }

    @Test func specialKeysBecomeTokens() {
        #expect(MacroRecorder.text(for: key(0x28, "\r")) == ("{tap Enter}"))
        #expect(MacroRecorder.text(for: key(0x50, nil)) == ("{tap ←}"))
        #expect(MacroRecorder.text(for: key(0x3A, nil)) == ("{tap F1}"))
    }

    @Test func chordsWrapModifiers() {
        #expect(MacroRecorder.text(for: key(0x06, "c", .command)) == ("{down LCmd}{tap C}{up LCmd}"))
        #expect(MacroRecorder.text(for: key(0x21, "4", [.command, .shift])) == ("{down LSft}{down LCmd}{tap 4}{up LCmd}{up LSft}"))
    }

    @Test func ignoresReleasesAndBareModifiers() {
        #expect(MacroRecorder.text(for: key(0x04, "a", phase: .up)) == nil)
        #expect(MacroRecorder.text(for: key(0xE3, nil, isModifier: true)) == nil)
    }

    @Test func recordedTextEncodes() throws {
        let text = ["{down LCmd}{tap Space}{up LCmd}", "term", "{tap Enter}"].joined()
        #expect(throws: Never.self) { try MacroCodec.encode(text) }
    }
}
