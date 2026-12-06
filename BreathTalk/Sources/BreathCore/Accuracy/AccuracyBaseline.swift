import Foundation

/// The accuracy test run on simulated people across noise levels, for comparison with live runs.
///
/// Each simulated person breathes the deck as a script through `BreathSimulation`, which reacts to the engine the way
/// the coaching asks (wait for "ready", then move on once the letter shows). The session scores the same events. The
/// two stay in step because the simulated user only moves on after the engine's letter gap, and the session closes a
/// trial at that gap or earlier.
public enum AccuracyBaseline {
    public struct Run: Sendable {
        public var deck: [AccuracyTarget]
        public var trials: [AccuracyTrial]
        /// Simulated seconds from the start, settling included.
        public var duration: Double
    }

    /// The simulator's timing for an accuracy run: when no breath of a target is found at all, the simulated user waits
    /// longer than the session's no-breath timeout before breathing the next target, so it can't land in the old trial.
    public static func simulationTiming(session: AccuracySession.Config = .init()) -> BreathSimulation.Timing {
        var timing = BreathSimulation.Timing()
        timing.letterTimeout = max(timing.letterTimeout, session.noBreathTimeout + 20)
        return timing
    }

    public static func makeEngine(_ config: BreathTalkEngine.Config) -> BreathTalkEngine {
        var config = config
        config.mode = .morse
        // Accuracy scores every dash; none may vanish into an undo.
        config.undo = nil
        return BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
    }

    /// One simulated person through a deck shuffled from `seed`, simulated with the same seed.
    public static func simulate(count: Int, seed: UInt64, physiology: SyntheticPhysiology.Config,
                                engine: BreathTalkEngine.Config = .init(), session: AccuracySession.Config = .init()) throws -> Run {
        let deck = AccuracyDeck.make(count: count, seed: seed)
        var engine = engine
        engine.mode = .morse
        engine.undo = nil
        let simulation = try BreathSimulation.run(script: AccuracyDeck.script(for: deck), physiology: physiology,
                                                  timing: simulationTiming(session: session), seed: seed, engine: engine)
        let scorer = AccuracySession(deck: deck, engine: makeEngine(engine), config: session)
        for event in simulation.events where !scorer.isFinished { _ = scorer.handle(event) }
        return Run(deck: deck, trials: scorer.trials, duration: simulation.duration)
    }

    public static let noises = [0.0, 0.5, 1.0, 1.5, 2.0, 3.0]
    public static let missedRates = [0.0, 0.02]

    /// Every noise × missed-beat cell, `seeds` simulated people each.
    public static func run(noises: [Double] = noises, missed: [Double] = missedRates, seeds: Int = 10, count: Int = 20,
                           physiology base: SyntheticPhysiology.Config = .init(), engine: BreathTalkEngine.Config = .init(),
                           date: Date = Date()) throws -> AccuracyBaselineReport {
        var cells: [AccuracyBaselineReport.Cell] = []
        for noise in noises {
            for rate in missed {
                var physiology = base
                physiology.noise = noise
                physiology.missedBeatRate = rate
                var trials: [AccuracyTrial] = []
                var trialSeconds = 0.0
                for seed in 1...max(1, seeds) {
                    let run = try simulate(count: count, seed: UInt64(seed), physiology: physiology, engine: engine)
                    trials += run.trials
                    trialSeconds += run.trials.reduce(0) { $0 + $1.seconds }
                }
                cells.append(.init(noise: noise, missed: rate, runs: max(1, seeds), summary: .compute(trials),
                                   secondsPerRun: trialSeconds / Double(max(1, seeds))))
            }
        }
        let signal = switch engine.signal {
        case .auto: "auto"
        case .fixed(let s): s.rawValue
        }
        return AccuracyBaselineReport(date: date, signal: signal, count: count, seeds: max(1, seeds), cells: cells)
    }
}

/// A saved simulator baseline.
public struct AccuracyBaselineReport: Sendable, Equatable, Codable {
    public struct Cell: Sendable, Equatable, Codable {
        public var noise: Double
        public var missed: Double
        public var runs: Int
        public var summary: AccuracyReport.Summary
        /// Mean time from the first prompt to the last trial closing (the simulated user waits out every letter gap,
        /// so a person who goes on "ready" is quicker).
        public var secondsPerRun: Double
    }

    public var version = 1
    public var date: Date
    /// The heart-rate source simulated: "auto" (beats) or "hr", "ppg".
    public var signal: String
    public var count: Int
    public var seeds: Int
    public var cells: [Cell]

    /// The cell closest to typical conditions: noise 1 with 2% missed beats.
    public var typical: Cell? {
        cells.min { abs($0.noise - 1) + abs($0.missed - 0.02) * 10 < abs($1.noise - 1) + abs($1.missed - 0.02) * 10 }
    }
}
