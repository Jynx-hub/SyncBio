import Foundation
import BreathCore

/// A source with more to say than engine events: the live band reports the phone's connection and notes.
protocol StatusReporting: AnyObject {
    var statusLine: String { get }
    func takeNotices() -> [String]
}

/// A source that runs its start at once (`demo --from`): until engine time reaches `quietUntil`, nothing is spoken and
/// the panel isn't redrawn on every tick.
protocol CatchingUp: AnyObject {
    var quietUntil: Double? { get }
}

/// Feeds a source through the engine, shows what happens, speaks, and buzzes the band.
@MainActor
final class Runner {
    let engine: BreathTalkEngine
    let speaker: Speaker
    let display: Display
    /// Buzzes the band (live only).
    let buzz: (() -> Void)?
    /// Cues the start on the band (live only).
    let cueStart: (() -> Void)?
    /// Shows the engine's state somewhere else, with the last thing spoken (live: the phone's talk screen).
    let publish: ((BreathTalkEngine, String?) -> Void)?
    let hybrid: HybridController?
    /// Enter in the terminal or Go on the web page: `engine.start()` on the next event (`GoKey`).
    let go: GoMailbox?

    init(engine: BreathTalkEngine, speaker: Speaker, display: Display, buzz: (() -> Void)? = nil,
         cueStart: (() -> Void)? = nil, publish: ((BreathTalkEngine, String?) -> Void)? = nil,
         hybrid: HybridController? = nil, go: GoMailbox? = nil) {
        self.hybrid = hybrid
        self.go = go
        self.engine = engine
        self.speaker = speaker
        self.display = display
        self.buzz = buzz
        self.cueStart = cueStart
        self.publish = publish
    }

    /// Runs until the source ends. Returns everything spoken.
    func run(_ source: SignalSource) async -> [String] {
        var spoken: [String] = []
        let reporter = source as? StatusReporting
        let catchingUp = source as? CatchingUp
        display.start(label: source.label)
        hybrid?.start(engine: engine, display: display)
        for await event in source.events() {
            var outputs = engine.handle(event)
            var wentGo = false
            if let go, go.take() {
                let press = GoKey.press(engine)
                outputs += press.outputs
                wentGo = press.started
            }
            let quiet = catchingUp?.quietUntil.map { engine.now < $0 } ?? false
            for output in outputs {
                display.show(output, engine: engine)
                switch output {
                case .effect(.speak(let text)) where !quiet:
                    spoken.append(text)
                    speaker.speak(text)
                case .effect(.buzz):
                    buzz?()
                case .effect(.cueStart):
                    cueStart?()
                case .symbol(let symbol, let breath) where !quiet:
                    if let hybrid, let text = await hybrid.symbol(symbol, breath: breath, engine: engine, display: display) {
                        display.show(.effect(.speak(text)), engine: engine)
                        spoken.append(text)
                        speaker.speak(text)
                    }
                default:
                    break
                }
            }
            if wentGo { display.note(GoKey.startedNote, engine: engine) }
            if case .tick = event, !quiet { await hybrid?.tick(engine: engine, display: display) }
            if let reporter {
                for notice in reporter.takeNotices() { display.note(notice, engine: engine) }
                display.status = reporter.statusLine
            }
            if !quiet {
                display.frame(engine)
                publish?(engine, spoken.last)
            }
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
