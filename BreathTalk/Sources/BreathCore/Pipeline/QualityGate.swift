import Foundation

/// Tracks signal quality so the screen can warn and the detector can stay quiet on a bad signal.
/// Thresholds come from the cohort's 30 spot checks: 7.5 dB is good, under 5 dB is bad.
public struct QualityGate: Sendable {
    public enum Level: String, Sendable { case unknown, good, fair, bad }

    public var goodDb = 7.5
    public var badDb = 5.0
    /// No beat for this long counts as a bad signal.
    public var staleSeconds = 5.0
    public private(set) var lastSNR: (time: Double, db: Double)?
    public private(set) var lastBeatTime: Double?

    public init() {}

    /// When the band last sent SNR 255 (no reading).
    public private(set) var lastUnknownSNRTime: Double?

    /// SNR 255 is "no reading": it clears the last one, so the level rests on the beats alone, as it would with no SNR
    /// stream (the same level 255 used to get by passing for a very good signal).
    public mutating func recordSNR(time: Double, db: Double) {
        if SNRReading.isUnknown(db) {
            lastUnknownSNRTime = time
            lastSNR = nil
        } else {
            lastSNR = (time, db)
        }
    }

    /// True when the newest SNR reading (within 10 s) is the band's "no reading" 255.
    public func snrUnknown(at now: Double) -> Bool {
        guard let unknown = lastUnknownSNRTime, now - unknown <= 10 else { return false }
        return lastSNR == nil
    }
    public mutating func recordBeat(time: Double) { lastBeatTime = time }

    public func level(at now: Double) -> Level {
        if let beat = lastBeatTime, now - beat > staleSeconds { return .bad }
        guard let snr = lastSNR, now - snr.time <= 10 else { return lastBeatTime == nil ? .unknown : .good }
        if snr.db < badDb { return .bad }
        return snr.db >= goodDb ? .good : .fair
    }
}
