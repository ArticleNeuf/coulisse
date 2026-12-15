import SwiftUI

/// La grille réelle et sa version en attente consomment les mêmes mesures.
public struct MediaGridLayout: Sendable {
    public let minimum: CGFloat
    public let spacing: CGFloat
    public let rowSpacing: CGFloat
    public let margin: CGFloat

    public init(minimum: CGFloat, spacing: CGFloat, rowSpacing: CGFloat, margin: CGFloat) {
        self.minimum = minimum
        self.spacing = spacing
        self.rowSpacing = rowSpacing
        self.margin = margin
    }

    public var columns: [GridItem] {
        [GridItem(.adaptive(minimum: minimum), spacing: spacing, alignment: .topLeading)]
    }
}

/// Sans défileur, pour pouvoir l'intégrer à une page comportant déjà d'autres rayons.
public struct MediaGrid<Content: View>: View {
    private let layout: MediaGridLayout
    private let content: Content

    public init(layout: MediaGridLayout, @ViewBuilder content: () -> Content) {
        self.layout = layout
        self.content = content()
    }

    public var body: some View {
        LazyVGrid(columns: layout.columns, alignment: .leading, spacing: layout.rowSpacing) { content }
            .padding(.horizontal, layout.margin)
    }
}

/// Les sections suivent l'ordre de la source, y compris pour un tri décroissant.
public struct MediaSections<Item: Identifiable, Cell: View>: View {
    private let groups: [(title: String?, items: [Item])]
    private let titleSize: CGFloat
    private let cell: (Item) -> Cell

    public init(_ groups: [(title: String?, items: [Item])], titleSize: CGFloat = 20,
                @ViewBuilder cell: @escaping (Item) -> Cell) {
        self.groups = groups
        self.titleSize = titleSize
        self.cell = cell
    }

    public var body: some View {
        ForEach(groups.indices, id: \.self) { index in
            let group = groups[index]
            Section {
                ForEach(group.items) { item in cell(item) }
            } header: {
                if let title = group.title {
                    Text(title).font(.display(titleSize, relativeTo: .title3))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                }
            }
        }
    }
}

/// Le contenu d'une ligne, utilisable comme libellé de bouton, de lien ou en lecture seule.
public struct MediaRow<Artwork: View, Detail: View, Accessory: View>: View {
    private let title: String
    private let subtitle: String?
    private let spacing: CGFloat
    private let titleLines: Int
    private let titleColor: Color?
    private let titleFont: Font
    private let artwork: Artwork
    private let detail: Detail
    private let accessory: Accessory
    @Environment(\.dynamicTypeSize) private var size

    public init(title: String, subtitle: String? = nil, spacing: CGFloat = 12, titleLines: Int = 1,
                titleFont: Font = .headline, titleColor: Color? = nil,
                @ViewBuilder artwork: () -> Artwork,
                @ViewBuilder detail: () -> Detail = { EmptyView() },
                @ViewBuilder accessory: () -> Accessory = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.spacing = spacing
        self.titleLines = titleLines
        self.titleFont = titleFont
        self.titleColor = titleColor
        self.artwork = artwork()
        self.detail = detail()
        self.accessory = accessory()
    }

    public var body: some View {
        HStack(spacing: spacing) {
            artwork
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(titleFont).foregroundStyle(titleColor ?? .primary)
                    .lineLimit(size.isAccessibilitySize ? max(3, titleLines) : titleLines)
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary).oneLine()
                }
                detail
            }
            Spacer(minLength: 0)
            accessory
        }
        .contentShape(.rect)
    }
}

public enum MediaFormat: Sendable {
    case poster, landscape, square

    public var aspectRatio: CGFloat {
        switch self {
        case .poster: 2 / 3
        case .landscape: 16 / 9
        case .square: 1
        }
    }
}

/// Une seule case, dimensionnée par la grille qui recevra les médias.
public struct MediaSkeleton: View {
    private let format: MediaFormat
    private let cornerRadius: CGFloat

    public init(format: MediaFormat, cornerRadius: CGFloat = 8) {
        self.format = format
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: cornerRadius)
                .aspectRatio(format.aspectRatio, contentMode: .fit)
            Capsule().frame(maxWidth: 110).frame(height: 12)
            Capsule().frame(maxWidth: 70).frame(height: 10)
        }
        .foregroundStyle(Color.base300)
        .skeletonPulse()
        .accessibilityHidden(true)
    }
}

public extension View {
    func skeletonPulse(_ active: Bool = true) -> some View {
        modifier(SkeletonPulse(active: active))
    }

    /// Une barre peut rester visible avec une souris si l'on utilise seulement .hidden.
    func railScroll() -> some View {
        scrollIndicators(.never).scrollClipDisabled()
    }

    @ViewBuilder func compactTitle(pushed: Bool = false) -> some View {
        #if os(iOS) && !targetEnvironment(macCatalyst)
        toolbarTitleDisplayMode(pushed ? .inline : .inlineLarge)
        #else
        self
        #endif
    }

    @ViewBuilder func noRowSeparator() -> some View {
        #if os(tvOS)
        self
        #else
        listRowSeparator(.hidden)
        #endif
    }

    @ViewBuilder func cardButton() -> some View {
        #if os(tvOS)
        buttonStyle(FocusLiftStyle())
        #elseif targetEnvironment(macCatalyst)
        buttonStyle(.plain).pointer()
        #else
        buttonStyle(.plain).hoverEffect(.lift)
        #endif
    }
}

private struct SkeletonPulse: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    func body(content: Content) -> some View {
        content
            .opacity(dim && active && !reduceMotion ? 0.5 : 1)
            .onChange(of: active && !reduceMotion, initial: true) { _, animated in
                guard animated else { dim = false; return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}
