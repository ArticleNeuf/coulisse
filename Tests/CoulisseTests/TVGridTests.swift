#if os(tvOS)
import SwiftUI
import Testing
import UIKit
@testable import Coulisse

@Suite("Grille Apple TV") @MainActor
struct TVGridTests {
    struct Entry: Identifiable {
        let id: Int
        let title: String
        let progress: Int
    }

    @Test("Une cellule hors écran reprend la présentation courante sans relancer la pagination")
    func presentationAtDisplay() {
        var requests = 0
        func grid(_ title: String, _ progress: Int) -> TVGrid<Entry, Text> {
            TVGrid(sections: [(nil, [Entry(id: 1, title: title, progress: progress)])],
                   itemSize: CGSize(width: 100, height: 100),
                   presentation: { AnyHashable([$0.title, String($0.progress)]) },
                   reachedEnd: { requests += 1 }, select: { _ in }) { item, _ in
                Text(item.title)
            }
        }
        let initial = grid("Ancien", 1)
        let coordinator = initial.makeCoordinator()
        let collection = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
        let cell = TVGridHostingCell(frame: .zero)
        let path = IndexPath(item: 0, section: 0)
        coordinator.view = initial
        coordinator.collectionView(collection, willDisplay: cell, forItemAt: path)
        #expect(!coordinator.needsUpdate(cell, at: path))

        coordinator.view = grid("Nouveau", 75)
        #expect(coordinator.needsUpdate(cell, at: path))
        coordinator.collectionView(collection, willDisplay: cell, forItemAt: path)
        #expect(cell.presentation == AnyHashable(["Nouveau", "75"]))
        #expect(requests == 1)
        cell.prepareForReuse()
        #expect(coordinator.needsUpdate(cell, at: path))
    }
}
#endif
