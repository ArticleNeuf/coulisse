import CommonCrypto
import CryptoKit
import Foundation
import Security

/// Code local au profil. L’interface vérifie le code existant avant de le remplacer ou de le retirer.
@MainActor
public final class ProfilePIN {
    private let store: any ProfilePINStore
    private let now: () -> Date

    public convenience init() {
        self.init(store: PINKeychain.shared)
    }

    init(store: any ProfilePINStore, now: @escaping () -> Date = { .now }) {
        self.store = store
        self.now = now
    }

    public func isProtected(_ id: String) -> Bool {
        let key = Self.key(id)
        if store.isMarked(key) { return true }
        do {
            guard try store.read(key) != nil else { return false }
            // Le trousseau peut avoir survécu à une réinstallation.
            store.mark(key, protected: true)
            return true
        } catch {
            // Le simulateur ou Catalyst sans signature peuvent ne jamais avoir eu de trousseau.
            #if DEBUG && (targetEnvironment(simulator) || targetEnvironment(macCatalyst))
            if error as? PINError == .unsigned { return false }
            #endif
            return true
        }
    }

    public func set(_ code: String, for id: String) async throws {
        let key = try begin(code, id: id)
        defer { store.pending.remove(key) }
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, 16, &salt) == errSecSuccess else { throw PINError.unavailable }
        let verifier = try await Self.derive(code, salt: salt)
        try Task.checkCancellation()
        try save(Record(salt: Data(salt), verifier: verifier), for: key)
        store.mark(key, protected: true)
    }

    /// Une erreur de saisie renvoie false. Dès le cinquième échec, le message indique le délai.
    public func verify(_ code: String, for id: String) async throws -> Bool {
        let key = try begin(code, id: id)
        defer { store.pending.remove(key) }
        guard let data = try store.read(key),
              var record = try? JSONDecoder().decode(Record.self, from: data),
              record.salt.count == 16, record.verifier.count == 32,
              (0...10).contains(record.failures), (record.failures >= 5) == (record.until != nil)
        else { throw PINError.unavailable }

        if let until = record.until, until > now() {
            throw PINError.locked(Int(min(900, max(1, until.timeIntervalSince(now()).rounded(.up)))))
        }
        let candidate = try await Self.derive(code, salt: Array(record.salt))
        try Task.checkCancellation()
        if SymmetricKey(data: candidate) == SymmetricKey(data: record.verifier) {
            if record.failures != 0 {
                record.failures = 0
                record.until = nil
                try save(record, for: key)
            }
            return true
        }

        record.failures = min(10, record.failures + 1)
        if record.failures >= 5 {
            let delay = min(900, 30 << (record.failures - 5))
            record.until = now().addingTimeInterval(TimeInterval(delay))
            try save(record, for: key)
            throw PINError.locked(delay)
        }
        try save(record, for: key)
        return false
    }

    public func remove(_ id: String) throws {
        let key = Self.key(id)
        guard !store.pending.contains(key) else { throw PINError.busy }
        try store.delete(key)
        store.mark(key, protected: false)
    }

    private struct Record: Codable {
        let salt: Data
        let verifier: Data
        var failures = 0
        var until: Date?
    }

    private func save(_ record: Record, for key: String) throws {
        guard let data = try? JSONEncoder().encode(record) else { throw PINError.unavailable }
        try store.write(data, for: key)
    }

    private static func key(_ id: String) -> String {
        Data(SHA256.hash(data: Data(id.utf8))).base64EncodedString()
    }

    /// Plusieurs fenêtres peuvent vérifier le même compte pendant la dérivation.
    private func begin(_ code: String, id: String) throws -> String {
        guard code.utf8.count == 4, code.utf8.allSatisfy({ (48...57).contains($0) }) else { throw PINError.format }
        let key = Self.key(id)
        guard store.pending.insert(key).inserted else { throw PINError.busy }
        return key
    }

    @concurrent
    private static func derive(_ code: String, salt: [UInt8]) async throws -> Data {
        try Task.checkCancellation()
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = code.withCString { password in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, code.utf8.count, salt, salt.count,
                                  CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &bytes, 32)
        }
        guard status == kCCSuccess else { throw PINError.unavailable }
        return Data(bytes)
    }
}

enum PINError: LocalizedError, Equatable {
    case format, unavailable, unsigned, busy, locked(Int)

    var errorDescription: String? {
        switch self {
        case .format: "Le code doit contenir 4 chiffres de 0 à 9."
        case .unavailable, .unsigned: "Le trousseau est indisponible. Réessaie plus tard."
        case .busy: "Une vérification est déjà en cours pour ce profil."
        case .locked(let seconds): "Trop d’essais. Réessaie dans \(seconds) s."
        }
    }
}

@MainActor
protocol ProfilePINStore: AnyObject {
    var pending: Set<String> { get set }
    func isMarked(_ key: String) -> Bool
    func mark(_ key: String, protected: Bool)
    func read(_ key: String) throws -> Data?
    func write(_ data: Data, for key: String) throws
    func delete(_ key: String) throws
}

@MainActor
private final class PINKeychain: ProfilePINStore {
    static let shared = PINKeychain()
    var pending = Set<String>()
    private let service = "fr.cbrunie.coulisse.profile-pin.v1"

    // Les préférences ne contiennent que l’existence du verrou, jamais de quoi le vérifier.
    func isMarked(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: service + "." + key) }

    func mark(_ key: String, protected: Bool) {
        let name = service + "." + key
        if protected { UserDefaults.standard.set(true, forKey: name) }
        else { UserDefaults.standard.removeObject(forKey: name) }
    }

    private func query(_ key: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key]
    }

    func read(_ key: String) throws -> Data? {
        var request = query(key)
        request[kSecReturnData] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        if status == errSecMissingEntitlement { throw PINError.unsigned }
        guard status == errSecSuccess, let data = value as? Data else { throw PINError.unavailable }
        return data
    }

    func write(_ data: Data, for key: String) throws {
        // Une mise à jour ratée doit laisser intact le verrou précédent.
        var request = query(key)
        let changes: [CFString: Any] = [kSecValueData: data]
        var status = SecItemUpdate(request as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            request[kSecValueData] = data
            request[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status = SecItemAdd(request as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw PINError.unavailable }
    }

    func delete(_ key: String) throws {
        let status = SecItemDelete(query(key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw PINError.unavailable }
    }
}
