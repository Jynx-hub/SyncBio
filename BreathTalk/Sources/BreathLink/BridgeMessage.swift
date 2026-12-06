import Foundation
import BreathCore

/// One message between the iPhone bridge (which holds the band) and the Mac (which runs the model).
///
/// On the wire each message is one line of JSON with a `type` field, so the link is easy to read in a log and to fake
/// from a script. A type either side doesn't know decodes as `.unknown` and is ignored, so messages can be added later
/// without breaking an older bridge.
public enum BridgeMessage: Sendable, Equatable {
    // iPhone → Mac

    /// Sent once on connect. `code` is the link code `breathtalk live` shows; until a connection sends the right one,
    /// the Mac ignores it, so another device on the same Wi-Fi can't mint tokens or inject beats.
    case hello(device: String, sdk: String, code: String?)
    /// Where the band and the SDK session stand, sent whenever it changes.
    case status(BandStatus)
    /// A beat-to-beat interval from the band's `bbi` stream. `t` is the SDK's timestamp, passed through untouched.
    case bbi(t: Int64, ms: Int)
    /// A raw PPG value from the `ppg` stream (recorded for later; not used by the v1 model).
    case ppg(t: Int64, value: Double)
    /// Signal quality from the `snr` stream.
    case snr(t: Int64, db: Double)
    /// Heart rate from the `hr` stream (about once a second), in whole bpm.
    case hr(t: Int64, bpm: Int)
    /// Respiration rate from the `rr` stream, in breaths a minute. Recorded as a sanity check; too slow for dots and
    /// dashes.
    case rr(t: Int64, perMinute: Int)
    /// The SDK needs a fresh single-use token to register or sign back in. The Mac mints one with the SDK key, which
    /// never leaves the Mac.
    case needToken
    /// Something the phone wants shown on the Mac (an SDK error, a pairing failure).
    case note(String)
    /// A breath in a Word Waves reply round, for the Mac to pass to the reply server (`symbol` is `.` or `-`).
    /// `eventID` is unique per breath, so a repeat can never count twice.
    case replySymbol(menuID: String, eventID: String, symbol: String, uncertain: Bool, signalOK: Bool)

    // Mac → iPhone

    /// A freshly minted single-use SDK token, for exactly one `registerUser` call.
    case token(sdkToken: String, organizationId: String)
    /// Minting failed; the text says why (never the key).
    case tokenFailed(String)
    /// Buzz the band, to confirm a letter without looking at the screen. The phone picks the strength.
    case buzz(seconds: Int)
    /// Tell the user to start: the Mac's detector has settled, so breaths can be found from now on. The band lights green
    /// and pulses.
    case cueStart
    /// The Mac turned the connection away (a wrong link code) and is closing it.
    case refused(String)
    /// The phrase board, sent when the phone links: each shortcut, and the phrase SOS speaks.
    case board(phrases: [BoardPhrase], emergency: String)
    /// What the Mac is spelling and any phrase countdown, sent whenever it changes.
    case screen(ScreenState)
    /// The reply server's state: a new reply menu, its answer to a `replySymbol`, or the menu closing.
    case reply(ReplyState)

    /// A type this build doesn't know. Ignored.
    case unknown(String)
}

/// The phone's view of the band, for the Mac's status line.
public struct BandStatus: Codable, Sendable, Equatable {
    /// The SDK has a session the server accepts.
    public var signedIn: Bool
    /// Short, human-readable: "no band", "scanning", "press the band's button", "connected", "pairing failed: …".
    public var band: String
    /// A recording is running, so the band streams beats.
    public var streaming: Bool
    public var battery: Int?
    public var worn: Bool?

    public init(signedIn: Bool, band: String, streaming: Bool, battery: Int? = nil, worn: Bool? = nil) {
        self.signedIn = signedIn
        self.band = band
        self.streaming = streaming
        self.battery = battery
        self.worn = worn
    }
}

extension BridgeMessage {
    /// One line of JSON, newline included.
    public func encodedLine() -> Data {
        // Encoding a flat struct of strings and numbers can't fail.
        var data = (try? Self.encoder.encode(Wire(self))) ?? Data("{\"type\":\"unknown\"}".utf8)
        data.append(0x0A)
        return data
    }

    /// Decodes one line (without its newline).
    public init(line: Data) throws {
        self = try Self.decoder.decode(Wire.self, from: line).message
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return encoder
    }()

    private static let decoder = JSONDecoder()
}

/// The flat JSON shape of every message: `type` plus whichever fields that type uses.
struct Wire: Codable {
    var type: String
    var device: String?
    var sdk: String?
    var code: String?
    var status: BandStatus?
    var t: Int64?
    var ms: Int?
    var v: Double?
    var db: Double?
    var bpm: Int?
    var brpm: Int?
    var text: String?
    var sdkToken: String?
    var organizationId: String?
    var seconds: Int?
    var phrases: [BoardPhrase]?
    var screen: ScreenState?
    var reply: ReplyState?
    var menuId: String?
    var eventId: String?
    var symbol: String?
    var uncertain: Bool?
    var signalOk: Bool?

    init(type: String) { self.type = type }

    init(_ message: BridgeMessage) {
        switch message {
        case .hello(let device, let sdk, let code):
            self.init(type: "hello")
            self.device = device
            self.sdk = sdk
            self.code = code
        case .status(let status):
            self.init(type: "status")
            self.status = status
        case .bbi(let t, let ms):
            self.init(type: "bbi")
            self.t = t
            self.ms = ms
        case .ppg(let t, let value):
            self.init(type: "ppg")
            self.t = t
            v = value
        case .snr(let t, let db):
            self.init(type: "snr")
            self.t = t
            self.db = db
        case .hr(let t, let bpm):
            self.init(type: "hr")
            self.t = t
            self.bpm = bpm
        case .rr(let t, let perMinute):
            self.init(type: "rr")
            self.t = t
            brpm = perMinute
        case .needToken:
            self.init(type: "needToken")
        case .note(let text):
            self.init(type: "note")
            self.text = text
        case .token(let sdkToken, let organizationId):
            self.init(type: "token")
            self.sdkToken = sdkToken
            self.organizationId = organizationId
        case .tokenFailed(let text):
            self.init(type: "tokenFailed")
            self.text = text
        case .buzz(let seconds):
            self.init(type: "buzz")
            self.seconds = seconds
        case .cueStart:
            self.init(type: "cueStart")
        case .refused(let text):
            self.init(type: "refused")
            self.text = text
        case .board(let phrases, let emergency):
            self.init(type: "board")
            self.phrases = phrases
            text = emergency
        case .screen(let screen):
            self.init(type: "screen")
            self.screen = screen
        case .replySymbol(let menuID, let eventID, let symbol, let uncertain, let signalOK):
            self.init(type: "replySymbol")
            menuId = menuID
            eventId = eventID
            self.symbol = symbol
            self.uncertain = uncertain
            signalOk = signalOK
        case .reply(let state):
            self.init(type: "reply")
            reply = state
        case .unknown(let type):
            self.init(type: type)
        }
    }

    struct MissingField: Error, CustomStringConvertible {
        let type: String
        let field: String
        var description: String { "\(type) message without \(field)" }
    }

    var message: BridgeMessage {
        get throws {
            func need<T>(_ value: T?, _ field: String) throws -> T {
                guard let value else { throw MissingField(type: type, field: field) }
                return value
            }
            switch type {
            case "hello": return .hello(device: device ?? "iPhone", sdk: sdk ?? "?", code: code)
            case "status": return .status(try need(status, "status"))
            case "bbi": return .bbi(t: try need(t, "t"), ms: try need(ms, "ms"))
            case "ppg": return .ppg(t: try need(t, "t"), value: try need(v, "v"))
            case "snr": return .snr(t: try need(t, "t"), db: try need(db, "db"))
            case "hr": return .hr(t: try need(t, "t"), bpm: try need(bpm, "bpm"))
            case "rr": return .rr(t: try need(t, "t"), perMinute: try need(brpm, "brpm"))
            case "needToken": return .needToken
            case "note": return .note(text ?? "")
            case "token": return .token(sdkToken: try need(sdkToken, "sdkToken"), organizationId: try need(organizationId, "organizationId"))
            case "tokenFailed": return .tokenFailed(text ?? "")
            case "buzz": return .buzz(seconds: seconds ?? 1)
            case "cueStart": return .cueStart
            case "refused": return .refused(text ?? "")
            case "board": return .board(phrases: try need(phrases, "phrases"), emergency: text ?? "")
            case "screen": return .screen(try need(screen, "screen"))
            case "replySymbol":
                return .replySymbol(menuID: try need(menuId, "menuId"), eventID: try need(eventId, "eventId"),
                                    symbol: try need(symbol, "symbol"), uncertain: try need(uncertain, "uncertain"),
                                    signalOK: try need(signalOk, "signalOk"))
            case "reply": return .reply(try need(reply, "reply"))
            default: return .unknown(type)
            }
        }
    }
}

/// Splits a byte stream into lines. A line longer than `maxLine` is dropped, so a peer that never sends a newline
/// can't grow memory without bound.
public struct LineBuffer: Sendable {
    public let maxLine: Int
    private var pending = Data()
    private var discarding = false

    public init(maxLine: Int = 64 * 1024) {
        self.maxLine = maxLine
    }

    /// Adds bytes and returns every line they complete, without newlines. Empty lines are skipped.
    public mutating func append(_ data: Data) -> [Data] {
        var lines: [Data] = []
        var rest = data[...]
        while let newline = rest.firstIndex(of: 0x0A) {
            if discarding {
                discarding = false
            } else {
                pending.append(rest[rest.startIndex..<newline])
                if pending.last == 0x0D { pending.removeLast() }
                if !pending.isEmpty, pending.count <= maxLine { lines.append(pending) }
            }
            pending = Data()
            rest = rest[rest.index(after: newline)...]
        }
        if !discarding {
            pending.append(rest)
            if pending.count > maxLine {
                pending = Data()
                discarding = true
            }
        }
        return lines
    }
}

/// The 6-digit code that lets a phone link to this Mac. Made once and kept in Application Support, so the phone only
/// has to be told it once.
public enum LinkCode {
    public static func defaultURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("BreathTalk/link-code")
    }

    public static func loadOrCreate(at url: URL = defaultURL()) throws -> String {
        if let saved = try? String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
           saved.count == 6, saved.allSatisfy(\.isNumber) {
            return saved
        }
        let code = String(format: "%06d", Int.random(in: 0..<1_000_000))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try code.write(to: url, atomically: true, encoding: .utf8)
        return code
    }
}
