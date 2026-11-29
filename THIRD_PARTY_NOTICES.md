# Third-party notices

KeyTuner has no package dependencies. It links only Apple system frameworks (SwiftUI, AppKit, IOKit).

## kle-serial

`Sources/KeyTuner/Layout/KLEParser.swift` follows the position-tracking rules of kle-serial and copies its legend-alignment table (`labelMap`).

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

KeyTuner is an independent implementation. It contains no code from QMK Firmware (GPL-2.0-or-later) or the VIA app (GPL-3.0). To talk to the keyboard it uses the protocol's public interface:

- VIA raw-HID command IDs and packet layout (QMK `quantum/via.h`)
- QMK keycode numbers (keycodes v1) and the send_string macro byte format
- The names of QMK's RGB Matrix effects, used as dropdown labels when a VIA JSON has no lighting menus

## Keyboard definitions

VIA JSON files (such as the one Keychron publishes for the V10 Max) are not bundled. Users download them and load them at run time.

## Trademarks

Keychron, VIA and QMK are names of their respective owners. KeyTuner isn't affiliated with or endorsed by them.
