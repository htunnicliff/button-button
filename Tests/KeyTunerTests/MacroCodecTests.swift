import XCTest
@testable import KeyTuner

final class MacroCodecTests: XCTestCase {
    func testPlainTextRoundTrips() throws {
        let text = "Hello, world!\n\tok"
        XCTAssertEqual(MacroCodec.decode(try MacroCodec.encode(text)), text)
    }

    func testTokensEncode() throws {
        XCTAssertEqual(try MacroCodec.encode("{tap Enter}"), [0x01, 0x01, 0x28])
        XCTAssertEqual(try MacroCodec.encode("{down LCmd}{up LCmd}"), [0x01, 0x02, 0xE3, 0x01, 0x03, 0xE3])
        XCTAssertEqual(try MacroCodec.encode("{delay 100}"), [0x01, 0x04, 0x31, 0x30, 0x30, 0x7C])
        XCTAssertEqual(try MacroCodec.encode("{tap 0x04}"), [0x01, 0x01, 0x04])
        XCTAssertEqual(try MacroCodec.encode("{raw 01 05 0x02}"), [0x01, 0x05, 0x02])
    }

    func testLiteralBraceEscapes() throws {
        XCTAssertEqual(try MacroCodec.encode("{{"), [0x7B])
        XCTAssertEqual(MacroCodec.decode([0x7B]), "{{")
    }

    func testTokensRoundTrip() throws {
        let text = "{down LCmd}{tap Space}{up LCmd}{delay 250}term{tap Enter}"
        XCTAssertEqual(MacroCodec.decode(try MacroCodec.encode(text)), text)
    }

    func testRejectsBadInput() {
        XCTAssertThrowsError(try MacroCodec.encode("{tap"))
        XCTAssertThrowsError(try MacroCodec.encode("{tap NotAKey}"))
        XCTAssertThrowsError(try MacroCodec.encode("{delay -1}"))
        XCTAssertThrowsError(try MacroCodec.encode("é"))
        // Control bytes would be read back as a macro terminator or action prefix.
        XCTAssertThrowsError(try MacroCodec.encode("\u{01}"))
    }

    func testMalformedDelayStaysRaw() throws {
        let bytes: [UInt8] = [0x01, 0x04, 0x41]
        let text = MacroCodec.decode(bytes)
        XCTAssertEqual(text, "{raw 01 04}A")
        XCTAssertEqual(try MacroCodec.encode(text), bytes)
    }

    func testSplitHonoursCountAndActions() {
        // An action whose keycode byte is 0x00-free, then a terminator, then a second macro.
        let buffer: [UInt8] = [0x61, 0x01, 0x01, 0x28, 0x00, 0x62, 0x00, 0x00, 0x00]
        let macros = MacroCodec.split(buffer, count: 3)
        XCTAssertEqual(macros, [[0x61, 0x01, 0x01, 0x28], [0x62], []])
    }

    func testBuildBufferPadsAndChecksSize() throws {
        let buffer = try MacroCodec.buildBuffer(["a", "b"], size: 8)
        XCTAssertEqual(buffer, [0x61, 0x00, 0x62, 0x00, 0x00, 0x00, 0x00, 0x00])
        XCTAssertThrowsError(try MacroCodec.buildBuffer(["abcdef"], size: 4))
    }
}

final class VialMacroFormatTests: XCTestCase {
    func testVialDelaysAreTwoBinaryBytes() throws {
        XCTAssertEqual(try MacroCodec.encode("{delay 100}", format: .vial), [0x01, 0x04, 101, 1])
        XCTAssertEqual(try MacroCodec.encode("{delay 600}", format: .vial), [0x01, 0x04, 91, 3])
        XCTAssertThrowsError(try MacroCodec.encode("{delay 70000}", format: .vial))
        let text = "a{delay 600}b{tap Enter}"
        let bytes = try MacroCodec.encode(text, format: .vial)
        XCTAssertEqual(MacroCodec.decode(bytes, format: .vial), text)
        // A delay byte of 0x00 would end the macro if split as VIA; Vial splitting keeps 4 bytes.
        XCTAssertEqual(MacroCodec.split(bytes + [0, 0x63, 0], count: 2, format: .vial).map(\.count), [bytes.count, 1])
    }
}
