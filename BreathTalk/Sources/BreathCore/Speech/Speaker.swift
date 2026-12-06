import Foundation

/// Says text out loud. The macOS program uses AVSpeechSynthesizer, the same engine the iOS app will use.
public protocol Speaker: AnyObject {
    func speak(_ text: String)
    /// Returns once everything queued has been spoken.
    func waitUntilDone() async
}

/// Speaks nothing; records what would have been said (tests, `--mute`).
public final class RecordingSpeaker: Speaker {
    public private(set) var spoken: [String] = []

    public init() {}

    public func speak(_ text: String) { spoken.append(text) }
    public func waitUntilDone() async {}
}
