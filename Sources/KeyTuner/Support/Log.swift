import Foundation
import os

/// Unified logging. View with Console.app (filter by subsystem "local.keytuner") or
/// `log stream --predicate 'subsystem == "local.keytuner"' --level debug`.
enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "local.keytuner"

    /// USB discovery and raw reports.
    static let hid = Logger(subsystem: subsystem, category: "HID")
    /// Connecting, reading and writing keyboards.
    static let keyboard = Logger(subsystem: subsystem, category: "Keyboard")
    /// Layout definitions: files, VIA's library, Vial firmware.
    static let layouts = Logger(subsystem: subsystem, category: "Layouts")
    /// Vial and manufacturer extensions.
    static let extensions = Logger(subsystem: subsystem, category: "Extensions")
}
