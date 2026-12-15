import SwiftUI

public enum EchoBrand: String, CaseIterable, Sendable {
    case projecteur, platine

    public var name: String { rawValue.capitalized }

    // Couleurs partagées entre le dessin, les accents natifs et les écrans de lancement.
    var night: UInt32 { self == .projecteur ? 0x100925 : 0x021F16 }
    var accent: UInt32 { self == .projecteur ? 0xFFAE78 : 0xB6F675 }
    var secondary: UInt32 { self == .projecteur ? 0xFF6AC0 : 0x54FAAA }
    // Les boutons et la teinte native sont indépendants du dégradé du logo.
    var button: UInt32 { self == .projecteur ? 0xFF80B7 : 0xA3EBC1 }
}

// Cet unique fichier sert aussi au rendu des catalogues Xcode sur Mac.
private func ink(_ rgb: UInt32) -> Color {
    Color(.sRGB, red: Double(rgb >> 16) / 255, green: Double(rgb >> 8 & 255) / 255,
          blue: Double(rgb & 255) / 255)
}

public struct EchoBackground: View {
    private let brand: EchoBrand

    public init(_ brand: EchoBrand) { self.brand = brand }

    public var body: some View {
        let cinema = brand == .projecteur
        LinearGradient(colors: (cinema ? [0x27145F, 0x100C2D, brand.night]
                                        : [0x032C25, brand.night, 0x071F08]).map(ink),
                       startPoint: .topLeading, endPoint: .bottomTrailing)
        .overlay {
            EllipticalGradient(colors: [ink(cinema ? 0xAB2EAB : 0x32C728).opacity(0.38), .clear],
                               center: UnitPoint(x: 0.55, y: 0.52), startRadiusFraction: 0,
                               endRadiusFraction: 0.53)
        }
    }
}

/// Les trois lames partent du même axe. À 1, elles ont l'écartement de l'icône.
public struct EchoMark: View {
    private let brand: EchoBrand
    private let spread: CGFloat

    public init(_ brand: EchoBrand, spread: CGFloat = 1) {
        self.brand = brand
        self.spread = spread
    }

    public var body: some View {
        GeometryReader { proxy in
            let h = min(proxy.size.height, proxy.size.width / 1.4)
            let cinema = brand == .projecteur
            let width = h * (cinema ? 0.84 : 1)
            let step = h * (cinema ? 0.245 : 0.2) * spread
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    EchoLayer(brand: brand, index: i, step: step, height: h)
                        .frame(width: width, height: h)
                        .offset(x: (CGFloat(i) - 1) * step)
                }
            }
            // Le centre optique du triangle est à gauche du centre de son cadre.
            .position(x: proxy.size.width / 2 + (cinema ? 0.04 * h : 0), y: proxy.size.height / 2)
        }
        .aspectRatio(1.4, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private struct EchoLayer: View {
    let brand: EchoBrand
    let index: Int
    let step: CGFloat
    let height: CGFloat

    private var colors: [UInt32] {
        switch (brand, index) {
        case (.projecteur, 0): [0x4C47FF, 0x1C0B7D, 0x6722FF]
        case (.projecteur, 1): [0xDF67FF, 0x9C129E, 0xFF3996]
        case (.projecteur, _): [brand.secondary, brand.accent, 0xFFF9E6]
        case (.platine, 0): [0x00A99F, 0x003633, 0x00867D]
        case (.platine, 1): [0x19FFA4, 0x007A4D, 0x52F941]
        case (.platine, _): [brand.secondary, 0x93DC56, 0xFAFFC4]
        }
    }

    var body: some View {
        let shape = EchoShape(brand: brand)
        let cinema = brand == .projecteur
        let front = index == 2
        let pigments = colors.map(ink)
        let shine = Color.white.opacity(front ? 0.94 : 0.66)
        let edge = LinearGradient(colors: [shine, pigments[0].opacity(0.8), .clear,
                                           pigments[2].opacity(0.8), shine],
                                  startPoint: .topLeading, endPoint: .bottomTrailing)
        ZStack {
            shape.fill(LinearGradient(colors: pigments, startPoint: .topLeading,
                                      endPoint: front && cinema ? .trailing : .bottomTrailing))
            // La lumière traverse les recouvrements et souligne la tranche intérieure.
            ZStack {
                if cinema {
                    let glint: UInt32 = front ? 0xFFE78D : (index == 1 ? 0xFF49FD : 0x913CFF)
                    RadialGradient(colors: [ink(glint), .clear],
                                   center: UnitPoint(x: 0.26, y: 1), startRadius: 0, endRadius: height * 0.34)
                        .opacity(0.78)
                }
                if cinema && index > 0 {
                    shape.fill(LinearGradient(colors: [.white.opacity(0.48), .clear, .white.opacity(0.3)],
                                              startPoint: .leading, endPoint: .trailing))
                        .offset(x: -step)
                        .opacity(front ? 0.6 : 1)
                }
                shape.stroke(edge, lineWidth: height * 0.045).blur(radius: height * 0.035)
                shape.stroke(edge, lineWidth: height * 0.009).blur(radius: height * 0.008)
                shape.stroke(LinearGradient(colors: [shine, .clear, shine], startPoint: .top, endPoint: .bottom),
                             lineWidth: height * 0.006)
                if front && !cinema {
                    Circle().stroke(ink(0x285F04).opacity(0.26), lineWidth: height * 0.014)
                        .scaleEffect(0.64)
                    Circle().fill(ink(0xF5FFD2).opacity(0.45)).scaleEffect(0.43)
                    Circle().fill(ink(0x041F0D)).scaleEffect(0.079)
                }
            }
            .clipShape(shape)
        }
        .shadow(color: pigments[0].opacity(front ? 0.36 : 0.28), radius: height * 0.062)
    }
}

private struct EchoShape: Shape {
    let brand: EchoBrand

    func path(in rect: CGRect) -> Path {
        if brand == .platine { return Path(ellipseIn: rect) }
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: p(0, 0.134))
        path.addCurve(to: p(0.218, 0.024), control1: p(0, 0.023), control2: p(0.108, -0.035))
        path.addLine(to: p(0.925, 0.394))
        path.addCurve(to: p(0.925, 0.606), control1: p(1.025, 0.446), control2: p(1.025, 0.554))
        path.addLine(to: p(0.218, 0.976))
        path.addCurve(to: p(0, 0.866), control1: p(0.108, 1.035), control2: p(0, 0.977))
        path.closeSubpath()
        return path
    }
}

/// Le nom garde sa largeur pendant que le signe se décale pour lui faire place.
public struct EchoWordmark: View {
    private let brand: EchoBrand
    private let size: CGFloat
    private let spread: CGFloat
    private let reveal: CGFloat
    private let initialHeight: CGFloat

    public init(_ brand: EchoBrand, size: CGFloat) {
        self.init(brand, size: size, spread: 1, reveal: 1, initialHeight: 100)
    }

    init(_ brand: EchoBrand, size: CGFloat, spread: CGFloat, reveal: CGFloat, initialHeight: CGFloat) {
        self.brand = brand
        self.size = size
        self.spread = spread
        self.reveal = reveal
        self.initialHeight = initialHeight
    }

    public var body: some View {
        #if !os(macOS)
        let _ = fontsRegistered
        #endif
        let height = size * 0.96
        let inset = height * 1.4 + size * 0.25
        let letters = max(0, (reveal - 0.48) / 0.52)
        Text(verbatim: brand.name)
            .font(.custom("Space Grotesk", fixedSize: size).weight(.bold))
            .tracking(-0.045 * size)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .mask(alignment: .leading) {
                LinearGradient(colors: [.white, .clear],
                               startPoint: UnitPoint(x: letters * 1.35 - 0.35, y: 0.5),
                               endPoint: UnitPoint(x: letters * 1.35, y: 0.5))
            }
            .opacity(letters)
            .offset(x: (1 - letters) * (size * 1.25 + 0.36 * (initialHeight - height)))
            .padding(.leading, inset)
            .frame(minHeight: height)
            .overlay {
                GeometryReader { proxy in
                    let h = height + (initialHeight - height) * (1 - reveal)
                    let origin = proxy.size.width * 0.5
                    EchoMark(brand, spread: spread)
                        .frame(width: 1.4 * h, height: h)
                        .position(x: origin + (height * 0.7 - origin) * reveal,
                                  y: proxy.size.height * 0.5)
                }
            }
    }
}
