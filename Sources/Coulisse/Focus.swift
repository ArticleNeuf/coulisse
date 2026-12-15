import SwiftUI

// Le focus de l'Apple TV sans le plateau du style `.card` : celui-ci dessine son propre fond, carré
// ou à ses propres coins, derrière les photos rondes et les vignettes arrondies.

public extension View {
    /// Le bouton SwiftUI et la cellule de TVGrid utilisent la même animation.
    func focusLift(focused: Bool, pressed: Bool = false) -> some View {
        self
            .scaleEffect(pressed ? 1.02 : focused ? 1.08 : 1)
            .shadow(color: .black.opacity(focused ? 0.55 : 0), radius: focused ? 24 : 0, y: focused ? 16 : 0)
            .animation(.easeOut(duration: 0.18), value: focused)
            .animation(.easeOut(duration: 0.1), value: pressed)
    }
}

#if os(tvOS)
/// Une vignette, une pochette, une photo ronde : elle grandit et prend une ombre sous le focus,
/// avec sa propre forme.
public struct FocusLiftStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Lift(label: configuration.label, pressed: configuration.isPressed)
    }

    private struct Lift<Label: View>: View {
        let label: Label
        let pressed: Bool
        @Environment(\.isFocused) private var focused

        var body: some View {
            label
                .focusLift(focused: focused, pressed: pressed)
        }
    }
}

/// Un texte qu'on ouvre (un résumé, des paroles) : un voile discret sous le focus, pas un bouton.
public struct FocusTextStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        Veil(label: configuration.label)
    }

    private struct Veil<Label: View>: View {
        let label: Label
        @Environment(\.isFocused) private var focused

        var body: some View {
            label
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(.white.opacity(focused ? 0.12 : 0), in: .rect(cornerRadius: 14))
                .padding(.horizontal, -14).padding(.vertical, -10)
                .animation(.easeOut(duration: 0.18), value: focused)
        }
    }
}
#endif
