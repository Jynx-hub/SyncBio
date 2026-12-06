import AVFoundation
import BreathCore

/// Speaks with AVSpeechSynthesizer, queuing utterances in order. `pending` is guarded by `lock`; the synthesizer is
/// only driven from the main actor.
final class AVSpeaker: NSObject, Speaker, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    private let synthesizer = AVSpeechSynthesizer()
    private let volume: Float
    private let lock = NSLock()
    private var pending = 0

    init(volume: Float = 1) {
        self.volume = volume
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.volume = volume
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        lock.withLock { pending += 1 }
        synthesizer.speak(utterance)
    }

    func waitUntilDone() async {
        let deadline = Date().addingTimeInterval(60)
        while lock.withLock({ pending }) > 0, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        lock.withLock { pending = max(0, pending - 1) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        lock.withLock { pending = max(0, pending - 1) }
    }
}
