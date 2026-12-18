import SwiftUI

/// Une lecture à la fois par écran. Plusieurs demandes reçues pendant une lecture
/// partagent la suivante, pour tenir compte d'une mutation arrivée entre-temps.
@MainActor public final class RefreshCoordinator {
    private var running = false
    private var started = 0
    private var finished = 0
    private var waiters: [UUID: CheckedContinuation<Void, Never>] = [:]

    public init() {}

    public func run(_ read: @MainActor () async -> Void) async {
        let requested = started + 1
        while !Task.isCancelled, finished < requested {
            if running {
                await waitForCompletion()
                continue
            }
            // Le premier appelant encore actif exécute la lecture dans sa propre tâche.
            // Les autres attendent sa fin, y compris si elle est déjà démarrée à leur réveil.
            running = true
            started += 1
            await read()
            running = false
            // Une lecture annulée laisse les autres appelants reprendre le relais.
            if !Task.isCancelled { finished = started }
            let pending = waiters.values
            waiters.removeAll()
            for waiter in pending { waiter.resume() }
            return
        }
    }

    private func waitForCompletion() async {
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled { continuation.resume() }
                else { waiters[id] = continuation }
            }
        } onCancel: {
            Task { @MainActor in self.waiters.removeValue(forKey: id)?.resume() }
        }
    }
}

public extension View {
    /// La tâche vit avec la vue. La reprise de la scène déclenche une lecture immédiate.
    @MainActor func periodicRefresh(every interval: Duration, using coordinator: RefreshCoordinator? = nil,
                                    _ read: @escaping @MainActor () async -> Void) -> some View {
        modifier(PeriodicRefresh(interval: interval, coordinator: coordinator, read: read))
    }
}

private struct PeriodicRefresh: ViewModifier {
    let interval: Duration
    let coordinator: RefreshCoordinator?
    let read: @MainActor () async -> Void
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content.task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                if let coordinator { await coordinator.run(read) } else { await read() }
                do { try await Task.sleep(for: interval) } catch { return }
            }
        }
    }
}

public extension SearchHistory {
    /// La tâche de la vue est annulée à la frappe suivante. L'app choisit le délai,
    /// les sources et les critères de mémorisation.
    func search(_ query: String, after delay: Duration, rememberAfter: Duration = .seconds(2),
                perform: @MainActor () async -> Bool) async {
        guard !query.isEmpty else { return }
        do {
            try await Task.sleep(for: delay)
            try Task.checkCancellation()
            guard await perform() else { return }
            try await Task.sleep(for: rememberAfter)
            try Task.checkCancellation()
            remember(query)
        } catch { /* La saisie ou la page a changé. */ }
    }
}

/// Sur l’accueil, le retour au formulaire reste disponible pendant une nouvelle tentative.
public struct ServerUnavailable: View {
    private let message: String
    private let retry: @MainActor () async -> Void
    private let logout: @MainActor () -> Void
    @State private var retrying = false
    @State private var confirming = false

    public init(_ error: any Error, retry: @escaping @MainActor () async -> Void, logout: @escaping @MainActor () -> Void) {
        message = error is URLError
            ? "Vérifiez la connexion réseau ou déconnectez-vous pour changer l’adresse du serveur."
            : error.localizedDescription
        self.retry = retry
        self.logout = logout
    }

    public var body: some View {
        ContentUnavailableView {
            Label("Serveur injoignable", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            VStack(spacing: 16) {
                Button("Réessayer", systemImage: "arrow.clockwise") { retrying = true }
                    .clickDisabled(retrying)
                Button("Se déconnecter", role: .destructive) { confirming = true }
                    .tint(.red)
                    .pointer()
                    .confirmationDialog("Se déconnecter du serveur ?", isPresented: $confirming, titleVisibility: .visible) {
                        Button("Se déconnecter", role: .destructive, action: logout)
                        Button("Annuler", role: .cancel) {}
                    } message: {
                        Text("L’écran de connexion permettra de modifier l’adresse du serveur.")
                    }
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .task(id: retrying) {
            guard retrying else { return }
            await retry()
            retrying = false
        }
    }
}

public extension View {
    /// Si le contenu est encore utilisable, seul le pied de la page signale l'échec.
    @MainActor func collectionFailure(_ message: String?, hasContent: Bool,
                                      retry: @escaping @MainActor () async -> Void) -> some View {
        modifier(CollectionFailure(message: message, hasContent: hasContent, retry: retry))
    }
}

private struct CollectionFailure: ViewModifier {
    let message: String?
    let hasContent: Bool
    let retry: @MainActor () async -> Void
    @State private var retrying = false

    func body(content: Content) -> some View {
        content.overlay(alignment: hasContent ? .bottom : .center) {
            if let message {
                VStack(spacing: 12) {
                    if !hasContent {
                        Label("Impossible de charger", systemImage: "wifi.exclamationmark").font(.headline)
                    }
                    Text(message).font(.callout).multilineTextAlignment(.center)
                    Button("Réessayer") { retrying = true }.disabled(retrying)
                }
                .padding()
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .padding()
            }
        }
        .task(id: retrying) {
            guard retrying else { return }
            await retry()
            retrying = false
        }
    }
}
