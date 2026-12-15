import SwiftUI

/// Le halo reste en haut des pages pour garder un fond calme sous les affiches et les listes.
public struct EchoBackdrop: View {
    private let login: Bool

    public init(login: Bool = false) { self.login = login }

    public var body: some View {
        LinearGradient(colors: [.base200, .base100], startPoint: .top, endPoint: .center)
            .overlay {
                EllipticalGradient(colors: [Palette.current.edge.opacity(login ? 0.21 : 0.08), .clear],
                                   center: .topLeading, startRadiusFraction: 0, endRadiusFraction: 0.75)
            }
            .overlay {
                if login {
                    EllipticalGradient(colors: [Color.echoSecondary.opacity(0.16), .clear],
                                       center: UnitPoint(x: 0.64, y: 0.30),
                                       startRadiusFraction: 0, endRadiusFraction: 0.48)
                }
            }
    }
}

extension View {
    /// La même couleur unie et la même encre pour les commandes principales des deux apps.
    public func echoPrimaryButton() -> some View {
        buttonStyle(.glassProminent)
            .tint(Color.echoButton)
            .foregroundStyle(Color.brandContent)
    }

    /// La télécommande garde le bouton natif qui s’éclaire au focus.
    func echoLoginButton() -> some View {
        #if os(tvOS)
        echoPrimaryButton()
        #else
        buttonStyle(EchoLoginButton())
        #endif
    }
}

#if !os(tvOS)
private struct EchoLoginButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.brandContent)
            .padding(.vertical, 12)
            .background(Color.echoButton, in: .capsule)
            .contentShape(.capsule)
            .opacity(enabled ? 1 : 0.55)
            .brightness(configuration.isPressed ? -0.10 : 0)
    }
}
#endif
