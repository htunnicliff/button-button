import XCTest
@testable import KeyTuner

final class LightingEffectTests: XCTestCase {
    func testNamesMapToEffects() {
        let expected: [(String, LightingEffect)] = [
            ("None", .off), ("All Off", .off),
            ("Solid Color", .solid),
            ("Breathing", .breathing),
            ("Band Sat.", .band(.saturation)), ("Band Val", .band(.brightness)),
            ("Band Pinwheel Sat", .bandPinwheel(.saturation)), ("Band Pinwheel Val", .bandPinwheel(.brightness)),
            ("Band Spiral Sat", .bandSpiral(.saturation)), ("Band Spiral Val", .bandSpiral(.brightness)),
            ("Cycle All", .cycleAll),
            ("Cycle Left Right", .cycleScroll(vertical: false)), ("Cycle Left/Right", .cycleScroll(vertical: false)),
            ("Cycle Up Down", .cycleScroll(vertical: true)),
            ("Rainbow Moving Chevron", .chevron),
            ("Cycle Out In", .cycleOutIn(dual: false)), ("Cycle Out In Dual", .cycleOutIn(dual: true)),
            ("Cycle Pinwheel", .cyclePinwheel), ("Cycle Spiral", .cycleSpiral),
            ("Dual Beacon", .beacon(tight: false)), ("Rainbow Beacon", .beacon(tight: true)),
            ("Rainbow Pinwheels", .rainbowPinwheels),
            ("Raindrops", .raindrops(jellybean: false)), ("Jellybean Raindrops", .raindrops(jellybean: true)),
            ("Hue Breathing", .hueBreathing), ("Hue Pendulum", .huePendulum), ("Hue Wave", .hueWave),
            ("Typing Heatmap", .typingHeatmap), ("Digital Rain", .digitalRain),
            ("Pixel Rain", .pixelRain), ("Pixel Flow", .pixelFlow), ("Pixel Fractal", .pixelFractal),
            ("Starlight", .starlight),
            ("Gradient Up Down", .gradient(vertical: true)), ("Gradient Left Right", .gradient(vertical: false)),
            ("Alphas Mods", .alphasMods),
            ("Solid Reactive Simple", .reactive(.key, palette: .chosen, multi: false, restingLit: false)),
            ("Solid Reactive", .reactive(.key, palette: .chosen, multi: true, restingLit: true)),
            ("Reactive Wide", .reactive(.wide, palette: .chosen, multi: false, restingLit: false)),
            ("Solid Reactive Multi Wide", .reactive(.wide, palette: .chosen, multi: true, restingLit: false)),
            ("Reactive Cross", .reactive(.cross, palette: .chosen, multi: false, restingLit: false)),
            ("Reactive Multinexus", .reactive(.nexus, palette: .chosen, multi: true, restingLit: false)),
            ("Splash", .reactive(.splash, palette: .rainbow, multi: false, restingLit: false)),
            ("Multi Splash", .reactive(.splash, palette: .rainbow, multi: true, restingLit: false)),
            ("Solid Splash", .reactive(.splash, palette: .chosen, multi: false, restingLit: false)),
            // Names from Keychron's V10 Max JSON
            ("Reactive Simple", .reactive(.key, palette: .chosen, multi: false, restingLit: false)),
            ("Reactive Multiwide", .reactive(.wide, palette: .chosen, multi: true, restingLit: false)),
            ("Per Key RGB", .perKey), ("Mix PGB", .mixed), ("Mix RGB", .mixed),
            ("Solid Multi Splash", .reactive(.splash, palette: .chosen, multi: true, restingLit: false)),
        ]
        for (name, effect) in expected {
            XCTAssertEqual(LightingEffect(name: name), effect, name)
        }
    }

    func testBandSpiralKeepsTheChosenHue() {
        let renderer = EffectRenderer(effect: .bandSpiral(.brightness), hue: 0.5, saturation: 1)
        for t in stride(from: 0.0, to: 5, by: 0.7) {
            XCTAssertEqual(renderer.light(x: 0.3, y: 0.6, row: 2, column: 4, isModifier: false, time: t).hue, 0.5)
        }
    }

    func testReactiveSimpleIsDarkAwayFromPresses() {
        let renderer = EffectRenderer(effect: LightingEffect(name: "Solid Reactive Simple"), hue: 0.5, saturation: 1)
        var lit = 0
        for column in 0..<14 {
            for row in 0..<5 {
                let light = renderer.light(x: (Double(column) + 0.5) / 14, y: (Double(row) + 0.5) / 5,
                                           row: row, column: column, isModifier: false, time: 3.2)
                if light.brightness > 0.05 { lit += 1 }
            }
        }
        XCTAssertLessThanOrEqual(lit, 2, "only the pressed key glows")
    }

    func testStaticEffectsDontAnimate() {
        XCTAssertFalse(LightingEffect.solid.isAnimated)
        XCTAssertFalse(LightingEffect.gradient(vertical: true).isAnimated)
        XCTAssertTrue(LightingEffect.bandSpiral(.brightness).isAnimated)
    }
}
