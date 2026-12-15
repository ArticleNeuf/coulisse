import SwiftUI

/// La page ne connaît pas la source. Une panne de rafraîchissement peut laisser les éléments
/// déjà chargés à l'écran. Les squelettes sont dessinés par le conteneur du mode actif.
public enum CollectionStatus: View {
    case content
    case loading
    case empty(String, systemImage: String, description: String? = nil)
    case disconnected(String, description: String)
    case failed(String, description: String)
    case filtered(reset: () -> Void)

    public var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    public var body: some View {
        switch self {
        case .content, .loading:
            EmptyView()
        case let .empty(title, symbol, description):
            message(title, symbol, description)
        case let .disconnected(title, description):
            message(title, "tray", description)
        case let .failed(title, description):
            message(title, "wifi.exclamationmark", description)
        case let .filtered(reset):
            ContentUnavailableView {
                Label("Aucun résultat", systemImage: "line.3.horizontal.decrease")
            } description: {
                Text("Aucun élément ne correspond à la recherche ou aux filtres.")
            } actions: {
                Button("Réinitialiser les filtres", action: reset).pointer()
            }
        }
    }

    private func message(_ title: String, _ symbol: String, _ description: String?) -> some View {
        ContentUnavailableView(title, systemImage: symbol, description: description.map { Text($0) })
            #if os(tvOS)
            // Garder un point de focus pour que la télécommande puisse quitter la page vide.
            .focusable()
            #endif
    }
}

/// L'image et le retrait du séparateur partagent la même mesure, y compris pour un envoi sans image.
public struct CollectionRowLayout: Sendable {
    public let width: CGFloat
    public let height: CGFloat
    public let spacing: CGFloat
    public var separatorInset: CGFloat { width + spacing }

    public init(width: CGFloat, height: CGFloat, spacing: CGFloat = 14) {
        self.width = width
        self.height = height
        self.spacing = spacing
    }

    public static let album = Self(width: 56, height: 56, spacing: 12)
    public static let poster = Self(width: 52, height: 78)
    public static let landscape = Self(width: 120, height: 68)
    public static let text = Self(width: 0, height: 0, spacing: 0)
    public static func square(_ side: CGFloat) -> Self { Self(width: side, height: side) }

    @MainActor public func thumbnail(_ image: some View) -> some View {
        image.frame(width: width, height: height).clipShape(.rect(cornerRadius: 8))
    }

    @MainActor public var skeleton: some View {
        HStack(spacing: spacing) {
            if width > 0 { thumbnail(Color.base300) }
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4).fill(Color.base300).frame(maxWidth: 170).frame(height: 16)
                RoundedRectangle(cornerRadius: 4).fill(Color.base300).frame(maxWidth: 110).frame(height: 12)
            }
            Spacer(minLength: 0)
        }
        .skeletonPulse()
        .accessibilityHidden(true)
    }
}

#if !os(tvOS)
public extension MediaGridLayout {
    @MainActor static var album: Self {
        Self(minimum: 150, spacing: 16, rowSpacing: 20, margin: Screen.listMargin)
    }
}

/// Demandes et Téléchargements. Le chargement et le tri appartiennent à l'app, au-dessus du
/// changement de présentation. Sur iPhone et iPad, le balayage exige une liste native.
public struct CollectionPage<Item: Identifiable, Filters: View, Row: View, Card: View, Actions: View>: View {
    private let title: String
    private let items: [Item]
    private let status: CollectionStatus
    private let prompt: String
    private let recent: String
    @Binding private var query: String
    @Binding private var byTitle: Bool
    @Binding private var ascending: Bool
    @Binding private var asList: Bool
    private let layout: MediaGridLayout
    private let format: MediaFormat
    private let rowLayout: CollectionRowLayout
    private let swipeActions: Bool
    private let filters: Filters
    private let actions: Actions
    private let row: (Item) -> Row
    private let card: (Item) -> Card

    public init(_ title: String, items: [Item], status: CollectionStatus, query: Binding<String>, prompt: String,
                recent: String, byTitle: Binding<Bool>, ascending: Binding<Bool>, asList: Binding<Bool>,
                layout: MediaGridLayout, format: MediaFormat, rowLayout: CollectionRowLayout, swipeActions: Bool = false,
                @ViewBuilder filters: () -> Filters, @ViewBuilder row: @escaping (Item) -> Row,
                @ViewBuilder card: @escaping (Item) -> Card, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title
        self.items = items
        self.status = status
        _query = query
        self.prompt = prompt
        self.recent = recent
        _byTitle = byTitle
        _ascending = ascending
        _asList = asList
        self.layout = layout
        self.format = format
        self.rowLayout = rowLayout
        self.swipeActions = swipeActions
        self.filters = filters()
        self.row = row
        self.card = card
        self.actions = actions()
    }

    public var body: some View {
        collection
            // Une cellule de chargement peut avoir le même identifiant entier qu'un média.
            // Recréer le défileur à la fin du premier chargement, jamais au rafraîchissement.
            .id(status.isLoading)
            .scrollIndicators(.never)
            .overlay { status }
            .collectionHeader(title, query: $query, prompt: prompt, margin: layout.margin) {
                SortMenu([SortOption(false, recent, symbol: "clock"),
                          SortOption(true, "Titre", symbol: "textformat", ascendingFirst: true)],
                         selection: $byTitle, ascending: $ascending)
                CollectionModeButton(asList: $asList)
                actions
            } below: {
                filters
            }
    }

    private var nativeList: Bool {
        #if targetEnvironment(macCatalyst)
        false
        #else
        asList && swipeActions
        #endif
    }

    @ViewBuilder private var collection: some View {
        if nativeList {
            List {
                rows
                    .listRowInsets(EdgeInsets(top: 0, leading: layout.margin, bottom: 0, trailing: layout.margin))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .contentMargins(.vertical, 16, for: .scrollContent)
        } else {
            ScrollView {
                if asList {
                    LazyVStack(spacing: 0) { rows }
                        .padding(.horizontal, layout.margin)
                        .padding(.vertical, 16)
                } else {
                    MediaGrid(layout: layout) {
                        if status.isLoading {
                            ForEach(0 ..< 12, id: \.self) { _ in
                                MediaSkeleton(format: format)
                                    .frame(width: skeletonWidth)
                                    .accessibilityHidden(true)
                            }
                        } else {
                            ForEach(items, content: card)
                        }
                    }
                    .padding(.vertical, 16)
                }
            }
        }
    }

    private var skeletonWidth: CGFloat? {
        if case .poster = format { return layout.minimum }
        return nil
    }

    @ViewBuilder private var rows: some View {
        if status.isLoading {
            ForEach(0 ..< 8, id: \.self) { _ in line(rowLayout.skeleton) }
        } else {
            ForEach(items) { item in line(row(item)) }
        }
    }

    private func line(_ content: some View) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .overlay(alignment: .bottom) {
                // Une List peut fournir la direction horizontale à sa cellule.
                VStack(spacing: 0) { Divider() }
                    .padding(.leading, rowLayout.separatorInset)
            }
    }
}
#endif

#if DEBUG && !os(tvOS)
/// Les puces simulent les réponses du serveur. Saisir un titre absent pour essayer la remise à zéro.
private struct CollectionPreview: View {
    private struct Album: Identifiable {
        let id: Int
        let title: String
        var color: Color { id.isMultiple(of: 2) ? .indigo : .teal }
    }

    @State private var scenario = "Contenu"
    @State private var query = ""
    @State private var byTitle = false
    @State private var ascending = false
    @State private var asList = true

    private var albums: [Album] {
        guard scenario == "Contenu" else { return [] }
        var items = (1 ... 24).map { Album(id: $0, title: $0 == 1 ? "Les derniers jours de l'été à la montagne" : "Album \($0)") }
        if !query.isEmpty { items = items.filter { $0.title.localizedStandardContains(query) } }
        if byTitle { items.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
        return ascending ? items : items.reversed()
    }

    private var status: CollectionStatus {
        switch scenario {
        case "Chargement": .loading
        case "Vide": .empty("Aucun téléchargement", systemImage: "arrow.down.circle")
        case "Erreur": .failed("Impossible de charger", description: "Le serveur ne répond pas.")
        case "Déconnecté": .disconnected("Compte déconnecté", description: "Connectez-vous dans Réglages.")
        default: albums.isEmpty ? .filtered { query = "" } : .content
        }
    }

    var body: some View {
        NavigationStack {
            CollectionPage("Téléchargements", items: albums, status: status,
                           query: $query, prompt: "Rechercher un album",
                           recent: "Récents", byTitle: $byTitle, ascending: $ascending, asList: $asList,
                           layout: .album, format: .square, rowLayout: .album) {
                FilterBar {
                    ForEach(["Contenu", "Chargement", "Vide", "Erreur", "Déconnecté"], id: \.self) { name in
                        FilterChip(name, selected: scenario == name) { scenario = name }
                    }
                }
            } row: { album in
                MediaRow(title: album.title, subtitle: "Artiste", spacing: CollectionRowLayout.album.spacing) {
                    CollectionRowLayout.album.thumbnail(album.color)
                }
            } card: { album in
                VStack(alignment: .leading) {
                    album.color.aspectRatio(1, contentMode: .fit).clipShape(.rect(cornerRadius: 8))
                    Text(album.title).oneLine()
                    Text("Artiste").font(.caption).foregroundStyle(.secondary)
                }
            }
            .pageBackground()
        }
        .preferredColorScheme(.dark)
    }
}

#Preview("Collections et états") { CollectionPreview() }
#endif
