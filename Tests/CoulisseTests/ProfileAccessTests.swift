import Foundation
import Testing
@testable import Coulisse

@Suite("Accès aux profils") @MainActor
struct ProfileAccessTests {
    private let suite = "CoulisseTests.ProfileAccess." + UUID().uuidString
    private let store = MemoryPINStore()

    private func reopen() -> ProfileAccess {
        ProfileAccess(defaults: UserDefaults(suiteName: suite)!, pin: ProfilePIN(store: store))
    }

    private func clean() {
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    @Test("Seul un compte unique est choisi automatiquement sans préférence")
    func startup() {
        defer { clean() }
        let access = reopen()
        #expect(access.preferred(among: []) == nil)
        #expect(access.preferred(among: ["a"]) == "a")
        #expect(access.defaultID == nil)
        #expect(access.preferred(among: ["a", "b"]) == nil)
        let gate = ProfileGate()
        var opened = false
        gate.authorize(access, profiles: [("a", "Alice")]) { opened = true }
        #expect(opened)
        #expect(gate.prompt == nil)
    }

    @Test("La préférence persiste, son retrait ou la disparition du compte l’efface")
    func preference() {
        defer { clean() }
        let access = reopen()
        access.prefer("b")
        #expect(reopen().preferred(among: ["a", "b"]) == "b")
        access.prefer(nil)
        #expect(reopen().preferred(among: ["b", "a"]) == nil)
        access.prefer("b")
        #expect(reopen().preferred(among: ["a", "c"]) == nil)
        #expect(reopen().defaultID == nil)
        access.prefer("b")
        #expect(reopen().preferred(among: ["a"]) == "a")
        #expect(reopen().defaultID == nil)
    }

    @Test("Un profil unique ou préféré garde son code à chaque ouverture")
    func lockedPreference() async throws {
        defer { clean() }
        let access = reopen()
        try await access.pin.set("0134", for: "a")
        access.prefer("a")
        let restored = reopen()
        #expect(restored.hasPIN("a"))
        #expect(restored.needsPIN("a"))
        #expect(!restored.needsPIN("b"))
        for ids in [["a"], ["b", "a"]] {
            let selected = try #require(restored.preferred(among: ids))
            #expect(selected == "a")
            let gate = ProfileGate()
            var opened = false
            gate.authorize(restored, profiles: [(selected, "Alice")]) { opened = true }
            #expect(!opened)
            #expect(gate.prompt?.checks.map(\.key) == ["a"])
        }
    }

    @Test("Le code parental protège les adultes sans PIN et n’est demandé qu’une fois au groupe")
    func family() async throws {
        defer { clean() }
        let access = reopen()
        let parent = ProfileAccess.parentKey
        #expect(throws: PINError.unavailable) { try access.setChild(true, for: "c") }
        #expect(!access.hasChildren)
        let gate = ProfileGate()
        gate.enableChild(access, id: "c") {}
        let setup = try #require(gate.prompt)
        #expect(setup.checks.isEmpty)
        #expect(setup.create?.key == parent)
        try await access.pin.set("4782", for: parent)
        try setup.apply()
        try await access.pin.set("1467", for: "b")
        access.prefer("a")

        let restored = reopen()
        #expect(restored.isChild("c"))
        #expect(!restored.needsPIN("c"))
        #expect(!restored.hasPIN("a"))
        #expect(restored.preferred(among: ["c", "a", "b"]) == "a")
        #expect(restored.entryKey("a") == parent)
        #expect(restored.entryKey("b") == "b")
        var opened = false
        gate.authorize(restored, profiles: [("c", "Chloé"), ("a", "Alice"), ("d", "Denis"), ("b", "Bob")],
                       parent: true) { opened = true }
        #expect(!opened)
        #expect(gate.prompt?.checks.map(\.key) == [parent, "b"])
    }

    @Test("Une séance commune déverrouille les participants et ne partage jamais la bibliothèque d’un enfant")
    func participants() async throws {
        defer { clean() }
        let access = reopen()
        try await access.pin.set("1234", for: ProfileAccess.parentKey)
        try access.setChild(true, for: "C")
        let profiles = ProfileSelectionTests()
        let accounts = [profiles.a, profiles.b, profiles.c, profiles.remote]
        let gate = ProfileGate()
        var members: [String]?
        gate.select(profiles.a, companions: accounts, among: accounts, current: profiles.a, active: [], access: access) {
            members = $0.map(\.id)
        }
        #expect(members == nil)
        let prompt = try #require(gate.prompt)
        #expect(prompt.checks.map(\.key) == [ProfileAccess.parentKey])
        try prompt.apply()
        #expect(members == ["B"])
        gate.select(profiles.c, companions: accounts, among: accounts, current: profiles.a, active: [], access: access) {
            members = $0.map(\.id)
        }
        #expect(members == [])
    }

    @Test("Seule la désactivation du dernier profil enfant retire le code parental")
    func disableChild() async throws {
        defer { clean() }
        let access = reopen()
        let parent = ProfileAccess.parentKey
        try await access.pin.set("0314", for: parent)
        try access.setChild(true, for: "a")
        let gate = ProfileGate()
        gate.enableChild(access, id: "b") {}
        let setup = try #require(gate.prompt)
        #expect(setup.checks.map(\.key) == [parent])
        #expect(setup.create == nil)
        try setup.apply()
        try access.setChild(false, for: "a")
        #expect(reopen().entryKey("a") == parent)
        #expect(access.hasPIN(parent))
        store.unavailable = true
        #expect(throws: PINError.unavailable) { try access.setChild(false, for: "b") }
        #expect(reopen().isChild("b"))
        store.unavailable = false
        try access.setChild(false, for: "b")
        let restored = reopen()
        #expect(!restored.hasChildren)
        #expect(!restored.hasPIN(parent))
        #expect(!restored.needsPIN("a"))
    }

    @Test("Oublier l’enfant préféré retire ses codes et conserve celui d’un autre profil")
    func forget() async throws {
        defer { clean() }
        let access = reopen()
        try await access.pin.set("1234", for: ProfileAccess.parentKey)
        try await access.pin.set("2345", for: "a")
        try await access.pin.set("3456", for: "b")
        try access.setChild(true, for: "a")
        access.prefer("a")
        #expect(access.entryKey("a") == "a")
        access.forget("a")
        let restored = reopen()
        #expect(restored.defaultID == nil)
        #expect(!restored.hasChildren)
        #expect(!restored.hasPIN(ProfileAccess.parentKey))
        #expect(!restored.needsPIN("a"))
        #expect(restored.entryKey("b") == "b")
    }
}
