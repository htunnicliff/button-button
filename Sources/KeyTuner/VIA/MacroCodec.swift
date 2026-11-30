import Foundation

enum MacroError: LocalizedError {
    case unclosedToken
    case nonASCII(Character)
    case badToken(String)
    case inMacro(Int, String)
    case tooLong(Int, Int)

    var errorDescription: String? {
        switch self {
        case .unclosedToken:
            return String(localized: "A { has no matching }. Type {{ for a literal {.")
        case .nonASCII(let character):
            return String(localized: "\"\(String(character))\" can't be typed by a macro. Macros can only type plain ASCII (US layout).")
        case .badToken(let token):
            return
                "\"{\(token)}\" isn't understood. Use {tap X}, {down X}, {up X}, {delay ms} or {raw hex…}, where X is a key name like Enter, LCmd or 0x04."
        case .inMacro(let index, let message):
            return String(localized: "M\(index): \(message)")
        case .tooLong(let used, let available):
            return String(localized: "The macros need \(used) bytes, but the keyboard only has room for \(available).")
        }
    }
}

/// Converts VIA's macro buffer to and from editable text.
///
/// Format (QMK send_string): plain ASCII is typed as-is; 0x01 starts an action:
/// 01 01 kc = tap, 01 02 kc = press, 01 03 kc = release, 01 04 "digits" | = delay.
/// Macros are separated by 0x00.
enum MacroCodec {
    /// How a firmware stores {delay} actions.
    enum Format: Equatable {
        /// VIA: 01 04, the milliseconds as ASCII digits, then "|".
        case via
        /// Vial: 01 04 then two bytes, ms % 255 + 1 and ms / 255 + 1 (so neither is zero).
        case vial

        static let vialMaxDelay = 254 + 254 * 255
    }

    static func split(_ buffer: [UInt8], count: Int, format: Format = .via) -> [[UInt8]] {
        var macros: [[UInt8]] = []
        var current: [UInt8] = []
        var index = 0
        while index < buffer.count && macros.count < count {
            let byte = buffer[index]
            if byte == 0x00 {
                macros.append(current)
                current = []
                index += 1
                continue
            }
            if byte == 0x01, index + 1 < buffer.count {
                let action = buffer[index + 1]
                var end = index + 2
                switch action {
                case 0x01...0x03:
                    end = index + 3
                case 0x04 where format == .vial:
                    end = index + 4
                case 0x04:
                    var cursor = index + 2
                    while cursor < buffer.count && buffer[cursor] != 0x7C && buffer[cursor] != 0x00 { cursor += 1 }
                    end = (cursor < buffer.count && buffer[cursor] == 0x7C) ? cursor + 1 : cursor
                case 0x05...0x07:
                    end = index + 4
                default:
                    break
                }
                end = min(end, buffer.count)
                current.append(contentsOf: buffer[index..<end])
                index = end
                continue
            }
            current.append(byte)
            index += 1
        }
        if macros.count < count { macros.append(current) }
        while macros.count < count { macros.append([]) }
        return macros
    }

    /// The name used for a key inside {tap …} tokens, or its hex value if the name would not parse back.
    static func keyToken(_ code: UInt8) -> String {
        if let label = Keycodes.basicLabels[UInt16(code)],
            !label.contains(" "), !label.contains("}"), !label.contains("{"),
            Keycodes.reverseBasic[label.lowercased()] == UInt16(code)
        {
            return label
        }
        return String(format: "0x%02X", code)
    }

    static func decode(_ bytes: [UInt8], format: Format = .via) -> String {
        var text = ""
        var index = 0
        while index < bytes.count {
            let byte = bytes[index]
            if byte == 0x01, index + 1 < bytes.count {
                let action = bytes[index + 1]
                switch action {
                case 0x01...0x03:
                    if index + 2 < bytes.count {
                        let operation = ["tap", "down", "up"][Int(action) - 1]
                        text += "{\(operation) \(keyToken(bytes[index + 2]))}"
                        index += 3
                        continue
                    }
                case 0x04 where format == .vial:
                    if index + 3 < bytes.count, bytes[index + 2] != 0, bytes[index + 3] != 0 {
                        let milliseconds = Int(bytes[index + 2]) - 1 + (Int(bytes[index + 3]) - 1) * 255
                        text += "{delay \(milliseconds)}"
                        index += 4
                        continue
                    }
                case 0x04:
                    var cursor = index + 2
                    while cursor < bytes.count && (0x30...0x39).contains(bytes[cursor]) { cursor += 1 }
                    // Only a well-formed "digits|" delay becomes a token; anything else stays raw so it round-trips.
                    if cursor > index + 2, cursor < bytes.count, bytes[cursor] == 0x7C {
                        let digits = String(decoding: bytes[(index + 2)..<cursor], as: UTF8.self)
                        text += "{delay \(digits)}"
                        index = cursor + 1
                        continue
                    }
                default:
                    break
                }
                let end = (0x05...0x07).contains(action) ? min(index + 4, bytes.count) : index + 2
                text += "{raw " + bytes[index..<end].map { String(format: "%02X", $0) }.joined(separator: " ") + "}"
                index = end
                continue
            }
            switch byte {
            case 0x7B:
                text += "{{"
            case 0x0A:
                text += "\n"
            case 0x09:
                text += "\t"
            case 0x20...0x7E:
                text.append(Character(UnicodeScalar(byte)))
            default:
                text += String(format: "{raw %02X}", byte)
            }
            index += 1
        }
        return text
    }

    static func encode(_ text: String, format: Format = .via) throws -> [UInt8] {
        var output: [UInt8] = []
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "{" {
                if index + 1 < characters.count && characters[index + 1] == "{" {
                    output.append(0x7B)
                    index += 2
                    continue
                }
                guard let close = characters[index...].firstIndex(of: "}") else { throw MacroError.unclosedToken }
                let token = String(characters[(index + 1)..<close]).trimmingCharacters(in: .whitespaces)
                output += try encodeToken(token, format: format)
                index = close + 1
                continue
            }
            // 0x00 ends a macro and 0x01 starts an action, so only printable ASCII, tab and newline are allowed.
            guard let ascii = character.asciiValue, ascii == 0x09 || ascii == 0x0A || (0x20...0x7E).contains(ascii) else {
                throw MacroError.nonASCII(character)
            }
            output.append(ascii)
            index += 1
        }
        return output
    }

    private static func encodeToken(_ token: String, format: Format) throws -> [UInt8] {
        let parts = token.split(separator: " ").map(String.init)
        guard let operation = parts.first?.lowercased() else { throw MacroError.badToken(token) }
        let arguments = Array(parts.dropFirst())
        switch operation {
        case "tap", "down", "up":
            guard arguments.count == 1,
                let code = Keycodes.parseKeycode(arguments[0]),
                code > 0, code <= 0xFF
            else { throw MacroError.badToken(token) }
            let action: UInt8 = operation == "tap" ? 0x01 : (operation == "down" ? 0x02 : 0x03)
            return [0x01, action, UInt8(code)]
        case "delay":
            guard arguments.count == 1, let milliseconds = Int(arguments[0]), milliseconds >= 0 else {
                throw MacroError.badToken(token)
            }
            if format == .vial {
                guard milliseconds <= Format.vialMaxDelay else { throw MacroError.badToken(token) }
                return [0x01, 0x04, UInt8(milliseconds % 255 + 1), UInt8(milliseconds / 255 + 1)]
            }
            return [0x01, 0x04] + Array(String(milliseconds).utf8) + [0x7C]
        case "raw":
            var bytes: [UInt8] = []
            for argument in arguments {
                let digits = argument.lowercased().hasPrefix("0x") ? String(argument.dropFirst(2)) : argument
                guard let value = UInt8(digits, radix: 16), value != 0 else { throw MacroError.badToken(token) }
                bytes.append(value)
            }
            return bytes
        default:
            throw MacroError.badToken(token)
        }
    }

    /// Encodes all macros into one zero-padded buffer of exactly `size` bytes.
    static func buildBuffer(_ macros: [String], size: Int, format: Format = .via) throws -> [UInt8] {
        var bytes: [UInt8] = []
        for (index, macro) in macros.enumerated() {
            do {
                bytes += try encode(macro, format: format)
            } catch {
                throw MacroError.inMacro(index, error.localizedDescription)
            }
            bytes.append(0x00)
        }
        guard bytes.count <= size else { throw MacroError.tooLong(bytes.count, size) }
        return bytes + [UInt8](repeating: 0, count: size - bytes.count)
    }
}
