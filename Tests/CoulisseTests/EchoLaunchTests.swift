import SwiftUI
import Testing
@testable import Coulisse

@Suite("Ouverture Échos") @MainActor
struct EchoLaunchTests {
    @Test("Du signe superposé au titre du formulaire sur iPad")
    func login() {
        let target = CGRect(x: 408, y: 120, width: 208, height: 54)
        var frame = EchoLaunchFrame(brand: .platine, elapsed: 0, canvas: CGSize(width: 1024, height: 768),
                                    title: target, titleSize: 44)
        #expect(frame.spread == 0 && frame.reveal == 0)
        #expect(frame.position == CGPoint(x: 512, y: 384))
        frame.animatableData = 0.67
        #expect(frame.spread == 1 && frame.reveal == 1)
        #expect(frame.width > target.width)
        #expect(frame.opacity == 1)
        frame.animatableData = 1.04
        #expect(frame.position == CGPoint(x: target.midX, y: target.midY))
        #expect(frame.width == target.width)
        #expect(frame.opacity > 0)
        frame.animatableData = EchoLaunchFrame.duration
        #expect(frame.opacity == 0)
    }

    @Test("Un compte connecté garde le nom centré jusqu’au fondu")
    func home() {
        var frame = EchoLaunchFrame(brand: .projecteur, elapsed: 0, canvas: CGSize(width: 390, height: 844),
                                    title: nil, titleSize: nil)
        for t in stride(from: 0.0, through: 1.2, by: 0.02) {
            frame.animatableData = t
            #expect(frame.position == CGPoint(x: 195, y: 422))
            #expect(frame.reveal <= frame.spread)
        }
        #expect(frame.opacity == 0)
    }
}
