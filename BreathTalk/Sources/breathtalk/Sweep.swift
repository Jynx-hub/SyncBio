import Foundation
import BreathCore

/// Robustness check on synthetic data: how often a script decodes exactly as noise and missed beats grow, and how well
/// each measurement separates dots from dashes.
enum Sweep {
    struct Trial {
        var spoken: [String]
        var symbols: [(Symbol, BreathEvent)]
        var source: ScriptedSource
    }

    static func runTrial(script: String, noise: Double, missed: Double, seed: UInt64, config: BreathTalkEngine.Config,
                         physiology base: SyntheticPhysiology.Config) throws -> Trial {
        var physiology = base
        physiology.noise = noise
        physiology.missedBeatRate = missed
        let source = try ScriptedSource(script: script, physiology: physiology, seed: seed, engine: config)
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        var spoken: [String] = []
        var symbols: [(Symbol, BreathEvent)] = []
        for event in source.allEvents() {
            for output in engine.handle(event) {
                switch output {
                case .effect(.speak(let text)): spoken.append(text)
                case .symbol(let symbol, let breath): symbols.append((symbol, breath))
                default: break
                }
            }
        }
        return Trial(spoken: spoken, symbols: symbols, source: source)
    }

    static func run(script: String, trials: Int, config: BreathTalkEngine.Config, physiology: SyntheticPhysiology.Config) throws {
        let expected = BreathScript.expectedText(try BreathScript.parse(script)).lowercased()
        let streams = physiology.streams.map(\.rawValue).sorted().joined(separator: "+")
        print("Sweep: \"\(script)\" (expects to hear \"\(expected)\"), \(trials) seeds per cell, streams \(streams)"
              + (physiology.streams.contains(.hr) ? String(format: " (hr smoothed over %.0f s)", physiology.hrSmoothingSeconds) : ""))
        print("Cells: runs that said it exactly / trials, then letter accuracy of what was said.\n")
        let noises = [0.0, 1.0, 2.0, 3.0]
        let missedRates = [0.0, 0.02, 0.05]
        print("noise ↓ missed →  " + missedRates.map { pad(String(format: "%.0f%%", $0 * 100), 18) }.joined())
        for noise in noises {
            var row = String(format: "%-17.1f ", noise)
            for missed in missedRates {
                var exact = 0
                var accuracy = 0.0
                for seed in 1...trials {
                    let trial = try runTrial(script: script, noise: noise, missed: missed, seed: UInt64(seed), config: config, physiology: physiology)
                    let heard = trial.spoken.joined(separator: " ").lowercased()
                    if heard == expected { exact += 1 }
                    accuracy += max(0, 1 - Double(editDistance(heard, expected)) / Double(max(1, expected.count)))
                }
                row += pad(String(format: "%d/%d  %3.0f%%", exact, trials, 100 * accuracy / Double(trials)), 18)
            }
            print(row)
        }
        try separation(script: script, trials: trials, config: config, physiology: physiology)
    }

    /// Matches detected breaths to the script's real dots and dashes and reports how well each feature separates them.
    static func separation(script: String, trials: Int, config: BreathTalkEngine.Config, physiology: SyntheticPhysiology.Config) throws {
        var values: [SymbolClassifier.Feature: (dots: [Double], dashes: [Double])] = [:]
        var unmatched = 0
        for seed in 1...trials {
            let trial = try runTrial(script: script, noise: 1, missed: 0.02, seed: UInt64(seed), config: config, physiology: physiology)
            let deliberate = trial.source.simulation.breaths.filter(\.deliberate)
            for (_, breath) in trial.symbols {
                guard let truth = deliberate.min(by: { abs($0.start - breath.start) < abs($1.start - breath.start) }),
                      abs(truth.start - breath.start) < 6 else { unmatched += 1; continue }
                let isDash = truth.inhale > 3.5
                for feature in SymbolClassifier.Feature.allCases {
                    let v = breath.measure(feature)
                    if isDash { values[feature, default: ([], [])].dashes.append(v) } else { values[feature, default: ([], [])].dots.append(v) }
                }
            }
        }
        print("\nDot/dash separation at noise 1, 2% missed beats (\(unmatched) detections matched no real breath):")
        for feature in SymbolClassifier.Feature.allCases {
            guard let v = values[feature], let dm = RobustStats.median(v.dots), let am = RobustStats.median(v.dashes),
                  let ds = RobustStats.standardDeviation(v.dots), let as_ = RobustStats.standardDeviation(v.dashes) else { continue }
            let dPrime = (am - dm) / ((ds * ds + as_ * as_) / 2).squareRoot()
            print("  " + pad(feature.rawValue, 6) + String(format: " dots median %.2f s (n=%d), dashes median %.2f s (n=%d), d′ %.1f, suggested cutoff %.2f s",
                                                         dm, v.dots.count, am, v.dashes.count, dPrime, (dm * am).squareRoot()))
        }
        let active = config.signal == .fixed(.hr) ? config.perSecondHRClassifier : config.heartRateClassifier
        print(String(format: "  in use: %@ with cutoff %.2f s", active.feature.rawValue as NSString, active.cutoff))
    }

    static func pad(_ s: String, _ width: Int) -> String {
        s.count >= width ? s + " " : s.padding(toLength: width, withPad: " ", startingAt: 0)
    }

    static func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + [Int](repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }
}
