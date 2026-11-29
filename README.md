# KeyTuner

A native macOS (SwiftUI) configurator for VIA-enabled QMK keyboards, built for the **Keychron V10 Max (Alice layout)**. It talks to the keyboard over the same raw-HID VIA protocol that VIA and Keychron Launcher use, so changes are saved on the keyboard itself.

## What it does

- **Keymap:** draws the real Alice layout (rotated halves included) from the VIA JSON, on every layer (Mac, Mac Fn, Windows, Win Fn). Click a key and pick a keycode, or drag a keycode from the inspector onto any key. Drag one key onto another to copy it. ⌘Z undoes. Transparent keys on Fn layers show what they fall through to, faded.
- **Find by pressing:** turn it on and press a key on your keyboard to select it on screen.
- **Combine:** build ⌘-style combos, tap-for-key/hold-for-modifier keys and tap-for-key/hold-for-layer keys from parts, without knowing QMK's hex encoding. You can capture the base key by pressing it.
- **Knob:** click either side of the dial, or drag to turn it, to choose which direction to edit.
- **Lighting:** a live preview of the effect, a hue/saturation wheel with swatches, an effect gallery with search, and brightness and speed sliders. If the JSON has its own menus, KeyTuner uses them.
- **Macros:** press Record and type: text stays text, and shortcuts become `{down LCmd}{tap Space}{up LCmd}`-style tokens. You can also write `{tap Enter}`, `{down LCmd}`, `{up LCmd}` and `{delay 100}` tokens yourself.
- **Backup:** export or import the whole keymap as JSON, or reset to the factory keymap.

## Build

You need macOS 15 or later and Xcode 16+ (or the Command Line Tools with Swift 6). The code builds in the Swift 6 language mode.

```bash
Scripts/make-app.sh    # builds KeyTuner.app; drag it to /Applications
# or, for a quick run from Terminal:
swift run -c release
# run the unit tests:
swift test
```

To work on it in Xcode, run `open Package.swift`.

## First run

1. Plug the V10 Max in with USB-C and set the switch on the back to **Cable**. VIA doesn't work over Bluetooth or 2.4 GHz.
2. Close Keychron Launcher or VIA if either is open in a browser. Only one app should talk to the keyboard at a time.
3. Download the **V10 Max** JSON from Keychron's page "Firmware and JSON files of the Keychron QMK V and V Max series keyboards", unzip it, and click **Load VIA JSON…** in the sidebar. KeyTuner remembers it and connects to the keyboard it describes, even when a Keychron Link dongle is also plugged in. Without the JSON you get a plain row×column grid that still works.
4. **Export a backup** (Keyboard menu, or the backup button in the Keymap toolbar) before you change anything.

If macOS says access is denied, allow KeyTuner (or Terminal, when using `swift run`) under System Settings → Privacy & Security → Input Monitoring, then relaunch.

## Notes

- Keycodes follow QMK's current numbering (VIA protocol 12+), which Keychron's V Max firmware uses. If KeyTuner warns about an older protocol, update the firmware first.
- If the JSON has no lighting menus, the effect names are QMK's defaults. Your firmware may enable a different set, so an effect's name might not match what you see.
- Macros type ASCII as if on a US layout. The buffer is shared by all macros. The counter shows how much space is left.

## Project layout

All paths are under `Sources/KeyTuner/`.

- `App/`: app entry point and menu commands
- `HID/`: IOKit raw-HID discovery (`HIDManager`) and the 32-byte request/response channel (`HIDDevice`)
- `VIA/`: VIA commands (`VIAClient`), keycode names and the palette (`Keycodes`), macro buffer ⇄ text (`MacroCodec`)
- `Layout/`: VIA JSON parsing (`KeyboardDefinition`), the KLE layout parser and the lighting menus
- `Store/`: app state (`KeyboardStore`) and the backup file format
- `Views/`: SwiftUI UI: a sidebar for the keyboard and sections, the keymap canvas with a keycode inspector, lighting, and macros

Unit tests for the parsers and codecs live in `Tests/KeyTunerTests/`.

The app icon is drawn in code by `Scripts/render-icon.swift`. After changing it, run `Scripts/make-icon.sh` to regenerate `Resources/AppIcon.icns`.

## Licenses

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for code KeyTuner borrows from (kle-serial, MIT) and how it relates to QMK and VIA.
