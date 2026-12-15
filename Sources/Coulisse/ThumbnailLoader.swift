import ImageIO
import UIKit

/// Une seule tâche par image, taille et activation du profil. Un défilement peut annuler la
/// demande d'une cellule sans interrompre les autres cellules qui attendent la même image.
private actor DecodeGate {
    static let shared = DecodeGate(limit: max(2, min(6, ProcessInfo.processInfo.activeProcessorCount)))
    private let limit: Int
    private var running = 0
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Bool, Never>)] = []

    init(limit: Int) { self.limit = limit }

    func acquire() async -> Bool {
        guard !Task.isCancelled else { return false }
        if running < limit {
            running += 1
            return true
        }
        let id = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume(returning: false)
                } else if running < limit {
                    running += 1
                    continuation.resume(returning: true)
                } else {
                    waiters.append((id, continuation))
                }
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    private func cancel(_ id: UUID) {
        if let index = waiters.firstIndex(where: { $0.id == id }) {
            let waiter = waiters.remove(at: index)
            waiter.continuation.resume(returning: false)
        }
    }

    func release() {
        while !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.continuation.resume(returning: true)
            return
        }
        running = max(0, running - 1)
    }
}

@MainActor
public final class ThumbnailLoader {
    private struct RequestKey: Hashable {
        let revision: UUID
        let pixels: Int
        let resource: String
    }

    private final class CacheKey: NSObject {
        let value: RequestKey
        let cachedHash: Int

        init(_ value: RequestKey) {
            self.value = value
            self.cachedHash = value.hashValue
        }

        override var hash: Int { cachedHash }

        override func isEqual(_ object: Any?) -> Bool {
            guard let other = object as? CacheKey else { return false }
            return value == other.value
        }
    }

    private struct Download {
        let id: UUID
        let task: Task<UIImage?, Never>
        var readers = 1
    }

    private let memory = NSCache<CacheKey, UIImage>()
    private var downloads: [RequestKey: Download] = [:]

    public init(costLimit: Int = 150_000_000) {
        memory.totalCostLimit = costLimit
    }

    public func cached(_ resource: String, pixels: Int, profile: ProfileCache) -> UIImage? {
        guard profile.isValid else { return nil }
        return memory.object(forKey: CacheKey(RequestKey(revision: profile.revision, pixels: pixels, resource: resource)))
    }

    public func image(_ resource: String, pixels: Int, profile: ProfileCache,
                      load: @escaping @MainActor () async -> UIImage?) async -> UIImage? {
        guard profile.isValid, !Task.isCancelled else { return nil }
        let key = RequestKey(revision: profile.revision, pixels: pixels, resource: resource)
        let cacheKey = CacheKey(key)
        if let image = memory.object(forKey: cacheKey) { return image }

        let download: Download
        if var active = downloads[key] {
            active.readers += 1
            download = active
        } else {
            let id = UUID()
            let task = Task { () -> UIImage? in
                defer { if downloads[key]?.id == id { downloads[key] = nil } }
                guard !Task.isCancelled, profile.isValid, let image = await load(),
                      !Task.isCancelled, profile.isValid else { return nil }
                let cost = image.cgImage.map { $0.height * $0.bytesPerRow } ?? 0
                memory.setObject(image, forKey: cacheKey, cost: cost)
                return image
            }
            download = Download(id: id, task: task)
        }
        downloads[key] = download
        let result = await withTaskCancellationHandler {
            await download.task.value
        } onCancel: {
            Task { @MainActor in
                guard var current = self.downloads[key], current.id == download.id else { return }
                current.readers -= 1
                if current.readers == 0 {
                    self.downloads[key] = nil
                    current.task.cancel()
                } else {
                    self.downloads[key] = current
                }
            }
        }
        return !Task.isCancelled && profile.isValid ? result : nil
    }

    /// Une taille nulle demande la résolution d'origine, par exemple pour l'écran verrouillé.
    @concurrent
    public static func decode(_ data: Data, pixels: Int) async -> UIImage? {
        guard !Task.isCancelled, !data.isEmpty else { return nil }
        guard await DecodeGate.shared.acquire() else { return nil }
        defer { Task { await DecodeGate.shared.release() } }
        guard !Task.isCancelled else { return nil }
        guard pixels > 0 else { return await UIImage(data: data)?.byPreparingForDisplay() }
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: pixels,
              ] as CFDictionary)
        else { return nil }
        return UIImage(cgImage: thumbnail)
    }
}
