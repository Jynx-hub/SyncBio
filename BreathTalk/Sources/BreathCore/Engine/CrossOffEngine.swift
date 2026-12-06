import Foundation

extension BreathTalkEngine {
    var isCrossOff: Bool { config.mode == .game && config.game.select == .crossoff }

    /// When the breath forming now began: the key press, or the detector's candidate (not the fall after a breath that
    /// already counted, and not one gone late, which is more like a new heart-rate level). Cross-off only. A
    /// rising breath can't be told small from big until it peaks, and gating the hold on the peak so far made real
    /// breaths miss their beat (replays of 2026-12-06), so any candidate holds the beat.
    var crossOffForming: Double? {
        guard isCrossOff else { return nil }
        if let held = inhaleStartedAt { return held }
        let detector = pipeline.detector
        return detector.isLate ? nil : detector.pendingSince
    }

    /// The minimum peak in bpm while the cross-off beat runs: a peak this high still unconfirmed after
    /// `peakConfirmSeconds` is confirmed then instead of going late (`BreathEventDetector.confirmLateAbove`). It held the
    /// beat, and on the band a big breath's heart rate can fall back slowly; going late let the beat run on and read H.
    /// While calibrating (`CrossOffOptions.applyCalibration`) the game never starts, so the level is
    /// `BigBreathCalibration.normalFloor` instead: a big breath is confirmed at the peak wait as in the game, not gone
    /// late with a smaller, later peak, so the measured σ means the same thing in the game.
    var crossOffLateConfirmBpm: Double? {
        guard isCrossOff, let min = config.crossOffMinPeak, let sigma = pipeline.detector.sigma else { return nil }
        if min >= BigBreathCalibration.measuringMinPeak { return BigBreathCalibration.normalFloor * sigma / crossOffPeakScale }
        guard game.crossOff != nil else { return nil }
        return min * sigma / crossOffPeakScale
    }

    /// Peaks are in σ of the warm-up's noise level; the minimum peak is judged against that σ held to
    /// `crossOffSigmaCap`, so an inflated warm-up σ can't put it out of reach. 1 when σ is at or under the cap.
    var crossOffPeakScale: Double {
        guard let sigma = pipeline.detector.sigma, sigma > config.crossOffSigmaCap else { return 1 }
        return sigma / config.crossOffSigmaCap
    }

    /// How far the forming breath has risen so far, in the same σ as the minimum peak (held to `crossOffSigmaCap`).
    /// Nil with no candidate forming, before σ is known, and on timed input. Display only (calibration reads it).
    public var crossOffFormingPeak: Double? {
        guard inhaleStartedAt == nil, let sigma = pipeline.detector.sigma, let rise = pipeline.detector.pendingPeakBpm else { return nil }
        return rise / sigma * crossOffPeakScale
    }

    /// The forming breath has risen far enough to pass the minimum peak (so it can count). True with no minimum.
    var crossOffFormingIsBig: Bool {
        guard let min = config.crossOffMinPeak, inhaleStartedAt == nil else { return true }
        guard let peak = crossOffFormingPeak else { return false }
        return peak >= min
    }

    /// EXPERIMENTAL inhale/exhale: the shown trace in breath thresholds, at the time it shows (`traceDelay` back).
    /// Heart rate falling below baseline (an exhale and hold) reads under zero. Nil while heart rate falls back after a
    /// breath that counted, so that tail isn't taken for an exhale, and on timed input.
    var crossOffLevel: (time: Double, value: Double)? {
        guard isCrossOff, config.game.inhaleExhale, inhaleStartedAt == nil, !isRelaxing, let shown = traceShown else { return nil }
        let detector = pipeline.detector
        let threshold = detector.thresholdHigh ?? detector.config.minThresholdBpm
        return (now - Self.traceDelay, shown / threshold)
    }

    /// Cross-off, EXPERIMENTAL inhale/exhale on timed input: a long press is an exhale. Nil for everything else (the
    /// breath goes through the game as usual).
    func crossOffAccept(_ symbol: Symbol, _ breath: BreathEvent) -> [EngineOutput]? {
        guard isCrossOff, config.game.inhaleExhale, game.started, breath.origin == .direct, symbol.kind == .dash else { return nil }
        return [.symbol(symbol, breath)] + play(game.receiveCrossOff(symbol, at: breath.end, startedAt: breath.start, exhale: true))
    }

    /// Cross-off: the options a B in the forming breath's beat would keep, while one is forming. Display only.
    public var crossOffReading: Set<Int>? {
        guard isCrossOff, crossOffFormingIsBig else { return nil }
        return game.crossOffReading(formingSince: crossOffForming)
    }

    /// Cross-off: the code beat (from 0) the forming breath is being read for.
    public var crossOffReadingBeat: Int? {
        guard isCrossOff, crossOffFormingIsBig, let window = game.crossOffReadingWindow(formingSince: crossOffForming) else { return nil }
        return game.crossOffBeat(window: window)
    }

    /// The Undo beat button: takes back the last beat, so the options it crossed off come back.
    public func undoBeat() -> [EngineOutput] {
        guard isCrossOff else { return [] }
        let last = game.beats?.input.last
        guard game.undoBeat(now: now) else { return [.undo(.nothing)] }
        return [.undo(.removedBeat(last?.rawValue ?? ""))]
    }

    /// The Reset button: clears the round's beats and starts them over.
    public func resetCrossOff() -> [EngineOutput] {
        guard isCrossOff, game.resetCrossOff(now: now) else { return [] }
        return [.game(.reset)]
    }

    /// The Next words button: the next page of options.
    public func nextPage() -> [EngineOutput] {
        guard config.mode == .game, let round = game.nextPage(now: now) else { return [] }
        return [.game(round)]
    }

    /// Cross-off's options: suggested replies, then the fixed list.
    /// With `suggestedOnly` (the Conversation tab's reply cards) the fixed list is left out.
    func crossOffOptions() -> [VocabEntry] {
        CrossOffOptions.make(suggested: suggestedOptions, fallback: suggestedOnly ? [] : CrossOffOptions.fallback)
    }
}
