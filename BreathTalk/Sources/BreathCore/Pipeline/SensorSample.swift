import Foundation

/// One reading from the band (or a stand-in). Times are seconds on the source's own clock.
public enum SensorSample: Sendable, Equatable {
    /// Beat-to-beat interval in milliseconds, for the beat that ended at `time`.
    case bbi(time: Double, ms: Double)
    /// Raw PPG value. Parsed and carried, not used in v1 (PPG fusion comes later).
    case ppg(time: Double, value: Double)
    /// Signal quality in dB.
    case snr(time: Double, db: Double)
    /// Heart rate the band reports about once a second (its `hr` stream), in bpm. Smoother and slower than `bbi`, but
    /// it may keep coming when beats don't.
    case hr(time: Double, bpm: Double)

    public var time: Double {
        switch self {
        case .bbi(let t, _), .ppg(let t, _), .snr(let t, _), .hr(let t, _): t
        }
    }
}

/// One deliberate breath, found by the detector or reported directly (the spacebar).
public struct BreathEvent: Sendable, Equatable {
    public enum Origin: Sendable, Equatable {
        /// Found in the heart-rate signal; the timing measures come from there.
        case detected
        /// Reported directly; every timing measure is the inhale duration itself.
        case direct
    }

    /// When the breath started showing (the low threshold crossing, or key down).
    public var start: Double
    /// When it ended (back under the low threshold, or key up), or when it counted at its peak (the detector's
    /// `reportAtPeak`).
    public var end: Double
    /// Width at 50% of the event's own peak, which cancels the detector's fixed lag. A breath reported at its peak is
    /// measured only as far as the trace had fallen then, so its width runs short; the engine reports at peaks only when
    /// no classifier uses width.
    public var width: Double
    /// Time from the 50% rising crossing to the peak.
    public var rise: Double
    /// Time from where the final rise began (20% of peak, or the trough before it) to the peak: heart rate climbs for as
    /// long as the inhale lasts.
    public var climb: Double
    /// Peak height in multiples of the resting noise level (σ).
    public var peak: Double
    public var origin: Origin
    /// How much to trust this breath, 0…1 (`BreathConfidence`): set by the pipeline from the beats around it, nil
    /// where nothing scored it.
    public var confidence: Double? = nil

    public init(start: Double, end: Double, width: Double, rise: Double, climb: Double, peak: Double, origin: Origin) {
        self.start = start
        self.end = end
        self.width = width
        self.rise = rise
        self.climb = climb
        self.peak = peak
        self.origin = origin
    }

    /// A breath reported directly with its inhale duration.
    public static func direct(start: Double, end: Double) -> BreathEvent {
        let held = end - start
        var event = BreathEvent(start: start, end: end, width: held, rise: held, climb: held, peak: 1, origin: .direct)
        event.confidence = 1
        return event
    }

    public func measure(_ feature: SymbolClassifier.Feature) -> Double {
        switch feature {
        case .width: width
        case .rise: rise
        case .climb: climb
        case .inhale: min(climb, 1.5 * rise)
        }
    }
}

/// Everything a source can hand the engine.
public enum SourceEvent: Sendable, Equatable {
    case sample(SensorSample)
    /// A breath measured by the source itself (spacebar), skipping detection. It also ends the inhale that
    /// `.activity(true)` started, so a source sends this at release, not `.activity(false)`.
    case breath(BreathEvent)
    /// An inhale is in progress (key held), so gap timers wait. `false` cancels one that won't become a breath.
    case activity(Bool, at: Double)
    /// Time passed with nothing else to say; drives the letter and word gaps.
    case tick(Double)
}

/// Anything that produces source events: synthetic heartbeats, a replayed export, the keyboard, or the band.
public protocol SignalSource {
    var label: String { get }
    func events() -> AsyncStream<SourceEvent>
}
