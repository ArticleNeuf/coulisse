import SwiftUI

// Les rayons et les longues grilles par lettre, partagés par Platine et Projecteur : mêmes marges,
// jamais de barre de défilement (même sur Mac avec une souris), la même réglette.

/// Le titre d'un rayon, et son sous-titre ; avec `chevron`, il se lit comme un lien vers le rayon entier.
public struct RailTitle: View {
    let title: String
    let subtitle: String?
    let size: CGFloat
    let chevron: Bool

    public init(_ title: String, subtitle: String? = nil, size: CGFloat = 20, chevron: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.size = size
        self.chevron = chevron
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(title).font(.display(size, relativeTo: .title3))
                if chevron { Image(systemName: "chevron.right").font(.headline).foregroundStyle(.secondary) }
            }
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
}

/// Un rayon : son en-tête (d'ordinaire un `RailTitle`), un accessoire à droite (« Tout voir »), et
/// des cartes qui défilent de côté.
public struct Rail<Header: View, Content: View, Accessory: View>: View {
    let spacing: CGFloat
    let margin: CGFloat
    let header: Header
    let content: Content
    let accessory: Accessory

    public init(spacing: CGFloat = 14, margin: CGFloat = 16, @ViewBuilder header: () -> Header,
                @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.spacing = spacing
        self.margin = margin
        self.header = header()
        self.content = content()
        self.accessory = accessory()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                header
                Spacer()
                accessory.font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.horizontal, margin)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: spacing) { content }
                    .padding(.horizontal, margin)
            }
            .railScroll()
        }
    }
}

public extension Rail where Header == RailTitle {
    /// Un rayon au titre simple.
    init(_ title: String, subtitle: String? = nil, titleSize: CGFloat = 20, spacing: CGFloat = 14, margin: CGFloat = 16,
         @ViewBuilder content: () -> Content, @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.init(spacing: spacing, margin: margin, header: { RailTitle(title, subtitle: subtitle, size: titleSize) },
                  content: content, accessory: accessory)
    }
}

/// Une longue grille rangée par lettre, avec la réglette à droite (iPhone, iPad, Mac) : les albums
/// et les artistes de Platine, les films et les séries de Projecteur. Une seule colonne en fait une liste.
public struct LetterGrid<Item: Identifiable, Cell: View>: View where Item.ID: CustomStringConvertible {
    let sections: [LetterSection<Item>]
    let columns: [GridItem]
    let spacing: CGFloat
    let margin: CGFloat
    let titleSize: CGFloat
    let cell: (Item) -> Cell
    @State private var tracker = LetterTracker()

    public init(_ sections: [LetterSection<Item>], layout: MediaGridLayout, titleSize: CGFloat = 20,
                @ViewBuilder cell: @escaping (Item) -> Cell) {
        self.init(sections, columns: layout.columns, spacing: layout.rowSpacing,
                  margin: layout.margin, titleSize: titleSize, cell: cell)
    }

    public init(_ sections: [LetterSection<Item>], columns: [GridItem], spacing: CGFloat = 20, margin: CGFloat = 16,
                titleSize: CGFloat = 20, @ViewBuilder cell: @escaping (Item) -> Cell) {
        self.sections = sections
        self.columns = columns
        self.spacing = spacing
        self.margin = margin
        self.titleSize = titleSize
        self.cell = cell
    }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: columns, alignment: .leading, spacing: spacing) {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.items) { item in
                                cell(item)
                                    .id(item.id.description)
                                    .tracksLetter(section.letter, id: item.id.description, in: tracker)
                            }
                        } header: {
                            Text(section.letter).font(.display(titleSize, relativeTo: .title3))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.horizontal, margin)
                .padding(.vertical)
            }
            .scrollIndicators(.never)
            .tracksListTop(in: tracker)
            #if !os(tvOS)
            .safeAreaInset(edge: .trailing, spacing: 0) {
                if !sections.isEmpty {
                    AlphabetRail(available: sections.map(\.letter), tracker: tracker) { letter in
                        if let first = sections.first(where: { $0.letter == letter })?.items.first {
                            proxy.scrollTo(first.id.description, anchor: .top)
                        }
                    }
                }
            }
            #endif
        }
    }
}

/// Le titre d'une lettre dans une liste : sans fond ni séparateur.
public struct ListHeading: View {
    let title: String
    let size: CGFloat

    public init(title: String, size: CGFloat = 20) {
        self.title = title
        self.size = size
    }

    public var body: some View {
        Text(title).font(.display(size, relativeTo: .title3))
            .accessibilityAddTraits(.isHeader)
            .listRowBackground(Color.clear)
            #if !os(tvOS)
            .listRowSeparator(.hidden)
            #endif
    }
}

/// Une longue liste rangée par lettre, avec la réglette par-dessus son bord droit (comme l'index
/// natif, la liste garde toute sa largeur) : les artistes et les morceaux de Platine.
/// `top` passe avant les lettres (un bouton de lecture, un squelette) ; `showsRail` la cache
/// (pendant une recherche, un chargement).
public struct LetterList<Item: Identifiable, Row: View, Top: View>: View where Item.ID: CustomStringConvertible {
    let sections: [LetterSection<Item>]
    let showsRail: Bool
    let top: Top
    let row: (Item) -> Row
    @State private var tracker = LetterTracker()

    public init(_ sections: [LetterSection<Item>], showsRail: Bool = true, @ViewBuilder top: () -> Top = { EmptyView() },
                @ViewBuilder row: @escaping (Item) -> Row) {
        self.sections = sections
        self.showsRail = showsRail
        self.top = top()
        self.row = row
    }

    public var body: some View {
        ScrollViewReader { proxy in
            List {
                top
                ForEach(sections) { section in
                    ListHeading(title: section.letter)
                    ForEach(section.items) { item in
                        row(item)
                            .padding(.trailing, showsRail ? 12 : 0)
                            .id(item.id.description)
                            .tracksLetter(section.letter, id: item.id.description, in: tracker)
                            .listRowBackground(Color.clear)
                    }
                }
            }
            .listStyle(.plain)
            .scrollIndicators(.never)
            .tracksListTop(in: tracker)
            #if !os(tvOS)
            .overlay(alignment: .trailing) {
                if showsRail, !sections.isEmpty {
                    AlphabetRail(available: sections.map(\.letter), tracker: tracker) { letter in
                        if let first = sections.first(where: { $0.letter == letter })?.items.first {
                            proxy.scrollTo(first.id.description, anchor: .top)
                        }
                    }
                }
            }
            #endif
        }
    }
}
