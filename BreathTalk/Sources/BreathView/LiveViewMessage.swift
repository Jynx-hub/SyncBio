import Foundation
import BreathCore
import BreathLink

/// One message for the page: an SSE event name and its one-line JSON.
public struct LiveViewMessage: Sendable, Equatable {
    public let event: String
    public let json: Data

    public init(event: String, json: Data) {
        self.event = event
        self.json = json
    }

    init<T: Encodable>(_ event: String, _ payload: T) {
        self.event = event
        // Sorted keys keep the output stable for tests; the encoder never writes a raw newline, so SSE's one-line
        // `data:` holds.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        json = (try? encoder.encode(payload)) ?? Data("null".utf8)
    }

    /// The message as an SSE frame.
    public var sse: Data { SSE.frame(event: event, json: json) }
}

/// Server-Sent Events framing.
public enum SSE {
    /// `event: <name>\ndata: <json>\n\n`. JSON from `JSONEncoder` is one line, so one `data:` line carries it.
    public static func frame(event: String, json: Data) -> Data {
        var data = Data("event: \(event)\ndata: ".utf8)
        data.append(json)
        data.append(Data("\n\n".utf8))
        return data
    }

    /// Sent first on every stream: the browser waits this long (ms) before reconnecting.
    public static let retry = Data("retry: 1000\n\n".utf8)
    /// A comment line, so proxies and the browser see the stream is alive.
    public static let ping = Data(": ping\n\n".utf8)
}

/// What the page is showing: the live band, a replay, a simulation or the spacebar.
public enum LiveViewSource: String, Codable, Sendable {
    case live, replay, sim, keys
}

// MARK: - Payloads

public struct ViewSymbol: Codable, Sendable, Equatable {
    public var kind: String
    public var uncertain: Bool
}

public struct ViewSuggestion: Codable, Sendable, Equatable {
    public var text: String
    public var isPhrase: Bool
    public var breathsSaved: Int
}

/// A phrase shortcut waiting for the word gap to close.
public struct ViewPhrase: Codable, Sendable, Equatable {
    public var shortcut: String?
    public var text: String
    /// Seconds of stillness left before the phrase is spoken.
    public var remaining: Double
    /// Seconds left to start a breath that keeps spelling instead.
    public var breatheWithin: Double
}

public struct ViewQuality: Codable, Sendable, Equatable {
    /// `QualityGate.Level`: unknown, good, fair, bad.
    public var level: String
    /// The detector's own rule: the screen warns exactly when the detector would.
    public var bad: Bool
    public var snrDb: Double?
    public var beatAgeSeconds: Double?
    /// 0–100, display only (see `QualityScore`).
    public var score: Int?
    /// The band's newest SNR reading is 255 (no reading): shown as "SNR unknown". `snrDb` stays nil then.
    public var snrUnknown: Bool? = nil
}

public struct ViewChoice: Codable, Sendable, Equatable {
    public var text: String
    public var isPhrase: Bool
    /// "dot" (short breath) or "dash" (long), in order.
    public var pattern: [String]
}

public struct ViewBall: Codable, Sendable, Equatable {
    public var segment: Int
    public var forming: Double?
    public var height: Double
    public var leaning: String?
}

public struct ViewScore: Codable, Sendable, Equatable {
    public var hits: Int
    public var misses: Int
    public var streak: Int
    public var bestStreak: Int
    public var secondsPerWord: Double?
}

/// The wave game's board.
public struct ViewGame: Codable, Sendable, Equatable {
    public var choices: [ViewChoice]
    /// Indexes of the choices whose line still matches.
    public var remaining: [Int]
    public var breaths: [String]
    public var ball: ViewBall
    public var page: Int
    public var target: Int?
    public var challenge: Bool
    public var score: ViewScore
    public var stepRemaining: Double?
    public var refreshRemaining: Double?
    /// Scan mode only (nil when lines are breathed): "scan", the lit option, seconds until it steps on, seconds each
    /// option stays lit, and the options while confirming a reply (Say it, Back) in place of the choices.
    public var select: String? = nil
    public var lit: Int? = nil
    public var litRemaining: Double? = nil
    public var dwell: Double? = nil
    public var confirm: [String]? = nil
    /// False until one deep breath or Go starts the game (the page shows its Go button until then).
    public var started: Bool? = nil
    /// Scan mode: the choice the breath forming now will pick, while the detector reads it (`scanReading`).
    public var reading: Int? = nil
}

/// Everything on screen except the wave points, which travel as deltas.
public struct LiveViewState: Codable, Sendable, Equatable {
    /// Source seconds (`engine.now`).
    public var t: Double
    public var mode: String
    public var hasBeats: Bool
    public var settling: Bool
    public var settleProgress: Double
    public var settleSeconds: Double
    public var thresholdHigh: Double?
    public var thresholdLow: Double?
    public var sigma: Double?
    public var heartRate: Double?
    public var activeSignal: String?
    public var quality: ViewQuality

    public var pending: Bool
    public var inhaleSeconds: Double?
    public var letterGapRemaining: Double?
    public var wordGapRemaining: Double?
    public var symbols: [ViewSymbol]

    public var word: String
    public var sentence: [String]
    public var suggestions: [ViewSuggestion]
    public var selected: Int
    public var phrase: ViewPhrase?

    public var game: ViewGame?
    public var link: LinkStatus?
    /// The signal checks (`SignalWatch`); nil from older engines.
    public var signal: ViewSignalState? = nil
}

/// Whether breaths can be trusted right now.
public struct ViewSignalState: Codable, Sendable, Equatable {
    /// waitingForSteadyBeats (the settle waits: adjust the band), reading, or holding (weak signal: breaths dropped).
    public var state: String
    /// Share of the last 10 s covered by beats, 0…1.
    public var coverage: Double?
    /// Seconds since the newest beat.
    public var beatGapSeconds: Double?
    public var heldBreaths: Int
    /// Settles run again because the noise came out too high.
    public var settleRestarts: Int
}

public struct ViewFrame: Codable, Sendable, Equatable {
    public var state: LiveViewState
    /// New wave points since the last frame, `[t, v]`.
    public var trace: [[Double]]
}

public struct ViewBreath: Codable, Sendable, Equatable {
    public var t: Double
    public var start: Double
    public var end: Double
    public var kind: String
    public var uncertain: Bool
    public var measure: Double
    public var width: Double
    public var peak: Double
    public var origin: String
    public var text: String
    /// How much to trust the breath, 0…1 (`BreathConfidence`); nil from older engines.
    public var confidence: Double? = nil
}

public struct ViewDecoded: Codable, Sendable, Equatable {
    public var t: Double
    /// letter, command, sos, invalid or idle.
    public var kind: String
    public var letter: String?
    public var text: String
}

public struct ViewGameEvent: Codable, Sendable, Equatable {
    public var t: Double
    /// round, step, picked, reset or idle.
    public var kind: String
    public var word: String?
    public var text: String
}

public struct ViewText: Codable, Sendable, Equatable {
    public var t: Double
    public var text: String
}

public struct ViewSignal: Codable, Sendable, Equatable {
    public var t: Double
    public var source: String
}

public struct ViewLogLine: Codable, Sendable, Equatable {
    public var t: Double
    /// breath, decoded, game, speak, signal or note.
    public var kind: String
    public var text: String
}

public struct ViewFinish: Codable, Sendable, Equatable {
    public var spoken: [String]
}

/// Sent first to every new page, so one opened late still shows the whole run.
public struct ViewSnapshot: Codable, Sendable, Equatable {
    public var label: String
    public var source: LiveViewSource
    /// Source seconds per wall second; the page scrolls the wave at this rate between frames.
    public var speed: Double
    public var state: LiveViewState
    public var trace: [[Double]]
    public var breaths: [ViewBreath]
    public var log: [ViewLogLine]
    public var finished: ViewFinish?
}
