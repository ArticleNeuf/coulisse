import SwiftUI

/// La page des comptes. L’app compose les cartes et fournit sa propre pile de navigation.
public struct SettingsPage<Content: View>: View {
    private let title: String
    private let content: Content

    public init(_ title: String = "Réglages", @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    public var body: some View {
        #if os(tvOS)
        ScrollView {
            VStack(alignment: .leading, spacing: 50) { content }
                .padding(80)
                .frame(maxWidth: 1100, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .pageBackground()
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Text(title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                content
            }
            .padding(.horizontal, Screen.listMargin)
            .padding(.top, Screen.isWide ? 16 : 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .settingsStyle()
        .navigationTitle(title)
        .pageTitlebar()
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .scrollEdgeEffectHidden(true, for: .top)
        #endif
    }
}

/// Les profils défilent même si le nombre de comptes dépasse la largeur de la carte.
public struct ProfileStrip<Content: View>: View {
    private let content: (CGFloat) -> Content
    private let centered: Bool
    @State private var compact = false
    @ScaledMetric(relativeTo: .body) private var minimumWidth: CGFloat = 444

    public init(centered: Bool = false, @ViewBuilder content: @escaping (_ side: CGFloat) -> Content) {
        self.content = content
        self.centered = centered
    }

    public var body: some View {
        let minimum = minimumWidth
        ScrollView(.horizontal) {
            #if os(tvOS)
            HStack(alignment: .top, spacing: 60) { content(180) }
                .padding(.vertical, 24)
                .padding(.horizontal, 80)
            #else
            HStack(alignment: .top, spacing: compact ? 18 : 28) { content(compact ? 72 : 96) }
                .padding(20)
            #endif
        }
        .defaultScrollAnchor(centered ? .center : .leading, for: .alignment)
        .scrollIndicators(.never)
        #if os(tvOS)
        .scrollClipDisabled()
        .padding(.horizontal, centered ? 0 : -80)
        #else
        // Trois médaillons de 116, deux intervalles de 28 et les marges.
        .onGeometryChange(for: Bool.self) { $0.size.width < minimum } action: { compact = $0 }
        #endif
    }
}

/// L’avatar, le nom et les options du compte dans une carte. Sur tvOS l’app donne
/// directement le bouton ouvrant le dialogue de choix.
public struct AccountRow<Face: View, Actions: View>: View {
    private let name: String
    private let subtitle: String
    private let current: String?
    private let showsDivider: Bool
    private let face: Face
    private let actions: Actions

    public init(_ name: String, subtitle: String, current: String? = nil, showsDivider: Bool,
                @ViewBuilder face: (_ side: CGFloat) -> Face, @ViewBuilder actions: () -> Actions) {
        self.name = name
        self.subtitle = subtitle
        self.current = current
        self.showsDivider = showsDivider
        self.face = face(Self.side)
        self.actions = actions()
    }

    private static var side: CGFloat { 40 }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.headline).lineLimit(2)
            Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
        }
    }

    @ViewBuilder private var currentLabel: some View {
        if let current { Text(current).font(.caption.weight(.semibold)).foregroundStyle(Color.brand) }
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                face.frame(width: Self.side, height: Self.side).background(Color.base300).clipShape(.circle)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        identity.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        currentLabel.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        identity
                        currentLabel
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                #if os(tvOS)
                actions
                #else
                Menu { actions } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.08), in: .circle)
                }
                .compactMenu()
                .accessibilityLabel("Options de \(name)")
                #endif
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            if showsDivider { Divider().padding(.leading, 16 + Self.side + 12) }
        }
    }
}

/// Le nom du serveur et son adresse dans la carte de réglages ou sur l’Apple TV.
public struct ServerField: View {
    private let title: String
    private let prompt: String
    @Binding private var text: String

    public init(_ title: String, prompt: String, text: Binding<String>) {
        self.title = title
        self.prompt = prompt
        _text = text
    }

    public var body: some View {
        #if os(tvOS)
        HStack(spacing: 24) {
            Text(title).frame(width: 340, alignment: .leading)
            field.frame(maxWidth: .infinity, alignment: .leading)
        }
        #else
        HStack(spacing: 16) {
            Text(title).frame(minWidth: Screen.isWide ? 120 : 80, alignment: .leading)
            field.multilineTextAlignment(.trailing).foregroundStyle(.secondary).keyboardType(.URL)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        #endif
    }

    private var field: some View {
        TextField(prompt, text: $text)
            .accessibilityLabel(title)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}
