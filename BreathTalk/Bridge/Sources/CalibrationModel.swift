import BreathCore
import Foundation
import Observation

/// One big-breath calibration run on the band (the Game tab's sheet). It runs its own engine on a copy of the Game tab's
/// band pipeline, set so no breath ever counts (`CrossOffOptions.applyCalibration`): every detected breath comes back
/// with its peak in the same σ cross-off uses, and the game never starts. Measuring waits until the band has settled
/// and a baseline and σ exist; the session then walks through normal breathing and three big breaths.
@MainActor @Observable
final class CalibrationModel {
    private(set) var phase: BigBreathCalibrationSession.Phase = .settling
    /// The largest peak of each big breath so far (nil: none detected).
    private(set) var bigPeaks: [Double?] = []
    /// What the ring shows: the settle countdown, or the current step's.
    private(set) var countdown: GameModel.Countdown?
    private(set) var warning: String?
    /// Measuring has begun (the band was settled with a baseline).
    private(set) var measuring = false

    let timing = BigBreathCalibrationSession.Timing()
    /// Called once when a run finishes, success or not.
    @ObservationIgnored var onResult: (BigBreathCalibration.Result) -> Void = { _ in }

    @ObservationIgnored private let engine: BreathTalkEngine
    @ObservationIgnored private var session: BigBreathCalibrationSession
    @ObservationIgnored private let now: () -> Double
    @ObservationIgnored private var reported = false
    /// The failed run's suggested level, once "Use anyway" saved it.
    private(set) var acceptedSuggestion: Double?

    /// `config` is the Game tab's band config (detection and profile); `pipeline` its band pipeline, settled or part-way.
    init(config: BreathTalkEngine.Config, pipeline: BreathPipeline, now: @escaping () -> Double) {
        var config = config
        CrossOffOptions.applyCalibration(to: &config)
        engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()), pipeline: pipeline)
        // A warm band (σ already known) is left as it is and measuring starts at once. A fresh start skips the
        // 30 s start gate and aims to finish the quiet start in about 20 s.
        engine.prepareShortCalibrationSettle()
        session = BigBreathCalibrationSession(timing: timing)
        self.now = now
        refresh()
    }

    /// The band pipeline as calibration left it (it kept settling and tracking), for the game to carry on with.
    var pipeline: BreathPipeline { engine.pipeline }

    /// The band has a baseline and σ: only then do peaks mean anything. A warm pipeline already has σ, so
    /// measuring can start at once even if the start-guide trace happens to be empty.
    private var bandReady: Bool {
        engine.pipeline.detector.sigma != nil
    }

    var result: BigBreathCalibration.Result? {
        if case .done(let result) = phase { result } else { nil }
    }

    var headline: String {
        switch phase {
        case .settling: "The band is settling: breathe normally"
        case .normal: "Breathe normally"
        case .big(let index, _):
            "Big breath \(index + 1) of \(timing.bigCount): in slow and deep, much bigger than normal"
        case .rest: "Rest: breathe normally"
        case .done(let result):
            if result.calibrated || acceptedSuggestion != nil {
                String(format: "Your big-breath level: %.1fσ — saved.", acceptedSuggestion ?? result.minPeak)
            } else if result.failure == .unsettled {
                "Hold still, signal too noisy"
            } else if let suggested = result.suggested {
                String(format: "Big breaths were close to normal ones — suggested level %.1fσ.", suggested)
            } else {
                String(format: "Couldn't tell normal from big breaths — keeping %.0fσ.", CrossOffOptions.defaultMinPeak)
            }
        }
    }

    var hint: String {
        switch phase {
        case .settling: "Measuring starts once the band has settled."
        case .normal: "Breathe as you usually do, nice and relaxed."
        case .big: "Then breathe all the way out."
        case .rest(let next, _) where next < timing.bigCount: "Big breath \(next + 1) of \(timing.bigCount) is next."
        case .rest: "Almost done: the last big breath is still being measured."
        case .done(let result):
            if result.calibrated || acceptedSuggestion != nil {
                "Breaths this big or bigger count as B."
            } else if result.failure == .unsettled {
                "The band never got a steady baseline. Sit still and try again, or snug the band."
            } else if result.suggested != nil {
                "Retry with deeper, longer big breaths, or use this level anyway."
            } else {
                "Try again with bigger, slower breaths."
            }
        }
    }

    /// Why a run failed, as a sentence ("Only 1 big breath detected (need 2)."); nil otherwise.
    var failureReason: String? {
        guard acceptedSuggestion == nil, let text = result?.failure?.text else { return nil }
        return text.prefix(1).uppercased() + text.dropFirst() + "."
    }

    /// Overall progress through the scripted steps (0 while settling, 1 when done), from the session clock.
    var overallProgress: Double { session.progress }

    /// The large on-screen number: elapsed seconds while settling, seconds left otherwise.
    var timerSeconds: Int {
        switch phase {
        case .settling:
            Int(session.settleElapsed.rounded(.down))
        case .normal(let remaining), .big(_, let remaining), .rest(_, let remaining):
            Int(remaining.rounded(.up))
        case .done:
            0
        }
    }

    /// Caption under the large timer, driven by the session phase (not a wall clock).
    var timerCaption: String {
        switch phase {
        case .settling:
            "Settling… \(timerSeconds) s"
        case .normal:
            "Breathe normally"
        case .big(let index, _):
            "Big breath \(index + 1) of \(timing.bigCount)"
        case .rest:
            "Rest"
        case .done:
            ""
        }
    }

    /// A band event from the Game tab (main queue).
    func band(_ event: SourceEvent) {
        update(engine.handle(event))
    }

    /// Ticks the engine and the session's timers while the sheet is up.
    func run() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            update(engine.handle(.tick(now())))
        }
    }

    /// Saves a failed run's suggested level as if it had calibrated (same `onResult` path as a good run).
    func useAnyway() {
        guard acceptedSuggestion == nil, let accepted = result?.acceptingSuggestion() else { return }
        acceptedSuggestion = accepted.minPeak
        onResult(accepted)
    }

    /// Starts the steps over on the same band (it stays settled).
    func retry() {
        session = BigBreathCalibrationSession(timing: timing)
        reported = false
        acceptedSuggestion = nil
        update([])
    }

    private func update(_ outputs: [EngineOutput]) {
        let now = now()
        // Just before the 30 s cap, adopt any σ already measured so a noisy start proceeds instead of hanging.
        if case .settling = session.phase, session.settleElapsed >= session.timing.maxSettleSeconds - 1, !bandReady {
            _ = engine.acceptBestSettle()
        }
        session.update(now: now, settling: !bandReady, outputs: outputs, formingPeak: engine.crossOffFormingPeak)
        refresh()
        if let result, !reported {
            reported = true
            onResult(result)
        }
    }

    private func refresh() {
        phase = session.phase
        bigPeaks = session.bigPeaksSoFar
        warning = engine.signalWarning
        switch phase {
        case .settling:
            measuring = false
            // Elapsed, not a remaining estimate: settle has no fixed length. total 0 hides the header ring.
            countdown = GameModel.Countdown(label: "Settling…", seconds: session.settleElapsed, total: 0)
        case .normal(let remaining):
            measuring = true
            countdown = GameModel.Countdown(label: "normal", seconds: remaining, total: timing.normalSeconds)
        case .big(_, let remaining):
            measuring = true
            countdown = GameModel.Countdown(label: "big", seconds: remaining, total: timing.bigWindowSeconds)
        case .rest(_, let remaining):
            measuring = true
            countdown = GameModel.Countdown(label: "rest", seconds: remaining, total: timing.restSeconds)
        case .done:
            countdown = nil
        }
    }
}
