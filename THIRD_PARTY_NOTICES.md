# Third-party notices

ButtonButton has no package dependencies. It links only Apple system frameworks (SwiftUI, AppKit, IOKit).

## kle-serial

`Sources/ButtonButton/Layout/KLEParser.swift` follows the position-tracking rules of kle-serial and copies its legend-alignment table (`labelMap`).

- Project: https://github.com/ijprest/kle-serial
- License: MIT

```text
MIT License

Copyright (c) 2013-2019 Ian Prest

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## QMK and VIA (interoperability only)

ButtonButton is an independent implementation. It contains no code from QMK Firmware (GPL-2.0-or-later), the VIA app (GPL-3.0), Vial (vial-gui and vial-qmk, GPL-2.0) or Keychron's QMK fork (GPL-2.0). To talk to keyboards it uses their protocols' public interfaces:

- VIA raw-HID command IDs, packet layout and layout-option packing (QMK `quantum/via.h`, the VIA app)
- VIA's stock lighting menus (channels, value IDs and QMK's RGB Light effect names) and its `showIf` condition syntax
- QMK keycode numbers (from QMK's keycode spec in `data/constants/keycodes`) and the send_string macro byte format
- The names of QMK's RGB Matrix effects, used as dropdown labels when a VIA JSON has no lighting menus
- Vial's command IDs, entry layouts (tap dance, combos, key overrides), QMK setting IDs and sizes, and macro delay encoding (vial-qmk `quantum/vial.h`, `qmk_settings.c`, `dynamic_keymap.c`)
- Keychron's extra command IDs and feature bits (Keychron's QMK fork, `keyboards/keychron/common`)

The KLE layout handling also follows how VIA's definition reader positions keys and layout options, so layouts match VIA.

## Keyboard definitions

No keyboard definitions are bundled. ButtonButton loads the JSON a person picks, downloads a keyboard's definition from VIA's public library (usevia.app) when asked or automatically (sending only the vendor and product id), or reads it from Vial firmware. Definitions are stored only on the person's Mac. The opt-in corpus tests download VIA's definitions at test time; none are committed.

## Trademarks

Keychron, VIA, Vial and QMK are names of their respective owners. ButtonButton isn't affiliated with or endorsed by them.
