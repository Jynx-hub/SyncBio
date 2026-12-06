import Foundation
import Testing
@testable import BreathCore

/// The "reading…" flash of a started scan game (`BreathTalkEngine.scanReading`): it shows the word the breath forming
/// now will pick from the moment the detector opens a candidate, clears when no breath counts, and never picks.
@Suite struct ScanReadingTests {
    private struct Played {
        var outputs: [(time: Double, output: EngineOutput)] = []
        /// `scanReading` after each sample, with the detector's candidate start then.
        var reading: [(time: Double, index: Int?, text: String?, since: Double?)] = []
        /// The word lit after each sample, once the scan runs.
        var lit: [(time: Double, text: String)] = []

        func lit(at time: Double) -> String? { lit.last { $0.time <= time }?.text }
        /// The trace as the detector built it (time on the 10 Hz grid, bpm above baseline).
        var trace: [BreathEventDetector.TracePoint] = []

        var breaths: [BreathEvent] { outputs.compactMap { if case .symbol(_, let b) = $0.output { b } else { nil } } }
        var picks: [(time: Double, text: String)] {
            outputs.compactMap { if case .game(.picked(let choice, _)) = $0.output { ($0.time, choice.text) } else { nil } }
        }
        var startedAt: Double? { outputs.first { $0.output == .game(.started) }?.time }
        /// Each candidate's first flash: when it showed, the word, and the candidate start.
        var flashes: [(time: Double, text: String, since: Double)] {
            var out: [(Double, String, Double)] = []
            var last: Double?
            for r in reading {
                guard let text = r.text, let since = r.since else { continue }
                if since != last { out.append((r.time, text, since)) }
                last = since
            }
            return out
        }
        var everRead: Bool { reading.contains { $0.index != nil } }
        /// Where the trace's rise to the peak near `time` began: the last 20% crossing of that peak before it (as
        /// `BreathEvent.climb` measures it).
        func onset(near time: Double) -> Double? {
            let around = trace.filter { abs($0.time - time) < 6 }
            guard let peak = around.max(by: { $0.value < $1.value }) else { return nil }
            return trace.last { $0.time < peak.time && $0.value < 0.2 * peak.value }?.time
        }
    }

    private func config(_ mode: BreathTalkEngine.Mode, select: SelectMode = .scan) -> BreathTalkEngine.Config {
        var config = BreathTalkEngine.Config()
        config.mode = mode
        config.game.select = select
        return config
    }

    /// Beats at 70 bpm with raised-cosine bumps in heart rate (full width at half max = `fwhm`), and anything `extra`
    /// adds, as the band sends them; Go at `goAt`.
    private func play(_ config: BreathTalkEngine.Config, bumps: [(center: Double, fwhm: Double, height: Double)],
                      until end: Double = 90, goAt: Double? = 40, read: Bool = true,
                      actions: [(at: Double, run: (BreathTalkEngine) -> [EngineOutput])] = [],
                      extra: (Double) -> Double = { _ in 0 }) -> Played {
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        var played = Played()
        var t = 0.0
        var went = false
        var pending = actions
        while t <= end {
            while let next = pending.first, t >= next.at {
                played.outputs += next.run(engine).map { (t, $0) }
                pending.removeFirst()
            }
            if let goAt, !went, t >= goAt {
                went = true
                played.outputs += engine.start().map { (t, $0) }
            }
            var bpm = 70.0 + extra(t)
            for bump in bumps where abs(t - bump.center) < bump.fwhm {
                bpm += bump.height * (1 + cos(.pi * (t - bump.center) / bump.fwhm)) / 2
            }
            let ms = 60_000 / bpm
            t += ms / 1000
            played.outputs += engine.handle(.sample(.bbi(time: t, ms: ms))).map { (t, $0) }
            if read {
                let index = engine.scanReading
                played.reading.append((t, index, index.map { engine.game.choices[$0].text }, engine.pipeline.detector.pendingSince))
            }
            if let index = engine.game.scanLit, index < engine.game.choices.count {
                played.lit.append((t, engine.game.choices[index].text))
            }
            for point in engine.pipeline.detector.trace where point.time > played.trace.last?.time ?? -.infinity {
                played.trace.append(point)
            }
        }
        return played
    }

    /// One beat at the 70 bpm the harness plays: the band's grid point is only known once the next beat lands.
    private static let beat = 60.0 / 70

    @Test func readingAppearsAsTheCandidateOpens() {
        for bump in [(center: 52.0, fwhm: 3.0, height: 15.0), (center: 52.0, fwhm: 4.0, height: 15.0),
                     (center: 52.0, fwhm: 6.0, height: 15.0), (center: 52.0, fwhm: 3.0, height: 9.0)] {
            let label = Comment(rawValue: "fwhm \(bump.fwhm) height \(bump.height)")
            let played = play(config(.game), bumps: [bump])
            // On the very sample that opens the candidate: 0 s on the engine's clock.
            let opened = played.reading.indices.filter { i in
                played.reading[i].since != nil && (i == 0 || played.reading[i - 1].since != played.reading[i].since)
            }
            #expect(opened.count == 1, label)
            for i in opened { #expect(played.reading[i].index != nil, label) }
            guard let flash = played.flashes.first, let onset = played.onset(near: flash.since + 2),
                  let pick = played.picks.first else {
                Issue.record("no flash or pick, \(label)")
                continue
            }
            // Within 0.3 s of the rise as the trace shows it (the candidate opens at the low threshold, here at or
            // before the 20% point), plus at most one beat for the band's next beat to deliver that grid point.
            #expect(flash.since - onset <= 0.3, label)
            #expect(flash.time - flash.since <= Self.beat + 0.05, label)
            #expect(flash.time - onset <= 0.3 + Self.beat, label)
            #expect(pick.text == flash.text, label)
            #expect(pick.time > flash.time, label)
        }
    }

    @Test func readingNeverShowsOutsideAStartedScanWordRound() {
        // A deep breath (it starts an unstarted game), then two ordinary ones.
        let bumps: [(center: Double, fwhm: Double, height: Double)] = [(45, 5, 30), (60, 3, 15), (72, 4, 15)]
        for (mode, select) in [(BreathTalkEngine.Mode.morse, SelectMode.scan), (.game, .code)] {
            let played = play(config(mode, select: select), bumps: bumps)
            #expect(played.breaths.count == 3)
            #expect(!played.everRead, Comment(rawValue: "\(mode) \(select)"))
        }
        // An unstarted scan game: ordinary breaths never flash.
        let idle = play(config(.game), bumps: [(60, 3, 9), (72, 4, 9)], goAt: nil)
        #expect(idle.startedAt == nil && idle.breaths.count == 2)
        #expect(!idle.everRead)
        // The deep start breath doesn't flash either; the ordinary breaths after it do, each once.
        let deep = play(config(.game), bumps: bumps, goAt: nil)
        guard let started = deep.startedAt else {
            Issue.record("the deep breath didn't start the game")
            return
        }
        #expect(!deep.reading.contains { $0.time <= started && $0.index != nil })
        #expect(deep.flashes.count == 2)
        #expect(deep.picks.count == 2)

        // Hold (or keys): the inhale is timed directly; the detector never sees it.
        let hold = BreathTalkEngine(config: { var c = BreathTalkEngine.Config.directInput; c.mode = .game; c.game.select = .scan; return c }(),
                                    composer: Composer(store: InMemoryVocabularyStore()))
        _ = hold.handle(.tick(0))
        _ = hold.start()
        var held = false
        for (start, length) in [(2.0, 1.0), (9.0, 2.5), (16.0, 1.0)] {
            _ = hold.handle(.activity(true, at: start))
            for t in stride(from: start, to: start + length, by: 0.1) {
                _ = hold.handle(.tick(t))
                held = held || hold.scanReading != nil
            }
            _ = hold.handle(.activity(false, at: start + length))
            _ = hold.handle(.breath(BreathEvent(start: start, end: start + length, width: length, rise: length / 2,
                                                climb: length / 2, peak: 1, origin: .direct)))
            held = held || hold.scanReading != nil
        }
        #expect(!held)

        // A reply round (Go pressed on it): replies keep their own flow, with no flash.
        let cards: [ReplyState.Card] = [.init(code: ".", text: "Yes"), .init(code: "-", text: "No")]
        var reply = config(.game)
        reply.game.select = .scan
        let replies = play(reply, bumps: [(60, 3, 15), (72, 4, 15)], goAt: nil, actions: [
            (44, { $0.dealReplies(ReplyState(event: "menu_opened", phase: "ready", menu_id: "m1", responses: cards)) }),
            (45, { $0.start() }),
        ])
        #expect(replies.startedAt != nil)
        #expect(replies.breaths.count == 2)
        #expect(!replies.everRead)
    }

    @Test func readingClearsWhenNoBreathCounts() {
        // A small bump: over the low threshold, never the high one.
        let small = play(config(.game), bumps: [(60, 3, 4)], until: 100)
        #expect(small.everRead)
        #expect(small.breaths.isEmpty && small.picks.isEmpty)
        #expect(small.reading.last?.index == nil)
        // Sitting up (an overshoot that levels off) and a step that stays up: shown while they could still be a
        // breath, cleared once the peak goes `peakConfirmSeconds` unconfirmed, and nothing is picked.
        let limit = BreathEventDetector.Config().peakConfirmSeconds
        let rises: [(String, (Double) -> Double)] = [
            ("sitting up", { t in t < 60 ? 0 : (10 + 10 * exp(-(t - 60) / 6)) * min(1, (t - 60) / 3) }),
            ("lasting step", { t in t < 60 ? 0 : 15 }),
        ]
        for (name, extra) in rises {
            let played = play(config(.game), bumps: [], until: 120, extra: extra)
            let on = played.reading.filter { $0.index != nil }
            guard let first = on.first, let last = on.last else {
                Issue.record("\(name) never flashed")
                continue
            }
            #expect(played.breaths.isEmpty && played.picks.isEmpty, Comment(rawValue: name))
            #expect(last.time - first.time <= limit + 3, Comment(rawValue: name))
            #expect(played.reading.last?.index == nil, Comment(rawValue: name))
        }
    }

    @Test func readingPreviewsThePickAndChangesNothing() {
        // Breaths that begin just after the highlight stepped (so the pick is the word before it) and well after.
        var previousWord = 0
        for center in stride(from: 50.0, through: 64.0, by: 1.0) {
            let bumps = [(center: center, fwhm: 3.0, height: 15.0), (center: center + 14, fwhm: 4.0, height: 15.0)]
            let read = play(config(.game), bumps: bumps)
            let blind = play(config(.game), bumps: bumps, read: false)
            let label = Comment(rawValue: "center \(center)")
            #expect(read.picks.count == 2, label)
            #expect(read.picks.map(\.text) == blind.picks.map(\.text), label)
            #expect(read.picks.map(\.time) == blind.picks.map(\.time), label)
            #expect(read.breaths == blind.breaths, label)
            for pick in read.picks {
                let flash = read.flashes.last { $0.time < pick.time }
                #expect(flash?.text == pick.text, label)
                if let flash, read.lit(at: flash.time) != flash.text { previousWord += 1 }
            }
        }
        #expect(previousWord > 0, "some flashes preview the word before the lit one, as the pick will")
    }
}
