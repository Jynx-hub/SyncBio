import AVFoundation
import Foundation
import BreathCore

/// Records the person talking to the user for the Conversation tab: 16 kHz mono 16-bit WAV (about 32 KB a second, so
/// 15 s is well under the server's 2 MB limit), metered every 50 ms into `SilenceEndpointer`, which stops it after
/// 1.5 s of quiet once they've spoken. The band (Bluetooth LE) and the Mac link (Wi-Fi) don't use the audio session,
/// so both keep running. Bluetooth headsets are left out (`.allowBluetooth` off), so the phone's own mic is used.
@MainActor
final class ConversationRecorder {
    enum Failure: LocalizedError {
        case denied, unavailable
        var errorDescription: String? {
            switch self {
            case .denied: "Microphone access is off: Settings › BreathTalk Bridge › Microphone"
            case .unavailable: "The microphone couldn't start"
            }
        }
    }

    /// The meter level (dBFS) and seconds recorded, for the screen.
    var onLevel: (Double, Double) -> Void = { _, _ in }
    /// The recording ended: its file (nil if it failed), why, and whether anyone spoke.
    var onFinish: (URL?, SilenceEndpointer.StopReason?, Bool) -> Void = { _, _, _ in }

    private(set) var isRecording = false
    #if os(iOS)
    private var recorder: AVAudioRecorder?
    #endif
    private var meter: Task<Void, Never>?
    private var endpointer = SilenceEndpointer()

    private var url: URL { FileManager.default.temporaryDirectory.appendingPathComponent("conversation.wav") }

    func start() async throws {
        #if os(iOS)
        guard !isRecording else { return }
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.denied }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .duckOthers])
        try session.setActive(true)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000, AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
        ]
        try? FileManager.default.removeItem(at: url)
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        guard recorder.record() else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw Failure.unavailable
        }
        self.recorder = recorder
        endpointer = SilenceEndpointer()
        isRecording = true
        meter = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                self?.tick()
            }
        }
        #else
        throw Failure.unavailable
        #endif
    }

    /// A second tap: stop now and send what there is.
    func stop() { finish(nil) }

    /// Drop the recording without sending it (leaving the tab mid-recording).
    func discard() {
        guard isRecording else { return }
        finish(nil, send: false)
    }

    private func tick() {
        #if os(iOS)
        guard let recorder, isRecording else { return }
        recorder.updateMeters()
        let level = Double(recorder.averagePower(forChannel: 0))
        let time = recorder.currentTime
        onLevel(level, time)
        if case .stop(let reason) = endpointer.push(time: time, level: level) { finish(reason) }
        #endif
    }

    private func finish(_ reason: SilenceEndpointer.StopReason?, send: Bool = true) {
        guard isRecording else { return }
        isRecording = false
        meter?.cancel()
        meter = nil
        #if os(iOS)
        recorder?.stop()
        recorder = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        if send {
            onFinish(url, reason, endpointer.speechStarted)
        } else {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// The recording is only kept until it's uploaded.
    func deleteFile() { try? FileManager.default.removeItem(at: url) }
}

/// Says the picked reply out loud on the phone (the Mac never speaks in this tab).
@MainActor
final class ConversationVoice {
    private let synthesizer = AVSpeechSynthesizer()
    #if os(iOS)
    private let delegate = VoiceSession()
    #endif

    init() {
        #if os(iOS)
        synthesizer.delegate = delegate
        #endif
    }

    func speak(_ text: String) {
        #if os(iOS)
        // Playback, so the silent switch doesn't mute the voice, and out of the speaker rather than the earpiece.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        synthesizer.speak(AVSpeechUtterance(string: text))
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}

#if os(iOS)
/// Lets other apps' audio come back up once the voice has finished.
private final class VoiceSession: NSObject, AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { release(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { release(synthesizer) }

    private func release(_ synthesizer: AVSpeechSynthesizer) {
        guard !synthesizer.isSpeaking else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
#endif
