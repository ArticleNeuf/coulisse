import Foundation
import Testing
import UIKit
@testable import Coulisse

@Suite("Données du profil")
struct ProfileCacheTests {
    private let server = URL(string: "https://library.invalid")!
    private let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)

    @Test("Deux profils ou serveurs n'ont ni fichiers ni préférences en commun")
    func isolation() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = ProfileCache(server: server, account: "A", root: folder)
        let second = ProfileCache(server: server, account: "B", root: folder)
        let other = ProfileCache(server: URL(string: "https://other.invalid")!, account: "A", root: folder)
        let data = Data("album".utf8)
        try first.store(data, for: "/cover")
        #expect(throws: URLError.self) { try second.read("/cover") }
        #expect(throws: URLError.self) { try other.read("/cover") }
        #expect(first.preferenceKey("history") != second.preferenceKey("history"))
        #expect(first.preferenceKey("history") != other.preferenceKey("history"))
        try second.store(Data([2]), for: "/cover")

        first.invalidate()
        let reconnected = ProfileCache(server: server, account: "A", root: folder)
        #expect(reconnected.revision != first.revision)
        #expect(reconnected.preferenceKey("history") == first.preferenceKey("history"))
        #expect(try reconnected.read("/cover") == data)
        reconnected.remove()
        let fresh = ProfileCache(server: server, account: "A", root: folder)
        #expect(throws: URLError.self) { try fresh.read("/cover") }
        #expect(try second.read("/cover") == Data([2]))
    }

    @Test("Une réponse GET invalide laisse la dernière version lisible sur le disque")
    func validation() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileCache(server: server, account: "A", root: folder)
        let request = URLRequest(url: server.appending(path: "library"))
        let valid = try await profile.response(for: request, fromDisk: false) { request in
            #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
            return Data("[1,2]".utf8)
        }
        let decode = { (data: Data) in try JSONDecoder().decode([Int].self, from: data) }
        _ = try valid.decode(decode)
        let invalid = try await profile.response(for: request, fromDisk: false) { _ in Data("{}".utf8) }
        #expect(throws: DecodingError.self) { try invalid.decode(decode) }
        let disk = try await profile.response(for: request, fromDisk: true) { _ in
            Issue.record("La passe disque a appelé le réseau")
            return Data()
        }
        #expect(try disk.decode(decode) == [1, 2])
        await #expect(throws: URLError.self) {
            try await profile.response(for: request, service: "other", fromDisk: true) { _ in Data() }
        }
    }

    private func update(_ profile: ProfileCache, total: Int) async throws -> Int {
        let response = try await profile.response(for: URLRequest(url: server), fromDisk: false) { _ in
            Data(String(total).utf8)
        }
        return try response.decode { try JSONDecoder().decode(Int.self, from: $0) }
    }

    private func reopen() async throws -> Int {
        let fresh = ProfileCache(server: server, account: "A", root: folder)
        let disk = try await fresh.response(for: URLRequest(url: server), fromDisk: true) { _ in
            Issue.record("La réouverture hors ligne a appelé le réseau")
            return Data()
        }
        return try disk.decode { try JSONDecoder().decode(Int.self, from: $0) }
    }

    private func cachedFile() throws -> URL {
        let manager = FileManager.default
        let directories = try manager.contentsOfDirectory(at: folder.appending(path: "profiles"), includingPropertiesForKeys: nil)
        let directory = try #require(directories.first)
        let files = try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return try #require(files.first)
    }

    @Test("Un GET identique épargne le disque et reconstitue un fichier ou un dossier purgé")
    func purge() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileCache(server: server, account: "A", root: folder)
        let manager = FileManager.default
        _ = try await update(profile, total: 201)
        let file = try cachedFile()
        let marker = Date(timeIntervalSince1970: 1_700_000_000)
        try manager.setAttributes([.modificationDate: marker], ofItemAtPath: file.path(percentEncoded: false))
        _ = try await update(profile, total: 201)
        let attributes = try manager.attributesOfItem(atPath: file.path(percentEncoded: false))
        #expect(attributes[.modificationDate] as? Date == marker)

        try manager.removeItem(at: file)
        _ = try await update(profile, total: 201)
        #expect(try await reopen() == 201)

        try manager.removeItem(at: file.deletingLastPathComponent())
        _ = try await update(profile, total: 202)
        #expect(try await reopen() == 202)
    }

    @Test("Une écriture refusée laisse le réseau utilisable et la prochaine réponse peut la réessayer")
    func failedWrite() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileCache(server: server, account: "A", root: folder)
        let manager = FileManager.default
        _ = try await update(profile, total: 201)
        let file = try cachedFile()
        let backup = folder.appending(path: "previous")
        try manager.moveItem(at: file, to: backup)
        // Un dossier à la place du fichier simule le refus d'une écriture atomique, même sous CI.
        try manager.createDirectory(at: file, withIntermediateDirectories: false)
        #expect(try await update(profile, total: 202) == 202)
        try manager.removeItem(at: file)
        try manager.moveItem(at: backup, to: file)
        #expect(try await reopen() == 201)
        _ = try await update(profile, total: 202)
        #expect(try await reopen() == 202)
    }

    @Test("Une mutation n'est ni enregistrée ni rejouée pendant la passe disque")
    func mutations() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let profile = ProfileCache(server: server, account: "A", root: folder)
        var post = URLRequest(url: server)
        post.httpMethod = "POST"
        let response = try await profile.response(for: post, fromDisk: false) { _ in Data([1]) }
        _ = try response.decode { $0 }
        for request in [post, URLRequest(url: server)] {
            await #expect(throws: URLError.self) {
                try await profile.response(for: request, fromDisk: true) { _ in
                    Issue.record("Mutation rejouée")
                    return Data()
                }
            }
        }
    }

    @Test("Une bascule de compte pendant la requête ou le décodage écarte la réponse")
    func lateResult() async throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let request = URLRequest(url: server)
        let first = ProfileCache(server: server, account: "A", root: folder)
        await #expect(throws: CancellationError.self) {
            try await first.response(for: request, fromDisk: false) { _ in
                first.invalidate()
                return Data([1])
            }
        }
        let second = ProfileCache(server: server, account: "A", root: folder)
        let response = try await second.response(for: request, fromDisk: false) { _ in Data([2]) }
        second.invalidate()
        #expect(throws: CancellationError.self) { try response.decode { $0 } }
        let fresh = ProfileCache(server: server, account: "A", root: folder)
        await #expect(throws: URLError.self) {
            try await fresh.response(for: request, fromDisk: true) { _ in Data() }
        }
    }

    @Test("Le rafraîchissement suit la lecture locale, sauf si la tâche a été annulée")
    @MainActor func phases() async {
        var order = [Bool]()
        await CachedLoad.run { order.append(CachedLoad.fromDisk) }
        #expect(order == [true, false])
        let cancelled = Task { @MainActor in
            await CachedLoad.run {
                order.append(CachedLoad.fromDisk)
                withUnsafeCurrentTask { $0?.cancel() }
            }
        }
        await cancelled.value
        #expect(order == [true, false, true])
        #expect(!CachedLoad.fromDisk)
    }

    @Test("Deux cellules partagent le décodage, sans réutiliser une autre taille ou un profil quitté")
    @MainActor func thumbnails() async throws {
        let loader = ThumbnailLoader()
        let profile = ProfileCache()
        let png = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 16)).pngData { _ in }
        var calls = 0
        let fetch: @MainActor @Sendable () async -> UIImage? = {
            calls += 1
            return await ThumbnailLoader.decode(png, pixels: 12)
        }
        let first = Task { await loader.image("cover", pixels: 12, profile: profile, load: fetch) }
        let second = Task { await loader.image("cover", pixels: 12, profile: profile, load: fetch) }
        let firstImage = await first.value
        let secondImage = await second.value
        #expect(calls == 1)
        #expect(firstImage?.cgImage?.width == 12)
        #expect(firstImage === secondImage)
        #expect(loader.cached("cover", pixels: 24, profile: profile) == nil)
        #expect(loader.cached("cover", pixels: 12, profile: ProfileCache()) == nil)
        profile.invalidate()
        #expect(loader.cached("cover", pixels: 12, profile: profile) == nil)
        let corrupt = await ThumbnailLoader.decode(Data(), pixels: 12)
        #expect(corrupt == nil)
    }
}
