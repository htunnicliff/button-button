import Foundation
import Testing

@testable import ButtonButton

struct KeycodesTests {
    @Test func basicLabels() {
        #expect(Keycodes.label(for: 0x04) == "A")
        #expect(Keycodes.label(for: 0x28) == "Enter")
        #expect(Keycodes.label(for: 0x0001) == ("▽"))
    }

    @Test func compositeLabels() {
        #expect(Keycodes.label(for: 0x0804) == "LCmd(A)")
        #expect(Keycodes.label(for: 0x1104) == "RCtl(A)")
        #expect(Keycodes.label(for: 0x5221) == "MO(1)")
        #expect(Keycodes.label(for: 0x5262) == "TG(2)")
        #expect(Keycodes.label(for: 0x7703) == "M3")
        #expect(Keycodes.label(for: 0x412C) == ("Space\n/L1"))
    }

    @Test func customKeycodeLabels() {
        let custom = [CustomKeycode(name: "Mission Control", shortName: "MCtl"), CustomKeycode(name: "Siri", shortName: nil)]
        #expect(Keycodes.label(for: 0x7E00, custom: custom) == "MCtl")
        #expect(Keycodes.label(for: 0x7E01, custom: custom) == "Siri")
        #expect(Keycodes.label(for: 0x7E02, custom: custom) == "KB2")
    }

    @Test func parseKeycode() {
        #expect(Keycodes.parseKeycode("0x2104") == 0x2104)
        #expect(Keycodes.parseKeycode("KC_A") == 0x04)
        #expect(Keycodes.parseKeycode("enter") == 0x28)
        #expect(Keycodes.parseKeycode(" LCmd ") == 0xE3)
        #expect(Keycodes.parseKeycode("0x") == nil)
        #expect(Keycodes.parseKeycode("0x10000") == nil)
        #expect(Keycodes.parseKeycode("nonsense") == nil)
    }

    @Test func categoriesIncludeOptionalSections() {
        let names = Keycodes.categories(layers: 4, macroCount: 2, custom: [CustomKeycode(name: "X", shortName: nil)]).map(\.name)
        #expect(names.contains("Keyboard"))
        #expect(names.contains("Macros"))
        #expect(!Keycodes.categories(layers: 4, macroCount: 0, custom: []).map(\.name).contains("Macros"))
    }
}
