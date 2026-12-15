import Testing
import Coulisse

@Suite("Publication de la bibliothèque") @MainActor
struct LibraryDisplayStoreTests {
    @Test("Un ancien calcul terminé en dernier ne remplace ni les lignes ni leurs compteurs")
    func outOfOrder() async {
        let display = LibraryDisplayStore<[String: Int]>()
        var release: CheckedContinuation<Void, Never>?
        let first = Task {
            await display.update {
                await withCheckedContinuation { release = $0 }
                return ["premier": 1]
            }
        }
        while release == nil { await Task.yield() }
        await display.update { ["dernier": 2] }
        #expect(display.value == ["dernier": 2])
        release?.resume()
        await first.value
        #expect(display.value == ["dernier": 2])
    }

    @Test("Une actualisation annulée conserve le dernier résultat visible")
    func cancelled() async {
        let display = LibraryDisplayStore<String>()
        await display.update { "visible" }
        let next = Task {
            await display.update {
                withUnsafeCurrentTask { $0?.cancel() }
                return "annulé"
            }
        }
        await next.value
        #expect(display.value == "visible")
    }
}
