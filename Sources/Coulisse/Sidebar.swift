#if !os(tvOS)
import SwiftUI

// La barre latérale de Platine et de Projecteur, sur Mac et iPad : mêmes lignes, même sélection,
// même pied (demandes, téléchargements, admin, puis le compte). Une app n'écrit que ses pages.

/// Une ligne de la barre latérale : l'icône à la couleur de l'app, le texte toujours lisible.
public struct SidebarRow: View {
    let title: String
    let symbol: String

    public init(_ title: String, systemImage: String) {
        self.title = title
        symbol = systemImage
    }

    public var body: some View {
        Label {
            // Sans couleur explicite, la ligne choisie s'efface quand la fenêtre n'a plus le focus.
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(Color.echoButton)
        }
    }
}

public extension View {
    /// La liste d'une barre latérale en `NavigationSplitView`, réglée comme Musique : sélection grise
    /// discrète, lignes de 30 pt, largeur de colonne commune, sans bouton pour la replier.
    func sidebarList() -> some View {
        tint(.white.opacity(0.14))
            .environment(\.defaultMinListRowHeight, 30)
            .navigationSplitViewColumnWidth(min: 200, ideal: 230)
            .toolbar(removing: .sidebarToggle)
    }
}

/// Où vit le pied : sous une liste de `NavigationSplitView` (Mac), ou sous la barre latérale d'un `TabView` (iPad).
public enum SidebarFooterStyle: Sendable { case list, tabView }

/// Le pied de la barre latérale : quelques pages (demandes, téléchargements, admin…), un trait,
/// puis le compte. `list` sous une liste de `NavigationSplitView` (Mac) ; `tabView` sous la barre
/// latérale d'un `TabView` (iPad), dont il reprend le retrait, la hauteur et la pastille.
public struct SidebarFooter<ID: Hashable, Avatar: View>: View {
    public struct Item {
        let title: String
        let symbol: String
        let id: ID

        public init(_ title: String, systemImage: String, id: ID) {
            self.title = title
            symbol = systemImage
            self.id = id
        }
    }

    let items: [Item]
    let account: String
    let accountID: ID
    let selected: ID?
    let style: SidebarFooterStyle
    let select: (ID) -> Void
    let avatar: Avatar

    /// Les entrées communes aux bibliothèques. Les identifiants sont ceux de la navigation de l'app.
    public init(following: ID, requests: ID, downloads: ID, admin: ID? = nil, unseen: Int = 0,
                account: String, accountID: ID, selected: ID?, style: SidebarFooterStyle = .list,
                select: @escaping (ID) -> Void, @ViewBuilder avatar: () -> Avatar) {
        var items: [Item] = [
            Item(unseen > 0 ? "Suivis · \(unseen)" : "Suivis", systemImage: "heart", id: following),
            Item("Demandes", systemImage: "tray.and.arrow.down", id: requests),
            Item("Téléchargements", systemImage: "arrow.down.circle", id: downloads)
        ]
        if let admin { items.append(Item("Admin", systemImage: "shield", id: admin)) }
        self.init(items, account: account, accountID: accountID, selected: selected, style: style,
                  select: select, avatar: avatar)
    }

    public init(_ items: [Item], account: String, accountID: ID, selected: ID?, style: SidebarFooterStyle = .list,
                select: @escaping (ID) -> Void, @ViewBuilder avatar: () -> Avatar) {
        self.items = items
        self.account = account
        self.accountID = accountID
        self.selected = selected
        self.style = style
        self.select = select
        self.avatar = avatar()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(items.indices, id: \.self) { index in
                let item = items[index]
                Button { select(item.id) } label: {
                    Label {
                        Text(item.title)
                    } icon: {
                        Image(systemName: item.symbol)
                            .foregroundStyle(style == .tabView && selected == item.id ? Color.brandContent : Color.echoButton)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .modifier(FooterRow(style: style, selected: selected == item.id))
                }
                .buttonStyle(.plain).pointer()
            }
            Divider().padding(.vertical, 6).padding(.horizontal, style == .tabView ? 16 : 0)
            // Le compte s'ouvre en grand dans la page, pas dans une feuille.
            Button { select(accountID) } label: {
                HStack(spacing: 10) {
                    avatar.frame(width: style == .tabView ? 28 : 26, height: style == .tabView ? 28 : 26).clipShape(.circle)
                        .background(style == .tabView && selected == accountID ? Color.brandContent : .clear, in: .circle)
                    Text(account).oneLine()
                    Spacer(minLength: 0)
                }
                .modifier(FooterRow(style: style, selected: selected == accountID))
            }
            .buttonStyle(.plain).pointer()
        }
        .padding(.horizontal, style == .list ? 10 : 0)
        .padding(.bottom, style == .list ? 10 : 0)
    }
}

/// Une ligne du pied calée sur celles de la liste au-dessus.
private struct FooterRow: ViewModifier {
    let style: SidebarFooterStyle
    let selected: Bool

    func body(content: Content) -> some View {
        switch style {
        case .list:
            content
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(selected ? Color.white.opacity(0.1) : .clear, in: .rect(cornerRadius: 8))
                .contentShape(.rect)
        case .tabView:
            // Mesuré sur la barre latérale d'iPadOS : pastille à 16 pt du bord, icône 21 pt plus loin.
            content
                .padding(.horizontal, 21)
                .frame(minHeight: 44)
                .foregroundStyle(selected ? Color.brandContent : Color.primary)
                .background { if selected { Capsule().fill(Color.echoButton) } }
                .contentShape(.capsule)
                .padding(.horizontal, 16)
        }
    }
}
#endif
