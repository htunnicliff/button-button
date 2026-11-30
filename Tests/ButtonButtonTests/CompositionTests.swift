import Foundation
import Testing

@testable import ButtonButton

struct CompositionTests {
    @Test func comboEncodes() {
        #expect((KeycodeComposition(behavior: .combo, base: 0x04, modifiers: [.command]).keycode) == 0x0804)
        #expect((KeycodeComposition(behavior: .combo, base: 0x21, modifiers: [.command, .shift]).keycode) == 0x0A21)
        #expect((KeycodeComposition(behavior: .combo, base: 0x04, modifiers: [.right, .control]).keycode) == 0x1104)
        // No modifiers is just the basic key.
        #expect((KeycodeComposition(behavior: .combo, base: 0x04).keycode) == 0x0004)
    }

    @Test func tapHoldEncodes() {
        #expect((KeycodeComposition(behavior: .modTap, base: 0x29, modifiers: [.control]).keycode) == 0x2129)
        #expect((KeycodeComposition(behavior: .modTap, base: 0x29).keycode) == nil)
        #expect((KeycodeComposition(behavior: .layerTap, base: 0x2C, layer: 1).keycode) == 0x412C)
        #expect((KeycodeComposition(behavior: .layerTap, base: 0x2C, layer: 16).keycode) == nil)
    }

    @Test func oneShotAndLayerMod() {
        #expect((KeycodeComposition(behavior: .oneShot, modifiers: [.shift]).keycode) == 0x52A2)
        #expect((KeycodeComposition(behavior: .oneShot).keycode) == nil)
        #expect((KeycodeComposition(behavior: .layerMod, modifiers: [.command], layer: 2).keycode) == 0x5048)
        #expect(Keycodes.label(for: 0x5048) == "LM2(LCmd)")
    }

    @Test func legacyDialectHidesRenumberedKeys() {
        #expect(Keycodes.label(for: 0x5221, dialect: .legacy) == "0x5221")
        #expect(Keycodes.label(for: 0x0804, dialect: .legacy) == "LCmd(A)")
        let names = Keycodes.categories(layers: 4, macroCount: 4, custom: [], dialect: .legacy).map(\.name)
        #expect(!names.contains("Macros"))
        #expect(!names.contains("Lighting"))
        #expect(names.contains("Basic"))
    }

    @Test(arguments: [0x0004, 0x0804, 0x1104, 0x2129, 0x412C, 0x52A2, 0x5048] as [UInt16])
    func decodesBackToTheSameKeycode(code: UInt16) {
        #expect(KeycodeComposition(keycode: code)?.keycode == code)
    }

    @Test func plainLayerKeysAreNotCompositions() {
        #expect(KeycodeComposition(keycode: 0x5221) == nil)
    }
}
