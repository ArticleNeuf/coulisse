import Testing
@testable import Coulisse

@Suite("Profils de lecture") @MainActor
struct ProfileSelectionTests {
    struct Account: PlaybackProfile {
        let id: String
        var server = "maison"
        var profileName: String { id }
    }

    let a = Account(id: "A")
    let b = Account(id: "B")
    let c = Account(id: "C")
    let remote = Account(id: "D", server: "ailleurs")

    @Test("Dans les réglages, on garde le profil principal et les comptes de son serveur")
    func settings() {
        var selection = ProfileSelection(current: a, companions: [a, b, b, remote])
        #expect(selection.profiles == [a, b])
        selection.toggle(a, keepingLead: true)
        selection.toggle(remote, keepingLead: true)
        selection.toggle(c, keepingLead: true)
        #expect(selection.lead == a)
        #expect(selection.companions == [b, c])
        selection.toggle(b, keepingLead: true)
        selection.toggle(c, keepingLead: true)
        #expect(selection.profiles == [a])
    }

    @Test("Sur Apple TV, le premier profil coché mène et annuler conserve la sélection initiale")
    func television() {
        let active = ProfileSelection(current: a, companions: [b])
        var draft = active
        draft.toggle(a, keepingLead: false)
        draft.toggle(c, keepingLead: false)
        #expect(draft.lead == b)
        #expect(draft.companions == [c])
        #expect(active.profiles == [a, b])
        draft.toggle(b, keepingLead: false)
        draft.toggle(c, keepingLead: false)
        #expect(draft.lead == nil)
        draft.toggle(remote, keepingLead: false)
        #expect(draft.lead == remote)
        #expect(!draft.allows(a))
    }
}
