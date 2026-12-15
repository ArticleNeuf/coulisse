import Foundation

/// Une ouverture ne se reconnaît pas au titre joué. Un retour sur le même titre,
/// ou un arrêt pendant son chargement, invalide aussi les réponses en attente.
public nonisolated struct PlaybackLifetime: Sendable {
    public private(set) var revision = UUID()
    private var open = false
    public var current: UUID? { open ? revision : nil }

    public init() {}

    @discardableResult
    public mutating func begin() -> UUID {
        revision = UUID()
        open = true
        return revision
    }

    public mutating func stop() {
        revision = UUID()
        open = false
    }

    public func accepts(_ opening: UUID) -> Bool { current == opening }
}

/// Calculs communs aux barres de lecture tactiles, au survol Mac et à la télécommande.
public nonisolated enum PlaybackProgress {
    public static func fraction(at seconds: Double, duration: Double) -> Double {
        guard seconds.isFinite, duration.isFinite, duration > 0 else { return 0 }
        return min(max(seconds / duration, 0), 1)
    }

    /// Une durée encore inconnue ou une barre sans largeur ne permettent pas de chercher une position.
    public static func position(x: Double, width: Double, duration: Double) -> Double? {
        guard x.isFinite, width.isFinite, width > 0, duration.isFinite, duration > 0 else { return nil }
        return fraction(at: x, duration: width) * duration
    }

    /// Heures facultatives et minutes sur deux chiffres pour les compteurs TV.
    public static func time(_ seconds: Double, paddedMinutes: Bool = false) -> String {
        let total = seconds.isFinite && seconds > 0 && seconds < Double(Int.max) ? Int(seconds) : 0
        let hours = total / 3600, minutes = total / 60 % 60, rest = total % 60
        if hours > 0 { return String(format: "%lld:%02lld:%02lld", hours, minutes, rest) }
        return String(format: paddedMinutes ? "%02lld:%02lld" : "%lld:%02lld", minutes, rest)
    }
}

#if !os(tvOS)
import AVKit
import SwiftUI

/// La barre des onglets. La vignette et la commande de fin dépendent du type de lecture.
public struct MiniPlayerBar<Artwork: View, Trailing: View>: View {
    private let title: String
    private let subtitle: String?
    private let error: String?
    private let playing: Bool
    private let playPauseColor: Color
    private let toggle: () -> Void
    private let artwork: Artwork
    private let trailing: Trailing

    public init(title: String, subtitle: String?, error: String? = nil, playing: Bool,
                playPauseColor: Color = .echoButton, toggle: @escaping () -> Void, @ViewBuilder artwork: () -> Artwork,
                @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.error = error
        self.playing = playing
        self.playPauseColor = playPauseColor
        self.toggle = toggle
        self.artwork = artwork()
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 10) {
            artwork
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.subheadline.weight(.medium)).oneLine()
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.yellow).oneLine()
                } else if let subtitle {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).oneLine()
                }
            }
            Spacer(minLength: 0)
            Button(action: toggle) {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .foregroundStyle(playPauseColor)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel(playing ? "Pause" : "Lecture")
            .pointer()
            trailing
        }
        .font(.title3)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .contentShape(.rect)
    }
}

/// Le sélecteur système AirPlay laisse l'application choisir la priorité vidéo.
public struct RoutePicker: UIViewRepresentable {
    private let video: Bool

    public init(video: Bool = false) { self.video = video }

    public func makeUIView(context: Context) -> AVRoutePickerView { AVRoutePickerView() }

    public func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.prioritizesVideoDevices = video
        view.tintColor = UIColor.white.withAlphaComponent(video ? 1 : 0.7)
        view.activeTintColor = UIColor(Color.echoButton)
    }
}
#endif
