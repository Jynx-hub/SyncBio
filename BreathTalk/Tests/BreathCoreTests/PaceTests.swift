import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

/// The paced-breathing measurement: the cues, the lung volume they ask for, each band signal made from samples, and how
/// a signal is scored against the cues.
@Suite struct PaceTests {
    /// The standard schedule's cues, shown back to back from `t0`.
    private func timeline(at t0: Double = 100) -> PaceTimeline {
        var t = t0
        return PaceTimeline(PaceSchedule.standard.cues.map { cue in
            defer { t += cue.seconds }
            return PaceTimeline.Entry(time: t, cue: cue)
        })
    }

    /// `value(volume at t - lag)` on the 10 Hz grid over the whole run, plus a few seconds for the lag.
    private func series(_ timeline: PaceTimeline, lag: Double, noise: Double = 0, seed: UInt64 = 1,
                        _ value: (Double) -> Double) -> GridSeries {
        var rng = SeededRandom(seed: seed)
        let start = timeline.start!
        let count = Int(((timeline.end! + 6 - start) * 10).rounded())
        // Through the same running median and smoothing a band signal gets.
        return BreathSignals.condition(GridSeries(start: start, rate: 10, values: (0..<count).map { i in
            let t = start + Double(i) / 10
            return value(timeline.volume(at: t - lag) ?? 0) + noise * rng.gaussian()
        }))
    }

    @Test func cuesSurviveASessionNote() {
        for cue in PaceSchedule.standard.cues { #expect(PaceCue(text: cue.text) == cue) }
        #expect(PaceCue(text: "in 4 1") == PaceCue(.inhale, 4))
        #expect(PaceCue(text: "hold 6 0.5") == PaceCue(.hold, 6, depth: 0.5))
        for bad in ["", "in 4", "sniff 4 1", "in -1 1", "in 4 2", "in four 1"] { #expect(PaceCue(text: bad) == nil, "\(bad)") }
    }

    @Test func theScheduleFindsTheCueRunning() {
        let schedule = PaceSchedule.standard
        #expect(schedule.duration == 224)
        #expect(schedule.cue(at: 0)?.index == 0)
        #expect(schedule.cue(at: 29.9)?.index == 0)
        #expect(schedule.cue(at: 30)?.index == 1)
        #expect(schedule.cue(at: 30)?.start == 30)
        #expect(schedule.cue(at: 34)?.index == 2)
        #expect(schedule.cue(at: 34)?.start == 34)
        #expect(schedule.cue(at: 224) == nil)
        #expect(schedule.cue(at: -1) == nil)
    }

    @Test func theCuesRampWhileBreathingAndStayFlatWhileHolding() {
        let line = timeline(at: 100)
        #expect(line.volume(at: 99) == nil)
        #expect(line.volume(at: 110) == 0, "the opening rest")
        #expect(line.pacedStart == 130)
        #expect(abs(line.volume(at: 132)! - 0.5) < 1e-9, "halfway through a 4 s inhale")
        #expect(line.volume(at: 134) == 1)
        #expect(abs(line.volume(at: 136)! - 0.5) < 1e-9, "halfway out")
        // The first full hold: in 4 s from 226, hold 8 s from 230.
        #expect(line.entries.first { $0.cue.kind == .hold }?.time == 230)
        #expect(line.volume(at: 235) == 1)
        // The first half hold sits at half a breath.
        let half = line.entries.first { $0.cue.kind == .hold && $0.cue.depth < 1 }!
        #expect(line.volume(at: half.time + 3) == 0.5)
        #expect(line.end == 324)
        #expect(line.volume(at: 325) == nil)
    }

    @Test func aSignalThatTrailsTheCuesIsFoundAtItsLag() throws {
        let line = timeline()
        let fit = try #require(PaceFit.fit(series(line, lag: 1.7) { 3 + 8 * $0 }, timeline: line))
        #expect(fit.r > 0.999)
        #expect(abs(fit.lag - 1.7) < 0.051)
        #expect(abs(fit.gain - 8) < 0.01)
        #expect(abs(fit.offset) < 0.01, "the running median takes the 3 off")
        #expect(abs(fit.holdKept! - 1) < 0.01)
        #expect(abs(fit.halfReads! - 0.5) < 0.01)
        #expect(fit.coverage > 0.99)
    }

    @Test func aSignalThatMovesTheOtherWayStillReads() throws {
        let line = timeline()
        let fit = try #require(PaceFit.fit(series(line, lag: 0.5) { -5 * $0 }, timeline: line))
        #expect(fit.r < -0.999)
        #expect(abs(fit.lag - 0.5) < 0.051)
        #expect(abs(fit.holdKept! - 1) < 0.01, "read through its own gain, a flipped signal still holds")
    }

    @Test func noiseLowersTheMatch() throws {
        let line = timeline()
        let clean = try #require(PaceFit.fit(series(line, lag: 1) { $0 }, timeline: line))
        let noisy = try #require(PaceFit.fit(series(line, lag: 1, noise: 2) { $0 }, timeline: line))
        #expect(noisy.r < clean.r - 0.2)
        #expect(abs(noisy.lag - 1) < 0.6)
    }

    @Test func tooLittleDataIsNoFit() {
        let line = timeline()
        var sparse = series(line, lag: 1) { $0 }
        sparse.values = sparse.values.enumerated().map { $0.offset % 20 == 0 ? $0.element : nil }
        #expect(PaceFit.fit(sparse, timeline: line) == nil, "one point in 20 is 10 s of data")
    }

    // MARK: Signals from samples

    /// A PPG at 12.5 Hz: a 1.2 Hz pulse whose size and baseline both follow the cues `lag` seconds late.
    private func ppg(_ line: PaceTimeline, lag: Double, baseline: Double, swell: Double) -> [SensorSample] {
        stride(from: line.start! - 5, through: line.end! + 6, by: 0.08).map { t in
            let volume = line.volume(at: t - lag) ?? 0
            return .ppg(time: t, value: baseline * volume + 5000 * (1 + swell * volume) * sin(2 * .pi * 1.2 * t))
        }
    }

    private func fit(_ kind: BreathSignals.Kind, _ samples: [SensorSample], _ line: PaceTimeline) -> PaceFit? {
        let made = BreathSignals.make(samples, from: line.start!, to: line.end! + 5)
        return made.first { $0.kind == kind }.flatMap { PaceFit.fit($0.series, timeline: line) }
    }

    @Test func thePPGBaselineFollowsWhereTheBloodVolumeShifts() throws {
        let line = timeline()
        let fit = try #require(fit(.ppgBaseline, ppg(line, lag: 0.3, baseline: 3000, swell: 0), line))
        #expect(fit.r > 0.85)
        #expect(fit.lag < 2, "0.3 s plus the filters")
        #expect(fit.holdKept! > 0.7, "nothing in the processing drains a held breath")
    }

    @Test func thePulseSizeFollowsWhenBreathingSwellsIt() throws {
        let line = timeline()
        let fit = try #require(fit(.ppgPulse, ppg(line, lag: 0.3, baseline: 0, swell: 0.4), line))
        #expect(fit.r > 0.8)
        #expect(fit.lag < 2)
    }

    @Test func beatsFollowHeartRate() throws {
        let line = timeline()
        // Heart rate 66 bpm plus 12 per full breath, 1.2 s behind the lungs, as beats.
        var samples: [SensorSample] = []
        var t = line.start! - 5
        while t < line.end! + 6 {
            let bpm = 66 + 12 * (line.volume(at: t - 1.2) ?? 0)
            let interval = 60 / bpm
            t += interval
            samples.append(.bbi(time: t, ms: interval * 1000))
            samples.append(.hr(time: t.rounded(), bpm: bpm.rounded()))
        }
        let beats = try #require(fit(.beats, samples, line))
        #expect(beats.r > 0.9)
        #expect((1.2...2.5).contains(beats.lag), "1.2 s plus a beat and the smoothing")
        #expect(fit(.ppgBeats, samples, line) == nil, "no PPG in these samples")
    }

    @Test func paceReportHasAFusedRow() throws {
        let line = timeline()
        // Beats that follow the lungs, and a PPG whose pulse swells with them: the fused row follows, and the pulse
        // earns a share of it.
        var samples = ppg(line, lag: 0.3, baseline: 0, swell: 0.4)
        var t = line.start! - 5
        while t < line.end! + 6 {
            let interval = 60 / (66 + 12 * (line.volume(at: t - 1.2) ?? 0))
            t += interval
            samples.append(.bbi(time: t, ms: interval * 1000))
        }
        let report = try #require(PaceReport.make(samples: samples, timeline: line))
        let fused = try #require(report.rows.last)
        #expect(fused.name == "fused")
        #expect(try #require(fused.fit).r > 0.8)
        #expect(try #require(report.fusion).meanShare(.pulse) > 0.05)
    }

    // MARK: The report

    private func row(_ name: String, r: Double, lag: Double, holdKept: Double?) -> PaceReport.Row {
        PaceReport.Row(name: name, series: GridSeries(start: 0, rate: 10, values: []),
                       fit: PaceFit(r: r, lag: lag, gain: 1, offset: 0, coverage: 1, seconds: 100, holdKept: holdKept, halfReads: nil),
                       coverage: 1)
    }

    @Test func theReportPicksWhatToSteerBy() {
        let line = timeline()
        func decide(_ rows: [PaceReport.Row]) -> PaceReport.Decision { PaceReport(timeline: line, rows: rows).decision }
        #expect(decide([row("hr", r: 0.8, lag: 3, holdKept: 0.1), row("baseline", r: 0.7, lag: 0.8, holdKept: 0.9)])
                == .endPosition("baseline"), "the fast follower wins over a closer slow one")
        #expect(decide([row("beats", r: 0.75, lag: 1.2, holdKept: 0.2)]) == .latePeak("beats"))
        #expect(decide([row("hr", r: 0.8, lag: 3, holdKept: 0.1)]) == .borderline("hr"), "close but too late")
        #expect(decide([row("pulse", r: -0.5, lag: 1, holdKept: nil)]) == .borderline("pulse"))
        #expect(decide([row("hr", r: 0.2, lag: 1, holdKept: nil)]) == .stop)
        #expect(decide([]) == .stop)
    }

    @Test func aRecordedRunGivesBackItsCues() {
        let records: [SessionLog.Record] = [
            .init(at: 1, message: .note(EventNote(name: "link.connected", detail: "10.0.0.2").text)),
            .init(at: 10, message: .note(EventNote(name: SessionLog.paceNote, detail: "rest 30 0").text)),
            .init(at: 40, message: .note(EventNote(name: SessionLog.paceNote, detail: "in 4 1").text)),
            .init(at: 41, message: .hr(t: 1, bpm: 70)),
            .init(at: 44, message: .note(EventNote(name: SessionLog.paceNote, detail: "nonsense").text)),
            .init(at: 50, message: .note(EventNote(name: SessionLog.paceEndNote).text)),
        ]
        let line = SessionLog.paceTimeline(records)
        #expect(line.entries == [.init(time: 10, cue: PaceCue(.rest, 30)), .init(time: 40, cue: PaceCue(.inhale, 4))])
        #expect(SessionLog.frames(records).flatMap(\.notices).contains("cue: Breathe in"))
    }
}
