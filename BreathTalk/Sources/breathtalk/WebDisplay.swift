import Foundation
import BreathCore
import BreathLink
import BreathView

/// A source with a phone and a band to show on the page: `live`, and `demo` playing a recording as live.
protocol LinkStatusReporting: AnyObject {
    var linkStatus: LinkStatus { get }
}

extension LiveSource: LinkStatusReporting {}

/// Sends the run to the `--web` page. It gets the same calls as the terminal display and uses the same `Describe`
/// lines, so the page and the terminal say the same thing.
final class WebDisplay: Display {
    var status: String?
    private let model: LiveViewModel
    private let server: WebServer
    /// The phone and the band (live and demo only).
    private let linkStatus: (() -> LinkStatus)?
    private var engine: BreathTalkEngine?
    private var lastFrame = Date.distantPast
    /// The page gets at most this many frames a second; one-off events go out at once.
    private let framesPerSecond = 10.0

    init(model: LiveViewModel, server: WebServer, linkStatus: (() -> LinkStatus)?) {
        self.model = model
        self.server = server
        self.linkStatus = linkStatus
    }

    func start(label: String) {}

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        self.engine = engine
        let text: String? = switch output {
        case .symbol(let symbol, let breath): Describe.symbol(symbol, breath, game: engine.config.mode == .game)
        case .decoded(let decoded): Describe.decoded(decoded, composer: engine.composer)
        case .game(let event): Describe.game(event)
        default: nil
        }
        guard let message = model.message(for: output, engine: engine, text: text) else { return }
        server.publish(message, snapshot: model.snapshot(engine))
    }

    func note(_ text: String, engine: BreathTalkEngine) {
        self.engine = engine
        server.publish(model.note(text, engine: engine), snapshot: model.snapshot(engine))
    }

    func frame(_ engine: BreathTalkEngine) {
        self.engine = engine
        guard Date().timeIntervalSince(lastFrame) >= 1 / framesPerSecond else { return }
        sendFrame(engine)
    }

    func finish(spoken: [String]) {
        if let engine { sendFrame(engine) }
        let finish = model.finish(spoken: spoken)
        server.publish(finish, snapshot: engine.map(model.snapshot))
    }

    /// The first snapshot, before the run starts, so a page opened while waiting has something to show.
    func publishInitial(_ engine: BreathTalkEngine) {
        self.engine = engine
        model.link = linkStatus?()
        server.publish(nil, snapshot: model.snapshot(engine))
    }

    private func sendFrame(_ engine: BreathTalkEngine) {
        lastFrame = Date()
        model.link = linkStatus?()
        let frame = model.frame(engine)
        server.publish(frame, snapshot: model.snapshot(engine))
    }
}

/// Shows a run on two displays at once (the terminal and the page). `startNotes` go to both once they've started:
/// the panel takes over the screen in `start`, so a line printed before it would vanish.
final class TeeDisplay: Display {
    private let first: Display
    private let second: Display
    private let engine: BreathTalkEngine
    private let startNotes: [String]

    init(_ first: Display, _ second: Display, engine: BreathTalkEngine, startNotes: [String] = []) {
        self.first = first
        self.second = second
        self.engine = engine
        self.startNotes = startNotes
    }

    var status: String? {
        get { first.status }
        set {
            first.status = newValue
            second.status = newValue
        }
    }

    func start(label: String) {
        first.start(label: label)
        second.start(label: label)
        for note in startNotes { self.note(note, engine: engine) }
    }

    func show(_ output: EngineOutput, engine: BreathTalkEngine) {
        first.show(output, engine: engine)
        second.show(output, engine: engine)
    }

    func note(_ text: String, engine: BreathTalkEngine) {
        first.note(text, engine: engine)
        second.note(text, engine: engine)
    }

    func frame(_ engine: BreathTalkEngine) {
        first.frame(engine)
        second.frame(engine)
    }

    func finish(spoken: [String]) {
        first.finish(spoken: spoken)
        second.finish(spoken: spoken)
    }
}
