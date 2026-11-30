import Foundation

/// Every UserDefaults key ButtonButton uses, in one place.
enum SettingsKey {
    /// Bool, default true: look up unknown keyboards in VIA's library.
    static let downloadLayoutsFromVIA = "downloadLayoutsFromVIA"

    /// [Int]: the layout options last chosen for a keyboard ("VVVV-PPPP"), used when the board can't say.
    static func layoutChoices(keyboard: String) -> String {
        "layoutChoices.\(keyboard)"
    }
}
