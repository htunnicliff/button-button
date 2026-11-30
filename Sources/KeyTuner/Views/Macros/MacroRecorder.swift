import AppKit

/// Turns key presses into macro text: plain typing stays text, everything else becomes tokens.
enum MacroRecorder {
    /// The macro text for one key press, or nil if the press adds nothing (a modifier on its own, a key release).
    static func text(for key: CapturedKey) -> String? {
        guard key.phase == .down, !key.isModifier else { return nil }

        let chord = key.modifiers.intersection([.control, .option, .command])
        if !chord.isEmpty {
            // ⌘C and friends: hold the modifiers around a tap. Shift joins in when it is also held.
            let held = chord.union(key.modifiers.intersection(.shift))
            let modifiers: [(NSEvent.ModifierFlags, String)] = [
                (.control, "LCtl"), (.option, "LOpt"), (.shift, "LSft"), (.command, "LCmd"),
            ].filter { held.contains($0.0) }
            let downs = modifiers.map { "{down \($0.1)}" }.joined()
            let ups = modifiers.reversed().map { "{up \($0.1)}" }.joined()
            return downs + "{tap \(MacroCodec.keyToken(key.usage))}" + ups
        }

        switch key.usage {
        case 0x28: return "{tap Enter}"
        case 0x2B: return "{tap Tab}"
        case 0x2A: return "{tap Bksp}"
        default: break
        }

        // Printable characters are typed as text (Shift is already applied to them).
        if let characters = key.characters, characters.count == 1,
            let ascii = characters.first?.asciiValue, (0x20...0x7E).contains(ascii)
        {
            let typed = key.modifiers.contains(.shift) ? shifted(characters) : characters
            return typed == "{" ? "{{" : typed
        }
        return "{tap \(MacroCodec.keyToken(key.usage))}"
    }

    /// `charactersIgnoringModifiers` drops Shift, so apply it for a US layout.
    private static func shifted(_ text: String) -> String {
        let map: [Character: Character] = [
            "1": "!", "2": "@", "3": "#", "4": "$", "5": "%", "6": "^", "7": "&", "8": "*", "9": "(", "0": ")",
            "-": "_", "=": "+", "[": "{", "]": "}", "\\": "|", ";": ":", "'": "\"", ",": "<", ".": ">", "/": "?", "`": "~",
        ]
        guard let character = text.first else { return text }
        if let mapped = map[character] { return String(mapped) }
        return text.uppercased()
    }
}
