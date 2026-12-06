import Foundation

/// Decides when to stop recording the person talking to the user (the Conversation tab): 1.5 s of quiet after they
/// have started speaking, a maximum length, or nobody speaking at all. Platform-independent: it takes one level per
/// meter frame (dBFS, e.g. `AVAudioRecorder.averagePower`, or `dbfs(rms:)` of a buffer) with its time in seconds.
///
/// Speech is a level clearly above the room's noise floor. The floor starts as the quietest level of the first frames,
/// drops at once to anything quieter, and rises slowly toward the quietest level of the last second. Speech has gaps
/// between words, so the floor holds still while someone talks; a steady fan is absorbed within a couple of seconds.
public struct SilenceEndpointer: Sendable {
    public struct Config: Sendable, Equatable {
        /// Quiet after speech that ends the recording.
        public var silenceToStop = 1.5
        public var maxDuration = 15.0
        /// Give up when nobody has spoken by then.
        public var noSpeechTimeout = 6.0
        /// Speech is at least this far above the floor…
        public var speechMarginDB = 12.0
        /// …and never quieter than this.
        public var minimumSpeechDB = -45.0
        /// Loud frames must last this long to start speech, so a click or a tap on the phone doesn't.
        public var minimumSpeechSeconds = 0.1
        /// The first frames only measure the room (someone needs a moment after tapping Record anyway).
        public var calibrationSeconds = 0.2
        /// How fast the floor rises toward the quietest recent level.
        public var floorTimeConstant = 1.0
        /// The window for that quietest level.
        public var floorWindow = 1.0
        public init() {}
    }

    public enum StopReason: String, Sendable, Equatable { case silence, maxLength, noSpeech }
    public enum Decision: Sendable, Equatable {
        case recording
        case stop(StopReason)
    }

    public let config: Config
    /// The room's noise level (dBFS); nil before the first frame.
    public private(set) var floorDB: Double?
    public private(set) var speechStarted = false
    /// The last frame that counted as speech.
    public private(set) var lastSpeechAt: Double?
    public private(set) var stopped: StopReason?

    private var startedAt: Double?
    private var lastTime: Double?
    private var loudSince: Double?
    private var recent: [(time: Double, level: Double)] = []
    private static let epsilon = 1e-6

    public init(config: Config = Config()) {
        self.config = config
    }

    /// The level a speech frame must reach now.
    public var thresholdDB: Double? {
        floorDB.map { max($0 + config.speechMarginDB, config.minimumSpeechDB) }
    }

    /// Linear RMS (0…1 full scale) to dBFS, floored at -160 like `AVAudioRecorder`.
    public static func dbfs(rms: Double) -> Double {
        guard rms.isFinite, rms > 0 else { return -160 }
        return max(-160, 20 * log10(rms))
    }

    public mutating func push(time: Double, level rawLevel: Double) -> Decision {
        if let stopped { return .stop(stopped) }
        let level = rawLevel.isFinite ? max(-160, min(0, rawLevel)) : -160
        let start = startedAt ?? time
        startedAt = start
        let dt = lastTime.map { max(0, time - $0) } ?? 0
        lastTime = time
        let elapsed = time - start

        recent.append((time, level))
        recent.removeAll { time - $0.time > config.floorWindow + Self.epsilon }
        let quietest = recent.map(\.level).min() ?? level

        if elapsed < config.calibrationSeconds - Self.epsilon || floorDB == nil {
            floorDB = min(floorDB ?? level, level)
            loudSince = nil
        } else if let floor = floorDB, let threshold = thresholdDB {
            if level >= threshold {
                let since = loudSince ?? time
                loudSince = since
                if speechStarted || time - since >= config.minimumSpeechSeconds - Self.epsilon {
                    speechStarted = true
                    lastSpeechAt = time
                }
            } else {
                loudSince = nil
            }
            if quietest < floor {
                floorDB = quietest
            } else if dt > 0 {
                floorDB = floor + (quietest - floor) * (1 - exp(-dt / config.floorTimeConstant))
            }
        }

        if speechStarted, let last = lastSpeechAt, time - last >= config.silenceToStop - Self.epsilon {
            stopped = .silence
        } else if elapsed >= config.maxDuration - Self.epsilon {
            stopped = .maxLength
        } else if !speechStarted, elapsed >= config.noSpeechTimeout - Self.epsilon {
            stopped = .noSpeech
        }
        return stopped.map(Decision.stop) ?? .recording
    }
}
