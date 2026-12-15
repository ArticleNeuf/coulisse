import SwiftUI

/// Une pastille d'icône, comme dans l'app Réglages : un symbole blanc sur une
/// couleur, ou le vrai logo d'un service.
public struct IconTile: View {
    public enum Glyph {
        case symbol(String)
        /// Un logo en couleurs, posé sur une pastille sombre.
        case logo(String)
        /// Un logo monochrome, en blanc sur la couleur de la marque.
        case mark(String)
    }

    let glyph: Glyph
    let color: Color
    let size: CGFloat

    public init(symbol: String, color: Color = .brand, size: CGFloat = 30) {
        self.init(.symbol(symbol), color: color, size: size)
    }

    public init(_ glyph: Glyph, color: Color = .brand, size: CGFloat = 30) {
        self.glyph = glyph
        self.color = color
        self.size = size
    }

    public var body: some View {
        Group {
            switch glyph {
            case let .symbol(name):
                Image(systemName: name)
                    .font(.system(size: size / 2, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(color.gradient, in: .rect(cornerRadius: size * 8 / 30))
            case let .logo(name):
                Image(name, bundle: .main).resizable().scaledToFit()
                    .padding(4)
                    .frame(width: size, height: size)
                    .background(Color.base300, in: .rect(cornerRadius: size * 8 / 30))
            case let .mark(name):
                Image(name, bundle: .main).resizable().scaledToFit()
                    .foregroundStyle(.white)
                    .padding(6)
                    .frame(width: size, height: size)
                    .background(color.gradient, in: .rect(cornerRadius: size * 8 / 30))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: size * 8 / 30).strokeBorder(.white.opacity(0.08)))
    }
}

public extension View {
    /// Le fond d’une ligne dans une section groupée. La télé conserve le fond du focus.
    @ViewBuilder func rowBackground() -> some View {
        #if os(tvOS)
        self
        #else
        listRowBackground(Color.base200)
            .macRowSpacing()
        #endif
    }

    /// Les commandes restent à droite dans les formulaires du Mac.
    @ViewBuilder func settingsControls() -> some View {
        #if targetEnvironment(macCatalyst)
        listSectionSpacing(.compact)
            .disclosureGroupStyle(TrailingDisclosureStyle())
            .toggleStyle(TrailingSwitchStyle())
        #else
        self
        #endif
    }

    /// Le fond et les commandes des réglages. Sur tvOS la teinte suit le focus.
    func settingsStyle() -> some View {
        settingsControls()
            #if !os(tvOS)
            .scrollContentBackground(.hidden)
            .tint(.brand)
            #endif
            .background {
                ZStack {
                    Color.base100
                    RadialGradient(colors: [Color.brand.opacity(0.14), .clear], center: .top, startRadius: 0, endRadius: 420)
                }
                .ignoresSafeArea()
            }
    }

    func settingsRow() -> some View {
        #if os(tvOS)
        rowBackground()
        #else
        rowBackground().buttonStyle(SettingsActionStyle())
        #endif
    }

    /// Le Mac colle les lignes de liste les unes aux autres : on leur rend l'air de l'iPhone.
    func macRowSpacing() -> some View {
        #if targetEnvironment(macCatalyst)
        listRowInsets(.vertical, 8)
        #else
        self
        #endif
    }
}

/// Les actions des réglages, comme dans l'app Réglages : texte blanc et icône
/// de la marque ; une action destructive est rouge, icône comprise.
private struct SettingsActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ActionBody(configuration: configuration)
    }

    private struct ActionBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            let destructive = configuration.role == .destructive
            configuration.label
                .labelStyle(ActionLabel(color: destructive ? .red : .brand))
                .foregroundStyle(destructive ? Color.red : Color.primary)
                .contentShape(.rect)
                .opacity(enabled ? (configuration.isPressed ? 0.5 : 1) : 0.4)
                .pointer()
        }
    }

    private struct ActionLabel: LabelStyle {
        let color: Color

        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 14) {
                configuration.icon.foregroundStyle(color).frame(width: 26)
                configuration.title
            }
        }
    }
}

#if targetEnvironment(macCatalyst)
/// Le chevron à droite, comme sur l'iPhone : celui du Mac, à gauche, mord sur les icônes.
private struct TrailingDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { withAnimation(.snappy) { configuration.isExpanded.toggle() } } label: {
            HStack {
                configuration.label
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(configuration.isExpanded ? 90 : 0))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain).pointer()
        if configuration.isExpanded { configuration.content }
    }
}

/// L'interrupteur au bord droit, comme sur l'iPhone : Catalyst dessine sinon une case à cocher à gauche.
private struct TrailingSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 8)
            // Le libellé reste pour VoiceOver, caché à l'écran : il est déjà à gauche.
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
                .labelsHidden()
                .pointer()
        }
    }
}
#endif

/// Libellé de navigation ou de commande dans les réglages.
public struct SettingsLabel: View {
    private let title: String
    private let symbol: String
    private let color: Color
    private let badge: Int

    public init(_ title: String, _ symbol: String, _ color: Color, badge: Int = 0) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.badge = badge
    }

    public var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color)
            Text(title)
            if badge > 0 {
                Spacer()
                Text(String(badge)).font(.caption.weight(.semibold))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(Color.brand, in: .capsule).foregroundStyle(Color.brandContent)
            }
        }
    }
}

/// Pour les listes natives et les formulaires. La vue appelante peut conserver le contenu
/// précédent et placer la ligne d’erreur au-dessus pendant une panne de rafraîchissement.
public struct LoadStatusRow: View {
    private let error: String?
    private let retry: @MainActor () async -> Void
    @State private var retrying = false

    public init(_ error: String?, retry: @escaping @MainActor () async -> Void) {
        self.error = error
        self.retry = retry
    }

    public var body: some View {
        if let error {
            VStack(alignment: .leading, spacing: 8) {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button("Réessayer", systemImage: "arrow.clockwise") { retrying = true }
                    .clickDisabled(retrying)
            }
            .task(id: retrying) {
                guard retrying else { return }
                await retry()
                retrying = false
            }
        } else {
            ProgressView().frame(maxWidth: .infinity).accessibilityLabel("Chargement")
        }
    }
}

public extension View {
    /// Ligne sur le fond de page, sans carte ni séparateur.
    func bareRow() -> some View {
        listRowBackground(Color.clear)
            .noRowSeparator()
            .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }
}

/// Les filtres et le champ constituent deux lignes de la liste parente.
public struct ListFilters: View {
    private let options: [(value: String, label: String)]
    @Binding private var selection: String
    @Binding private var search: String
    private let prompt: String
    private let submit: () -> Void

    public init(_ options: [(value: String, label: String)], selection: Binding<String>,
                search: Binding<String>, prompt: String, submit: @escaping () -> Void) {
        self.options = options
        _selection = selection
        _search = search
        self.prompt = prompt
        self.submit = submit
    }

    public var body: some View {
        FilterChips(options: options, selection: $selection).bareRow()
        SearchField(text: $search, prompt: prompt, submitOnClear: true, submit: submit).bareRow()
    }
}
