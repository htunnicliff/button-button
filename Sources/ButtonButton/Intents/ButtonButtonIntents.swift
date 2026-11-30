import AppIntents
import Foundation

/// Shortcuts and Siri actions. They act on the keyboard ButtonButton is connected to, so they open the app.

struct SetLightingBrightnessIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Keyboard Brightness"
    static let description = IntentDescription("Sets the lighting brightness of the keyboard connected to ButtonButton.")
    static let openAppWhenRun = true

    @Parameter(title: "Brightness", description: "0 to 100 percent", inclusiveRange: (0, 100))
    var percent: Int

    @Dependency var store: KeyboardStore

    static var parameterSummary: some ParameterSummary {
        Summary("Set keyboard brightness to \(\.$percent)%")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await store.waitForKeyboard()
        guard store.setBrightness(percent: percent) else { throw ButtonButtonIntentError.noLighting }
        return .result()
    }
}

struct SetLightingEffectIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Keyboard Lighting Effect"
    static let description = IntentDescription("Switches the lighting effect of the keyboard connected to ButtonButton, by name.")
    static let openAppWhenRun = true

    @Parameter(title: "Effect", description: "An effect name as shown in ButtonButton, such as Breathing or Solid Color")
    var effect: String

    @Dependency var store: KeyboardStore

    static var parameterSummary: some ParameterSummary {
        Summary("Set keyboard lighting to \(\.$effect)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        try await store.waitForKeyboard()
        guard let applied = store.setEffect(named: effect) else { throw ButtonButtonIntentError.unknownEffect(effect) }
        return .result(dialog: "Lighting set to \(applied).")
    }
}

struct ReconnectKeyboardIntent: AppIntent {
    static let title: LocalizedStringResource = "Reconnect Keyboard"
    static let description = IntentDescription("Reads everything from the keyboard again.")
    static let openAppWhenRun = true

    @Dependency var store: KeyboardStore

    @MainActor
    func perform() async throws -> some IntentResult {
        try await store.waitForKeyboard()
        await store.reloadAll()
        return .result()
    }
}

enum ButtonButtonIntentError: Error, CustomLocalizedStringResourceConvertible {
    case noKeyboard
    case noLighting
    case unknownEffect(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .noKeyboard: "No keyboard is connected to ButtonButton. Plug it in with a cable."
        case .noLighting: "The connected keyboard has no brightness control ButtonButton can set."
        case .unknownEffect(let name): "The keyboard has no lighting effect called \(name)."
        }
    }
}

struct ButtonButtonShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetLightingEffectIntent(),
            phrases: ["Set \(.applicationName) lighting effect", "Change keyboard lighting in \(.applicationName)"],
            shortTitle: "Lighting Effect",
            systemImageName: "lightbulb.max"
        )
        AppShortcut(
            intent: SetLightingBrightnessIntent(),
            phrases: ["Set keyboard brightness in \(.applicationName)"],
            shortTitle: "Brightness",
            systemImageName: "sun.max"
        )
        AppShortcut(
            intent: ReconnectKeyboardIntent(),
            phrases: ["Reconnect my keyboard in \(.applicationName)"],
            shortTitle: "Reconnect",
            systemImageName: "arrow.clockwise"
        )
    }
}

// MARK: - Store actions used by intents

extension KeyboardStore {
    /// Waits up to five seconds for the app to finish connecting (an intent may launch it).
    func waitForKeyboard() async throws {
        for _ in 0..<50 {
            if isConnected && !busy { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw ButtonButtonIntentError.noKeyboard
    }

    /// Sets the first brightness control the keyboard answered. Returns false if there is none.
    func setBrightness(percent: Int) -> Bool {
        guard let control = lightingControls.first(where: { $0.label.localizedCaseInsensitiveContains("bright") }),
            case .range(let low, let high) = control.kind
        else { return false }
        let value = low + (high - low) * min(max(percent, 0), 100) / 100
        let bytes: [UInt8] =
            control.byteCount == 2
            ? [UInt8(truncatingIfNeeded: value >> 8), UInt8(truncatingIfNeeded: value)] : [UInt8(clamping: value)]
        updateLighting(control, bytes, send: true)
        return true
    }

    /// Picks the effect whose name matches (ignoring case and punctuation). Returns its display name.
    func setEffect(named name: String) -> String? {
        func normalised(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let wanted = normalised(name)
        for control in lightingControls {
            guard case .dropdown(let options) = control.kind,
                let option = options.first(where: { normalised($0.label) == wanted })
                    ?? options.first(where: { normalised($0.label).contains(wanted) })
            else { continue }
            updateLighting(control, [UInt8(clamping: option.value)], send: true)
            return option.label
        }
        return nil
    }
}
