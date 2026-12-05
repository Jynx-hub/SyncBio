import Foundation
import BreathCore

/// Shows an accuracy run: the target, what to breathe now, and how it's going.
@MainActor
protocol AccuracyDisplay: AnyObject {
    func start(title: String)
    func show(_ event: AccuracyEvent, session: AccuracySession)
    func note(_ text: String, session: AccuracySession)
    /// The source's own status line (live: the phone and the band).
    var status: String? { get set }
    func frame(_ session: AccuracySession)
    func finish()
}

/// The words both displays use.
enum AccuracyText {
    static func target(_ target: AccuracyTarget) -> String {
        switch target.kind {
        case .dot: "dot  ·"
        case .dash: "dash –"
        case .letter: "\(target.letter)  \(AccuracyTarget.draw(target.code))"
        }
    }

    /// What the speaker says when a target comes up.
    static func spoken(_ target: AccuracyTarget) -> String {
        switch target.kind {
        case .dot: "dot"
        case .dash: "dash"
        case .letter: "letter \(target.letter): " + target.symbols.map { $0 == .dot ? "dot" : "dash" }.joined(separator: ", ")
        }
    }

    static func breathing(_ kind: SymbolKind, timed: Bool) -> String {
        switch kind {
        case .dot: timed ? "hold space 1–2 s" : "DEEP breath in, 1–2 s, then relax"
        case .dash: timed ? "hold space 5–6 s" : "SLOW breath in, count to 5, then relax"
        }
    }

    static func cue(_ cue: AccuracyCue, timed: Bool) -> String {
        switch cue {
        case .settling(let progress):
            return String(format: "breathe normally while the noise level is measured… %.0f%%", progress * 100)
        case .ready(let kind, let position, let total, let closesIn):
            let step = total > 1 ? "breath \(position + 1) of \(total) ▶ " : "▶ "
            guard let kind else { return "wait" }
            let wait = position == 0 ? String(format: "skipped in %.0f s", closesIn) : String(format: "letter closes in %.0f s", closesIn)
            return step + breathing(kind, timed: timed) + "  (\(wait))"
        case .forming(let seconds):
            return String(format: timed ? "inhaling %.1f s…" : "breath forming %.1f s… relax, breathe out, wait for the ✓", seconds)
        case .closing(let remaining):
            return String(format: "got it, breathe normally · next in %.1f s", remaining)
        case .finished:
            return "done"
        }
    }

    static func mark(_ breath: AccuracyBreath) -> String {
        mark(breath.symbol, expected: breath.expected.flatMap { $0.first.flatMap(SymbolKind.init(rawValue:)) })
    }

    static func mark(_ symbol: Symbol, expected: SymbolKind?) -> String {
        let drawn = (symbol.kind == .dot ? "·" : "–") + (symbol.uncertain ? "?" : "")
        guard let expected else { return "\(drawn) (extra)" }
        return "\(drawn) " + (expected == symbol.kind ? "✓" : "✗")
    }

    static func scored(_ trial: AccuracyTrial) -> String {
        var text = "#\(trial.index + 1) \(trial.target.label) → \(trial.readAs) " + (trial.correct ? "✓" : "✗")
        if trial.usedFlip { text += " (an unsure breath flipped)" }
        if trial.closeReason != .complete { text += trial.closeReason == .timeout ? " (no breath)" : " (letter gap)" }
        return text
    }

    /// About how long the rest of the run takes: the targets left at this run's pace so far, or a rough guess per type.
    static func remainingSeconds(_ session: AccuracySession) -> Double {
        let left: [AccuracyTarget]
        if case .trial(let i) = session.phase { left = Array(session.deck[i...]) } else { left = [] }
        let pace = AccuracyReport.Summary.compute(session.trials).secondsByType
        let guess: [AccuracyTarget.Kind: Double] = [.dot: 10, .dash: 14, .letter: 22]
        return left.reduce(0) { $0 + (pace[$1.kind.rawValue] ?? guess[$1.kind] ?? 15) }
    }
}

/// One line per event, for logs, pipes and the simulator at full speed.
@MainActor
final class PlainAccuracyDisplay: AccuracyDisplay {
    var status: String?
    private var nextStatus = 0.0

    func start(title: String) { print("BreathTalk accuracy · \(title)") }

    func show(_ event: AccuracyEvent, session: AccuracySession) {
        let t = Describe.time(session.engine.now)
        switch event {
        case .warmedUp:
            let sigma = session.engine.pipeline.detector.sigma.map { String(format: " (noise σ %.1f bpm)", $0) } ?? ""
            print("\(t) ready\(sigma): \(session.deck.count) targets")
        case .prompted(let index, let target):
            print("\(t) #\(index + 1)/\(session.deck.count) TARGET \(AccuracyText.target(target))")
        case .breath(let symbol, let breath, let expected):
            print("\(t)   \(Describe.symbol(symbol, breath))  \(AccuracyText.mark(symbol, expected: expected))")
        case .stray(let symbol, let breath):
            print("\(t)   late breath from the target before: \(Describe.symbol(symbol, breath))")
        case .scored(let trial):
            print("\(t) \(AccuracyText.scored(trial))" + String(format: "  %.1f s", trial.seconds))
        case .finished:
            break
        }
    }

    func note(_ text: String, session: AccuracySession) { print("\(Describe.time(session.engine.now)) \(text)") }

    func frame(_ session: AccuracySession) {
        if let status, session.engine.now >= nextStatus {
            print("\(Describe.time(session.engine.now)) phone \(status)")
            nextStatus = session.engine.now + 10
        }
    }

    func finish() {}
}

private let bold = "\u{1B}[1m", dim = "\u{1B}[2m", red = "\u{1B}[31m", green = "\u{1B}[32m", yellow = "\u{1B}[33m",
            cyan = "\u{1B}[36m", reset = "\u{1B}[0m"

/// The live panel: target, cue, what's been read, and progress, redrawn in place.
@MainActor
final class PanelAccuracyDisplay: AccuracyDisplay {
    var status: String?
    private var title = ""
    private var log: [String] = []
    private var lastDraw = Date.distantPast
    private let timed: Bool
    private let quitHint: String

    init(timed: Bool, quitHint: String) {
        self.timed = timed
        self.quitHint = quitHint
    }

    func start(title: String) {
        self.title = title
        Terminal.enterAltScreen()
    }

    func show(_ event: AccuracyEvent, session: AccuracySession) {
        switch event {
        case .scored(let trial): log.append(AccuracyText.scored(trial))
        case .stray: log.append("a late breath from the target before (not scored)")
        case .warmedUp where !timed: log.append("noise level set; first target up")
        default: break
        }
        if log.count > 4 { log.removeFirst(log.count - 4) }
        draw(session)
    }

    func note(_ text: String, session: AccuracySession) {
        log.append(text)
        if log.count > 4 { log.removeFirst(log.count - 4) }
        draw(session)
    }

    func frame(_ session: AccuracySession) {
        guard Date().timeIntervalSince(lastDraw) >= 0.1 else { return }
        draw(session)
    }

    func finish() { Terminal.restore() }

    private func draw(_ session: AccuracySession) {
        lastDraw = Date()
        let engine = session.engine
        let detector = engine.pipeline.detector
        var lines = ["\(bold)BreathTalk accuracy\(reset) · \(title)\(dim)   \(quitHint)\(reset)"]
        if let status { lines.append("phone    \(status)") }
        if !timed {
            if engine.pipeline.quality.lastBeatTime != nil {
                let quality = engine.pipeline.quality.level(at: engine.now)
                let color = quality == .bad ? red : quality == .fair ? yellow : green
                let source = engine.pipeline.activeSignal?.rawValue ?? "–"
                let hr = (engine.pipeline.heartRate.map { String(format: "%.0f bpm", $0) } ?? "–") + " from \(source)"
                let sigma = detector.sigma.map { String(format: " · noise σ %.1f bpm", $0) } ?? ""
                lines.append("signal   \(color)\(quality.rawValue)\(reset) · heart rate \(hr)\(sigma)")
                lines.append("trace    " + PanelDisplay.sparkline(detector, width: 60, colors: (red, yellow, dim, reset)))
            } else {
                lines.append("signal   \(dim)waiting for heartbeats: open the Bridge app, pair the band, tap Start\(reset)")
            }
        }

        let done = session.trials.count
        let total = session.deck.count
        let correct = session.trials.filter(\.correct).count
        let width = 20
        let filled = total > 0 ? width * done / total : 0
        let bar = String(repeating: "█", count: filled) + String(repeating: "░", count: width - filled)
        let left = Int((AccuracyText.remainingSeconds(session) / 60).rounded(.up))
        lines.append("progress \(done)/\(total) \(bar)  correct \(correct)/\(done)" + (session.isFinished ? "" : " · ~\(left) min left"))
        lines.append("")
        if let target = session.current {
            lines.append("TARGET   \(bold)\(cyan)\(AccuracyText.target(target))\(reset)")
        } else {
            lines.append("TARGET   \(dim)–\(reset)")
        }
        let cue = session.cue()
        let cueColor = if case .forming = cue { yellow } else if case .closing = cue { green } else { bold }
        lines.append("cue      \(cueColor)\(AccuracyText.cue(cue, timed: timed))\(reset)")
        lines.append("got      " + (session.breaths.isEmpty ? "\(dim)…\(reset)" : session.breaths.map(AccuracyText.mark).joined(separator: "  ")))
        lines.append("")
        lines.append(dim + (timed ? "hold space for each inhale; a short gap, then the next target comes up"
            : "wait for the ✓ before the next breath: a breath shows a few seconds after you take it") + reset)
        lines += log.reversed().map { "\(dim)\($0)\(reset)" }
        Terminal.write("\u{1B}[H" + lines.map { $0 + "\u{1B}[K" }.joined(separator: "\n") + "\u{1B}[J")
    }
}
