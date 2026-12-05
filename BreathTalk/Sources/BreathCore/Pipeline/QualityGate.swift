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

    public mutating func recordSNR(time: Double, db: Double) { lastSNR = (time, db) }
    public mutating func recordBeat(time: Double) { lastBeatTime = time }

    public func level(at now: Double) -> Level {
        if let beat = lastBeatTime, now - beat > staleSeconds { return .bad }
        guard let snr = lastSNR, now - snr.time <= 10 else { return lastBeatTime == nil ? .unknown : .good }
        if snr.db < badDb { return .bad }
        return snr.db >= goodDb ? .good : .fair
    }
}
