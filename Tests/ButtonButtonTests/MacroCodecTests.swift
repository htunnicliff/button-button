import Foundation
import Testing

@testable import ButtonButton

struct MacroCodecTests {
    @Test func plainTextRoundTrips() throws {
        let text = "Hello, world!\n\tok"
        #expect(MacroCodec.decode(try MacroCodec.encode(text)) == text)
    }

    @Test func tokensEncode() throws {
        #expect((try MacroCodec.encode("{tap Enter}")) == [0x01, 0x01, 0x28])
        #expect((try MacroCodec.encode("{down LCmd}{up LCmd}")) == [0x01, 0x02, 0xE3, 0x01, 0x03, 0xE3])
        #expect((try MacroCodec.encode("{delay 100}")) == [0x01, 0x04, 0x31, 0x30, 0x30, 0x7C])
        #expect((try MacroCodec.encode("{tap 0x04}")) == [0x01, 0x01, 0x04])
        #expect((try MacroCodec.encode("{raw 01 05 0x02}")) == [0x01, 0x05, 0x02])
    }

    @Test func literalBraceEscapes() throws {
        #expect((try MacroCodec.encode("{{")) == [0x7B])
        #expect(MacroCodec.decode([0x7B]) == ("{{"))
    }

    @Test func tokensRoundTrip() throws {
        let text = "{down LCmd}{tap Space}{up LCmd}{delay 250}term{tap Enter}"
        #expect(MacroCodec.decode(try MacroCodec.encode(text)) == text)
    }

    @Test func rejectsBadInput() {
        #expect(throws: (any Error).self) { try MacroCodec.encode("{tap") }
        #expect(throws: (any Error).self) { try MacroCodec.encode("{tap NotAKey}") }
        #expect(throws: (any Error).self) { try MacroCodec.encode("{delay -1}") }
        #expect(throws: (any Error).self) { try MacroCodec.encode("é") }
        // Control bytes would be read back as a macro terminator or action prefix.
        #expect(throws: (any Error).self) { try MacroCodec.encode("\u{01}") }
    }

    @Test func malformedDelayStaysRaw() throws {
        let bytes: [UInt8] = [0x01, 0x04, 0x41]
        let text = MacroCodec.decode(bytes)
        #expect(text == ("{raw 01 04}A"))
        #expect((try MacroCodec.encode(text)) == bytes)
    }

    @Test func splitHonoursCountAndActions() {
        // An action whose keycode byte is 0x00-free, then a terminator, then a second macro.
        let buffer: [UInt8] = [0x61, 0x01, 0x01, 0x28, 0x00, 0x62, 0x00, 0x00, 0x00]
        let macros = MacroCodec.split(buffer, count: 3)
        #expect(macros == [[0x61, 0x01, 0x01, 0x28], [0x62], []])
    }

    @Test func buildBufferPadsAndChecksSize() throws {
        let buffer = try MacroCodec.buildBuffer(["a", "b"], size: 8)
        #expect(buffer == [0x61, 0x00, 0x62, 0x00, 0x00, 0x00, 0x00, 0x00])
        #expect(throws: (any Error).self) { try MacroCodec.buildBuffer(["abcdef"], size: 4) }
    }
}

struct VialMacroFormatTests {
    @Test func vialDelaysAreTwoBinaryBytes() throws {
        #expect((try MacroCodec.encode("{delay 100}", format: .vial)) == [0x01, 0x04, 101, 1])
        #expect((try MacroCodec.encode("{delay 600}", format: .vial)) == [0x01, 0x04, 91, 3])
        #expect(throws: (any Error).self) { try MacroCodec.encode("{delay 70000}", format: .vial) }
        let text = "a{delay 600}b{tap Enter}"
        let bytes = try MacroCodec.encode(text, format: .vial)
        #expect(MacroCodec.decode(bytes, format: .vial) == text)
        // A delay byte of 0x00 would end the macro if split as VIA; Vial splitting keeps 4 bytes.
        #expect(MacroCodec.split(bytes + [0, 0x63, 0], count: 2, format: .vial).map(\.count) == [bytes.count, 1])
    }
}
