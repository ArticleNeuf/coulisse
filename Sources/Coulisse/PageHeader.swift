import SwiftUI

#if !os(tvOS)
public extension View {
    /// À placer sur la racine de l’onglet, en dehors des états de chargement.
    /// La barre native reçoit les gestes, y compris devant une image en plein écran.
    func rootPageHeader<Action: View>(_ title: String, brand: EchoBrand? = nil, hero: Bool = false,
                                      showsAction: Bool = true, @ViewBuilder action: () -> Action) -> some View {
        let button = action()
        return modifier(TitleAfterHeader(title: title, after: hero ? nil : 60, brand: brand, largeTitle: !hero))
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .toolbar {
                if showsAction {
                    ToolbarItem(placement: .topBarTrailing) {
                        button
                            .labelStyle(.iconOnly)
                            .buttonStyle(HeaderActionStyle())
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
    }
}

private struct HeaderActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.tint)
            .frame(width: 44, height: 44)
            .contentShape(.rect)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}
#endif

public extension View {
    /// Marges du contenu sous le titre de la barre des onglets principaux.
    @MainActor func rootPagePadding() -> some View {
        padding(.top, Screen.isWide ? nil : 6).padding(.bottom)
    }
}

/// Le grand titre à gauche et ses boutons à droite, sur une ligne.
public struct PageTitle<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: Trailing

    public init(_ title: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.trailing = trailing()
    }

    @Environment(\.statusBarInset) private var statusBar

    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title).font(.largeTitle.bold()).lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            trailing
        }
        // Juste sous l'heure : la page passe sous la barre (`underEmptyBar`), c'est l'en-tête qui se place.
        .padding(.top, statusBar - 14)
    }
}

/// Un bouton rond de l'en-tête, en verre comme ceux de la barre.
public struct HeaderButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    public init(_ symbol: String, label: String, action: @escaping () -> Void) {
        self.symbol = symbol
        self.label = label
        self.action = action
    }

    public var body: some View {
        Button(action: action) { HeaderIcon(symbol) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/// L'icône ronde en verre d'un bouton ou d'un menu de l'en-tête.
public struct HeaderIcon: View {
    let symbol: String

    public init(_ symbol: String) { self.symbol = symbol }

    public var body: some View {
        Image(systemName: symbol)
            .font(.body.weight(.medium))
            // Comme un bouton de la barre d'iOS : l'icône à la couleur de l'app.
            .foregroundStyle(.tint)
            .frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle)
    }
}

/// Un champ de recherche dans la page, comme celui d'iOS.
public struct SearchField: View {
    @Binding var text: String
    let prompt: String
    let submitOnClear: Bool
    let submit: () -> Void
    @FocusState private var focused: Bool

    public init(text: Binding<String>, prompt: String, submitOnClear: Bool = false, submit: @escaping () -> Void = {}) {
        _text = text
        self.prompt = prompt
        self.submitOnClear = submitOnClear
        self.submit = submit
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $text)
                .focused($focused)
                .submitLabel(.search)
                .onSubmit(submit)
                .autocorrectionDisabled()
                #if !os(tvOS)
                .textInputAutocapitalization(.never)
                #endif
            if !text.isEmpty {
                Button {
                    text = ""
                    if submitOnClear { submit() }
                } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).pointer()
                    .accessibilityLabel("Effacer la recherche")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}

public extension View {
    /// Le défilement passe sous la barre de navigation, vide tant que l'en-tête de la page se voit ;
    /// `PageTitle` se place alors juste sous l'heure. À mettre sur le défilement.
    func underEmptyBar() -> some View { modifier(UnderEmptyBar()) }

    /// Pas de titre dans la barre tant que l'en-tête de la page se voit ; il revient, petit, une fois
    /// dépassé. `after` : la hauteur défilée à partir de laquelle il revient ; par défaut, plus de la
    /// moitié de l'écran (un en-tête d'image).
    func titleAfterHeader(_ title: String, after: CGFloat? = nil, brand: EchoBrand? = nil) -> some View {
        modifier(TitleAfterHeader(title: title, after: after, brand: brand))
    }
}

private struct TitleAfterHeader: ViewModifier {
    let title: String
    let after: CGFloat?
    let brand: EchoBrand?
    var largeTitle = false
    @State private var scrolled = false

    func body(content: Content) -> some View {
        content
            .navigationTitle(title)
            #if !os(tvOS)
            // Sur iPad, les onglets occupent la ligne du titre. iOS garde le grand titre dessous.
            .toolbarTitleDisplayMode(largeTitle && Screen.isWide ? .large : .inline)
            .toolbar {
                if largeTitle && !Screen.isWide && !scrolled {
                    ToolbarItem(placement: .topBarLeading) {
                        Text(title)
                            .font(.display(28, relativeTo: .title))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                if !largeTitle || !Screen.isWide || scrolled {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 7) {
                            if let brand { EchoMark(brand).frame(width: 24, height: 17) }
                            Text(title).font(.headline)
                        }
                        .frame(width: scrolled ? nil : 0)
                        .opacity(scrolled ? 1 : 0)
                        .accessibilityHidden(!scrolled)
                        .allowsHitTesting(false)
                        .animation(.easeOut(duration: 0.2), value: scrolled)
                    }
                }
            }
            // Le flou sous la barre seulement une fois l'en-tête dépassé : en haut, la page reste nette.
            .scrollEdgeEffectHidden(!scrolled, for: .top)
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > (after ?? geometry.containerSize.height * 0.55)
            } action: { _, past in
                scrolled = past
            }
            #endif
    }
}

private struct UnderEmptyBar: ViewModifier {
    @State private var statusBar: CGFloat = 0


    func body(content: Content) -> some View {
        #if os(tvOS)
        content
        #else
        content
            .environment(\.statusBarInset, statusBar)
            .ignoresSafeArea(.container, edges: .top)
            // La hauteur de l'heure et de l'île : celle de la fenêtre, sans la barre de navigation.
            // Relue à chaque changement de taille (rotation) ; la fenêtre ne se lit que sur le fil principal.
            .readWindowTop($statusBar)
        #endif
    }
}

extension EnvironmentValues {
    /// La hauteur de la barre d'état, pour un en-tête qui passe sous la barre de navigation.
    @Entry var statusBarInset: CGFloat = 0
}

public extension View {
    /// L'image d'un en-tête, derrière la vue qui fixe la mise en page : elle déborde de `bleed` points
    /// dessous et s'efface sur ses `fade` derniers points. Le milieu du fondu se règle en points, pas en
    /// proportion : il tombe au même endroit (entre les points d'un carrousel et le premier rayon, par
    /// exemple) quelle que soit la hauteur de la fenêtre.
    func heroBackdrop<Image: View>(bleed: CGFloat, fade: CGFloat, @ViewBuilder image: () -> Image) -> some View {
        let image = image()
        return background(alignment: .top) {
            GeometryReader { geometry in
                image
                    .frame(width: geometry.size.width, height: geometry.size.height + bleed)
                    .mask {
                        VStack(spacing: 0) {
                            Rectangle()
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: fade)
                        }
                    }
            }
            .allowsHitTesting(false)
        }
    }
}

#if !os(tvOS)
extension View {
    /// Au démarrage, la première mesure peut précéder la création de la fenêtre principale.
    @MainActor func readWindowTop(_ value: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGSize.self) { $0.size } action: { _ in value.wrappedValue = Screen.windowTop() }
            .onReceive(NotificationCenter.default.publisher(for: UIWindow.didBecomeKeyNotification)) { _ in
                value.wrappedValue = Screen.windowTop()
            }
    }

    /// Le titre est dessiné dans la page. Même à la racine d'une pile, ne pas afficher
    /// de second grand titre natif. La barre du Mac garde ses boutons de fenêtre.
    func pageTitlebar() -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
            .keepsTitlebar()
    }
}
#endif
