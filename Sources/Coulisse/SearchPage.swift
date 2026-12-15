import SwiftUI

/// L'app lit et enregistre ses recherches, y compris au changement de compte.
/// Un même historique reçoit la validation au clavier et les résultats confirmés par l'app.
@MainActor @Observable
public final class SearchHistory {
    public private(set) var items: [String]
    private let save: ([String]) -> Void

    public init(_ items: [String], save: @escaping ([String]) -> Void) {
        self.items = items
        self.save = save
    }

    public func remember(_ query: String) {
        guard !query.isEmpty else { return }
        let others = items.filter { $0.compare(query, options: [.caseInsensitive, .diacriticInsensitive]) != .orderedSame }
        items = Array(([query] + others).prefix(15))
        save(items)
    }

    public func remove(_ query: String) {
        items.removeAll { $0 == query }
        save(items)
    }

    public func clear() {
        items.removeAll()
        save(items)
    }
}

/// Recherche globale. Chaque app fournit les genres, les sections de résultats
/// et ses propres tâches réseau, indépendamment de la position du champ.
public struct SearchPage<Explore: View, Results: View>: View {
    @Binding private var text: String
    private let prompt: String
    private let widePrompt: String?
    private let history: SearchHistory
    private let titleSize: CGFloat
    private let loading: Bool
    private let isEmpty: Bool
    private let error: String?
    private let explore: Explore
    private let results: Results
    @ScaledMetric(relativeTo: .body) private var recentWidth: CGFloat = 240

    public init(text: Binding<String>, prompt: String, widePrompt: String? = nil, history: SearchHistory,
                titleSize: CGFloat = 20, loading: Bool, isEmpty: Bool, error: String? = nil,
                @ViewBuilder explore: () -> Explore, @ViewBuilder results: () -> Results) {
        _text = text
        self.prompt = prompt
        self.widePrompt = widePrompt
        self.history = history
        self.titleSize = titleSize
        self.loading = loading
        self.isEmpty = isEmpty
        self.error = error
        self.explore = explore()
        self.results = results()
    }

    private var query: String { text.trimmingCharacters(in: .whitespaces) }

    public var body: some View {
        #if os(tvOS)
        list(wide: true, pinned: true)
            .navigationTitle("Rechercher")
            .searchable(text: $text, prompt: prompt)
            .onSubmit(of: .search) { history.remember(query) }
        #else
        GeometryReader { area in
            // Deux cartes et les marges. La barre du Mac reste ancrée même en petite fenêtre.
            let wide = area.size.width >= 2 * recentWidth + 12 + 40
            #if targetEnvironment(macCatalyst)
            let pinned = true
            #else
            let pinned = wide && Screen.isWide
            #endif
            if pinned {
                list(wide: wide, pinned: true)
                    .navigationTitle("Rechercher")
                    .pageTitlebar()
                    .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        SearchField(text: $text, prompt: wide ? (widePrompt ?? prompt) : prompt) { history.remember(query) }
                            .frame(maxWidth: 440).frame(maxWidth: .infinity)
                            .padding(.horizontal, 16).padding(.bottom, 10)
                    }
            } else {
                list(wide: wide, pinned: false).underEmptyBar().titleAfterHeader("Rechercher", after: 60)
            }
        }
        #endif
    }

    private func list(wide: Bool, pinned: Bool) -> some View {
        List {
            #if !os(tvOS)
            if !pinned {
                VStack(alignment: .leading, spacing: 14) {
                    PageTitle("Rechercher")
                    SearchField(text: $text, prompt: prompt) { history.remember(query) }
                }
                .listRowBackground(Color.clear)
                .noRowSeparator()
            }
            #endif
            if query.isEmpty {
                if !history.items.isEmpty { recents(wide: wide) }
                explore
            }
            results
        }
        .listStyle(.plain)
        .scrollIndicators(.never)
        #if !os(tvOS)
        .scrollDismissesKeyboard(.immediately)
        #endif
        .overlay {
            if !query.isEmpty, !loading, isEmpty {
                Group {
                    if let error {
                        ContentUnavailableView("Recherche impossible", systemImage: "wifi.exclamationmark",
                                               description: Text(error))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
                #if os(tvOS)
                .focusable()
                #endif
            }
        }
        .pageBackground()
    }

    private var recentHeader: some View {
        HStack {
            Text("Recherches récentes").font(.display(titleSize, relativeTo: .title3)).accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Effacer") { history.clear() }
                .font(.subheadline)
                .buttonStyle(.borderless).pointer()
        }
    }

    @ViewBuilder private func recents(wide: Bool) -> some View {
        #if os(tvOS)
        recentHeader.listRowBackground(Color.clear)
        ForEach(history.items, id: \.self) { recent in
            recentRow(recent).listRowBackground(Color.clear)
        }
        #else
        VStack(alignment: .leading, spacing: 12) {
            recentHeader
            LazyVGrid(columns: [GridItem(wide ? .adaptive(minimum: recentWidth) : .flexible(), spacing: 12)], spacing: 12) {
                ForEach(history.items.prefix(wide ? 6 : 4), id: \.self) { recent in
                    recentRow(recent)
                        .padding(10)
                        .background(Color.white.opacity(0.06), in: .rect(cornerRadius: wide ? 14 : 10))
                }
            }
        }
        .padding(.top, 8)
        .listRowBackground(Color.clear)
        .noRowSeparator()
        #endif
    }

    private func recentRow(_ recent: String) -> some View {
        HStack(spacing: 12) {
            Button { text = recent } label: {
                HStack(spacing: 12) {
                    #if os(tvOS)
                    Image(systemName: "clock.arrow.circlepath").foregroundStyle(Color.brand)
                    Text(recent).oneLine()
                    #else
                    Image(systemName: "magnifyingglass").font(.headline).foregroundStyle(Color.brand)
                        .frame(width: 40, height: 40)
                        .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 8))
                    Text(recent).font(.headline).oneLine()
                    #endif
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            #if os(tvOS)
            .buttonStyle(.borderless).foregroundStyle(.primary)
            #else
            .buttonStyle(.plain).pointer()
            #endif
            Button { history.remove(recent) } label: { Image(systemName: "xmark").font(.caption) }
                .buttonStyle(.borderless).pointer()
                .foregroundStyle(.secondary)
                .accessibilityLabel("Retirer \(recent)")
        }
    }
}

#if !os(tvOS)
/// Les cartes « Explorer » se placent dans une même ligne de la liste de recherche.
/// Chaque carte est un bouton indépendant pour éviter le chevron de NavigationLink.
public struct ExploreGrid<Cards: View>: View {
    private let minimum: CGFloat
    private let titleSize: CGFloat
    private let cards: Cards

    public init(minimum: CGFloat, titleSize: CGFloat = 20, @ViewBuilder cards: () -> Cards) {
        self.minimum = minimum
        self.titleSize = titleSize
        self.cards = cards()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Explorer").font(.display(titleSize, relativeTo: .title3)).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 14)], spacing: 14) {
                cards
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 8)
        .listRowBackground(Color.clear)
        .noRowSeparator()
    }
}
#endif
