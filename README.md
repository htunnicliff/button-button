# ButtonButton

ButtonButton is a native Mac app for configuring QMK keyboards that run **VIA** or **Vial** firmware. You can remap keys, set up lighting and record macros without opening a browser. It uses the same raw-HID protocol as VIA and Vial, so your changes are saved on the keyboard itself and follow it to any computer.

## What you can do

- **Remap keys on every layer.** ButtonButton draws your keyboard's real layout, including split and rotated ones like the Alice. Click a key and pick a keycode, drag a keycode onto a key, or drag one key onto another to copy it. ⌘Z undoes. On Fn layers, transparent keys show what they fall through to, faded.
- **Find a key by pressing it.** Turn on **Find by Pressing**, then press a key on the keyboard to select it on screen.
- **Build combined keys without QMK's hex codes.** Make shortcuts like ⌘Space, keys that type on tap and act as a modifier on hold, and keys that type on tap and switch layers on hold. You can capture the base key by pressing it.
- **Set up knobs.** Click either side of the dial, or drag to turn it, to choose which direction you're editing.
- **Adjust lighting.** You get a live preview of the effect, a hue and saturation wheel with swatches, a searchable effect gallery, and brightness and speed sliders. If your keyboard's definition has its own lighting menus, ButtonButton uses them.
- **Record macros.** Press Record and type: text stays text, and shortcuts become tokens such as `{down LCmd}{tap Space}{up LCmd}`. You can also write `{tap Enter}`, `{down LCmd}`, `{up LCmd}` and `{delay 100}` yourself.
- **Back up your keymap.** Export or import the whole keymap as a JSON file, or reset the keyboard to its factory keymap.
- **Use Vial features.** Tap dance, combos, key overrides and common QMK settings (tapping term, one-shot and auto-shift timing, mouse keys) are all editable. Vial keeps macros and some other settings locked until you hold an unlock key combination; ButtonButton shows you which keys to hold on a drawing of your keyboard.
- **See Keychron details.** On Keychron boards, ButtonButton shows the firmware version and the active Mac or Windows layer, and lets you change debounce settings.
- **Automate with Shortcuts.** The Set Keyboard Brightness, Set Keyboard Lighting Effect and Reconnect Keyboard actions work in Shortcuts and with Siri.

## Requirements

- A Mac with Apple silicon, running macOS 15 Sequoia or later
- A keyboard running QMK with VIA or Vial enabled, connected with a USB cable. VIA and Vial don't work over Bluetooth or a 2.4 GHz receiver.

## Install

1. Download the latest zip from the [Releases page](https://github.com/htunnicliff/button-button/releases/latest), unzip it, and move **ButtonButton** to your Applications folder.
2. Open ButtonButton. macOS says it can't verify the developer and won't open the app. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down to the message about ButtonButton, and click **Open Anyway**.

macOS asks for this because ButtonButton isn't notarized: notarization requires a paid Apple Developer account. The release is built from this repository's source by GitHub Actions, and each download has a SHA-256 checksum beside it on the release page. You need to click Open Anyway again after each update.

If you're comfortable in Terminal, you can skip steps 2 and 3 by removing the download quarantine instead:

```bash
xattr -dr com.apple.quarantine /Applications/ButtonButton.app
```

## First run

1. Plug the keyboard in with a USB cable. If it has a connection switch, set it to cable mode.
2. Quit VIA, Vial and any maker's configurator (such as Keychron Launcher), including browser tabs. Only one app can talk to the keyboard at a time.
3. Give ButtonButton a layout for your keyboard. Most of the time this happens on its own:
   - For keyboards in VIA's public library, ButtonButton downloads the layout when the keyboard connects.
   - Vial keyboards carry their layout in the firmware, so ButtonButton reads it from there.
   - Otherwise, download the VIA JSON file from your keyboard maker's website and click **Load VIA JSON…** in the sidebar.

   ButtonButton remembers each keyboard's layout. Without one, it shows the keys as a plain grid of rows and columns, which still works.
4. **Export a backup** before you change anything. Use the Keyboard menu or the backup button in the Keymap toolbar.

If macOS says access is denied, allow ButtonButton under **System Settings → Privacy & Security → Input Monitoring**, then quit and reopen it. After you update ButtonButton, macOS may treat the new version as a different app, so you may need to remove the old entry and allow it again.

## Good to know

- **Firmware version.** ButtonButton uses QMK's current keycode numbering (VIA protocol 12 or later). If it warns that your keyboard uses an older protocol, update the keyboard's firmware before remapping keys.
- **Lighting effect names.** When a keyboard's definition has no lighting menus, ButtonButton lists QMK's default effects. Your firmware may include a different set, so an effect's name might not match what the keyboard shows.
- **Macros.** Macros type ASCII characters as if on a US keyboard layout. All macros share one buffer on the keyboard; the counter shows how much space is left.
- **Privacy.** ButtonButton connects to the internet only to look up layouts in VIA's public library at usevia.app, and it sends only the keyboard's vendor and product IDs. You can turn the lookup off in Settings. Nothing else leaves your Mac.

## Troubleshooting

**ButtonButton doesn't find my keyboard.** Check that it's connected by cable, that VIA or Vial is enabled in its firmware, and that no other configurator is open. Then unplug the keyboard and plug it back in.

**Keys are in the wrong places, or there's only a grid.** ButtonButton has no layout for the keyboard. Load the maker's VIA JSON file from the sidebar.

**Something else is wrong.** ButtonButton writes to the macOS unified log. Run this in Terminal, reproduce the problem, and include the output when you [open an issue](https://github.com/htunnicliff/button-button/issues):

```bash
/usr/bin/log stream --predicate 'subsystem == "io.github.htunnicliff.buttonbutton"' --level info
```

## Build from source

Building it yourself avoids the Open Anyway step, because macOS only quarantines apps you download. You need macOS 15 or later and Xcode 16 or later.

```bash
git clone https://github.com/htunnicliff/button-button.git
```

```bash
cd button-button && Scripts/make-app.sh
```

This builds `ButtonButton.app` in the repository folder; move it to Applications. To work on the code in Xcode, run `open Package.swift`.

## Contributing

ButtonButton is a Swift package written in Swift 6. All sources live in `Sources/ButtonButton/`:

| Folder | Contents |
| --- | --- |
| `App/` | App entry point and menu commands |
| `HID/` | Finding keyboards over IOKit and the 32-byte raw-HID channel |
| `VIA/` | VIA commands, keycode names and the macro text format |
| `Vial/` | Vial's extra protocol: unlocking, tap dance, combos, key overrides and QMK settings |
| `Layout/` | VIA definition parsing, the KLE layout parser and lighting menus |
| `Store/` | App state, the VIA library lookup and the backup file format |
| `Vendor/` | Vendor extensions such as Keychron's |
| `Intents/` | Shortcuts and Siri actions |
| `Views/` | The SwiftUI interface |

Before you open a pull request:

- **Run the tests** with `swift test`. They cover the parsers and codecs and run whole flows against a simulated VIA and Vial keyboard. An opt-in check parses every definition VIA publishes and compares key positions with VIA's own parser: run `BUTTONBUTTON_CORPUS=1 swift test --filter DefinitionCorpusTests`.
- **Format the code** with `swift format format --in-place --recursive Sources Tests`. swift-format ships with the Swift toolchain, and `.swift-format` holds the rules.
- **Refresh the String Catalog** with `Scripts/update-strings.sh` if you changed any text the app shows. CI fails when `Resources/Localizable.xcstrings` is out of date. To add a language, open the catalog in Xcode and add it.

The app icon is drawn in code by `Scripts/render-icon.swift`. After changing it, run `Scripts/make-icon.sh` to regenerate `Resources/AppIcon.icon` (the layered macOS 26 icon) and `Resources/AppIcon.icns` (the flat fallback).

### How releases are made

GitHub Actions runs the CI workflow on every push and pull request: it lints, builds, tests, checks the String Catalog and uploads the built app as an artifact. Pushing a version tag such as `v1.2.0` runs the release workflow, which tests, builds the app with that version, and publishes it on the Releases page with its checksum and install notes. Builds are ad hoc signed and not notarized. The build number is the commit count.

## Licenses

ButtonButton includes code adapted from [kle-serial](https://github.com/ijprest/kle-serial) (MIT). See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for details and for how ButtonButton relates to QMK, VIA and Vial.
