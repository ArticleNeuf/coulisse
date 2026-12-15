import SwiftUI

/// Un compte en médaillon : sa photo ou ses initiales, son nom dessous. Il porte lui-même son focus
/// (cerclé de blanc, soulevé) ; le compte en cours est cerclé de la couleur de marque.
public struct ProfileBubble<Face: View>: View {
    let name: String
    let caption: String?
    let current: Bool
    let side: CGFloat
    let face: Face
    @Environment(\.isFocused) private var focused

    public init(name: String, caption: String? = nil, current: Bool = false, side: CGFloat? = nil,
                @ViewBuilder face: () -> Face) {
        self.name = name
        self.caption = caption
        self.current = current
        self.side = side ?? (Screen.isWide ? 180 : 84)
        self.face = face()
    }

    public var body: some View {
        VStack(spacing: Screen.isWide ? 20 : 8) {
            face
                .frame(width: side, height: side)
                .background(Color.base300)
                .clipShape(.circle)
                .overlay {
                    if focused { Circle().strokeBorder(.white, lineWidth: 5) }
                    else if current { Circle().strokeBorder(Color.echoGradient, lineWidth: 5) }
                }
                .shadow(color: .black.opacity(focused ? 0.5 : 0), radius: 20, y: 10)
                .scaleEffect(focused ? 1.12 : 1)
            VStack(spacing: 2) {
                Text(name).foregroundStyle(focused || current ? .primary : .secondary).lineLimit(1)
                if let caption { Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
        }
        .frame(width: side + 20)
        .accessibilityAddTraits(current ? .isSelected : [])
        .animation(.easeOut(duration: 0.15), value: focused)
    }
}

public extension ProfileBubble where Face == ProfileInitials {
    /// Les initiales du nom, ou un symbole (« plus » pour ajouter un compte).
    init(name: String, symbol: String? = nil, caption: String? = nil, current: Bool = false, side: CGFloat? = nil) {
        let side = side ?? (Screen.isWide ? 180 : 84)
        self.init(name: name, caption: caption, current: current, side: side) {
            ProfileInitials(name: name, symbol: symbol, side: side)
        }
    }
}

/// Le visage par défaut d'un médaillon : l'initiale, ou un symbole.
public struct ProfileInitials: View {
    let name: String
    let symbol: String?
    let side: CGFloat

    public init(name: String, symbol: String? = nil, side: CGFloat) {
        self.name = name
        self.symbol = symbol
        self.side = side
    }

    public var body: some View {
        if let symbol {
            Image(systemName: symbol).font(.system(size: side * 0.35, weight: .medium)).foregroundStyle(.secondary)
        } else {
            Text(String(name.prefix(1)).uppercased()).font(.system(size: side * 0.36, weight: .semibold))
        }
    }
}

/// Sans plateau carré : le médaillon porte lui-même son focus.
public struct BubbleButtonStyle: ButtonStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(.rect) }
}

public extension ButtonStyle where Self == BubbleButtonStyle {
    static var bubble: BubbleButtonStyle { BubbleButtonStyle() }
}

/// « Qui regarde ? », « Qui écoute ? » : la question, et les médaillons des comptes au centre.
public struct ProfilePicker<Content: View>: View {
    let title: String
    let instructions: String?
    let content: Content

    public init(_ title: String, instructions: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.instructions = instructions
        self.content = content()
    }

    public var body: some View { actions { EmptyView() } }

    /// Pour la sélection de plusieurs profils, placer les commandes sous les médaillons.
    public func actions<Buttons: View>(@ViewBuilder _ buttons: () -> Buttons) -> some View {
        VStack(spacing: 60) {
            VStack(spacing: 12) {
                Text(title).font(.display(46 / Font.displayScale, relativeTo: .largeTitle))
                if let instructions { Text(instructions).foregroundStyle(.secondary) }
            }
            ProfileStrip(centered: true) { _ in content }
            buttons()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageBackground()
    }
}
