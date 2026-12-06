import Foundation

/// One cue of a paced-breathing run: breathe in, hold, breathe out or rest, for a set time.
public struct PaceCue: Sendable, Equatable {
    public enum Kind: String, Sendable {
        case rest
        case inhale = "in"
        case hold
        case exhale = "out"
    }

    public var kind: Kind
    public var seconds: Double
    /// How full the lungs are by the end of the cue: 1 for a full breath, 0.5 for halfway, 0 at rest.
    public var depth: Double

    public init(_ kind: Kind, _ seconds: Double, depth: Double? = nil) {
        self.kind = kind
        self.seconds = seconds
        self.depth = depth ?? (kind == .inhale || kind == .hold ? 1 : 0)
    }

    /// What the screen says.
    public var prompt: String {
        switch kind {
        case .rest: "Breathe normally"
        case .inhale: depth < 0.9 ? "Breathe in halfway" : "Breathe in"
        case .hold: "Hold"
        case .exhale: "Breathe out"
        }
    }

    /// What's spoken, kept short so it lands on the beat.
    public var spoken: String {
        switch kind {
        case .rest: "relax"
        case .inhale: depth < 0.9 ? "halfway in" : "in"
        case .hold: "hold"
        case .exhale: "out"
        }
    }

    /// The cue in a session note, "in 4 1": kind, seconds, depth.
    public var text: String {
        "\(kind.rawValue) \(Self.format(seconds)) \(Self.format(depth))"
    }

    public init?(text: String) {
        let words = text.split(separator: " ")
        guard words.count == 3, let kind = Kind(rawValue: String(words[0])), let seconds = Double(words[1]),
              let depth = Double(words[2]), seconds > 0, (0...1).contains(depth) else { return nil }
        self.init(kind, seconds, depth: depth)
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}

/// The cues of a paced-breathing run, back to back.
public struct PaceSchedule: Sendable, Equatable {
    public var cues: [PaceCue]

    public init(_ cues: [PaceCue]) {
        self.cues = cues
    }

    /// About 3.7 minutes. It opens with 30 s of normal breathing, so filters and baselines settle before anything is
    /// asked. Then come breaths at two speeds, two full-breath holds (does the signal stay up while the lungs do?) and
    /// two half-breath holds (does halfway read as halfway, as steering to a middle lane needs?).
    public static let standard: PaceSchedule = {
        var cues = [PaceCue(.rest, 30)]
        for _ in 0..<6 { cues += [PaceCue(.inhale, 4), PaceCue(.exhale, 4)] }
        for _ in 0..<4 { cues += [PaceCue(.inhale, 6), PaceCue(.exhale, 6)] }
        for _ in 0..<2 { cues += [PaceCue(.inhale, 4), PaceCue(.hold, 8), PaceCue(.exhale, 4), PaceCue(.rest, 8)] }
        for _ in 0..<2 {
            cues += [PaceCue(.inhale, 3, depth: 0.5), PaceCue(.hold, 6, depth: 0.5), PaceCue(.exhale, 3), PaceCue(.rest, 8)]
        }
        cues.append(PaceCue(.rest, 10))
        return PaceSchedule(cues)
    }()

    public var duration: Double { cues.reduce(0) { $0 + $1.seconds } }

    /// The cue running `elapsed` seconds in, and when it started; nil once the schedule is over.
    public func cue(at elapsed: Double) -> (index: Int, start: Double)? {
        guard elapsed >= 0 else { return nil }
        var start = 0.0
        for (index, cue) in cues.enumerated() {
            if elapsed < start + cue.seconds { return (index, start) }
            start += cue.seconds
        }
        return nil
    }
}

/// When each cue was shown, and the lung volume the cues asked for as a function of time: a steady ramp while breathing
/// in or out, flat while holding or resting. That's the reference every band signal is scored against.
public struct PaceTimeline: Sendable, Equatable {
    public struct Entry: Sendable, Equatable {
        public var time: Double
        public var cue: PaceCue

        public init(time: Double, cue: PaceCue) {
            self.time = time
            self.cue = cue
        }
    }

    public let entries: [Entry]

    public init(_ entries: [Entry]) {
        self.entries = entries.sorted { $0.time < $1.time }
    }

    public var start: Double? { entries.first?.time }
    /// When the last cue ran out.
    public var end: Double? { entries.last.map { $0.time + $0.cue.seconds } }

    /// When the first cue that asks for something (after the opening rest) was shown.
    public var pacedStart: Double? { entries.first { $0.cue.kind != .rest }?.time }

    /// The lung volume asked for at `t`, 0 at rest to 1 for a full breath; nil outside the run.
    public func volume(at t: Double) -> Double? {
        guard let end, let index = entries.lastIndex(where: { $0.time <= t }), t <= end else { return nil }
        let entry = entries[index]
        let from = index > 0 ? entries[index - 1].cue.depth : 0
        let to = entry.cue.depth
        switch entry.cue.kind {
        case .inhale, .exhale:
            return from + (to - from) * min(1, (t - entry.time) / entry.cue.seconds)
        case .hold, .rest:
            return to
        }
    }
}
