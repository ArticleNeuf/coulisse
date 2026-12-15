import SwiftUI
import Testing
@testable import Coulisse

@Suite("Couleurs Échos")
struct EchoPaletteTests {
    @Test("Les fonds et accents reprennent la palette de chaque app", arguments: EchoBrand.allCases)
    func assets(mark: EchoBrand) {
        let palette: Palette = mark == .projecteur ? .projecteur : .platine
        #expect(palette.base100 == Color(hex: mark.night))
        #expect(palette.brand == Color(hex: mark.accent))
        #expect(palette.secondary == Color(hex: mark.secondary))
        #expect(palette.button == Color(hex: mark.button))
        #expect(palette.button != palette.brand)
    }

    @Test("Les accents et les boutons unis restent lisibles sur les fonds de chaque app")
    func contrast() {
        func luminance(_ color: Color) -> Double {
            let rgb = color.resolve(in: EnvironmentValues())
            return 0.2126 * Double(rgb.linearRed) + 0.7152 * Double(rgb.linearGreen) + 0.0722 * Double(rgb.linearBlue)
        }

        for palette in [Palette.projecteur, .platine] {
            for tint in [palette.edge, palette.secondary, palette.brand, palette.button] {
                for dark in [palette.base100, palette.base200, palette.base300, palette.brandContent] {
                    let ratio = (luminance(tint) + 0.05) / (luminance(dark) + 0.05)
                    #expect(ratio >= 4.5)
                }
            }
        }
    }
}
