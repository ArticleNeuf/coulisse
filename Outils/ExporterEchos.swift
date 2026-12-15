// Sur Mac, depuis coulisse, avec projecteur et platine dans le même dossier parent.
// swiftc -parse-as-library Sources/Coulisse/EchoArtwork.swift Outils/ExporterEchos.swift -o /tmp/exporter-echos
// /tmp/exporter-echos
import CoreText
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@main @MainActor
struct ExporterEchos {
    static func main() throws {
        let here = URL(filePath: FileManager.default.currentDirectoryPath, directoryHint: .isDirectory)
        let font = here.appending(path: "Sources/Coulisse/Resources/SpaceGrotesk.ttf")
        guard CTFontManagerRegisterFontsForURL(font as CFURL, .process, nil) else {
            throw CocoaError(.fileReadCorruptFile, userInfo: [NSURLErrorKey: font])
        }
        for brand in EchoBrand.allCases {
            let app = here.deletingLastPathComponent().appending(path: brand.rawValue)
            let ios = app.appending(path: brand == .projecteur ? "iOS/Assets.xcassets" : "Shared/Assets.xcassets")
            try color(brand.night, named: "LaunchBackground", at: ios)
            try color(brand.button, named: "AccentColor", at: ios)
            if brand == .projecteur {
                try color(brand.button, named: "AccentColor", at: app.appending(path: "TV/TVAssets.xcassets"))
            }
            try icons(brand, at: ios)
            try television(brand, at: app.appending(path: "TV/TVAssets.xcassets/App Icon & Top Shelf Image.brandassets"))
        }
    }

    static func color(_ rgb: UInt32, named name: String, at catalog: URL) throws {
        let folder = catalog.appending(path: "\(name).colorset")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        func channel(_ shift: Int) -> String { String(format: "0x%02X", rgb >> shift & 255) }
        let json = """
        {
          "colors" : [ { "color" : { "color-space" : "srgb", "components" : { "alpha" : "1.000", "red" : "\(channel(16))", "green" : "\(channel(8))", "blue" : "\(channel(0))" } }, "idiom" : "universal" } ],
          "info" : { "author" : "xcode", "version" : 1 }
        }

        """
        try Data(json.utf8).write(to: folder.appending(path: "Contents.json"), options: .atomic)
    }

    static func icons(_ brand: EchoBrand, at catalog: URL) throws {
        let folder = catalog.appending(path: "AppIcon.appiconset")
        let mark = EchoMark(brand).frame(width: 830, height: 594)
        let background = EchoBackground(brand).frame(width: 1024, height: 1024)
        try png(background.overlay(mark), folder.appending(path: "icon.png"))
        try png(background.overlay(.black.opacity(0.55)).overlay(mark), folder.appending(path: "icon-dark.png"))
        try png(Color.black.frame(width: 1024, height: 1024).overlay(mark),
                folder.appending(path: "icon-tinted.png"), format: .gray)
        if brand == .platine {
            // Le mini-lecteur et CarPlay quand le titre n’a pas de pochette.
            try png(EchoMark(brand).frame(width: 468, height: 336).frame(width: 512, height: 512),
                    catalog.appending(path: "Record.imageset/record.png"), format: .alpha)
        }

        // Même cadre que la première image du lancement, avec de la place pour le halo.
        let launch = EchoMark(brand, spread: 0).frame(width: 140, height: 100).padding(24)
        for scale in 1...3 {
            let suffix = scale == 1 ? "" : "@\(scale)x"
            try png(launch, catalog.appending(path: "EchoLaunch.imageset/echo\(suffix).png"),
                    scale: scale, format: .alpha)
        }
    }

    static func television(_ brand: EchoBrand, at folder: URL) throws {
        for (stack, width, height, scale) in [("App Icon", 400, 240, 1), ("App Icon", 400, 240, 2),
                                              ("App Icon - App Store", 1280, 768, 1)] {
            let suffix = scale == 1 ? "" : "@2x"
            let root = folder.appending(path: "\(stack).imagestack")
            let w = CGFloat(width), h = CGFloat(height)
            let front = EchoMark(brand).frame(height: h * 0.68).frame(width: w, height: h)
            try png(front, root.appending(path: "Front.imagestacklayer/Content.imageset/front\(suffix).png"),
                    scale: scale, format: .alpha)
            try png(EchoBackground(brand).frame(width: w, height: h),
                    root.appending(path: "Back.imagestacklayer/Content.imageset/back\(suffix).png"), scale: scale)
        }
        for (name, filename, width) in [("Top Shelf Image", "shelf", 1920), ("Top Shelf Image Wide", "wide", 2320)] {
            let banner = EchoBackground(brand).frame(width: CGFloat(width), height: 720)
                .overlay(EchoWordmark(brand, size: 164))
            let root = folder.appending(path: "\(name).imageset")
            try png(banner, root.appending(path: "\(filename).png"))
            try png(banner, root.appending(path: "\(filename)@2x.png"), scale: 2)
        }
    }

    enum Format { case rgb, alpha, gray }

    static func png(_ view: some View, _ file: URL, scale: Int = 1, format: Format = .rgb) throws {
        let renderer = ImageRenderer(content: view.environment(\.displayScale, CGFloat(scale)))
        renderer.scale = CGFloat(scale)
        // Un canal gris pour la teinte système, un canal alpha uniquement pour les calques.
        let space = format == .gray ? CGColorSpace.genericGrayGamma2_2 : CGColorSpace.sRGB
        let alpha: CGImageAlphaInfo = switch format {
        case .rgb: .noneSkipLast
        case .gray: .none
        case .alpha: .premultipliedLast
        }
        guard let source = renderer.cgImage, let colorSpace = CGColorSpace(name: space),
              let context = CGContext(data: nil, width: source.width, height: source.height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: colorSpace, bitmapInfo: alpha.rawValue),
              let target = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown, userInfo: [NSURLErrorKey: file]) }
        context.draw(source, in: CGRect(x: 0, y: 0, width: source.width, height: source.height))
        guard let image = context.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSURLErrorKey: file])
        }
    }
}
