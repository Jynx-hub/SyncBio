import Foundation
import Testing
@testable import BreathCore

/// How soon a started scan game picks after a breath's peak, and that the faster rule stays out of everything else.
@Suite struct ScanLatencyTests {
    private struct Played {
        var outputs: [(time: Double, output: EngineOutput)] = []
        /// The word lit at each sample, while the scan runs.
        var lit: [(time: Double, text: String)] = []

        var breaths: [BreathEvent] { outputs.compactMap { if case .symbol(_, let b) = $0.output { b } else { nil } } }
        var picks: [(time: Double, text: String)] {
            outputs.compactMap { if case .game(.picked(let choice, _)) = $0.output { ($0.time, choice.text) } else { nil } }
        }
        var startedAt: Double? { outputs.first { $0.output == .game(.started) }?.time }

        /// The word that was lit at `time`.
        func lit(at time: Double) -> String? { lit.last { $0.time <= time }?.text }
    }

    private func config(_ mode: BreathTalkEngine.Mode, select: SelectMode = .scan, early: Bool = true) -> BreathTalkEngine.Config {
        var config = BreathTalkEngine.Config()
        config.mode = mode
        config.game.select = select
        config.scanEarlyConfirm = early
        return config
    }

    /// Beats at 70 bpm with raised-cosine bumps in heart rate (full width at half max = `fwhm`), as the band sends
    /// them; Go at `goAt`.
    private func play(_ config: BreathTalkEngine.Config, bumps: [(center: Double, fwhm: Double, height: Double)],
                      until end: Double = 90, goAt: Double? = 40) -> Played {
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        var played = Played()
        var t = 0.0
        var went = false
        while t <= end {
            if let goAt, !went, t >= goAt {
                went = true
                played.outputs += engine.start().map { (t, $0) }
            }
            var bpm = 70.0
            for bump in bumps where abs(t - bump.center) < bump.fwhm {
                bpm += bump.height * (1 + cos(.pi * (t - bump.center) / bump.fwhm)) / 2
            }
            let ms = 60_000 / bpm
            t += ms / 1000
            played.outputs += engine.handle(.sample(.bbi(time: t, ms: ms))).map { (t, $0) }
            if let index = engine.game.scanLit, index < engine.game.choices.count {
                played.lit.append((t, engine.game.choices[index].text))
            }
        }
        return played
    }

    @Test func bandScanPickLandsWithinNSecondsOfThePeak() {
        for bump in [(center: 52.0, fwhm: 3.0, height: 15.0), (center: 57.0, fwhm: 4.0, height: 15.0)] {
            let usual = play(config(.game, early: false), bumps: [bump])
            let early = play(config(.game), bumps: [bump])
            #expect(early.startedAt != nil)
            guard let pick = early.picks.first, let before = usual.picks.first, let breath = early.breaths.first else {
                Issue.record("no pick")
                continue
            }
            #expect(early.picks.count == 1 && usual.picks.count == 1)
            #expect(pick.text == before.text, "the same word either way")
            #expect(pick.text == early.lit(at: breath.start - WaveGame.Timing.heartRate.scanLookback))
            #expect(pick.time <= before.time)
        }
        // Through the band's beats, picked this soon after the peak (the bump's center): a short breath 2.2 s against
        // 3.1 s, and with the 1.5 s window a typical 4 s one 3.0 s against 3.9 s (a 1 s window left it at 3.9 s).
        for (bump, within) in [((center: 52.0, fwhm: 3.0, height: 15.0), 2.4), ((center: 57.0, fwhm: 4.0, height: 15.0), 3.2)] {
            let usual = play(config(.game, early: false), bumps: [bump]).picks.first?.time ?? .infinity
            let early = play(config(.game), bumps: [bump]).picks.first?.time ?? .infinity
            #expect(early <= usual - 0.6)
            #expect(early - bump.center <= within)
        }
    }

    @Test func earlyConfirmOnlyWhileAScanGameIsStarted() {
        // A deep breath (it starts an unstarted game), then two ordinary ones.
        let bumps: [(center: Double, fwhm: Double, height: Double)] = [(45, 5, 30), (60, 3, 15), (72, 4, 15)]
        func ends(_ played: Played) -> [Double] { played.breaths.map(\.end) }
        let cases: [(mode: BreathTalkEngine.Mode, select: SelectMode, goAt: Double?)] = [(.morse, .scan, 40), (.game, .code, 40)]
        for (mode, select, goAt) in cases {
            let label = "\(mode) \(select) go at \(String(describing: goAt))"
            let on = play(config(mode, select: select), bumps: bumps, goAt: goAt)
            let off = play(config(mode, select: select, early: false), bumps: bumps, goAt: goAt)
            #expect(on.breaths.count == 3)
            #expect(ends(on) == ends(off), Comment(rawValue: label))
            #expect(on.startedAt == off.startedAt)
        }
        // An unstarted scan game: breaths too small to start it (under 3× the 4 bpm threshold) count as before.
        let ordinary: [(center: Double, fwhm: Double, height: Double)] = [(60, 3, 9), (72, 4, 9)]
        let idle = play(config(.game), bumps: ordinary, goAt: nil)
        #expect(idle.startedAt == nil && idle.breaths.count == 2)
        #expect(ends(idle) == ends(play(config(.game, early: false), bumps: ordinary, goAt: nil)))
        // The deep breath starts the game the old way, at the same moment; the breaths after it count sooner.
        let on = play(config(.game), bumps: bumps, goAt: nil)
        let off = play(config(.game, early: false), bumps: bumps, goAt: nil)
        #expect(on.startedAt != nil && on.startedAt == off.startedAt)
        #expect(on.breaths.first?.end == off.breaths.first?.end)
        #expect(on.breaths.count == 3 && off.breaths.count == 3)
        #expect(on.breaths.map(\.start) == off.breaths.map(\.start))
        #expect(on.breaths[1].end < off.breaths[1].end)
    }
}
