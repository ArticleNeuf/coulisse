import SwiftUI

/// Libellé de lien pour les catégories d'une bibliothèque.
public struct LibraryCategory: View {
    private let title: String
    private let symbol: String
    private let separator: Bool
    private let iconWidth: CGFloat = 30
    private let spacing: CGFloat = 14

    public init(_ title: String, _ symbol: String, separator: Bool = false) {
        self.title = title
        self.symbol = symbol
        self.separator = separator
    }

    public var body: some View {
        HStack(spacing: spacing) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.brand).frame(width: iconWidth)
            Text(title).font(.title3)
            Spacer()
            Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            if separator {
                Rectangle().fill(.white.opacity(0.08)).frame(height: 0.5).padding(.leading, iconWidth + spacing)
            }
        }
        .contentShape(.rect)
    }
}

/// Les commandes et le premier rayon forment un en-tête compact. Les rayons suivants
/// ou la grille des nouveautés restent libres dans le même défilement vertical.
public struct FollowingHeader<Actions: View, Items: View, Empty: View>: View {
    private let hasItems: Bool
    private let subtitle: String?
    private let showsActions: Bool
    private let margin: CGFloat
    private let spacing: CGFloat
    private let titleSize: CGFloat
    private let actions: Actions
    private let items: Items
    private let empty: Empty
    private let showsTitle: Bool

    public init(hasItems: Bool, subtitle: String?, showsTitle: Bool = true, showsActions: Bool = true, margin: CGFloat = 16,
                spacing: CGFloat = 14, titleSize: CGFloat = 20,
                @ViewBuilder actions: () -> Actions, @ViewBuilder items: () -> Items,
                @ViewBuilder empty: () -> Empty = { EmptyView() }) {
        self.hasItems = hasItems
        self.subtitle = subtitle
        self.showsActions = showsActions
        self.margin = margin
        self.spacing = spacing
        self.titleSize = titleSize
        self.actions = actions()
        self.items = items()
        self.empty = empty()
        self.showsTitle = showsTitle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            #if !os(tvOS)
            if showsTitle {
                Text("Suivis").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, margin)
            }
            #endif
            if showsActions {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { actions }.fixedSize()
                    VStack(alignment: .leading, spacing: 12) { actions }
                }
                .padding(.horizontal, margin)
            }
            if hasItems {
                Rail("Vous suivez", subtitle: subtitle, titleSize: titleSize, spacing: spacing, margin: margin) {
                    items
                }
            } else {
                empty.padding(.horizontal, margin)
            }
        }
    }
}

public struct FollowingPage<Actions: View, Items: View, Empty: View, Content: View>: View {
    private let header: FollowingHeader<Actions, Items, Empty>
    private let spacing: CGFloat
    private let content: Content

    public init(hasItems: Bool, subtitle: String?, showsActions: Bool = true, margin: CGFloat = 16,
                spacing: CGFloat = 14, titleSize: CGFloat = 20,
                @ViewBuilder actions: () -> Actions, @ViewBuilder items: () -> Items,
                @ViewBuilder empty: () -> Empty = { EmptyView() }, @ViewBuilder content: () -> Content) {
        header = FollowingHeader(hasItems: hasItems, subtitle: subtitle, showsActions: showsActions, margin: margin,
                                 spacing: spacing, titleSize: titleSize, actions: actions, items: items, empty: empty)
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing * 2) {
                header
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical)
        }
        .scrollIndicators(.never)
        .navigationTitle("Suivis")
        #if !os(tvOS)
        .pageTitlebar()
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .scrollEdgeEffectHidden(true, for: .top)
        #endif
    }
}
