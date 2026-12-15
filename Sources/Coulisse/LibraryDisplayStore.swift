import Foundation
import Observation

/// Un résultat et ses compteurs sont publiés ensemble. Deux calculs peuvent se
/// croiser, par exemple si les écoutes arrivent pendant le tri du catalogue local.
@MainActor @Observable public final class LibraryDisplayStore<Value: Sendable> {
    public private(set) var value: Value?
    @ObservationIgnored private var request = UUID()

    public init() {}

    public func update(_ build: @MainActor () async -> Value) async {
        guard !Task.isCancelled else { return }
        let current = UUID()
        request = current
        let result = await build()
        guard request == current, !Task.isCancelled else { return }
        value = result
    }
}
