# ButtonButton

A native macOS (SwiftUI) configurator for QMK keyboards running **VIA** or **Vial** firmware. It talks to the keyboard over the same raw-HID protocol those apps use, so changes are saved on the keyboard itself. It started as a tool for the Keychron V10 Max (Alice layout) and works with any VIA or Vial board.

ButtonButton was called KeyTuner until November 2026. On first launch it moves KeyTuner's saved layouts and settings over.

## What it does

- **Keymap:** draws the real Alice layout (rotated halves included) from the VIA JSON, on every layer (Mac, Mac Fn, Windows, Win Fn). Click a key and pick a keycode, or drag a keycode from the inspector onto any key. Drag one key onto another to copy it. ⌘Z undoes. Transparent keys on Fn layers show what they fall through to, faded.
- **Find by pressing:** turn it on and press a key on your keyboard to select it on screen.
- **Combine:** build ⌘-style combos, tap-for-key/hold-for-modifier keys and tap-for-key/hold-for-layer keys from parts, without knowing QMK's hex encoding. You can capture the base key by pressing it.
- **Knob:** click either side of the dial, or drag to turn it, to choose which direction to edit.
- **Lighting:** a live preview of the effect, a hue/saturation wheel with swatches, an effect gallery with search, and brightness and speed sliders. If the JSON has its own menus, ButtonButton uses them.
- **Macros:** press Record and type: text stays text, and shortcuts become `{down LCmd}{tap Space}{up LCmd}`-style tokens. You can also write `{tap Enter}`, `{down LCmd}`, `{up LCmd}` and `{delay 100}` tokens yourself.
- **Backup:** export or import the whole keymap as JSON, or reset to the factory keymap.
- **Layouts for any keyboard:** ButtonButton remembers a layout per keyboard. If it has none, it downloads one from VIA's public library (you can turn this off in Settings), reads it from the firmware on Vial boards, or you can load the maker's VIA JSON.
- **Vial:** tap dance, combos, key overrides and common QMK settings (tapping term, one-shot and auto-shift timing, mouse keys). Vial keeps macros and other powerful settings locked until you hold an unlock key combination; ButtonButton shows which keys on a drawing of your keyboard.
- **Shortcuts and Siri:** "Set Keyboard Brightness", "Set Keyboard Lighting Effect" and "Reconnect Keyboard" actions.
- **Keychron extras:** firmware version, the active Mac/Windows layer, and debounce settings, detected by asking the firmware.

## Build

You need macOS 15 or later and Xcode 16+ (or the Command Line Tools with Swift 6). The code builds in the Swift 6 language mode.

```bash
Scripts/make-app.sh    # builds ButtonButton.app; drag it to /Applications (see Distribution to share it)
# or, for a quick run from Terminal:
swift run -c release
# run the unit tests:
swift test
```

To work on it in Xcode, run `open Package.swift`.

## First run

1. Plug the V10 Max in with USB-C and set the switch on the back to **Cable**. VIA doesn't work over Bluetooth or 2.4 GHz.
2. Close Keychron Launcher or VIA if either is open in a browser. Only one app should talk to the keyboard at a time.
3. Download the **V10 Max** JSON from Keychron's page "Firmware and JSON files of the Keychron QMK V and V Max series keyboards", unzip it, and click **Load VIA JSON…** in the sidebar. ButtonButton remembers it and connects to the keyboard it describes, even when a Keychron Link dongle is also plugged in. Without the JSON you get a plain row×column grid that still works.
4. **Export a backup** (Keyboard menu, or the backup button in the Keymap toolbar) before you change anything.

If macOS says access is denied, allow ButtonButton (or Terminal, when using `swift run`) under System Settings → Privacy & Security → Input Monitoring, then relaunch.

## Notes

- Keycodes follow QMK's current numbering (VIA protocol 12+), which Keychron's V Max firmware uses. If ButtonButton warns about an older protocol, update the firmware first.
- If the JSON has no lighting menus, the effect names are QMK's defaults. Your firmware may enable a different set, so an effect's name might not match what you see.
- Macros type ASCII as if on a US layout. The buffer is shared by all macros. The counter shows how much space is left.

## Project layout

All paths are under `Sources/ButtonButton/`.

- `App/`: app entry point and menu commands
- `HID/`: IOKit raw-HID discovery (`HIDManager`) and the 32-byte request/response channel (`HIDDevice`)
- `VIA/`: VIA commands (`VIAClient`), keycode names and the palette (`Keycodes`), macro buffer ⇄ text (`MacroCodec`)
- `Layout/`: VIA JSON parsing (`KeyboardDefinition`), the KLE layout parser and the lighting menus
- `Store/`: app state (`KeyboardStore`) and the backup file format
- `Views/`: SwiftUI UI: a sidebar for the keyboard and sections, the keymap canvas with a keycode inspector, lighting, and macros

Unit tests for the parsers and codecs live in `Tests/ButtonButtonTests/`.

The app icon is drawn in code by `Scripts/render-icon.swift`. After changing it, run `Scripts/make-icon.sh` to regenerate `Resources/AppIcon.icns`.

## Tests

`swift test` runs the unit tests and whole-flow tests against a simulated VIA (and Vial) keyboard. Two opt-in checks parse every keyboard definition VIA publishes and compare key positions with VIA's own parse:

```bash
BUTTONBUTTON_CORPUS=1 swift test --filter DefinitionCorpusTests
```

Add `BUTTONBUTTON_VIA_KEYBOARDS=/path/to/the-via/keyboards` to include the source definitions from a local checkout.

## Logs

ButtonButton logs to the unified log under the subsystem `local.buttonbutton` (categories HID, Keyboard, Layouts, Extensions). Watch it live with:

```bash
/usr/bin/log stream --predicate 'subsystem == "local.buttonbutton"' --level info
```

## Releases

Two GitHub Actions workflows live in `.github/workflows/`:

- **CI** (every push and pull request): swift-format lint, build, tests, a check that the String Catalog is current, and an ad-hoc-signed `ButtonButton.app` uploaded as a build artifact.
- **Release** (push a tag such as `v1.2.0`): tests, builds with the tag's version, signs with your Developer ID and the Hardened Runtime, notarizes and staples, then publishes a GitHub release with the zipped app and its SHA-256.

The release workflow needs these repository secrets:

| Secret | What it holds |
| --- | --- |
| `DEVELOPER_ID_CERTIFICATE_P12` | Your "Developer ID Application" certificate and private key, exported as .p12 and base64-encoded (`base64 -i cert.p12 \| pbcopy`) |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | The .p12 export password |
| `DEVELOPER_ID_IDENTITY` | The identity name, e.g. `Developer ID Application: Your Name (TEAMID)` |
| `APP_STORE_CONNECT_KEY_ID` | An App Store Connect API key's ID (Users and Access → Integrations → Keys) |
| `APP_STORE_CONNECT_ISSUER_ID` | That key's issuer ID |
| `APP_STORE_CONNECT_KEY_P8` | The downloaded `AuthKey_<id>.p8`, base64-encoded |

Before the first public release, change `BUNDLE_IDENTIFIER` in `Config/version.env` from `local.buttonbutton` to a reverse-DNS name you own.

## Distribution

`Scripts/make-app.sh` signs ad hoc by default, which runs on your own Mac. To share the app, sign with a Developer ID and notarize it (the Hardened Runtime is turned on automatically; ButtonButton isn't sandboxed):

```bash
CODESIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" Scripts/make-app.sh
```

```bash
Scripts/notarize.sh
```

The version lives in `Config/version.env` (the release workflow overrides it from the tag); the build number is the commit count.

## Localization

User-facing text lives in `Resources/Localizable.xcstrings`. After changing text, refresh the catalog (CI fails if you forget):

```bash
Scripts/update-strings.sh
```

To add a language, open the catalog in Xcode and add it; `make-app.sh` compiles the catalog into the app.

## App icon

`Resources/AppIcon.icon` is an Icon Composer document (macOS 26's layered Liquid Glass icons); `make-app.sh` compiles it with `actool`. `Resources/AppIcon.icns` is the flat fallback. Both come from `Scripts/render-icon.swift` via `Scripts/make-icon.sh`.

## Formatting

The code is formatted with swift-format, which ships with the Swift toolchain. `.swift-format` holds the rules and `.editorconfig` the editor basics.

```bash
swift format lint --recursive Sources Tests          # check
swift format format --in-place --recursive Sources Tests  # fix
```

## Licenses

See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for code ButtonButton borrows from (kle-serial, MIT) and how it relates to QMK and VIA.
