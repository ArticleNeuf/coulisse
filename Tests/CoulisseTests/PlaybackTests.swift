import Testing
@testable import Coulisse

@Suite("Commandes de lecture")
struct PlaybackTests {
    @Test("Un ancien aperçu ou remplissage ne peut pas atteindre la nouvelle lecture du même titre")
    func replaced() {
        var life = PlaybackLifetime()
        let first = life.begin()
        #expect(life.accepts(first))
        let second = life.begin()
        #expect(!life.accepts(first))
        #expect(life.accepts(second))
        let resumed = life.begin()
        #expect(!life.accepts(first))
        #expect(!life.accepts(second))
        #expect(life.accepts(resumed))
    }

    @Test("Un arrêt invalide le chargement du bac, même avant le premier morceau")
    func stopped() {
        var life = PlaybackLifetime()
        let loading = life.revision
        life.stop()
        #expect(life.current == nil)
        #expect(loading != life.revision)
        let playing = life.begin()
        life.stop()
        #expect(!life.accepts(playing))
        #expect(life.current == nil)
    }

    @Test("Une durée inconnue ne donne aucune position à atteindre")
    func unavailable() {
        for duration in [0, -1, .nan, Double.infinity, -.infinity] {
            #expect(PlaybackProgress.position(x: 10, width: 100, duration: duration) == nil)
            #expect(PlaybackProgress.fraction(at: 20, duration: duration) == 0)
        }
        for width in [0, -1, .nan, Double.infinity] {
            #expect(PlaybackProgress.position(x: 10, width: width, duration: 7200) == nil)
        }
        #expect(PlaybackProgress.position(x: .infinity, width: 100, duration: 7200) == nil)
        #expect(PlaybackProgress.fraction(at: .nan, duration: 7200) == 0)
    }

    @Test("Un geste hors du cadre reste entre le début et la fin")
    func bounds() {
        #expect(PlaybackProgress.position(x: -10, width: 300, duration: 7200) == 0)
        #expect(PlaybackProgress.position(x: 150, width: 300, duration: 7200) == 3600)
        #expect(PlaybackProgress.position(x: 350, width: 300, duration: 7200) == 7200)
        #expect(PlaybackProgress.fraction(at: -1, duration: 7200) == 0)
        #expect(PlaybackProgress.fraction(at: 1800, duration: 7200) == 0.25)
        #expect(PlaybackProgress.fraction(at: 8000, duration: 7200) == 1)
    }

    @Test("Les minutes restent alignées sur Apple TV et les films longs affichent les heures")
    func clocks() {
        #expect(PlaybackProgress.time(19.9) == "0:19")
        #expect(PlaybackProgress.time(19, paddedMinutes: true) == "00:19")
        #expect(PlaybackProgress.time(3599) == "59:59")
        #expect(PlaybackProgress.time(3600) == "1:00:00")
        #expect(PlaybackProgress.time(7327, paddedMinutes: true) == "2:02:07")
        #expect(PlaybackProgress.time(-1) == "0:00")
        #expect(PlaybackProgress.time(.infinity) == "0:00")
    }
}
