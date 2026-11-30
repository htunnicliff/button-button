import Foundation

/// What ButtonButton knows about a Vial keyboard's extra features.
struct VialState {
    let protocolVersion: Int
    var unlock: VialClient.UnlockStatus?
    var tapDances: [VialTapDance] = []
    var combos: [VialCombo] = []
    var keyOverrides: [VialKeyOverride] = []
    /// Supported settings ButtonButton knows, with their current values.
    var settings: [VialSetting] = []
    var settingValues: [Int: Int] = [:]

    /// Insecure builds and boards without an unlock combo report no keys and count as unlocked.
    var isUnlocked: Bool { unlock?.unlocked ?? true }
}
