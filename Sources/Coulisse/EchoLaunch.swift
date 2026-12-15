import SwiftUI

// Le titre de connexion fournit sa position réelle, y compris en paysage et sur Mac.
private struct TitleTarget {
    let bounds: Anchor<CGRect>
    let size: CGFloat
}

private enum TitleKey: PreferenceKey {
    static let defaultValue: TitleTarget? = nil
    static func reduce(value: inout TitleTarget?, nextValue: () -> TitleTarget?) {
        value = value ?? nextValue()
    }
}

public struct EchoLoginTitle: View {
    private let brand: EchoBrand

    public init(_ brand: EchoBrand) { self.brand = brand }

    public var body: some View {
        #if os(tvOS)
        let size: CGFloat = 64
        #else
        let size: CGFloat = 44
        #endif
        EchoWordmark(brand, size: size)
            .anchorPreference(key: TitleKey.self, value: .bounds) { TitleTarget(bounds: $0, size: size) }
            .accessibilityAddTraits(.isHeader)
    }
}

public extension View {
    /// À placer sur la racine stable, en dehors des changements de compte.
    func echoLaunch(_ brand: EchoBrand) -> some View {
        modifier(EchoLaunch(brand: brand))
    }
}

private struct EchoLaunch: ViewModifier {
    let brand: EchoBrand
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var elapsed: CGFloat = 0
    @State private var finished = false

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(TitleKey.self) { target in
            if !finished && !reduceMotion {
                GeometryReader { proxy in
                    EchoLaunchFrame(brand: brand, elapsed: elapsed, canvas: proxy.size,
                                    title: target.map { proxy[$0.bounds] }, titleSize: target?.size)
                }
                .ignoresSafeArea()
                .accessibilityHidden(true)
                #if os(tvOS)
                .allowsHitTesting(false)
                #else
                .contentShape(Rectangle())
                .onTapGesture { finished = true }
                #endif
            }
        }
        .onAppear {
            guard !finished && elapsed == 0 else { return }
            guard !reduceMotion else { finished = true; return }
            withAnimation(.linear(duration: EchoLaunchFrame.duration)) {
                elapsed = EchoLaunchFrame.duration
            } completion: {
                finished = true
            }
        }
        .onChange(of: phase) { _, phase in
            if phase == .background { finished = true }
        }
    }
}

/// Une seule horloge pour l'ouverture du signe, le nom et le raccord au formulaire.
struct EchoLaunchFrame: View, Animatable {
    static let duration = 1.18
    let brand: EchoBrand
    nonisolated var elapsed: CGFloat
    let canvas: CGSize
    let title: CGRect?
    let titleSize: CGFloat?

    nonisolated var animatableData: CGFloat {
        get { elapsed }
        set { elapsed = newValue }
    }

    private func ease(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        let t = min(1, max(0, (elapsed - from) / (to - from)))
        return t * t * (3 - 2 * t)
    }

    var spread: CGFloat { ease(0, 0.36) }
    var reveal: CGFloat { ease(0.22, 0.67) }
    var opacity: CGFloat { 1 - ease(title == nil ? 0.87 : 0.98, Self.duration) }
    private var dock: CGFloat { title == nil ? 0 : ease(0.68, 1.04) }

    var position: CGPoint {
        let center = CGPoint(x: canvas.width / 2, y: canvas.height / 2)
        guard let title else { return center }
        return CGPoint(x: center.x + (title.midX - center.x) * dock,
                       y: center.y + (title.midY - center.y) * dock)
    }

    var width: CGFloat {
        // Sur une grande fenêtre le nom est d'abord plus large que le titre de connexion.
        let available = max(1, canvas.width - 32)
        return available + ((title?.width ?? available) - available) * dock
    }

    var body: some View {
        let size = min(72, canvas.width / 8.6)
        #if os(tvOS)
        let initialHeight: CGFloat = 180
        #else
        let initialHeight: CGFloat = 100
        #endif
        ZStack {
            Color.base100
            EchoBackground(brand).opacity(ease(0, 0.4) * 0.75)
            EchoWordmark(brand, size: size + ((titleSize ?? size) - size) * dock,
                         spread: spread, reveal: reveal, initialHeight: initialHeight)
                .frame(maxWidth: width)
                .position(position)
        }
        .compositingGroup()
        .opacity(opacity)
    }
}
