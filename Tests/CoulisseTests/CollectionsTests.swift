import SwiftUI
import Testing
@testable import Coulisse

@Suite("Comportements partagés")
struct CollectionsTests {
    #if !os(tvOS)
    @Test("Le rebond en haut de la liste ne fait pas clignoter l’en-tête")
    func header() {
        var compact = false
        let offsets = [0, 40, 41, 25, 11, 10, 25, -5]
        let changes = offsets.map { offset in
            compact = CollectionHeaderState.compact(afterScrollingTo: CGFloat(offset), wasCompact: compact)
            return compact
        }
        #expect(changes == [false, false, true, true, true, false, false, false])
    }

    @Test("Les grilles d’albums reprennent la marge des listes")
    @MainActor func albumGrid() {
        let grid = MediaGridLayout.album
        #expect(grid.margin == Screen.listMargin)
        #expect(grid.columns.first?.spacing == grid.spacing)
    }
    #endif

    @Test("Le séparateur démarre sous le texte, avec et sans illustration")
    func separator() {
        #expect(CollectionRowLayout.text.separatorInset == 0)
        #expect(CollectionRowLayout.album.separatorInset == 68)
        #expect(CollectionRowLayout.poster.separatorInset == 66)
        #expect(CollectionRowLayout.landscape.separatorInset == 134)
        #expect(CollectionRowLayout(width: 40, height: 60, spacing: 9).separatorInset == 49)
    }

    @Test("Les accents et les chiffres suivent la réglette commune")
    func alphabet() {
        let sections = Alphabet.sections(["1984", "Été", "Album 10", "Album 2", "école"]) { $0 }
        #expect(sections.map(\.letter) == ["A", "E", "#"])
        #expect(sections.first?.items == ["Album 2", "Album 10"])
        #expect(sections.last?.items == ["1984"])
    }

    @Test("Une recherche ne figure qu’une fois et reste liée à son compte")
    @MainActor func history() {
        var saved = [String]()
        let history = SearchHistory(["Été", "Nuit"]) { saved = $0 }
        let other = SearchHistory(["Autre"]) { _ in }
        history.remember("ete")
        history.remember("")
        #expect(saved == ["ete", "Nuit"])
        history.remove("Nuit")
        #expect(saved == ["ete"])
        for n in 1...20 { history.remember(String(n)) }
        #expect(saved == (6...20).reversed().map(String.init))
        history.clear()
        #expect(saved.isEmpty)
        #expect(other.items == ["Autre"])
    }
}
