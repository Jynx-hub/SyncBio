import Foundation
import BreathCore

/// A source with more to say than engine events: the live band reports the phone's connection and notes.
protocol StatusReporting: AnyObject {
    var statusLine: String { get }
    func takeNotices() -> [String]
}

/// Feeds a source through the engine, shows what happens, speaks, and buzzes the band.
@MainActor
final class Runner {
    let engine: BreathTalkEngine
    let speaker: Speaker
    let display: Display
    /// Buzzes the band (live only).
    let buzz: (() -> Void)?

    let hybrid: HybridController?

    init(engine: BreathTalkEngine, speaker: Speaker, display: Display, buzz: (() -> Void)? = nil,
         hybrid: HybridController? = nil) {
        self.hybrid = hybrid
        self.engine = engine
        self.speaker = speaker
        self.display = display
        self.buzz = buzz
    }

    /// Runs until the source ends. Returns everything spoken.
    func run(_ source: SignalSource) async -> [String] {
        var spoken: [String] = []
        let reporter = source as? StatusReporting
        display.start(label: source.label)
        hybrid?.start(engine: engine, display: display)
        for await event in source.events() {
            for output in engine.handle(event) {
                display.show(output, engine: engine)
                switch output {
                case .effect(.speak(let text)):
                    spoken.append(text)
                    speaker.speak(text)
                case .effect(.buzz):
                    buzz?()
                case .symbol(let symbol, let breath):
                    if let hybrid, let text = await hybrid.symbol(symbol, breath: breath, engine: engine, display: display) {
                        display.show(.effect(.speak(text)), engine: engine)
                        spoken.append(text)
                        speaker.speak(text)
                    }
                default:
                    break
                }
            }
            if case .tick = event { await hybrid?.tick(engine: engine, display: display) }
            if let reporter {
                for notice in reporter.takeNotices() { display.note(notice, engine: engine) }
                display.status = reporter.statusLine
            }
            display.frame(engine)
        }
        if let reporter {
            for notice in reporter.takeNotices() { display.note(notice, engine: engine) }
        }
        await hybrid?.finish()
        await speaker.waitUntilDone()
        display.finish(spoken: spoken)
        return spoken
    }
}
