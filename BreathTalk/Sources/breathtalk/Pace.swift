import Foundation
import BreathCore
import BreathLink

/// `breathtalk pace`: about 3.7 minutes of breathing to cues on the live band, every cue written into the session
/// recording, then the recording scored (`pace-report`): which band signal follows the breath closely and fast enough to
/// steer the Word Waves ball by.
enum PaceCommand {
    @MainActor
    static func live(_ options: inout Options) async throws {
        if options.flag("no-record") { throw CLIError("pace scores its recording; drop --no-record") }
        let source = try LiveCommands.liveSource(&options)
        let speak = options.flag("speak")
        let plain = options.flag("plain") || !Terminal.isInteractive
        try options.checkAllUsed()

        let schedule = PaceSchedule.standard
        let speaker: Speaker = speak ? AVSpeaker() : RecordingSpeaker()
        let display = PaceDisplay(schedule: schedule, plain: plain)
        LiveCommands.quitOnQ { source.stop() }
        display.start()

        var now = 0.0
        var startAt: Double?
        var shown = -1
        var finished = false
        // Read while the run is on: stopping the source lets go of its recorder.
        var recording: URL?
        for await event in source.events() {
            if recording == nil { recording = source.recordingURL }
            switch event {
            case .tick(let time): now = time
            // The schedule starts 2 s after the band's first sample reaches the Mac (the first ~5 s of stamps teach the
            // clock their unit, so samples start a little after streaming does).
            case .sample: if startAt == nil { startAt = now + 2 }
            default: break
            }
            for notice in source.takeNotices() { display.log(notice, at: now) }
            guard let start = startAt, now >= start else {
                display.draw(status: source.statusLine, cue: nil, elapsed: nil, starting: startAt.map { $0 - now })
                continue
            }
            guard let (index, cueStart) = schedule.cue(at: now - start) else {
                source.mark(EventNote(name: SessionLog.paceEndNote))
                finished = true
                break
            }
            if index != shown {
                shown = index
                let cue = schedule.cues[index]
                source.mark(EventNote(name: SessionLog.paceNote, detail: cue.text))
                if index == 0 { source.cueStart() }
                speaker.speak(cue.spoken)
                display.log("cue: \(cue.prompt) (\(Int(cue.seconds)) s)", at: now)
            }
            display.draw(status: source.statusLine, cue: (index, now - start - cueStart), elapsed: now - start, starting: nil)
        }
        source.stop()
        await speaker.waitUntilDone()
        display.finish()
        Terminal.restore()
        if let failure = source.failure { FileHandle.standardError.write(Data("breathtalk: \(failure)\n".utf8)) }
        guard let url = recording else { return }
        print("session recorded to \(url.path)")
        if !finished { print("stopped before the end; scoring what was recorded") }
        try report(path: url.path, csv: nil)
    }

    /// `breathtalk pace-report <file>`: every band signal against the cues of a recorded `pace` run.
    static func report(path: String, csv: String?) throws {
        let url = URL(fileURLWithPath: path)
        let records = try SessionLog.read(try String(contentsOf: url, encoding: .utf8))
        let timeline = SessionLog.paceTimeline(records)
        guard !timeline.entries.isEmpty else {
            throw CLIError("\(url.lastPathComponent) has no pace cues; record one with breathtalk pace")
        }
        let samples = SessionLog.events(records, tail: 0).compactMap { if case .sample(let s) = $0 { s } else { nil } }
        guard let report = PaceReport.make(samples: samples, timeline: timeline) else {
            throw CLIError("\(url.lastPathComponent): the cues never got past the opening rest")
        }
        print(summary(report, name: url.lastPathComponent), terminator: "")
        print(fusionCheck(report, records: records))
        if let csv {
            try table(report).write(toFile: csv, atomically: true, encoding: .utf8)
            print("wrote \(csv)")
        }
    }

    /// The fused row's channel shares, and its breathing rate against the band's own (`rr`), a slow sanity check.
    static func fusionCheck(_ report: PaceReport, records: [SessionLog.Record]) -> String {
        var lines = ["", report.fusion.map { "\($0)" } ?? "fusion: no points"]
        let rates = records.compactMap { if case .rr(_, let perMinute) = $0.message { Double(perMinute) } else { nil } }
        let fused = report.rows.last { $0.name == "fused" }
        let timeline = report.timeline
        let fusedRate = fused.flatMap { row in
            timeline.pacedStart.flatMap { from in timeline.end.flatMap { BreathSignals.breathsPerMinute(row.series, from: from, to: $0) } }
        }
        let band = RobustStats.median(rates).map { String(format: "%.0f", $0) } ?? "–"
        let ours = fusedRate.map { String(format: "%.1f", $0) } ?? "–"
        lines.append("breathing rate: band rr median \(band)/min (\(rates.count) readings), fused trace \(ours)/min")
        return lines.joined(separator: "\n")
    }

    static func summary(_ report: PaceReport, name: String) -> String {
        let timeline = report.timeline
        let paced = (timeline.end ?? 0) - (timeline.pacedStart ?? 0)
        var lines = ["\(name) · \(timeline.entries.count) cues · \(Int(paced.rounded())) s paced", ""]
        lines.append(pad("signal", 28) + pad("data", 6) + pad("follows", 9) + pad("lag", 7) + pad("hold", 7) + pad("half", 7) + "verdict")
        for row in report.rows {
            var line = pad(row.name, 28) + pad(percent(row.coverage), 6)
            if let fit = row.fit {
                line += pad(String(format: "%+.2f", fit.r), 9) + pad(String(format: "%.1f s", fit.lag), 7)
                // Read through a fit that barely matches, a hold means nothing.
                let reads = abs(fit.r) >= 0.3
                line += pad(reads ? fit.holdKept.map { percent($0) } ?? "–" : "–", 7)
                line += pad(reads ? fit.halfReads.map { percent($0) } ?? "–" : "–", 7)
            } else {
                line += pad("–", 9) + pad("–", 7) + pad("–", 7) + pad("–", 7)
            }
            lines.append(line + row.verdict)
        }
        lines += [
            "",
            "follows: correlation with the lung volume the cues asked for (±1 is perfect; minus means it moves the other way)",
            "lag: how far it trails the cues, your reaction to each cue included (the shared smoothing is taken out)",
            "hold: how much of a held full breath it still reads late in the hold (100% = it stays up like the lungs do)",
            "half: what a held half breath reads as (50% = halfway reads as halfway)",
            "",
        ]
        let decision = switch report.decision {
        case .endPosition(let name):
            "→ steer by \(name): it follows fast and stays up through a hold, so the lane is where the ball ends"
        case .latePeak(let name):
            "→ steer by \(name): it follows fast but sinks during a hold, so the lane is the highest point late in the ride"
        case .borderline(let name):
            "→ borderline: \(name) follows best, but not closely or quickly enough to promise steering; look at it together"
        case .stop:
            "→ stop: no band signal follows the breath well enough to steer by"
        }
        lines.append(decision)
        return lines.joined(separator: "\n") + "\n"
    }

    /// The cues' lung volume and every conditioned signal on one grid, for plotting.
    static func table(_ report: PaceReport) -> String {
        guard let series = report.rows.first?.series else { return "" }
        var lines = [(["t", "cue volume"] + report.rows.map(\.name)).joined(separator: ",")]
        for i in series.values.indices {
            let t = series.time(i)
            let volume = report.timeline.volume(at: t).map { String(format: "%.3f", $0) } ?? ""
            let values = report.rows.map { row in row.series.values.indices.contains(i) ? row.series.values[i].map { String(format: "%.4f", $0) } ?? "" : "" }
            lines.append(([String(format: "%.1f", t), volume] + values).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text + " " : text + String(repeating: " ", count: width - text.count)
    }

    private static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
}

/// The pace panel: the cue now, big, with a bar running out, the next cue, and the phone's line.
@MainActor
final class PaceDisplay {
    private let schedule: PaceSchedule
    private let plain: Bool
    private var log: [String] = []
    private var lastDraw = Date.distantPast

    init(schedule: PaceSchedule, plain: Bool) {
        self.schedule = schedule
        self.plain = plain
    }

    func start() {
        if plain {
            print("BreathTalk · pace: breathe with the cues for \(Int(schedule.duration.rounded())) s once the band streams")
        } else {
            Terminal.enterAltScreen()
        }
    }

    func log(_ text: String, at time: Double) {
        if plain {
            print("\(Describe.time(time)) \(text)")
        } else {
            log.append(text)
            if log.count > 5 { log.removeFirst(log.count - 5) }
        }
    }

    /// `cue` is the cue running and how far into it; `starting` the seconds until the schedule starts, once the band
    /// is streaming.
    func draw(status: String, cue: (index: Int, into: Double)?, elapsed: Double?, starting: Double?) {
        guard !plain, Date().timeIntervalSince(lastDraw) >= 0.05 else { return }
        lastDraw = Date()
        let bold = "\u{1B}[1m", dim = "\u{1B}[2m", green = "\u{1B}[32m", cyan = "\u{1B}[36m", yellow = "\u{1B}[33m",
            reset = "\u{1B}[0m"
        var lines = ["\(bold)BreathTalk\(reset) · pace\(dim)   breathe with the cues · q quits (what's recorded is still scored)\(reset)",
                     "phone   \(status)", ""]
        if let cue {
            let current = schedule.cues[cue.index]
            let left = max(0, current.seconds - cue.into)
            let width = 40
            let filled = Int((Double(width) * min(1, cue.into / current.seconds)).rounded())
            let color = current.kind == .inhale ? cyan : current.kind == .hold ? yellow : green
            lines.append("        \(bold)\(color)\(Self.spaced(current.prompt.uppercased()))\(reset)")
            lines.append("        \(color)" + String(repeating: "█", count: filled) + "\(dim)" + String(repeating: "░", count: width - filled)
                         + "\(reset)  " + String(format: "%.1f s", left))
            if cue.index + 1 < schedule.cues.count {
                let next = schedule.cues[cue.index + 1]
                lines.append("        \(dim)next: \(next.prompt.lowercased()) · \(Int(next.seconds)) s\(reset)")
            } else {
                lines.append("        \(dim)last one\(reset)")
            }
            lines.append("")
            let total = schedule.duration
            lines.append("        step \(cue.index + 1) of \(schedule.cues.count) · " + Self.clock(elapsed ?? 0) + " of " + Self.clock(total))
        } else if let starting {
            lines.append("        \(bold)Starting in \(Int(max(0, starting).rounded(.up))) s\(reset): breathe normally")
        } else {
            lines.append("        \(dim)waiting for the band: open the Bridge app, connect the band, tap Start streaming\(reset)")
        }
        lines.append("")
        lines += log.reversed().map { "\(dim)\($0)\(reset)" }
        Terminal.write("\u{1B}[H" + lines.map { $0 + "\u{1B}[K" }.joined(separator: "\n") + "\u{1B}[J")
    }

    func finish() {}

    /// "B R E A T H E   I N", so the cue reads from across the room.
    private static func spaced(_ text: String) -> String {
        text.map { $0 == " " ? "  " : String($0) }.joined(separator: " ")
    }

    private static func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
