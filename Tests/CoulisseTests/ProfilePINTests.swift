import Foundation
import Testing
@testable import Coulisse

@MainActor
final class MemoryPINStore: ProfilePINStore {
    var pending = Set<String>()
    var marks = Set<String>()
    var records: [String: Data] = [:]
    var unavailable = false
    var now = Date(timeIntervalSince1970: 1_800_000_000)

    func isMarked(_ key: String) -> Bool { marks.contains(key) }
    func mark(_ key: String, protected: Bool) {
        if protected { marks.insert(key) } else { marks.remove(key) }
    }

    func read(_ key: String) throws -> Data? {
        guard !unavailable else { throw PINError.unavailable }
        return records[key]
    }

    func write(_ data: Data, for key: String) throws {
        guard !unavailable else { throw PINError.unavailable }
        records[key] = data
    }

    func delete(_ key: String) throws {
        guard !unavailable else { throw PINError.unavailable }
        records[key] = nil
    }
}

@Suite("Code des profils") @MainActor
struct ProfilePINTests {
    @Test("Exactement quatre chiffres ASCII, y compris les zéros en tête")
    func format() async throws {
        let store = MemoryPINStore()
        let pin = ProfilePIN(store: store)
        for invalid in ["", "123", "12345", "12 3", "12a4", "１２３４", "١٢٣٤", "1234\n"] {
            await #expect(throws: PINError.format) { try await pin.set(invalid, for: "a") }
            await #expect(throws: PINError.format) { try await pin.verify(invalid, for: "a") }
        }
        #expect(store.records.isEmpty && store.marks.isEmpty)
        try await pin.set("0023", for: "a")
        #expect(try await pin.verify("0023", for: "a"))
    }

    @Test("Un sel par enregistrement, modification et retrait indépendants selon le serveur")
    func accountIsolation() async throws {
        let store = MemoryPINStore()
        let pin = ProfilePIN(store: store)
        let a = "alice@maison", b = "alice@ailleurs"
        #expect(!pin.isProtected(a))
        try await pin.set("1234", for: a)
        #expect(pin.isProtected(a))
        #expect(!pin.isProtected(b))
        try await pin.set("1234", for: b)
        #expect(Set(store.records.values).count == 2)
        #expect(store.marks == Set(store.records.keys))
        #expect(!store.marks.contains(a))
        try await pin.set("5678", for: a)
        #expect(try await pin.verify("1234", for: a) == false)
        #expect(try await pin.verify("5678", for: a))
        #expect(try await pin.verify("1234", for: b))
        try pin.remove(a)
        #expect(!pin.isProtected(a))
        #expect(pin.isProtected(b))
        await #expect(throws: PINError.unavailable) { try await pin.verify("5678", for: a) }
    }

    @Test("Le blocage persiste en changeant d’instance et le bon code réinitialise les essais")
    func lockout() async throws {
        let store = MemoryPINStore()
        let pin = ProfilePIN(store: store, now: { store.now })
        try await pin.set("0412", for: "a")
        try await pin.set("2330", for: "b")
        for _ in 1...4 {
            #expect(try await pin.verify("0000", for: "a") == false)
        }
        for delay in [30, 60, 120, 240, 480, 900, 900] {
            await #expect(throws: PINError.locked(delay)) { try await pin.verify("0000", for: "a") }
            store.now.addTimeInterval(Double(delay) - 0.1)
            let other = ProfilePIN(store: store, now: { store.now })
            await #expect(throws: PINError.locked(1)) { try await other.verify("0412", for: "a") }
            store.now.addTimeInterval(0.1)
        }
        #expect(try await pin.verify("2330", for: "b"))
        #expect(try await pin.verify("0412", for: "a"))
        #expect(try await pin.verify("0000", for: "a") == false)
    }

    @Test("Le verrou résiste à une erreur du trousseau, à la perte ou à la corruption des données")
    func unavailable() async throws {
        let store = MemoryPINStore()
        let pin = ProfilePIN(store: store)
        try await pin.set("1234", for: "a")
        let key = try #require(store.marks.first)
        store.marks.removeAll()
        #expect(pin.isProtected("a"))
        #expect(store.marks.contains(key))
        store.unavailable = true
        #expect(pin.isProtected("a"))
        await #expect(throws: PINError.unavailable) { try await pin.verify("1234", for: "a") }
        await #expect(throws: PINError.unavailable) { try await pin.set("4321", for: "a") }
        #expect(throws: PINError.unavailable) { try pin.remove("a") }
        #expect(store.marks.contains(key))
        store.unavailable = false
        #expect(try await pin.verify("1234", for: "a"))
        store.records[key] = Data([0xff])
        await #expect(throws: PINError.unavailable) { try await pin.verify("1234", for: "a") }
        store.records[key] = nil
        #expect(pin.isProtected("a"))
        await #expect(throws: PINError.unavailable) { try await pin.verify("1234", for: "a") }
    }

    @Test("Deux fenêtres ne modifient pas le même verrou pendant une vérification")
    func pending() async throws {
        let store = MemoryPINStore()
        let first = ProfilePIN(store: store), second = ProfilePIN(store: store)
        try await first.set("0010", for: "a")
        let key = try #require(store.marks.first)
        store.pending.insert(key)
        await #expect(throws: PINError.busy) { try await second.verify("0010", for: "a") }
        await #expect(throws: PINError.busy) { try await second.set("2002", for: "a") }
        #expect(throws: PINError.busy) { try second.remove("a") }
        store.pending.remove(key)
        #expect(try await first.verify("0010", for: "a"))
    }
}
