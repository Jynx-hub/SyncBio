import Foundation

/// Saves accuracy runs as JSON, one file per run, and rebuilds `summary.md` from every run in the folder. The default
/// folder is `sessions/accuracy`, which git ignores.
public enum AccuracyStore {
    public static let summaryName = "summary.md"
    public static let baselinePrefix = "sim-baseline-"

    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// `ryan-20261205-142233.json`: the name as letters, digits, `-` and `_`, then the local time.
    public static func fileName(person: String, date: Date) -> String {
        let name = safeName(person)
        // A run must never look like a baseline file, or loading would skip it.
        return "\(name.hasPrefix(baselinePrefix) ? "run-" + name : name)-\(stamp(date)).json"
    }

    public static func safeName(_ person: String) -> String {
        let kept = person.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" || $0 == "_" }
        let name = String(String.UnicodeScalarView(kept))
        return name.isEmpty ? "anon" : name
    }

    static func stamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }

    @discardableResult
    public static func save(_ report: AccuracyReport, in directory: URL) throws -> URL {
        try write(report, to: directory.appendingPathComponent(fileName(person: report.person, date: report.date)))
    }

    @discardableResult
    static func write<T: Encodable>(_ value: T, to url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(value).write(to: url, options: .atomic)
        return url
    }

    /// Every saved run in the folder, oldest first. Files that don't parse, or come from a newer version, are skipped
    /// and named in `skipped`.
    public static func loadAll(in directory: URL) -> (reports: [AccuracyReport], skipped: [String]) {
        var reports: [AccuracyReport] = []
        var skipped: [String] = []
        for url in jsonFiles(in: directory) where !url.lastPathComponent.hasPrefix(baselinePrefix) {
            guard let data = try? Data(contentsOf: url), let report = try? decoder.decode(AccuracyReport.self, from: data),
                  report.version <= AccuracyReport.currentVersion else {
                skipped.append(url.lastPathComponent)
                continue
            }
            reports.append(report)
        }
        return (reports.sorted { $0.date < $1.date }, skipped)
    }

    /// `sim-baseline-auto-20261205-142233.json`.
    @discardableResult
    public static func save(_ baseline: AccuracyBaselineReport, in directory: URL) throws -> URL {
        try write(baseline, to: directory.appendingPathComponent("\(baselinePrefix)\(safeName(baseline.signal))-\(stamp(baseline.date)).json"))
    }

    /// The newest saved baseline for each simulated signal.
    public static func latestBaselines(in directory: URL) -> [AccuracyBaselineReport] {
        var latest: [String: AccuracyBaselineReport] = [:]
        for url in jsonFiles(in: directory) where url.lastPathComponent.hasPrefix(baselinePrefix) {
            guard let data = try? Data(contentsOf: url),
                  let baseline = try? decoder.decode(AccuracyBaselineReport.self, from: data) else { continue }
            if baseline.date >= latest[baseline.signal]?.date ?? .distantPast { latest[baseline.signal] = baseline }
        }
        return latest.values.sorted { $0.signal < $1.signal }
    }

    static func jsonFiles(in directory: URL) -> [URL] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasSuffix(".json") }.sorted().map { directory.appendingPathComponent($0) }
    }

    /// Rewrites `summary.md` from every run in the folder (rebuilt, never appended, so parallel runs can't interleave).
    @discardableResult
    public static func writeSummary(in directory: URL) throws -> (url: URL, skipped: [String]) {
        let (reports, skipped) = loadAll(in: directory)
        let url = directory.appendingPathComponent(summaryName)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(AccuracySummary.markdown(reports, baselines: latestBaselines(in: directory)).utf8).write(to: url, options: .atomic)
        return (url, skipped)
    }
}

/// The team table: one row per run, and the pooled live number for the pitch.
public enum AccuracySummary {
    public struct Team: Sendable, Equatable {
        public var correct: Int
        public var total: Int
        public var people: Int
        public var runs: Int
        public var percent: Double { total > 0 ? 100 * Double(correct) / Double(total) : 0 }
    }

    /// Every complete live run pooled: total targets right over total prompted. Sim, spacebar and stopped runs stay out.
    public static func team(_ reports: [AccuracyReport]) -> Team? {
        let live = reports.filter { $0.source == .live && $0.complete }
        guard !live.isEmpty else { return nil }
        return Team(correct: live.reduce(0) { $0 + $1.summary.correct }, total: live.reduce(0) { $0 + $1.summary.total },
                    people: Set(live.map { $0.person.lowercased() }).count, runs: live.count)
    }

    public static func teamLine(_ team: Team) -> String {
        String(format: "Team (live): %.0f%% (%d/%d prompted symbols) across %d %@, %d run%@", team.percent, team.correct, team.total,
               team.people, (team.people == 1 ? "person" : "people") as NSString, team.runs, (team.runs == 1 ? "" : "s") as NSString)
    }

    public static func markdown(_ reports: [AccuracyReport], baselines: [AccuracyBaselineReport] = []) -> String {
        var lines = ["# BreathTalk accuracy", ""]
        if let team = team(reports) {
            lines.append("**\(teamLine(team))**")
        } else {
            lines.append("No complete live runs yet. Run `breathtalk accuracy --name <you>` with the band.")
        }
        lines += ["", "Prompted symbols: each target is prompted on its own, so this measures dot/dash and letter recognition,",
                  "not where free spelling splits letters.", ""]
        lines.append("| person | date | source | signal | n | % correct | symbol % | s/target | s/board pick | top confusions |")
        lines.append("|---|---|---|---|---|---|---|---|---|---|")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        for report in reports {
            let s = report.summary
            let signal = report.activeSignal.map { $0 == report.signal ? $0 : "\(report.signal)→\($0)" } ?? report.signal
            let n = report.complete ? "\(s.total)" : "\(s.total)/\(report.count) (stopped)"
            let cells = [
                report.person.replacingOccurrences(of: "|", with: "/"),
                formatter.string(from: report.date),
                report.source.rawValue + (report.noise.map { String(format: " (noise %.1f)", $0) } ?? ""),
                signal,
                n,
                String(format: "%.0f%% (%d/%d)", s.percent, s.correct, s.total),
                String(format: "%.0f%%", s.symbolAccuracy),
                seconds(s.medianSecondsPerTarget),
                seconds(s.secondsPerBoardPick),
                s.topConfusions().joined(separator: ", "),
            ]
            lines.append("| " + cells.joined(separator: " | ") + " |")
        }
        for baseline in baselines {
            lines += ["", "## Simulator baseline (\(baseline.signal), \(baseline.seeds) simulated people of \(baseline.count) per cell, "
                      + formatter.string(from: baseline.date) + ")", ""]
            lines += baselineTable(baseline).map { "    " + $0 }
            if let typical = baseline.typical {
                lines += ["", String(format: "Typical noise (%.1f, %.0f%% missed beats): %.0f%% correct.", typical.noise,
                                     typical.missed * 100, typical.summary.percent)]
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The baseline as a fixed-width table, for the terminal and the summary.
    public static func baselineTable(_ baseline: AccuracyBaselineReport) -> [String] {
        var rows = ["noise  missed  % correct  symbol %  dot→dash  dash→dot  missed  extra  s/target  min/run"]
        for cell in baseline.cells {
            let s = cell.summary
            // `String(format:)` ignores widths on %@, so the one text column is padded by hand.
            let perTarget = seconds(s.medianSecondsPerTarget)
            let padded = String(repeating: " ", count: max(0, 8 - perTarget.count)) + perTarget
            rows.append(String(format: "%5.1f  %5.0f%%  %8.0f%%  %7.0f%%  %8d  %8d  %6d  %5d  ", cell.noise, cell.missed * 100,
                               s.percent, s.symbolAccuracy, s.dotAsDash, s.dashAsDot, s.missedBreaths, s.extraBreaths)
                        + padded + String(format: "  %7.1f", cell.secondsPerRun / 60))
        }
        return rows
    }

    static func seconds(_ value: Double?) -> String {
        value.map { String(format: "%.1f", $0) } ?? "–"
    }
}
