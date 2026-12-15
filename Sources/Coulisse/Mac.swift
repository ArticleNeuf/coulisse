import SwiftUI

// Le Mac (Catalyst) : la fenêtre sans barre de titre, le retour flottant, et le curseur qui dit ce qui
// se clique. Ailleurs, ces modificateurs ne font rien.

public extension View {
    /// La fenêtre sans titre ni barre d'outils, comme l'app TV d'Apple : l'image des en-têtes monte
    /// jusqu'en haut. À poser sur la vue racine de la scène.
    @ViewBuilder func macWindowChrome() -> some View {
        #if targetEnvironment(macCatalyst)
        onAppear {
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                scene.titlebar?.titleVisibility = .hidden
                scene.titlebar?.toolbar = nil
            }
        }
        #else
        self
        #endif
    }
}

extension View {
    /// Sur Mac, une page à en-tête n'a pas de barre, comme sur Apple TV : l'image monte jusqu'en haut
    /// de la fenêtre, et le retour flotte dessus en rond de verre. Ailleurs, rien ne change.
    /// `back` : une page poussée dans la pile ; la racine (Accueil, Découvrir) n'a pas de retour.
    public func floatingBack(_ back: Bool = true) -> some View { modifier(FloatingBack(back: back)) }
}

private struct FloatingBack: ViewModifier {
    let back: Bool
    @Environment(\.dismiss) private var dismiss

    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        // La barre reste, vide et transparente : la cacher change la barre de titre de la fenêtre, et les
        // trois boutons de la fenêtre sautaient d'une page à l'autre.
        content
            .navigationTitle("")
            .navigationBarBackButtonHidden()
            // Une barre sans rien dedans, Catalyst la retire de la fenêtre : ses trois boutons et la barre
            // latérale remontaient d'un cran sur les fiches. Un élément invisible la garde.
            .keepsTitlebar()
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .scrollEdgeEffectHidden(true, for: .top)
            .overlay(alignment: .topLeading) {
                if back {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .clickableGlass(in: .circle)
                    }
                    .buttonStyle(.plain).pointer()
                    .keyboardShortcut("[", modifiers: .command)
                    .accessibilityLabel("Retour")
                    // Près du haut de la fenêtre, un peu sous ses trois boutons ; pas sous la barre vide.
                    .padding(.leading, 16).padding(.top, 16)
                    .ignoresSafeArea(.container, edges: .top)
                }
            }
        #else
        content
        #endif
    }
}

extension View {
    /// Sur Mac : la main sur ce qui se clique, le sens interdit sur ce qui est désactivé, la flèche
    /// pendant un chargement (`loading`). Ailleurs, rien : le doigt n'a pas de curseur.
    @ViewBuilder public func pointer(loading: Bool = false) -> some View {
        #if targetEnvironment(macCatalyst)
        modifier(PointerCursor(loading: loading))
        #else
        self
        #endif
    }
}

extension View {
    /// `disabled`, et sur Mac le sens interdit au survol. Le curseur est posé hors de la désactivation :
    /// SwiftUI n'envoie aucun survol à ce qui est désactivé. Pas pour un chargement : la flèche y suffit.
    @ViewBuilder public func clickDisabled(_ disabled: Bool) -> some View {
        #if targetEnvironment(macCatalyst)
        self.disabled(disabled).modifier(PointerCursor(loading: false, forbidden: disabled))
        #else
        self.disabled(disabled)
        #endif
    }
}

#if targetEnvironment(macCatalyst)
private struct PointerCursor: ViewModifier {
    let loading: Bool
    /// Imposé de l'extérieur (`clickDisabled`) ; sinon, ce que dit l'environnement.
    var forbidden: Bool? = nil
    @Environment(\.isEnabled) private var environmentEnabled
    private var enabled: Bool { forbidden.map { !$0 } ?? environmentEnabled }
    @State private var hovering = false

    private var cursor: String { loading ? "arrowCursor" : enabled ? "pointingHandCursor" : "operationNotAllowedCursor" }

    func body(content: Content) -> some View {
        content
            .onHover { hovering = $0 }
            // Tant que la souris est dessus : sous les vignettes et le verre, UIKit remet sa flèche à chaque
            // mouvement sans prévenir SwiftUI. On la remplace aussitôt, dix fois par seconde.
            .task(id: hovering ? cursor : nil) {
                // `clickDisabled` sur un bouton actif : rien à faire, le bouton a déjà sa main.
                guard hovering, forbidden != false else { return }
                while !Task.isCancelled {
                    Cursor.set(cursor)
                    try? await Task.sleep(for: .milliseconds(150))
                }
                Cursor.set("arrowCursor")
            }
    }
}

/// Le curseur d'AppKit, que Catalyst n'expose pas : par son nom public (`pointingHandCursor`…).
// ponytail: pas de curseur « occupé » public sur macOS (celui de Safari est privé) ; la flèche en attendant.
@MainActor
public enum Cursor {
    private static let cursorClass = NSClassFromString("NSCursor") as? NSObject.Type
    private static let setSelector = NSSelectorFromString("set")
    private static var cached: [String: NSObject] = [:]

    public static func set(_ name: String) {
        let cursor: NSObject
        if let existing = cached[name] {
            cursor = existing
        } else {
            guard let type = cursorClass,
                  let resolved = type.perform(NSSelectorFromString(name))?.takeUnretainedValue() as? NSObject
            else { return }
            cached[name] = resolved
            cursor = resolved
        }
        _ = cursor.perform(setSelector)
    }
}
#endif

extension View {
    /// Du verre qui réagit à l'appui ; sur Mac, sans réaction et avec la main : le verre interactif
    /// d'UIKit y avalait le survol, et le curseur restait une flèche.
    @ViewBuilder public func clickableGlass(in shape: some Shape) -> some View {
        #if targetEnvironment(macCatalyst)
        glassEffect(.regular, in: shape).pointer()
        #else
        glassEffect(.regular.interactive(), in: shape)
        #endif
    }
}


extension View {
    /// Sur Mac, une barre sans rien dedans disparaît de la fenêtre : ses trois boutons et la barre latérale
    /// remontaient d'un cran. Un élément invisible la garde.
    @ViewBuilder public func keepsTitlebar() -> some View {
        #if targetEnvironment(macCatalyst)
        toolbar { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } }
        #else
        self
        #endif
    }
}
