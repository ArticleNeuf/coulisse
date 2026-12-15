import Testing
import Foundation
@testable import Coulisse

@Suite("Actualisation et index") @MainActor
struct RefreshTests {
    @Test("Une actualisation manuelle en cours de lecture ne chevauche pas la précédente")
    func overlap() async {
        let refresh = RefreshCoordinator()
        var events: [String] = []
        var second: Task<Void, Never>?
        await refresh.run {
            events.append("début")
            second = Task { await refresh.run { events.append("lecture") } }
            await Task.yield()
            events.append("fin")
        }
        await second?.value
        #expect(events == ["début", "fin", "lecture"])
    }

    @Test("Les appelants d'une même relecture attendent tous sa fin")
    func sharedCompletion() async {
        let refresh = RefreshCoordinator()
        var calls: [Task<Void, Never>] = []
        var queued = 0
        var reads = 0
        var returned = 0
        var release: CheckedContinuation<Void, Never>?
        await refresh.run {
            for _ in 0..<3 {
                calls.append(Task {
                    queued += 1
                    await refresh.run {
                        reads += 1
                        if reads == 1 { await withCheckedContinuation { release = $0 } }
                    }
                    returned += 1
                })
            }
            while queued < 3 { await Task.yield() }
        }
        while release == nil { await Task.yield() }
        for _ in 0..<10 { await Task.yield() }
        #expect(returned == 0)
        release?.resume()
        for call in calls { await call.value }
        #expect(reads == 1)
        #expect(returned == 3)
    }

    @Test("Annuler un appelant en attente ne déclenche pas de lecture supplémentaire")
    func cancelWaiting() async {
        let refresh = RefreshCoordinator()
        var queued = false
        var returned = false
        var read = false
        await refresh.run {
            let waiting = Task {
                queued = true
                await refresh.run { read = true }
                returned = true
            }
            while !queued { await Task.yield() }
            waiting.cancel()
            await waiting.value
            #expect(returned)
        }
        #expect(!read)
    }

    @Test("Si le premier appelant est annulé, le suivant assure la relecture")
    func cancelReader() async {
        let refresh = RefreshCoordinator()
        var calls: [Task<Void, Never>] = []
        var queued = 0
        var reads = 0
        var completed = 0
        await refresh.run {
            for _ in 0..<2 {
                calls.append(Task {
                    queued += 1
                    await refresh.run {
                        reads += 1
                        if reads == 1 { withUnsafeCurrentTask { $0?.cancel() } }
                        else { completed += 1 }
                    }
                })
            }
            while queued < 2 { await Task.yield() }
        }
        for call in calls { await call.value }
        #expect(reads == 2)
        #expect(completed == 1)
    }

    @Test("Une recherche annulée ou sans résultat ne modifie pas l’historique")
    func search() async {
        var saves = 0
        let history = SearchHistory([]) { _ in saves += 1 }
        let cancelled = Task {
            await history.search("ancienne", after: .zero, rememberAfter: .zero) {
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            }
        }
        await cancelled.value
        await history.search("vide", after: .zero, rememberAfter: .zero) { false }
        await history.search("nouvelle", after: .zero, rememberAfter: .zero) { true }
        #expect(history.items == ["nouvelle"])
        #expect(saves == 1)
    }

    @Test("Un filtre garde l’ordre de l’index et retire les sections vides")
    func filtering() async {
        let titles = ["Éloïse", "Album 10", "9", "Album 2", "Zorro"]
        let index = await Alphabet.index(titles) { $0 }
        let filtered = Alphabet.filtered(index) { $0 != "Zorro" }
        #expect(filtered.map(\.letter) == ["A", "E", "#"])
        #expect(filtered.flatMap(\.items) == ["Album 2", "Album 10", "Éloïse", "9"])
        #expect(index.count == 4)
    }
}
