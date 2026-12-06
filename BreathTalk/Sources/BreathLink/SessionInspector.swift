import Foundation
import BreathCore

/// What a recorded live session says about the band's streams: how much of each arrived, where it stopped, and what
/// else happened around each stop (`breathtalk inspect`).
public struct SessionReport: Sendable {
    /// Something that happened: a band-status change, a phone link, or a note from the phone.
    public struct Event: Sendable, Equatable {
        /// Session time. A phone event note carrying its own time (`event … t=<ms>`) is placed by that, since notes sent
        /// while the app was in the background arrive late.
        public var at: Double
        public var text: String
    }

    public struct Gap: Sendable, Equatable {
        /// Arrival of the last sample before the gap.
        public var start: Double
        public var length: Double
        /// Events within `nearbySeconds` of the gap.
        public var nearby: [Event]

        public var end: Double { start + length }
    }

    public struct Stream: Sendable {
        public var name: String
        public var count: Int
        public var first: Double?
        public var last: Double?
        /// Median time between arrivals.
        public var medianSpacing: Double?
        /// A gap is longer than the larger of the inspect gap (1 s) and 2.5 × the median spacing, so a 1/s stream isn't
        /// all gaps.
        public var gapThreshold: Double
        public var gaps: [Gap]
        /// Share of the streaming time this stream was arriving (no gap), 0…1; nil if there was no streaming time.
        public var coverage: Double?
        /// Samples carrying the same band stamp as the one before.
        public var duplicateStamps: Int

        /// Samples a second over the stream's own span.
        public var rate: Double? {
            guard let first, let last, last > first else { return nil }
            return Double(count) / (last - first)
        }
    }

    public var duration: Double
    /// When the phone said a recording was running (from `status`), or the whole session if it never said.
    public var streamingWindows: [ClosedRange<Double>]
    public var streams: [Stream]
    public var snrReadings: Int
    /// SNR readings of 255, which the band sends when it has no reading.
    public var snrSentinels: Int
    public var snrMedian: Double?
    public var batteryFirst: Int?
    public var batteryLast: Int?
    public var batteryMin: Int?
    /// Times the phone linked (`hello`).
    public var links: Int
    public var events: [Event]

    public var streamingSeconds: Double { streamingWindows.reduce(0) { $0 + $1.upperBound - $1.lowerBound } }

    public func stream(_ name: String) -> Stream? { streams.first { $0.name == name } }
}

public enum SessionInspector {
    public static let streamNames = ["bbi", "hr", "rr", "ppg", "snr"]
    public static let snrSentinel = SNRReading.unknown

    public static func report(_ records: [SessionLog.Record], gap: Double = 1, nearbySeconds: Double = 3) -> SessionReport {
        let start = records.first?.at ?? 0
        let end = records.last?.at ?? 0
        let events = Self.events(records)
        let windows = streamingWindows(records, end: end)

        var arrivals: [String: [Double]] = [:]
        var stamps: [String: [Int64]] = [:]
        var snr: [Double] = []
        var battery: [Int] = []
        var links = 0
        for record in records {
            let sample: (String, Int64)?
            switch record.message {
            case .bbi(let t, _): sample = ("bbi", t)
            case .hr(let t, _): sample = ("hr", t)
            case .rr(let t, _): sample = ("rr", t)
            case .ppg(let t, _): sample = ("ppg", t)
            case .snr(let t, let db):
                sample = ("snr", t)
                snr.append(db)
            case .status(let status):
                sample = nil
                if let level = status.battery { battery.append(level) }
            case .hello:
                sample = nil
                links += 1
            default:
                sample = nil
            }
            if let (name, t) = sample {
                arrivals[name, default: []].append(record.at)
                stamps[name, default: []].append(t)
            }
        }

        let streams = streamNames.map { name -> SessionReport.Stream in
            let times = arrivals[name] ?? []
            let spacings = zip(times, times.dropFirst()).map { $1 - $0 }
            let median = RobustStats.median(spacings)
            let threshold = max(gap, 2.5 * (median ?? 0))
            let gaps = zip(times, times.dropFirst()).compactMap { a, b -> SessionReport.Gap? in
                guard b - a > threshold else { return nil }
                let nearby = events.filter { $0.at >= a - nearbySeconds && $0.at <= b + nearbySeconds }
                return SessionReport.Gap(start: a, length: b - a, nearby: nearby)
            }
            let s = stamps[name] ?? []
            return SessionReport.Stream(
                name: name, count: times.count, first: times.first, last: times.last, medianSpacing: median,
                gapThreshold: threshold, gaps: gaps,
                coverage: coverage(times, windows: windows, threshold: threshold),
                duplicateStamps: zip(s, s.dropFirst()).filter { $0 == $1 }.count)
        }

        let real = snr.filter { $0 < snrSentinel }
        return SessionReport(
            duration: end - start, streamingWindows: windows, streams: streams,
            snrReadings: snr.count, snrSentinels: snr.count - real.count, snrMedian: RobustStats.median(real),
            batteryFirst: battery.first, batteryLast: battery.last, batteryMin: battery.min(),
            links: links, events: events)
    }

    /// Band-status changes, links and phone notes, in time order.
    static func events(_ records: [SessionLog.Record]) -> [SessionReport.Event] {
        // Phone time → session time: the fastest delivery of any timed note, the same idea as `BandClock`.
        let timed = records.compactMap { record -> (at: Double, phone: Double)? in
            guard case .note(let text) = record.message, let note = EventNote(text), let ms = note.phoneMs else { return nil }
            return (record.at, Double(ms) / 1000)
        }
        let offset = timed.map { $0.at - $0.phone }.min()

        var out: [SessionReport.Event] = []
        var previous: BandStatus?
        for record in records {
            switch record.message {
            case .hello(let device, _, _):
                out.append(.init(at: record.at, text: "phone linked (\(device))"))
            case .status(let status):
                defer { previous = status }
                guard let before = previous else {
                    out.append(.init(at: record.at, text: "band \(status.band)\(status.streaming ? ", streaming" : "")"))
                    continue
                }
                if status.band != before.band { out.append(.init(at: record.at, text: "band \(before.band) → \(status.band)")) }
                if status.streaming != before.streaming {
                    out.append(.init(at: record.at, text: status.streaming ? "streaming started" : "streaming stopped"))
                }
                if status.worn != before.worn {
                    out.append(.init(at: record.at, text: "worn \(describe(before.worn)) → \(describe(status.worn))"))
                }
                if status.signedIn != before.signedIn {
                    out.append(.init(at: record.at, text: status.signedIn ? "signed in" : "signed out"))
                }
            case .note(let text):
                if let note = EventNote(text), let ms = note.phoneMs, let offset {
                    out.append(.init(at: min(record.at, Double(ms) / 1000 + offset), text: note.display))
                } else if let note = EventNote(text) {
                    out.append(.init(at: record.at, text: note.display))
                } else {
                    out.append(.init(at: record.at, text: "note: \(text)"))
                }
            default:
                break
            }
        }
        return out.sorted { $0.at < $1.at }
    }

    private static func describe(_ worn: Bool?) -> String {
        worn.map { $0 ? "yes" : "no" } ?? "unknown"
    }

    private static func streamingWindows(_ records: [SessionLog.Record], end: Double) -> [ClosedRange<Double>] {
        var windows: [ClosedRange<Double>] = []
        var openedAt: Double?
        for record in records {
            guard case .status(let status) = record.message else { continue }
            if status.streaming, openedAt == nil { openedAt = record.at }
            if !status.streaming, let opened = openedAt {
                windows.append(opened...record.at)
                openedAt = nil
            }
        }
        if let opened = openedAt { windows.append(opened...max(opened, end)) }
        if windows.isEmpty, let first = records.first?.at { windows = [first...max(first, end)] }
        return windows
    }

    /// Share of the windows with a sample no further than `threshold` away on either side.
    private static func coverage(_ times: [Double], windows: [ClosedRange<Double>], threshold: Double) -> Double? {
        let total = windows.reduce(0) { $0 + $1.upperBound - $1.lowerBound }
        guard total > 0 else { return nil }
        var missing = 0.0
        for window in windows {
            let inside = times.filter { window.contains($0) }
            let edges = [window.lowerBound] + inside + [window.upperBound]
            for (a, b) in zip(edges, edges.dropFirst()) where b - a > threshold { missing += b - a }
        }
        return max(0, 1 - missing / total)
    }
}

/// A phone event in a note: `event <name>[ t=<phone epoch ms>][ <detail>]`. The Bridge sends these for band
/// connections, app foreground/background and recordings, and the Mac for link drops.
public struct EventNote: Sendable, Equatable {
    public var name: String
    public var phoneMs: Int64?
    public var detail: String?

    public init(name: String, phoneMs: Int64? = nil, detail: String? = nil) {
        self.name = name
        self.phoneMs = phoneMs
        self.detail = detail
    }

    public init?(_ text: String) {
        var words = text.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard words.count >= 2, words[0] == "event" else { return nil }
        name = words[1]
        words.removeFirst(2)
        if let first = words.first, first.hasPrefix("t="), let ms = Int64(first.dropFirst(2)) {
            phoneMs = ms
            words.removeFirst()
        }
        detail = words.isEmpty ? nil : words.joined(separator: " ")
    }

    /// The note's text, as sent.
    public var text: String {
        var parts = ["event", name]
        if let phoneMs { parts.append("t=\(phoneMs)") }
        if let detail { parts.append(detail) }
        return parts.joined(separator: " ")
    }

    var display: String { name + (detail.map { " " + $0 } ?? "") }
}

extension SessionReport {
    /// One screen: the streams, their gaps with the events around them, and the events while streaming.
    public func summary(name: String, maxGaps: Int = 20, maxEvents: Int = 14) -> String {
        let report = self
        var out = ""
        func line(_ text: String = "") { out += text + "\n" }
        func s(_ value: Double?) -> String { value.map { String(format: "%.1f", $0) } ?? "–" }

        let windows = report.streamingWindows.map { "\(s($0.lowerBound))–\(s($0.upperBound)) s" }.joined(separator: ", ")
        line("\(name) · \(s(report.duration)) s · streaming \(windows) (\(s(report.streamingSeconds)) s)")
        var facts: [String] = []
        if let first = report.batteryFirst, let last = report.batteryLast, let low = report.batteryMin {
            facts.append("battery \(first)% → \(last)% (min \(low)%)\(low < 30 ? " LOW" : "")")
        }
        facts.append("phone links \(report.links)")
        if report.snrReadings > 0 {
            facts.append("SNR \(report.snrSentinels)/\(report.snrReadings) readings are 255 (no reading)"
                         + (report.snrMedian.map { String(format: ", real median %.1f dB", $0) } ?? ""))
        }
        line(facts.joined(separator: " · "))
        line()
        line("stream   count  rate/s  spacing   gaps  longest  coverage  dup stamps")
        for stream in report.streams {
            let longest = stream.gaps.map(\.length).max()
            line(pad(stream.name, 7) + lpad("\(stream.count)", 7) + lpad(stream.rate.map { String(format: "%.2f", $0) } ?? "–", 8)
                 + lpad(stream.medianSpacing.map { String(format: "%.2f s", $0) } ?? "–", 9)
                 + lpad("\(stream.gaps.count)", 7) + lpad(longest.map { String(format: "%.1f s", $0) } ?? "–", 9)
                 + lpad(stream.count == 0 ? "–" : stream.coverage.map { String(format: "%.0f%%", 100 * $0) } ?? "–", 10)
                 + lpad("\(stream.duplicateStamps)", 12))
        }

        let gaps = report.streams.filter { $0.name != "snr" && $0.name != "rr" }
            .flatMap { stream in stream.gaps.map { (stream.name, stream.gapThreshold, $0) } }
            .sorted { $0.2.start < $1.2.start }
        if !gaps.isEmpty {
            line()
            line("gaps (bbi, hr, ppg), with events within 3 s:")
            for (name, _, gap) in gaps.prefix(maxGaps) {
                let near = gap.nearby.map { "\($0.text) @\(s($0.at))" }.joined(separator: "; ")
                line("  " + pad(name, 4) + lpad(s(gap.start), 7) + " s +" + pad(s(gap.length) + " s", 7)
                     + (near.isEmpty ? "" : "  ← " + near))
            }
            if gaps.count > maxGaps { line("  … \(gaps.count - maxGaps) more") }
            let explained = gaps.filter { !$0.2.nearby.isEmpty }.count
            line("  \(explained) of \(gaps.count) gaps have a band, phone or link event within 3 s")
        }

        let inStreaming = report.events.filter { event in report.streamingWindows.contains { $0.contains(event.at) } }
        if !inStreaming.isEmpty {
            line()
            line("events while streaming (\(inStreaming.count)):")
            for event in inStreaming.prefix(maxEvents) { line("  " + lpad(s(event.at), 7) + " s  " + event.text) }
            if inStreaming.count > maxEvents { line("  … \(inStreaming.count - maxEvents) more") }
        }
        return out
    }

    private func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text + " " : text.padding(toLength: width, withPad: " ", startingAt: 0)
    }

    private func lpad(_ text: String, _ width: Int) -> String {
        text.count >= width ? " " + text : String(repeating: " ", count: width - text.count) + text
    }
}
