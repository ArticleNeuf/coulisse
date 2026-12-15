#if os(tvOS)
import SwiftUI
import UIKit

/// La présentation réellement installée reste liée à la cellule, même hors écran.
final class TVGridHostingCell: UICollectionViewCell {
    var presentation: AnyHashable?

    override func prepareForReuse() {
        super.prepareForReuse()
        presentation = nil
    }
}

/// La hauteur de la bande au-dessus d'une `TVGrid`, où flotte son bouton : à retrancher en haut
/// quand la grille n'en a pas.
public enum TVGridStrip { public static let height: CGFloat = 76 }

/// Une grille de vignettes sur Apple TV : une bibliothèque, une liste paginée… D'un seul tenant, ou
/// en sections titrées. Une `UICollectionView` plutôt qu'une grille SwiftUI : tvOS garde l'onglet à
/// l'écran au défilement, et les cases prennent le focus elles-mêmes (une grille SwiftUI faisait
/// fouiller chaque vignette à chaque appui : le défilement saccadait).
/// Un bouton peut flotter en haut à droite ; la flèche haut y mène depuis n'importe quelle colonne.
public struct TVGrid<Element: Identifiable, Cell: View>: UIViewRepresentable {

    public struct Toggle {
        let title: String
        let symbol: String
        let action: () -> Void

        public init(title: String, symbol: String, action: @escaping () -> Void) {
            self.title = title
            self.symbol = symbol
            self.action = action
        }
    }

    /// Une section sans titre : la grille d'un seul tenant.
    let sections: [(title: String?, items: [Element])]
    /// La case : la vignette, son titre, et la place du soulèvement au focus.
    let itemSize: CGSize
    let spacing: CGFloat
    let margin: CGFloat
    let titleSize: CGFloat
    let toggle: Toggle?
    /// Les cases des rangées qui arrivent : de quoi précharger leurs images.
    let prefetch: ([Element]) -> Void
    /// La dernière case est demandée : la page suivante d'une liste paginée.
    let reachedEnd: (() -> Void)?
    let select: (Element) -> Void
    let presentation: (Element) -> AnyHashable
    /// La vignette, et si sa case a le focus.
    let cell: (Element, Bool) -> Cell

    public init(sections: [(title: String?, items: [Element])], itemSize: CGSize, spacing: CGFloat = 40, margin: CGFloat = 80,
                titleSize: CGFloat = 34, toggle: Toggle? = nil, prefetch: @escaping ([Element]) -> Void = { _ in },
                presentation: @escaping (Element) -> AnyHashable = { AnyHashable($0.id) },
                reachedEnd: (() -> Void)? = nil, select: @escaping (Element) -> Void,
                @ViewBuilder cell: @escaping (Element, Bool) -> Cell) {
        self.sections = sections
        self.itemSize = itemSize
        self.spacing = spacing
        self.margin = margin
        self.titleSize = titleSize
        self.toggle = toggle
        self.prefetch = prefetch
        self.reachedEnd = reachedEnd
        self.select = select
        self.presentation = presentation
        self.cell = cell
    }

    public func makeCoordinator() -> Coordinator { Coordinator() }

    public func makeUIView(context: Context) -> Host {
        let host = Host()
        host.grid.dataSource = context.coordinator
        host.grid.delegate = context.coordinator
        host.grid.prefetchDataSource = context.coordinator
        host.button.addAction(UIAction { [weak coordinator = context.coordinator] _ in coordinator?.view?.toggle?.action() },
                              for: .primaryActionTriggered)
        return host
    }

    public func updateUIView(_ host: Host, context: Context) {
        let previous = context.coordinator.view
        context.coordinator.view = self
        host.layout.itemSize = itemSize
        host.layout.minimumInteritemSpacing = spacing
        host.layout.minimumLineSpacing = spacing
        host.layout.sectionInset = UIEdgeInsets(top: 0, left: margin, bottom: spacing, right: margin)
        host.layout.headerReferenceSize = sections.first?.title == nil ? .zero : CGSize(width: 0, height: titleSize * 2)
        host.show(toggle, margin: margin)
        // Seulement si le contenu a changé : comparaison directe sans allouer un tableau d'AnyHashable.
        let sameShape: Bool = {
            guard let previous, previous.sections.count == sections.count else { return false }
            for (oldSection, newSection) in zip(previous.sections, sections) {
                if oldSection.title != newSection.title || oldSection.items.count != newSection.items.count { return false }
                for (oldItem, newItem) in zip(oldSection.items, newSection.items) where oldItem.id != newItem.id {
                    return false
                }
            }
            return true
        }()
        if !sameShape {
            context.coordinator.requestedEnd = false
            host.grid.reloadData()
        } else {
            // Le titre ou la progression peut changer sans déplacer la cellule qui porte le focus.
            for path in host.grid.indexPathsForVisibleItems {
                guard let cell = host.grid.cellForItem(at: path) as? TVGridHostingCell else { continue }
                if context.coordinator.needsUpdate(cell, at: path) { cell.setNeedsUpdateConfiguration() }
            }
        }
    }

    /// La grille, et au-dessus la bande du bouton : un guide de focus la couvre à gauche du bouton,
    /// la flèche haut depuis n'importe quelle colonne arrive donc sur lui.
    public final class Host: UIView {
        let layout = UICollectionViewFlowLayout()
        let grid: UICollectionView
        let button = UIButton(configuration: .glass())
        private let guide = UIFocusGuide()
        private var trailing: NSLayoutConstraint?

        init() {
            grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
            super.init(frame: .zero)
            grid.backgroundColor = .clear
            grid.clipsToBounds = false
            grid.register(TVGridHostingCell.self, forCellWithReuseIdentifier: "cell")
            grid.register(Header.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "header")
            for view in [grid, button] as [UIView] {
                view.translatesAutoresizingMaskIntoConstraints = false
                addSubview(view)
            }
            addLayoutGuide(guide)
            guide.preferredFocusEnvironments = [button]
            let trailing = button.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -80)
            self.trailing = trailing
            NSLayoutConstraint.activate([
                grid.topAnchor.constraint(equalTo: topAnchor, constant: TVGridStrip.height),
                grid.leadingAnchor.constraint(equalTo: leadingAnchor),
                grid.trailingAnchor.constraint(equalTo: trailingAnchor),
                grid.bottomAnchor.constraint(equalTo: bottomAnchor),
                button.topAnchor.constraint(equalTo: topAnchor),
                trailing,
                guide.topAnchor.constraint(equalTo: topAnchor),
                guide.bottomAnchor.constraint(equalTo: grid.topAnchor),
                guide.leadingAnchor.constraint(equalTo: leadingAnchor),
                guide.trailingAnchor.constraint(equalTo: button.leadingAnchor),
            ])
        }

        required init?(coder: NSCoder) { fatalError() }

        func show(_ toggle: Toggle?, margin: CGFloat) {
            trailing?.constant = -margin
            button.isHidden = toggle == nil
            guide.isEnabled = toggle != nil
            guard let toggle else { return }
            var configuration = button.configuration ?? .glass()
            configuration.title = toggle.title
            configuration.image = UIImage(systemName: toggle.symbol)
            configuration.imagePadding = 12
            configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
                var attributes = $0
                attributes.font = .systemFont(ofSize: 24, weight: .medium)
                return attributes
            }
            button.configuration = configuration
        }
    }

    public final class Coordinator: NSObject, UICollectionViewDataSource, UICollectionViewDelegate, UICollectionViewDataSourcePrefetching {
        var view: TVGrid?
        var requestedEnd = false

        private func element(_ path: IndexPath) -> Element? {
            guard let view, view.sections.indices.contains(path.section),
                  view.sections[path.section].items.indices.contains(path.item) else { return nil }
            return view.sections[path.section].items[path.item]
        }

        public func numberOfSections(in collection: UICollectionView) -> Int { view?.sections.count ?? 0 }

        public func collectionView(_ collection: UICollectionView, numberOfItemsInSection section: Int) -> Int {
            view?.sections[section].items.count ?? 0
        }

        func needsUpdate(_ cell: TVGridHostingCell, at path: IndexPath) -> Bool {
            guard let view, let item = element(path) else { return false }
            return cell.presentation != view.presentation(item)
        }

        private func configure(_ cell: TVGridHostingCell, at path: IndexPath, focused: Bool) {
            guard let view, let item = element(path) else { return }
            let make = view.cell
            cell.presentation = view.presentation(item)
            cell.contentConfiguration = UIHostingConfiguration { make(item, focused) }.margins(.all, 0)
        }

        public func collectionView(_ collection: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
            let cell = collection.dequeueReusableCell(withReuseIdentifier: "cell", for: path)
            cell.configurationUpdateHandler = { [weak self] cell, state in
                guard let cell = cell as? TVGridHostingCell else { return }
                self?.configure(cell, at: path, focused: state.isFocused)
            }
            return cell
        }

        /// La dernière case vraiment à l'écran, pas seulement préparée d'avance : sinon chaque page
        /// chargée en redemandait une autre, sans fin.
        public func collectionView(_ collection: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt path: IndexPath) {
            // UIKit peut préparer une cellule avant une mise à jour des données. Reprendre la
            // dernière valeur avant la première image sans recharger la grille.
            if let cell = cell as? TVGridHostingCell, needsUpdate(cell, at: path) {
                configure(cell, at: path, focused: cell.isFocused)
            }
            guard !requestedEnd, let view, path.section == view.sections.count - 1,
                  path.item == view.sections[path.section].items.count - 1 else { return }
            requestedEnd = true
            view.reachedEnd?()
        }

        public func collectionView(_ collection: UICollectionView, viewForSupplementaryElementOfKind kind: String,
                                   at path: IndexPath) -> UICollectionReusableView {
            let header = collection.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "header", for: path)
            if let header = header as? Header, let view {
                header.label.text = view.sections[path.section].title
                header.label.font = .systemFont(ofSize: view.titleSize, weight: .bold)
                header.leading?.constant = view.margin
            }
            return header
        }

        public func collectionView(_ collection: UICollectionView, prefetchItemsAt paths: [IndexPath]) {
            view?.prefetch(paths.compactMap(element))
        }

        public func collectionView(_ collection: UICollectionView, didSelectItemAt path: IndexPath) {
            if let element = element(path) { view?.select(element) }
        }
    }

    /// Le titre d'une section : la lettre, l'année, la note, comme les titres des rayons.
    final class Header: UICollectionReusableView {
        let label = UILabel()
        var leading: NSLayoutConstraint?

        override init(frame: CGRect) {
            super.init(frame: frame)
            label.textColor = .white
            label.translatesAutoresizingMaskIntoConstraints = false
            addSubview(label)
            let leading = label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 80)
            self.leading = leading
            NSLayoutConstraint.activate([leading, label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)])
        }

        required init?(coder: NSCoder) { fatalError() }
    }
}

/// Les cinq grilles gagnent 20 points à gauche. Une liste conserve son propre retrait.
public struct TVFilterPage<Filters: View, Content: View>: View {
    public enum Layout { case grid, list }
    private let layout: Layout
    private let filters: Filters
    private let content: Content

    public init(layout: Layout = .grid, @ViewBuilder filters: () -> Filters,
                @ViewBuilder content: () -> Content) {
        self.layout = layout
        self.filters = filters()
        self.content = content()
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            List { filters }.filterList()
            content.padding(.leading, layout == .grid ? -20 : 0)
        }
    }
}

/// Un filtre de la barre : son icône, son nom, une coche quand il est choisi.
public struct TVFilter: View {
    let title: String
    let symbol: String
    let on: Bool
    let action: () -> Void

    public init(_ title: String, _ symbol: String, on: Bool, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.on = on
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            FilterRow(title: title, symbol: symbol) {
                if on { Image(systemName: "checkmark").font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

/// Une ligne de liste de filtres à gauche, comme la bibliothèque de l'app TV : l'icône dans un rond,
/// sous celle de l'onglet, le texte à taille de menu.
public struct FilterRow<Trailing: View>: View {
    let title: String
    let symbol: String
    /// La couleur d'un état ; sans elle, l'icône suit le texte (noire sous le focus).
    let tint: Color?
    let trailing: Trailing

    public init(title: String, symbol: String, tint: Color? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 17) {
            Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                .foregroundStyle(tint.map(AnyShapeStyle.init) ?? AnyShapeStyle(.primary))
                .frame(width: 42, height: 42)
                .background(.white.opacity(0.14), in: .circle)
            Text(title).font(.system(size: 26, weight: .medium)).lineLimit(1)
            Spacer(minLength: 0)
            trailing
        }
        // tvOS ignore `listRowInsets` : l'icône rejoint celle de l'onglet (mesuré, 11 pt).
        .padding(.leading, -11)
    }
}

/// Le titre d'une section de la liste de filtres (« Genres ») : gris, à taille de menu, sans capitales.
public struct FilterTitle: View {
    let title: String
    public init(_ title: String) { self.title = title }

    public var body: some View {
        Text(title).font(.system(size: 24, weight: .semibold)).foregroundStyle(.white.opacity(0.6)).textCase(nil)
            .padding(.top, 20).padding(.bottom, 6).padding(.leading, -11)
    }
}

public extension View {
    /// La liste de filtres à gauche, mesurée sur l'app TV : 320 pt, sous l'onglet, la première ligne
    /// à la hauteur du contenu ; le plateau soulevé déborde sans être coupé.
    func filterList() -> some View {
        scrollClipDisabled()
            .frame(width: 330)
            .padding(.leading, -30)
            .padding(.top, 40)
    }
}
#endif
