import Foundation

/// Reads beat-to-beat intervals (and SNR, PPG when present) from a raw sensor CSV.
///
/// Header-driven, because the exact raw export layout isn't documented: the time column is `ts(ns)` (the SDK's device
/// export), `timestamp_ms`, or any `timestamp`/`ts`/`time` column with the unit guessed from its size; the interval
/// column is the first whose name contains `bbi` or `ibi`. Blank and `--` cells are skipped.
public enum RawExportParser {
    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case empty
        case noTimeColumn([String])
        case noIntervalColumn([String])
        case noRows

        public var description: String {
            switch self {
            case .empty: "the file is empty"
            case .noTimeColumn(let h): "no time column (want ts(ns), timestamp_ms or timestamp) in: \(h.joined(separator: ", "))"
            case .noIntervalColumn(let h): "no beat-interval column (name containing bbi or ibi) in: \(h.joined(separator: ", "))"
            case .noRows: "no rows with both a time and a beat interval"
            }
        }
    }

    public static func parse(_ csv: String, intervalColumn: String? = nil) throws -> [SensorSample] {
        // Spreadsheet exports often start with a byte-order mark, which would hide the first column's name.
        let text = csv.hasPrefix("\u{FEFF}") ? String(csv.dropFirst()) : csv
        var lines = text.split(whereSeparator: \.isNewline).map(String.init).makeIterator()
        guard let headerLine = lines.next() else { throw ParseError.empty }
        let header = splitRow(headerLine).map { $0.trimmingCharacters(in: .whitespaces) }
        let lower = header.map { $0.lowercased() }

        guard let (timeIndex, timeUnit) = timeColumn(lower) else { throw ParseError.noTimeColumn(header) }
        let intervalIndex: Int? = if let intervalColumn {
            lower.firstIndex(of: intervalColumn.lowercased())
        } else {
            lower.firstIndex { ($0.contains("bbi") || $0.contains("ibi")) && !isFlag($0) }
        }
        guard let intervalIndex else { throw ParseError.noIntervalColumn(header) }
        let snrIndex = lower.firstIndex { $0.contains("snr") }
        let ppgIndex = lower.firstIndex { $0.contains("ppg") && !isFlag($0) }

        var rows: [(time: Double, exact: Int64?, ms: Double?, snr: Double?, ppg: Double?)] = []
        while let line = lines.next() {
            let cells = splitRow(line)
            guard let rawTime = number(cells, timeIndex) else { continue }
            // Nanosecond epochs overflow a Double's precision; keep integers exact and subtract before scaling.
            let exact = Int64(cells[timeIndex].trimmingCharacters(in: .whitespaces))
            rows.append((rawTime, exact, number(cells, intervalIndex), snrIndex.flatMap { number(cells, $0) },
                         ppgIndex.flatMap { number(cells, $0) }))
        }
        let intervals = rows.compactMap(\.ms)
        guard !intervals.isEmpty, let first = rows.first else { throw ParseError.noRows }
        // Intervals given in seconds (all under 3) are converted to milliseconds.
        let msScale = (RobustStats.median(intervals) ?? 1000) < 3 ? 1000.0 : 1.0
        let scale = timeUnit ?? guessUnit(rows.compactMap { row in row.ms.map { (row.time, $0 * msScale) } })

        var out: [SensorSample] = []
        for row in rows {
            let offset = if let a = row.exact, let b = first.exact { Double(a - b) } else { row.time - first.time }
            let t = offset * scale
            if let ms = row.ms { out.append(.bbi(time: t, ms: ms * msScale)) }
            if let snr = row.snr { out.append(.snr(time: t, db: snr)) }
            if let ppg = row.ppg { out.append(.ppg(time: t, value: ppg)) }
        }
        return out.sorted { $0.time < $1.time }
    }

    /// Index of the time column and its unit in seconds (nil when the unit has to be guessed).
    private static func timeColumn(_ lower: [String]) -> (Int, Double?)? {
        let known: [(String, Double)] = [("ts(ns)", 1e-9), ("timestamp_ns", 1e-9), ("ts_ns", 1e-9),
                                         ("timestamp_ms", 1e-3), ("ts(ms)", 1e-3), ("ts_ms", 1e-3)]
        for (name, unit) in known {
            if let i = lower.firstIndex(of: name) { return (i, unit) }
        }
        for name in ["timestamp", "ts", "time", "t"] {
            if let i = lower.firstIndex(of: name) { return (i, nil) }
        }
        return nil
    }

    /// The unit (seconds per tick) that puts consecutive beats about one beat interval apart. Judged from spacing,
    /// not size, so a column counting milliseconds from zero isn't mistaken for seconds.
    private static func guessUnit(_ beats: [(time: Double, ms: Double)]) -> Double {
        let units = [1, 1e-3, 1e-6, 1e-9]
        let spacings = zip(beats, beats.dropFirst()).map { $1.time - $0.time }.filter { $0 > 0 }
        guard let spacing = RobustStats.median(spacings), let interval = RobustStats.median(beats.map(\.ms)) else {
            // One beat: fall back to the size of an epoch timestamp.
            let typical = beats.first.map { abs($0.time) } ?? 0
            return typical > 1e17 ? 1e-9 : typical > 1e14 ? 1e-6 : typical > 1e11 ? 1e-3 : 1
        }
        let seconds = interval / 1000
        return units.min { abs(log(spacing * $0 / seconds)) < abs(log(spacing * $1 / seconds)) } ?? 1
    }

    private static func isFlag(_ name: String) -> Bool {
        ["valid", "flag", "quality", "conf"].contains { name.contains($0) }
    }

    private static func number(_ cells: [String], _ index: Int) -> Double? {
        guard index < cells.count else { return nil }
        let cell = cells[index].trimmingCharacters(in: .whitespaces)
        guard !cell.isEmpty, cell != "--", let value = Double(cell), value.isFinite else { return nil }
        return value
    }

    /// Splits one CSV row, honouring double quotes.
    static func splitRow(_ line: String) -> [String] {
        var cells: [String] = []
        var cell = ""
        var quoted = false
        var chars = line.makeIterator()
        while let c = chars.next() {
            if c == "\"" {
                quoted.toggle()
            } else if c == ",", !quoted {
                cells.append(cell)
                cell = ""
            } else {
                cell.append(c)
            }
        }
        cells.append(cell)
        return cells
    }
}

/// Replays a parsed export through the engine, as if it were live.
public struct ReplaySource: SignalSource {
    public let name: String
    public let samples: [SensorSample]
    public var speed: Double?
    public var tickInterval = 0.1
    /// Quiet time added after the last sample so the last word gap passes.
    public var tail = 15.0

    public init(name: String, samples: [SensorSample], speed: Double? = nil) {
        self.name = name
        self.samples = samples
        self.speed = speed
    }

    public var label: String { "replay \(name)" }

    public func allEvents() -> [SourceEvent] {
        Playback.merge(samples, tickInterval: tickInterval, until: (samples.last?.time ?? 0) + tail)
    }

    public func events() -> AsyncStream<SourceEvent> {
        Playback.stream(allEvents(), speed: speed)
    }
}
