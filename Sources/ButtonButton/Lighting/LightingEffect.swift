import Foundation

/// What a QMK RGB Matrix effect looks like, recognised from its name, so ButtonButton can preview it.
///
/// Effect lists come from the firmware's VIA JSON (or QMK's defaults), so only names are known.
/// Names are normalised (lowercase, letters and digits only) and matched from most to least specific.
enum LightingEffect: Equatable {
    /// How a key's light is chosen.
    enum Palette: Equatable {
        /// The colour picked in ButtonButton.
        case chosen
        /// The full rainbow.
        case rainbow
    }

    /// Which channel a single-colour animation varies.
    enum Channel: Equatable { case brightness, saturation }

    /// How a reactive effect lights up around a pressed key.
    enum Reaction: Equatable {
        /// Only the pressed key.
        case key
        /// A soft spot around the pressed key.
        case wide
        /// The pressed key's whole row and column.
        case cross
        /// Light running away from the key along its row and column.
        case nexus
        /// A ring spreading out from the key.
        case splash
    }

    case off
    case solid
    case breathing
    /// Static gradient across the board, along x (left-right) or y (up-down).
    case gradient(vertical: Bool)
    /// Modifier keys in a second colour.
    case alphasMods
    /// A bright (or saturated) band sweeping left to right.
    case band(Channel)
    /// A three-blade pinwheel of brightness or saturation spinning around the centre.
    case bandPinwheel(Channel)
    /// A spinning spiral of brightness or saturation.
    case bandSpiral(Channel)
    /// The whole board changes colour together through the rainbow.
    case cycleAll
    /// A rainbow scrolling across the board.
    case cycleScroll(vertical: Bool)
    /// A rainbow scrolling from the edges into the centre (or two centres when `dual`).
    case cycleOutIn(dual: Bool)
    case chevron
    case cyclePinwheel
    case cycleSpiral
    /// A rainbow sweeping around the centre like a lighthouse; `tight` repeats it twice.
    case beacon(tight: Bool)
    /// Two rainbow pinwheels, one per half, spinning opposite ways.
    case rainbowPinwheels
    /// Keys change to random colours one at a time; `jellybean` also varies saturation.
    case raindrops(jellybean: Bool)
    /// The chosen hue swings slightly: all at once, as a pendulum, or as a wave.
    case hueBreathing, huePendulum, hueWave
    case typingHeatmap
    case digitalRain
    /// Random keys flash in random colours.
    case pixelRain
    /// Random colours flowing along the board.
    case pixelFlow
    /// Pulses spreading out to the left and right edges.
    case pixelFractal
    /// Random keys twinkle in the chosen colour.
    case starlight
    /// Keychron: every key keeps its own colour, set per key in Keychron Launcher.
    case perKey
    /// Keychron "Mix RGB": the board split into zones that each run their own effect.
    case mixed
    /// Light reacts to key presses. `restingLit` keeps unpressed keys lit in the chosen colour.
    case reactive(Reaction, palette: Palette, multi: Bool, restingLit: Bool)

    init(name: String) {
        let key = name.lowercased().filter { $0.isLetter || $0.isNumber }
        func has(_ fragment: String) -> Bool { key.contains(fragment) }
        let channel: Channel = has("sat") ? .saturation : .brightness

        if key.isEmpty || key == "none" || has("off") {
            self = .off
        } else if has("perkey") {
            self = .perKey
        } else if has("mix") {
            // Keychron's firmware spells it "Mix PGB" in some JSON files.
            self = .mixed
        } else if has("reactive") || has("splash") {
            let multi = has("multi")
            if has("splash") {
                self = .reactive(.splash, palette: has("solid") ? .chosen : .rainbow, multi: multi, restingLit: false)
            } else if has("nexus") {
                self = .reactive(.nexus, palette: .chosen, multi: multi, restingLit: false)
            } else if has("cross") {
                self = .reactive(.cross, palette: .chosen, multi: multi, restingLit: false)
            } else if has("wide") {
                self = .reactive(.wide, palette: .chosen, multi: multi, restingLit: false)
            } else if has("simple") {
                self = .reactive(.key, palette: .chosen, multi: false, restingLit: false)
            } else {
                // Plain "Solid Reactive": everything lit, pressed keys shift hue and fade back.
                self = .reactive(.key, palette: .chosen, multi: true, restingLit: true)
            }
        } else if has("heatmap") {
            self = .typingHeatmap
        } else if has("digitalrain") {
            self = .digitalRain
        } else if has("jellybean") {
            self = .raindrops(jellybean: true)
        } else if has("pixelrain") {
            self = .pixelRain
        } else if has("raindrop") {
            self = .raindrops(jellybean: false)
        } else if has("pixelflow") || has("riverflow") {
            self = .pixelFlow
        } else if has("pixelfractal") {
            self = .pixelFractal
        } else if has("starlight") {
            self = .starlight
        } else if has("alphas") {
            self = .alphasMods
        } else if has("gradient") {
            self = .gradient(vertical: has("updown"))
        } else if has("huebreath") {
            self = .hueBreathing
        } else if has("huependulum") {
            self = .huePendulum
        } else if has("huewave") {
            self = .hueWave
        } else if has("breath") {
            self = .breathing
        } else if has("band") {
            if has("pinwheel") {
                self = .bandPinwheel(channel)
            } else if has("spiral") {
                self = .bandSpiral(channel)
            } else {
                self = .band(channel)
            }
        } else if has("rainbowpinwheels") {
            self = .rainbowPinwheels
        } else if has("chevron") {
            self = .chevron
        } else if has("beacon") {
            self = .beacon(tight: has("rainbowbeacon"))
        } else if has("cycleall") {
            self = .cycleAll
        } else if has("outin") {
            self = .cycleOutIn(dual: has("dual"))
        } else if has("pinwheel") {
            self = .cyclePinwheel
        } else if has("spiral") {
            self = .cycleSpiral
        } else if has("updown") {
            self = .cycleScroll(vertical: true)
        } else if has("leftright") || has("cycle") || has("rainbow") {
            self = .cycleScroll(vertical: false)
        } else {
            self = .solid
        }
    }

    /// Whether the effect changes over time (static ones don't need to animate).
    var isAnimated: Bool {
        switch self {
        case .off, .solid, .gradient, .alphasMods, .perKey: false
        default: true
        }
    }
}

/// A key's light as hue, saturation and brightness, each 0…1.
struct KeyLight: Equatable {
    var hue: Double
    var saturation: Double
    var brightness: Double
}

/// Computes what a key shows for an effect at a moment in time.
struct EffectRenderer {
    let effect: LightingEffect
    /// The chosen colour, 0…1.
    var hue = 0.0
    var saturation = 1.0

    /// - Parameters:
    ///   - x: Key centre from the left edge, 0…1.
    ///   - y: Key centre from the top edge, 0…1.
    ///   - row, column: Integer key position, used to give each key stable randomness.
    ///   - isModifier: Whether the key is a modifier (for Alphas Mods).
    ///   - time: Seconds, already scaled by the effect speed.
    func light(x: Double, y: Double, row: Int, column: Int, isModifier: Bool, time t: Double) -> KeyLight {
        let chosen = KeyLight(hue: hue, saturation: saturation, brightness: 1)
        let dx = (x - 0.5) * 2.4  // the board is wider than tall
        let dy = y - 0.5
        let angle = atan2(dy, dx) / (2 * .pi)  // −0.5…0.5
        let distance = hypot(dx, dy)
        let seed = Self.scatter(row, column)

        func rainbow(_ position: Double) -> KeyLight {
            KeyLight(hue: Self.wrap(position), saturation: 1, brightness: 1)
        }
        func vary(_ channel: LightingEffect.Channel, _ level: Double) -> KeyLight {
            switch channel {
            case .brightness: KeyLight(hue: hue, saturation: saturation, brightness: 0.12 + 0.88 * level)
            case .saturation: KeyLight(hue: hue, saturation: saturation * level, brightness: 1)
            }
        }

        switch effect {
        case .off:
            return KeyLight(hue: 0, saturation: 0, brightness: 0)
        case .solid:
            return chosen
        case .breathing:
            return KeyLight(hue: hue, saturation: saturation, brightness: 0.1 + 0.9 * (sin(t * 1.6) + 1) / 2)
        case .gradient(let vertical):
            return KeyLight(hue: Self.wrap(hue + (vertical ? y : x) * 0.35), saturation: saturation, brightness: 1)
        case .alphasMods:
            return isModifier ? KeyLight(hue: Self.wrap(hue + 0.4), saturation: saturation, brightness: 1) : chosen
        case .band(let channel):
            let phase = (t * 0.25).truncatingRemainder(dividingBy: 1.4) - 0.2
            return vary(channel, max(0, 1 - abs(x - phase) * 4))
        case .bandPinwheel(let channel):
            return vary(channel, (cos((angle - t * 0.2) * 2 * .pi * 3) + 1) / 2)
        case .bandSpiral(let channel):
            return vary(channel, (cos((angle + distance * 0.9 - t * 0.2) * 2 * .pi) + 1) / 2)
        case .cycleAll:
            return rainbow(t * 0.1)
        case .cycleScroll(let vertical):
            return rainbow((vertical ? y : x) - t * 0.12)
        case .cycleOutIn(let dual):
            let reach = dual ? hypot(abs(dx) - 0.6, dy) : distance
            return rainbow(reach * 0.8 + t * 0.12)
        case .chevron:
            return rainbow(x - abs(y - 0.5) * 0.6 - t * 0.12)
        case .cyclePinwheel:
            return rainbow(angle + t * 0.12)
        case .cycleSpiral:
            return rainbow(angle + distance * 0.8 - t * 0.12)
        case .beacon(let tight):
            return rainbow(angle * (tight ? 2 : 1) + t * 0.15)
        case .rainbowPinwheels:
            let side = x < 0.5 ? -1.0 : 1.0
            let localAngle = atan2(dy, (x - (side < 0 ? 0.25 : 0.75)) * 2.4) / (2 * .pi)
            return rainbow(localAngle * side + t * 0.15)
        case .raindrops(let jellybean):
            let epoch = floor(t * 0.6 + seed * 6)
            let random = Self.scatter(row &+ Int(epoch) &* 31, column)
            return KeyLight(
                hue: Self.wrap(hue + (random - 0.5) * 0.6),
                saturation: jellybean ? 0.4 + 0.6 * Self.scatter(column, row &+ Int(epoch)) : saturation,
                brightness: 1)
        case .hueBreathing:
            return KeyLight(hue: Self.wrap(hue + 0.07 * sin(t * 1.4)), saturation: saturation, brightness: 1)
        case .huePendulum:
            return KeyLight(hue: Self.wrap(hue + 0.08 * sin(x * 5 - 3 * sin(t * 0.9))), saturation: saturation, brightness: 1)
        case .hueWave:
            return KeyLight(hue: Self.wrap(hue + 0.08 * sin(x * 6 - t * 2.4)), saturation: saturation, brightness: 1)
        case .typingHeatmap:
            // Home-row keys run hot, edges stay cool; presses flare up.
            let heat = max(0, 1 - hypot(dx * 0.7, (y - 0.45) * 1.6)) * (0.75 + 0.25 * sin(t * 2 + seed * 9))
            return KeyLight(hue: 0.66 * (1 - heat), saturation: 1, brightness: 0.25 + 0.75 * heat)
        case .digitalRain:
            let fall = (y - t * 0.35 - Self.scatter(column, 7) * 3).truncatingRemainder(dividingBy: 1.3)
            let level = max(0, 1 - abs(fall < 0 ? fall + 1.3 : fall) * 3.5)
            return KeyLight(hue: 0.33, saturation: level > 0.85 ? 0.3 : 1, brightness: 0.05 + 0.95 * level)
        case .pixelRain:
            let level = max(0, sin(t * 1.3 + seed * 40) - 0.7) / 0.3
            return KeyLight(hue: Self.scatter(column &* 3, row &+ Int(t)), saturation: 1, brightness: level)
        case .pixelFlow:
            return KeyLight(hue: Self.wrap(Self.scatter(Int((x * 14 - t * 3).rounded(.down)), 1)), saturation: 1, brightness: 1)
        case .pixelFractal:
            let level = (sin(abs(x - 0.5) * 12 - t * 3) + 1) / 2
            return KeyLight(hue: hue, saturation: saturation, brightness: level > 0.6 ? 1 : 0.05)
        case .starlight:
            let level = max(0, sin(t * 1.2 + seed * 30))
            return KeyLight(hue: hue, saturation: saturation, brightness: 0.08 + 0.92 * level * level)
        case .perKey:
            return KeyLight(hue: seed, saturation: 0.55 + 0.45 * Self.scatter(column, row), brightness: 1)
        case .mixed:
            // Three zones: a slow rainbow, the chosen colour breathing, and a scrolling rainbow.
            switch x {
            case ..<0.33: return rainbow(t * 0.08)
            case ..<0.66: return KeyLight(hue: hue, saturation: saturation, brightness: 0.2 + 0.8 * (sin(t * 1.6) + 1) / 2)
            default: return rainbow(x - t * 0.12)
            }
        case .reactive(let reaction, let palette, let multi, let restingLit):
            return reactive(
                reaction, palette: palette, multi: multi, restingLit: restingLit,
                x: x, y: y, row: row, column: column, time: t)
        }
    }

    /// Simulates someone typing: every 0.7 s a pseudo-random key is pressed.
    private func reactive(
        _ reaction: LightingEffect.Reaction, palette: LightingEffect.Palette, multi: Bool,
        restingLit: Bool, x: Double, y: Double, row: Int, column: Int, time t: Double
    ) -> KeyLight {
        let interval = 0.7
        let lifetime = multi ? 2.1 : interval
        var level = 0.0
        var ringHue = hue
        var press = floor(t / interval)
        while press * interval > t - lifetime {
            let age = t - press * interval
            let pressX = 0.1 + 0.8 * Self.scatter(Int(press), 3)
            let pressY = 0.1 + 0.8 * Self.scatter(Int(press), 11)
            let pressRow = Int(pressY * 5)
            let fade = max(0, 1 - age / lifetime)
            let ddx = (x - pressX) * 2.4
            let ddy = y - pressY
            let distance = hypot(ddx, ddy)
            var hit = 0.0
            switch reaction {
            case .key:
                hit = row == pressRow && abs(x - pressX) < 0.04 ? fade : 0
            case .wide:
                hit = max(0, 1 - distance / 0.35) * fade
            case .cross:
                hit = (row == pressRow || abs(x - pressX) < 0.04) ? fade : 0
            case .nexus:
                let travel = age * 1.6
                let onRow = row == pressRow && abs(abs(ddx) - travel) < 0.18
                let onColumn = abs(x - pressX) < 0.04 && abs(abs(ddy) - travel * 0.4) < 0.12
                hit = onRow || onColumn ? fade : 0
            case .splash:
                hit = max(0, 1 - abs(distance - age * 1.4) / 0.18) * fade
                ringHue = palette == .rainbow ? Self.wrap(distance * 0.8 + press * 0.1) : hue
            }
            level = max(level, hit)
            press -= 1
        }
        if restingLit {
            // Pressed keys jump to a shifted hue, then fade back to the chosen colour.
            return KeyLight(hue: Self.wrap(hue + 0.35 * level), saturation: saturation, brightness: 1)
        }
        return KeyLight(hue: ringHue, saturation: palette == .rainbow ? 1 : saturation, brightness: level)
    }

    static func wrap(_ value: Double) -> Double {
        let remainder = value.truncatingRemainder(dividingBy: 1)
        return remainder < 0 ? remainder + 1 : remainder
    }

    /// A stable pseudo-random 0…1 per pair of integers.
    static func scatter(_ a: Int, _ b: Int) -> Double {
        var hash = UInt32(truncatingIfNeeded: a &* 73_856_093 ^ b &* 19_349_663)
        hash ^= hash >> 13
        hash = hash &* 0x5BD1_E995
        hash ^= hash >> 15
        return Double(hash % 1000) / 1000
    }
}
