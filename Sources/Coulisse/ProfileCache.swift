import CryptoKit
import Foundation
import Synchronization

/// La lecture initiale n'autorise aucun accès réseau. Une vue qui disparaît pendant cette
/// première passe n'engage pas d'actualisation. Les deux appels héritent de la tâche de la vue.
public enum CachedLoad {
    @TaskLocal public static var fromDisk = false

    @MainActor public static func run(_ action: () async -> Void) async {
        await run(fromDisk: action, refresh: action)
    }

    @MainActor public static func run(fromDisk: () async -> Void, refresh: () async -> Void) async {
        guard !Task.isCancelled else { return }
        await $fromDisk.withValue(true) { await fromDisk() }
        guard !Task.isCancelled else { return }
        await $fromDisk.withValue(false) { await refresh() }
    }
}

/// Les fichiers survivent aux changements de compte. Chaque activation possède en revanche
/// sa propre révision, pour interdire la publication d'une réponse arrivée après une bascule.
public final class ProfileCache: Sendable {
    public let revision = UUID()
    private let namespace: String
    private let directory: URL?
    // Les vues peuvent vérifier une vignette en mémoire sans attendre l'écriture d'un fichier.
    private let valid = Atomic(true)
    private let writes = Mutex(false)
    nonisolated(unsafe) private let memory: NSCache<NSString, NSData> = {
        let cache = NSCache<NSString, NSData>()
        cache.totalCostLimit = 32_000_000
        return cache
    }()

    public init(server: URL, account: String, root: URL = .cachesDirectory) {
        namespace = Self.digest(server.absoluteString + "\u{0}" + account)
        directory = root.appending(path: "profiles").appending(path: namespace)
    }

    /// Avant identification, rien n'est écrit dans un espace partagé.
    public init() {
        namespace = UUID().uuidString
        directory = nil
    }

    public func preferenceKey(_ name: String) -> String { "\(name).\(namespace)" }
    public var isValid: Bool { valid.load(ordering: .acquiring) }

    public func invalidate() {
        writes.withLock { created in
            valid.store(false, ordering: .releasing)
            created = false
            memory.removeAllObjects()
        }
    }

    /// Détache d'abord le répertoire. Une reconnexion immédiate recrée un répertoire indépendant.
    public func remove() {
        invalidate()
        guard let directory else { return }
        let retired = directory.deletingLastPathComponent().appending(path: UUID().uuidString)
        do {
            try FileManager.default.moveItem(at: directory, to: retired)
        } catch {
            if FileManager.default.fileExists(atPath: directory.path) {
                try? FileManager.default.removeItem(at: directory)
            }
            return
        }
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: retired) }
    }

    public func read(_ key: String) throws -> Data {
        try checkActive()
        let cacheKey = key as NSString
        if let cached = memory.object(forKey: cacheKey) {
            try checkActive()
            return cached as Data
        }
        guard let file = directory?.appending(path: Self.digest(key)),
              let value = try? Data(contentsOf: file) else { throw URLError(.resourceUnavailable) }
        // Une écriture réseau a pu terminer pendant la lecture du fichier.
        return try writes.withLock { _ in
            try checkActive()
            if let current = memory.object(forKey: cacheKey) { return current as Data }
            memory.setObject(value as NSData, forKey: cacheKey, cost: value.count)
            return value
        }
    }

    public func store(_ data: Data, for key: String) throws {
        try store(data, for: key, skipIfUnchanged: false)
    }

    fileprivate func storeIfChanged(_ data: Data, for key: String) throws {
        try store(data, for: key, skipIfUnchanged: true)
    }

    private func store(_ data: Data, for key: String, skipIfUnchanged: Bool) throws {
        try checkActive()
        let cacheKey = key as NSString
        let file = directory?.appending(path: Self.digest(key))
        try writes.withLock { created in
            try checkActive()
            if let directory, let file {
                let manager = FileManager.default
                if skipIfUnchanged, let existing = memory.object(forKey: cacheKey), (existing as Data) == data,
                   manager.fileExists(atPath: file.path(percentEncoded: false)) { return }
                if !created {
                    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
                    created = true
                }
                do {
                    try data.write(to: file, options: .atomic)
                } catch {
                    // Le système peut purger Caches pendant que le profil reste actif.
                    guard !manager.fileExists(atPath: directory.path(percentEncoded: false)) else { throw error }
                    try manager.createDirectory(at: directory, withIntermediateDirectories: true)
                    try data.write(to: file, options: .atomic)
                }
            }
            // Seule une écriture réussie peut rendre la prochaine réponse identique superflue.
            memory.setObject(data as NSData, forKey: cacheKey, cost: data.count)
        }
    }

    /// Seuls les GET validés par le décodeur pourront remplacer la réponse précédente.
    /// Les autres méthodes ne sont jamais exécutées pendant une passe disque.
    public func response(for request: URLRequest, service: String = "", fromDisk: Bool,
                         fetch: (URLRequest) async throws -> Data) async throws -> CachedResponse {
        let key = request.httpMethod == "GET" ? request.url.map { service + " GET " + $0.absoluteString } : nil
        if fromDisk {
            guard let key else { throw URLError(.resourceUnavailable) }
            return CachedResponse(data: try read(key), cache: self, key: nil)
        }
        try checkActive()
        // La réponse HTTP système ne distingue pas nécessairement les profils.
        var request = request
        if key != nil { request.cachePolicy = .reloadIgnoringLocalCacheData }
        let data = try await fetch(request)
        try checkActive()
        return CachedResponse(data: data, cache: self, key: key)
    }

    fileprivate func checkActive() throws {
        guard isValid, !Task.isCancelled else { throw CancellationError() }
    }

    private static let hex: [UInt8] = Array("0123456789abcdef".utf8)

    private static func digest(_ key: String) -> String {
        var copy = key
        let hash = copy.withUTF8 { SHA256.hash(data: $0) }
        var bytes = [UInt8]()
        bytes.reserveCapacity(64)
        for byte in hash {
            bytes.append(hex[Int(byte >> 4)])
            bytes.append(hex[Int(byte & 0x0f)])
        }
        return String(decoding: bytes, as: UTF8.self)
    }
}

public struct CachedResponse: Sendable {
    public let data: Data
    fileprivate let cache: ProfileCache
    fileprivate let key: String?

    /// Une erreur d'écriture (disque plein, cache purgé) laisse la réponse réseau utilisable.
    public func decode<Value>(_ decode: (Data) throws -> Value) throws -> Value {
        try cache.checkActive()
        let value = try decode(data)
        if let key { try? cache.storeIfChanged(data, for: key) }
        try cache.checkActive()
        return value
    }
}
