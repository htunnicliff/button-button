import SwiftUI

/// Extra, manufacturer-specific features some firmware offers beyond VIA.
///
/// Extensions are found by asking the firmware, never by vendor id: each type's `detect` sends a
/// command only its firmware understands, and VIA firmware without it answers "unhandled".
@MainActor
protocol VendorExtension: AnyObject {
    /// Shown in the sidebar, e.g. "Keychron".
    var vendorName: String { get }
    /// Facts for the device card, e.g. firmware version.
    var details: [(label: String, value: String)] { get }
    /// Capabilities the firmware reports, as short tags.
    var capabilities: [String] { get }
    /// The base layer the keyboard is using right now (e.g. a Mac/Windows switch), if the firmware says.
    var activeBaseLayer: Int? { get }
    /// Whether `settingsView` has anything to show.
    var hasSettings: Bool { get }
    /// The extension's own settings panel.
    func settingsView() -> AnyView
    /// Reads current values again (after a reload).
    func refresh() async
}

enum VendorExtensions {
    /// Every known extension, in the order they are tried.
    static func detect(client: VIAClient, store: KeyboardStore) async -> (any VendorExtension)? {
        if let keychron = await KeychronExtension.detect(client: client, store: store) {
            Log.extensions.info("Keychron extensions detected")
            return keychron
        }
        return nil
    }
}
