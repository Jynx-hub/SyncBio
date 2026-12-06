import Foundation
import BreathCore

/// Puts one SDK stream's timestamps on the Mac's session clock (seconds since `live` started).
///
/// The SDK documents its timestamps only as integers, not their unit or epoch, so both are learned:
/// - the unit from how fast the stamps advance against arrival time (about 1 a second is seconds, 1,000 is
///   milliseconds, and so on), once `learnSeconds` of arrivals have been seen. Until then `time` is nil;
/// - the offset from the fastest delivery seen, so band time plus offset is never later than arrival.
///
/// Stamps that still haven't advanced after `giveUpSeconds` are ignored and samples go at their arrival. A jump of
/// more than `resetSeconds` (the band's clock reset, or a stream restarted) relearns the offset.
public struct BandClock: Sendable {
    public enum Unit: String, Sendable, CaseIterable {
        case seconds, milliseconds, microseconds, nanoseconds

        public var perSecond: Double {
            switch self {
            case .seconds: 1
            case .milliseconds: 1e3
            case .microseconds: 1e6
            case .nanoseconds: 1e9
            }
        }
    }

    public var learnSeconds = 5.0
    public var giveUpSeconds = 15.0
    public var resetSeconds = 30.0
    public private(set) var unit: Unit?
    /// The stamps never advanced, so samples are placed at their arrival.
    public private(set) var ignoringStamps = false
    private var first: (raw: Int64, arrival: Double)?
    private var offset = Double.infinity

    public init() {}

    /// Learns from this sample and returns its time, or nil while the unit is still being learned.
    public mutating func time(of raw: Int64, arrivedAt arrival: Double) -> Double? {
        if ignoringStamps { return arrival }
        guard let first else {
            self.first = (raw, arrival)
            return nil
        }
        if unit == nil {
            let span = arrival - first.arrival
            guard span >= learnSeconds, raw > first.raw else {
                if span >= giveUpSeconds { ignoringStamps = true }
                return ignoringStamps ? arrival : nil
            }
            let rate = log10(Double(raw - first.raw) / span)
            unit = Unit.allCases.min { abs(rate - log10($0.perSecond)) < abs(rate - log10($1.perSecond)) }
        }
        let band = self.band(raw)
        offset = min(offset, arrival - band)
        guard arrival - (band + offset) <= resetSeconds else {
            self.first = (raw, arrival)
            offset = arrival
            return arrival
        }
        return band + offset
    }

    /// Lets a sample held while the unit was learned count toward the fastest delivery.
    public mutating func learnOffset(from raw: Int64, arrivedAt arrival: Double) {
        guard !ignoringStamps, unit != nil else { return }
        offset = min(offset, arrival - band(raw))
    }

    /// The time of a sample already passed to `time` (one held while the unit was learned), without learning from it
    /// again. Never later than its arrival.
    public func time(ofEarlier raw: Int64, arrivedAt arrival: Double) -> Double {
        guard !ignoringStamps, unit != nil, offset.isFinite else { return arrival }
        return min(band(raw) + offset, arrival)
    }

    private func band(_ raw: Int64) -> Double {
        Double(raw - (first?.raw ?? raw)) / (unit?.perSecond ?? 1)
    }
}

/// Turns what the bridge sends into engine events on the Mac's clock, and keeps the numbers the status line shows.
///
/// Beats are held for the first few seconds, while the clock learns the stamps' unit, then released together on
/// their real times; that falls inside the detector's settling period, so nothing is lost.
public struct LiveSession: Sendable {
    public private(set) var device: String?
    public private(set) var sdk: String?
    public private(set) var band: BandStatus?
    public private(set) var beats = 0
    public private(set) var lastInterval: Int?
    public private(set) var lastSNR: Double?
    public private(set) var hrSamples = 0
    public private(set) var lastHR: Int?
    public private(set) var rrSamples = 0
    public private(set) var lastRR: Int?
    public private(set) var beatClock = BandClock()
    private var ppgClock = BandClock()
    private var snrClock = BandClock()
    private var hrClock = BandClock()
    private var lastHRTime: Double?
    public private(set) var ppgSamples = 0
    private var lastPPGTime: Double?
    private var held: [(t: Int64, ms: Int, arrival: Double)] = []
    private var lastBeat: Double?
    private var lastStamp: Int64?
    /// How far ahead of its arrival a beat spaced by intervals may be placed.
    public var maxLead = 4.0

    public init() {}

    public mutating func receive(_ message: BridgeMessage, at arrival: Double) -> [SourceEvent] {
        switch message {
        case .hello(let device, let sdk, _):
            self.device = device
            self.sdk = sdk
        case .status(let status):
            band = status
        case .bbi(let t, let ms):
            guard ms > 0 else { return [] }
            beats += 1
            lastInterval = ms
            held.append((t, ms, arrival))
            guard beatClock.time(of: t, arrivedAt: arrival) != nil else { return [] }
            // Every held beat helps pin the offset before any of them is placed, so the first ones aren't late.
            for beat in held { beatClock.learnOffset(from: beat.t, arrivedAt: beat.arrival) }
            let events = held.compactMap { beat in
                place(stamp: beat.t, ms: beat.ms, mapped: beatClock.time(ofEarlier: beat.t, arrivedAt: beat.arrival),
                      arrival: beat.arrival)
            }
            held.removeAll()
            return events
        case .ppg(let t, let value):
            ppgSamples += 1
            // PPG arrives in bursts, so arrival times say nothing about its spacing: it waits for the clock, and a
            // sample the clock places at or before the last one is dropped.
            guard let time = ppgClock.time(of: t, arrivedAt: arrival), time > (lastPPGTime ?? -.infinity) else { return [] }
            lastPPGTime = time
            return [.sample(.ppg(time: time, value: value))]
        case .snr(let t, let db):
            lastSNR = db
            return [.sample(.snr(time: snrClock.time(of: t, arrivedAt: arrival) ?? arrival, db: db))]
        case .hr(let t, let bpm):
            hrSamples += 1
            lastHR = bpm
            // Held back until the clock knows the stamps' unit, so heart rate only ever moves forward in time; the
            // detector's quiet start covers what's skipped.
            guard bpm > 0, let time = hrClock.time(of: t, arrivedAt: arrival), time > (lastHRTime ?? -.infinity) else {
                return []
            }
            lastHRTime = time
            return [.sample(.hr(time: time, bpm: Double(bpm)))]
        case .rr(_, let perMinute):
            rrSamples += 1
            lastRR = perMinute
        case .needToken, .note, .token, .tokenFailed, .buzz, .cueStart, .refused, .board, .screen, .replySymbol, .reply,
             .unknown:
            break
        }
        return []
    }

    /// The phone's line on the panel once it's linked: the device and where it connected from, the band, and the
    /// streams' counts. `breathtalk live` and `demo` both show this.
    public func statusLine(peer: String) -> String {
        var parts = ["\(device ?? "phone") (\(peer))"]
        if let band {
            parts.append(band.signedIn ? "signed in" : "not signed in")
            parts.append("band \(band.band)\(band.streaming ? ", streaming" : "")")
            if let battery = band.battery { parts.append("battery \(battery)%") }
            if band.worn == false { parts.append("NOT WORN") }
        }
        parts.append("\(beats) beats")
        parts.append("\(hrSamples) HR")
        if let hr = lastHR { parts.append("HR \(hr) bpm") }
        if let snr = lastSNR { parts.append(String(format: "SNR %.1f dB", snr)) }
        if let unit = beatClock.unit { parts.append("clock \(unit.rawValue)") }
        return parts.joined(separator: " · ")
    }

    /// The phone and the band as fields, for screens that draw their own status (the `--web` page): the same state as
    /// `statusLine`. `peer` is nil while no phone is linked. `live` and `demo` both report this.
    public func linkStatus(peer: String?, linkCode: String? = nil, addressHint: String? = nil) -> LinkStatus {
        LinkStatus(phoneConnected: peer != nil, device: peer == nil ? nil : device, peer: peer, linkCode: linkCode,
                   addressHint: addressHint, band: peer == nil ? nil : band, beats: beats, hrSamples: hrSamples,
                   lastHR: lastHR, lastSNR: lastSNR)
    }

    /// The phone's line while no phone is linked.
    public static func waitingLine(linkCode: String?, addressHint: String?) -> String {
        var parts = ["waiting for the iPhone bridge"]
        if let linkCode { parts.append("link code \(linkCode)") }
        if let addressHint { parts.append("not found? type \(addressHint) into the app") }
        return parts.joined(separator: " · ")
    }

    private mutating func place(stamp t: Int64, ms: Int, mapped: Double, arrival: Double) -> SourceEvent? {
        var time = mapped
        if let previous = lastBeat, let previousStamp = lastStamp, !beatClock.ignoringStamps {
            if t < previousStamp {
                // Older than a beat already placed: out of order, so it can't be placed truthfully.
                return nil
            } else if t == previousStamp {
                // The same stamp as the last beat (one packet): space by the intervals instead of stacking them. That
                // can run ahead of arrival by up to a packet; more than `maxLead` means the stamps aren't telling us
                // anything, so the beat is dropped.
                time = previous + Double(ms) / 1000
                guard time <= arrival + maxLead else { return nil }
            } else if mapped <= previous + 0.25 {
                // The clock's offset just tightened (a faster delivery than any before), so this beat lands on top of
                // the last one. Skip it; the next one is back in step.
                lastStamp = t
                return nil
            }
        } else if let previous = lastBeat {
            time = max(mapped, previous + 0.01)
        }
        lastBeat = time
        lastStamp = max(lastStamp ?? t, t)
        return .sample(.bbi(time: time, ms: Double(ms)))
    }
}

/// What the panel's log says when the link changes or the phone sends a note, in `live` and `demo` alike.
public enum LinkNotice: Sendable, Equatable {
    case linked(device: String, sdk: String)
    case phone(String)
    case disconnected(String)

    public var text: String {
        switch self {
        case .linked(let device, let sdk): "bridge on \(device) linked (Sensor Bio SDK \(sdk))"
        case .phone(let text): "phone: \(text)"
        case .disconnected(let reason): "phone disconnected: \(reason)"
        }
    }
}

/// Everything the bridge sent during a `live` run, one JSON line each with its arrival time, so the run can be
/// replayed exactly as the model saw it (`breathtalk replay sessions/live-….ndjson`).
public final class SessionRecorder {
    public let url: URL
    private let handle: FileHandle

    public init(directory: URL, started: Date = Date()) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        url = directory.appendingPathComponent("live-\(formatter.string(from: started)).ndjson")
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
        }
        handle = try FileHandle(forWritingTo: url)
    }

    public func record(_ message: BridgeMessage, at arrival: Double) {
        handle.write(SessionLog.line(message, at: arrival))
    }

    public func close() {
        try? handle.close()
    }
}

public enum SessionLog {
    struct Line: Codable {
        var at: Double
        var m: Wire
    }

    public struct Record: Sendable, Equatable {
        public var at: Double
        public var message: BridgeMessage

        public init(at: Double, message: BridgeMessage) {
            self.at = at
            self.message = message
        }
    }

    /// The note `breathtalk pace` writes for each cue, its detail the cue's `PaceCue.text`.
    public static let paceNote = "pace"
    /// Written when the cues run out.
    public static let paceEndNote = "pace.end"

    /// The cues of a `breathtalk pace` run, when each was shown.
    public static func paceTimeline(_ records: [Record]) -> PaceTimeline {
        PaceTimeline(records.compactMap { record in
            guard case .note(let text) = record.message, let note = EventNote(text), note.name == paceNote,
                  let cue = note.detail.flatMap(PaceCue.init(text:)) else { return nil }
            return PaceTimeline.Entry(time: record.at, cue: cue)
        })
    }

    static func line(_ message: BridgeMessage, at arrival: Double) -> Data {
        var data = (try? JSONEncoder().encode(Line(at: (arrival * 1000).rounded() / 1000, m: Wire(message)))) ?? Data()
        data.append(0x0A)
        return data
    }

    public static func read(_ text: String) throws -> [Record] {
        let decoder = JSONDecoder()
        return try text.split(whereSeparator: \.isNewline).map { line in
            let decoded = try decoder.decode(Line.self, from: Data(line.utf8))
            return Record(at: decoded.at, message: try decoded.m.message)
        }
    }

    /// The engine events a live run produced: the same session mapping, with ticks merged in as the live clock sent
    /// them, and `tail` seconds of ticks after the last message so a final word gap can pass.
    public static func events(_ records: [Record], tickInterval: Double = 0.05, tail: Double = 20) -> [SourceEvent] {
        frames(records, tickInterval: tickInterval, tail: tail).flatMap { $0.ticks + $0.events }
    }

    /// One recorded message as the live panel saw it: the ticks since the message before, what the message gave the
    /// engine, and the phone's line and the log notices right after it.
    public struct Frame: Sendable {
        public var at: Double
        public var ticks: [SourceEvent]
        public var events: [SourceEvent]
        /// The phone's line; nil while no phone is linked (the panel shows the waiting line).
        public var status: String?
        public var notices: [String]
        /// The same as fields, for the `--web` page.
        public var link: LinkStatus
    }

    /// The run message by message, with what `live` showed for each: the last frame holds the `tail` ticks.
    ///
    /// The phone's address comes from the Mac's `link.connected` note (recordings before it say "Wi-Fi"); a
    /// `link.disconnected` note unlinks it until the next `hello`.
    public static func frames(_ records: [Record], tickInterval: Double = 0.05, tail: Double = 20) -> [Frame] {
        guard let first = records.first?.at, let last = records.last?.at else { return [] }
        var session = LiveSession()
        var linked = false
        var peer = "Wi-Fi"
        var out: [Frame] = []
        var tick = (first / tickInterval).rounded(.up) * tickInterval
        for record in records {
            var ticks: [SourceEvent] = []
            while tick <= record.at {
                ticks.append(.tick(tick))
                tick += tickInterval
            }
            let events = session.receive(record.message, at: record.at)
            var notices: [String] = []
            switch record.message {
            case .hello(let device, let sdk, _):
                linked = true
                notices.append(LinkNotice.linked(device: device, sdk: sdk).text)
            case .note(let text):
                let event = EventNote(text)
                if event?.name == "link.connected" {
                    peer = event?.detail ?? peer
                } else if event?.name == "link.disconnected" {
                    linked = false
                    notices.append(LinkNotice.disconnected(event?.detail ?? "?").text)
                } else if event?.name == SessionLog.paceNote {
                    notices.append("cue: " + (event?.detail.flatMap(PaceCue.init(text:))?.prompt ?? "?"))
                } else if event?.name == SessionLog.paceEndNote {
                    notices.append("pace run over")
                } else {
                    notices.append(LinkNotice.phone(text).text)
                }
            default:
                break
            }
            out.append(Frame(at: record.at, ticks: ticks, events: events,
                             status: linked ? session.statusLine(peer: peer) : nil, notices: notices,
                             link: session.linkStatus(peer: linked ? peer : nil)))
        }
        var ticks: [SourceEvent] = []
        while tick <= last + tail {
            ticks.append(.tick(tick))
            tick += tickInterval
        }
        out.append(Frame(at: last + tail, ticks: ticks, events: [], status: out.last?.status, notices: [],
                         link: out.last?.link ?? LinkStatus(phoneConnected: false)))
        return out
    }
}

/// Replays a recorded live session through the same mapping the live run used.
public struct SessionReplaySource: SignalSource {
    public let name: String
    public let records: [SessionLog.Record]
    /// Playback speed; nil replays as fast as possible.
    public var speed: Double?

    public init(name: String, records: [SessionLog.Record], speed: Double? = nil) {
        self.name = name
        self.records = records
        self.speed = speed
    }

    public var label: String { "replay \(name)" }

    public func allEvents() -> [SourceEvent] { SessionLog.events(records) }

    public func events() -> AsyncStream<SourceEvent> {
        Playback.stream(allEvents(), speed: speed)
    }
}
