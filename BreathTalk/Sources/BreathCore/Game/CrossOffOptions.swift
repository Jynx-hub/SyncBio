import Foundation

/// Where the cross-off game's options come from: suggested replies first (the phone's Conversation cards), then a fixed
/// list that always works, with no Mac and no cards.
public enum CrossOffOptions {
    /// The smallest breath (peak, in σ of the resting noise) that counts in cross-off on the band: a normal breath
    /// reads as a hold, a big deliberate one as B. See `BreathTalkEngine.Config.crossOffMinPeak`. 5σ, not 6: in the
    /// simulated wearer, uncalibrated, 6σ picked 44/48 on the simulated band (27/48 at noise 1.5) and 18/48 on the real
    /// band's timing (3 s heart lag); 5σ picked 48/48 (39/48) and 29/48, reading about as few holds as B.
    public static let defaultMinPeak = 5.0
    /// Peaks the phone's Game tab can pick for the big-breaths-only filter (σ).
    public static let phoneMinPeaks = [5.0, 6.0, 7.0]
    /// Detection that worked on the band with `--signal ppg` on 2026-12-06: PPG beats, a 4 bpm threshold cap,
    /// weak-coverage 0.3, and no hold. The Game tab applies this on the band (the Bridge already streams PPG).
    public static let phoneThresholdCapBpm = 4.0
    public static let phoneWeakCoverage = 0.3
    public static let phoneBeatSeconds = 7.0
    /// The phone's cross-off beat: 7 s beats, for every signal.
    public static func applyPhoneBeats(to config: inout BreathTalkEngine.Config) {
        for timing in [\BreathTalkEngine.Config.gameTiming, \.perSecondHRGameTiming] {
            config[keyPath: timing].beatSeconds = phoneBeatSeconds
        }
    }

    /// PPG source, threshold cap, weak coverage and no hold: the pipeline the phone's Game tab settles on the band.
    public static func applyPhoneBandDetection(to config: inout BreathTalkEngine.Config) {
        config.signal = .fixed(.ppg)
        config.detector.maxThresholdBpm = phoneThresholdCapBpm
        config.watch.weakCoverage = phoneWeakCoverage
        config.watch.hold = false
    }

    /// Cross-off on the phone: the band detection, 7 s beats, and the big-breaths-only filter (default 5σ). A breath
    /// that passes the filter starts the game, short or long.
    public static func applyPhoneCrossOff(to config: inout BreathTalkEngine.Config, minPeak: Double = defaultMinPeak) {
        applyPhoneBandDetection(to: &config)
        applyPhoneBeats(to: &config)
        config.crossOffMinPeak = minPeak
    }

    /// Big-breath calibration: cross-off with a minimum peak no breath reaches, so every detected breath comes back as
    /// `.smallBreath` with its measured peak and the game never starts. No undo, so a big breath is never taken as one.
    public static func applyCalibration(to config: inout BreathTalkEngine.Config) {
        config.mode = .game
        config.game.select = .crossoff
        config.crossOffMinPeak = BigBreathCalibration.measuringMinPeak
        config.undo = nil
    }

    /// The fixed list. Help is kept off the all-hold code (4th of 4), so sitting still never calls for help.
    public static let fallback = ["Yes", "No", "Help", "Water", "Thank you", "Pain", "Bathroom", "I love you"]

    /// Suggestions first, then the fixed list, duplicates (ignoring case and spaces) and blanks removed. Pages of the
    /// game are slices of it, so the first `choiceCount` show first.
    /// `fallback` is the fixed list by default; the Conversation tab's breath/hold picking passes `[]`, so only the
    /// cards are options.
    public static func make(suggested: [String], fallback: [String] = CrossOffOptions.fallback) -> [VocabEntry] {
        var seen = Set<String>()
        var out: [VocabEntry] = []
        for text in suggested + fallback {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmed.lowercased()
            guard !trimmed.isEmpty, seen.insert(key).inserted else { continue }
            out.append(VocabEntry(text: trimmed))
        }
        return out
    }
}
