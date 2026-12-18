import SwiftUI

/// La même photo dans le menu, le pied de la barre latérale et l’onglet Apple TV.
public struct NavigationAvatar {
    private let photo: Image?

    public init() { photo = nil }

    @MainActor public init(_ image: UIImage) {
        #if os(tvOS)
        // Le libellé d’un onglet natif exige une Image. Découper le cercle une seule fois.
        let renderer = ImageRenderer(content: Image(uiImage: image).resizable().scaledToFill()
            .frame(width: 40, height: 40).clipShape(.circle))
        renderer.scale = 2
        photo = renderer.uiImage.map { Image(uiImage: $0).renderingMode(.original) }
        #else
        photo = Image(uiImage: image).renderingMode(.original)
        #endif
    }

    private func icon(together: Bool) -> Image {
        photo ?? Image(systemName: together ? "person.2.circle.fill" : "person.crop.circle.fill")
    }

    #if os(tvOS)
    public func tabLabel(_ name: String, together: Bool) -> Label<Text, Image> {
        Label { Text(name) } icon: { icon(together: together) }
    }
    #else
    /// Le menu de compte garde la même zone tactile avec ou sans photo et pastille.
    @MainActor public func menu<Actions: View>(_ label: String, account: String, together: Bool, unread: Bool = false,
                                               @ViewBuilder actions: () -> Actions) -> some View {
        Menu {
            actions()
        } label: {
            button(side: Screen.isWide ? 38 : 32, together: together)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if unread {
                        // À l’intérieur du verre, avec un contour lisible sur une photo claire.
                        Circle().fill(Color.echoSecondary)
                            .overlay { Circle().strokeBorder(Color.base100, lineWidth: 1) }
                            .frame(width: 10, height: 10)
                            .padding(6)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
        }
        .menuStyle(.button)
        .accessibilityLabel(label)
        .accessibilityValue(account)
        .accessibilityIdentifier("accountMenu")
    }

    @MainActor public func button(side: CGFloat, together: Bool) -> some View {
        icon(together: together)
            .resizable().scaledToFill()
            .foregroundStyle(Color.echoButton)
            .frame(width: side, height: side)
            .clipShape(.circle)
            .overlay(alignment: .bottomTrailing) {
                if together, photo != nil {
                    Image(systemName: "person.2.fill")
                        .font(.system(size: side * 0.26, weight: .semibold))
                        .foregroundStyle(Color.brandContent)
                        .frame(width: side * 0.48, height: side * 0.48)
                        .background(Color.echoButton, in: .circle)
                }
            }
    }
    #endif
}
