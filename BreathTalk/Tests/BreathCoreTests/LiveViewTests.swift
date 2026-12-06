import Foundation
import Testing
@testable import BreathCore
import BreathLink
@testable import BreathView

/// The `--web` live screen: the view model, SSE framing, request parsing and the loopback server.
@Suite struct LiveViewTests {
    private func decode<T: Decodable>(_ type: T.Type, _ message: LiveViewMessage) throws -> T {
        try JSONDecoder().decode(type, from: message.json)
    }

    /// Runs a simulated script through an engine and a view model, the way `WebDisplay` does.
    private func run(_ script: String, config: BreathTalkEngine.Config = .init())
        throws -> (messages: [LiveViewMessage], model: LiveViewModel, engine: BreathTalkEngine) {
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        let model = LiveViewModel(label: "sim", source: .sim)
        var messages: [LiveViewMessage] = []
        // A game waits for a start: press Go before the breaths.
        _ = engine.handle(.tick(0))
        _ = engine.start()
        for event in try ScriptedSource(script: script, physiology: .init(), seed: 1).allEvents() {
            for output in engine.handle(event) {
                if let message = model.message(for: output, engine: engine, text: "line") { messages.append(message) }
            }
            messages.append(model.frame(engine))
        }
        return (messages, model, engine)
    }

    @Test func aSimulatedHIGivesItsBreathsLettersAndSpeech() throws {
        let (messages, _, _) = try run("HI")
        let breaths = try messages.filter { $0.event == "breath" }.map { try decode(ViewBreath.self, $0) }
        #expect(breaths.map { $0.kind == "dot" ? "." : "-" }.joined() == "......")
        #expect(breaths.allSatisfy { $0.end >= $0.start && $0.origin == "detected" })
        let letters = try messages.filter { $0.event == "decoded" }.map { try decode(ViewDecoded.self, $0) }.filter { $0.kind == "letter" }
        #expect(letters.map(\.letter) == ["H", "I"])
        let spoken = try messages.filter { $0.event == "speak" }.map { try decode(ViewText.self, $0).text }
        #expect(spoken == ["hi"])
    }

    @Test func framesSendEachWavePointOnceAndTheSnapshotKeeps40Seconds() throws {
        let (messages, model, engine) = try run("HI")
        let frames = try messages.filter { $0.event == "frame" }.map { try decode(ViewFrame.self, $0) }
        let times = frames.flatMap { $0.trace.map { $0[0] } }
        #expect(!times.isEmpty)
        #expect(times == times.sorted())
        #expect(Set(times).count == times.count)
        // Nothing lost: every point the detector still holds went out in some frame.
        let held = engine.pipeline.detector.trace.map { ($0.time * 1000).rounded() / 1000 }
        #expect(Set(held).isSubset(of: Set(times)))

        let snapshot = try decode(ViewSnapshot.self, model.snapshot(engine))
        let first = try #require(snapshot.trace.first?[0]), last = try #require(snapshot.trace.last?[0])
        #expect(last - first <= 40)
        #expect(last == times.last)
        #expect(snapshot.breaths.count == 6)
        #expect(snapshot.state.sentence == ["hi"])
        #expect(snapshot.log.contains { $0.kind == "speak" && $0.text == "SPEAK \"hi\"" })
    }

    @Test func thePhraseCountdownWaitsOutThePhraseGapLikeTheTerminal() throws {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        let model = LiveViewModel(label: "sim", source: .sim)
        var longest = 0.0
        var spoken: [String] = []
        for event in try ScriptedSource(script: "W{PAUSE 12}", physiology: .init(), seed: 1).allEvents() {
            for case .effect(.speak(let text)) in engine.handle(event) { spoken.append(text) }
            let phrase = model.state(engine).phrase
            let countdown = engine.phraseCountdown
            #expect(phrase?.remaining == countdown?.speaksIn)
            #expect(phrase?.breatheWithin == countdown?.startBreathWithin)
            if engine.isPending { #expect(phrase == nil) }
            longest = max(longest, phrase?.remaining ?? 0)
        }
        #expect(spoken == ["I need water"])
        // The countdown starts when the letter shows, so it runs the phrase gap minus the letter gap, not the word gap's.
        let config = engine.decoder.config
        #expect(config.phraseGap > config.wordGap)
        #expect(longest > config.wordGap - config.letterGap + 1)
    }

    @Test func theGameModeCarriesItsBoard() throws {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        let (messages, model, engine) = try run("[..]", config: config)
        let state = try decode(ViewSnapshot.self, model.snapshot(engine)).state
        #expect(state.mode == "game")
        let game = try #require(state.game)
        #expect(game.choices.count == 4)
        #expect(game.choices.allSatisfy { $0.pattern.count == 2 })
        #expect(messages.contains { $0.event == "game" })
        #expect(messages.contains { $0.event == "speak" })
    }

    @Test func scanModeCarriesTheLitOption() throws {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .scan
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        let model = LiveViewModel(label: "sim", source: .sim)
        _ = engine.handle(.tick(0))
        _ = engine.start()
        _ = engine.handle(.tick(6))
        let game = try #require(try decode(ViewSnapshot.self, model.snapshot(engine)).state.game)
        #expect(game.select == "scan" && game.lit == 1 && game.dwell == 5 && game.confirm == nil)
        #expect(game.litRemaining == 4)
        // Code mode leaves them out.
        var code = BreathTalkEngine.Config()
        code.mode = .game
        let plain = BreathTalkEngine(config: code, composer: Composer(store: InMemoryVocabularyStore()))
        _ = plain.handle(.tick(0))
        let board = try #require(try decode(ViewSnapshot.self, model.snapshot(plain)).state.game)
        #expect(board.select == nil && board.lit == nil && board.dwell == nil)
        #expect(!String(decoding: model.snapshot(plain).json, as: UTF8.self).contains("\"lit\""))
    }

    @Test func scanModeCarriesTheWordBeingRead() throws {
        var config = BreathTalkEngine.Config()
        config.mode = .game
        config.game.select = .scan
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        let model = LiveViewModel(label: "sim", source: .sim)
        var t = 0.0
        var seen: [Int?] = []
        while t < 60 {
            if t >= 40, !engine.game.started { _ = engine.start() }
            let bpm = 70 + (abs(t - 52) < 3 ? 15 * (1 + cos(.pi * (t - 52) / 3)) / 2 : 0)
            t += 60 / bpm
            _ = engine.handle(.sample(.bbi(time: t, ms: 60_000 / bpm)))
            let game = try #require(try decode(ViewSnapshot.self, model.snapshot(engine)).state.game)
            #expect(game.reading == engine.scanReading)
            seen.append(game.reading)
        }
        #expect(seen.contains { $0 != nil } && seen.last == .some(nil))
        // The key only: the signal watch's state can be the value "reading".
        #expect(!String(decoding: model.snapshot(engine).json, as: UTF8.self).contains("\"reading\":"))
    }

    @Test(arguments: [
        (QualityGate.Level.good, 10.0 as Double?, nil as Double?, 100 as Int?),
        (.good, 7.5, nil, 67),
        (.bad, 5.0, nil, 33),
        (.bad, 2.0, nil, 0),
        (.good, 14.0, nil, 100),
        (.good, nil, 1.0, 80),
        (.bad, nil, 1.0, 15),
        (.unknown, nil, nil, nil),
        (.bad, 9.0, 6.0, 10),
        (.bad, nil, 8.0, 10),
    ])
    func qualityScore(level: QualityGate.Level, snr: Double?, beatAge: Double?, expected: Int?) {
        #expect(QualityScore.score(level: level, snrDb: snr, beatAge: beatAge) == expected)
    }

    @Test func sseFramesAreOneLineOfJSON() throws {
        let message = LiveViewMessage("note", ViewText(t: 1.5, text: "two\nlines"))
        let text = try #require(String(data: message.sse, encoding: .utf8))
        #expect(text.hasPrefix("event: note\ndata: {"))
        #expect(text.hasSuffix("}\n\n"))
        #expect(text.components(separatedBy: "\n").count == 4)
        #expect(String(data: SSE.ping, encoding: .utf8) == ": ping\n\n")
        #expect(String(data: SSE.retry, encoding: .utf8) == "retry: 1000\n\n")
    }

    @Test func thePageIsSelfContainedAndHandlesEveryEvent() {
        let html = LivePage.html
        #expect(html.contains("new EventSource(\"/events\")"))
        for event in ["snapshot", "frame", "breath", "decoded", "game", "speak", "signal", "note", "finish"] {
            #expect(html.contains("addEventListener(\"\(event)\""), "the page ignores \(event)")
        }
        // Nothing fetched from the internet (the SVG namespace is an identifier, not a request).
        let external = html.components(separatedBy: "http").dropFirst().filter { !$0.hasPrefix("://www.w3.org/2000/svg") }
        #expect(external.isEmpty)
        #expect(!html.contains("innerHTML"))
    }

    @Test func requestsRouteToThePageTheStreamAndTheState() {
        let get = { (path: String) in Data("GET \(path) HTTP/1.1\r\nHost: localhost:7470\r\nAccept: */*\r\n\r\n".utf8) }
        #expect(HTTPRequest.parse(get("/events")) == .request(method: "GET", path: "/events", host: "localhost:7470"))
        #expect(HTTPRequest.parse(Data("GET / HTTP/1.1\r\nHost: x".utf8)) == .incomplete)
        #expect(HTTPRequest.parse(Data("nonsense\r\n\r\n".utf8)) == .malformed)
        let huge = Data(("GET / HTTP/1.1\r\nX-Big: " + String(repeating: "a", count: 9000)).utf8)
        #expect(HTTPRequest.parse(huge) == .tooLarge)
        #expect(HTTPRequest.parse(huge + Data("\r\n\r\n".utf8)) == .tooLarge)

        #expect(WebRoute.route(method: "GET", path: "/", host: "localhost:7470") == .page)
        #expect(WebRoute.route(method: "GET", path: "/events?x=1", host: "127.0.0.1:7470") == .events)
        #expect(WebRoute.route(method: "GET", path: "/state", host: "[::1]:7470") == .state)
        #expect(WebRoute.route(method: "GET", path: "/secret", host: "localhost") == .notFound)
        #expect(WebRoute.route(method: "POST", path: "/state", host: "localhost") == .methodNotAllowed)
        // A page that rebinds its own name to 127.0.0.1 still sends its own Host.
        #expect(WebRoute.route(method: "GET", path: "/state", host: "evil.example:7470") == .forbidden)
        #expect(WebRoute.route(method: "GET", path: "/state", host: nil) == .forbidden)
    }

    @Test func goIsAPostFromThisMacOnly() {
        #expect(WebRoute.route(method: "POST", path: "/go", host: "localhost:7470") == .go, "curl sends no Origin")
        #expect(WebRoute.route(method: "POST", path: "/go", host: "localhost:7470", origin: "http://localhost:7470") == .go)
        #expect(WebRoute.route(method: "POST", path: "/go", host: "127.0.0.1:7470", origin: "http://127.0.0.1:7470") == .go)
        #expect(WebRoute.route(method: "POST", path: "/go", host: "[::1]:7470", origin: "http://[::1]:7470") == .go)
        #expect(WebRoute.route(method: "GET", path: "/go", host: "localhost:7470") == .methodNotAllowed)
        // Another site's page posting a form to localhost carries its own Origin.
        #expect(WebRoute.route(method: "POST", path: "/go", host: "localhost:7470", origin: "https://evil.example") == .forbidden)
        #expect(WebRoute.route(method: "POST", path: "/go", host: "localhost:7470", origin: "null") == .forbidden)
        #expect(WebRoute.route(method: "POST", path: "/go", host: "evil.example") == .forbidden)

        let post = Data("POST /go HTTP/1.1\r\nHost: localhost:7470\r\nOrigin: http://localhost:7470\r\nContent-Length: 0\r\n\r\n".utf8)
        #expect(HTTPRequest.parse(post) == .request(method: "POST", path: "/go", host: "localhost:7470"))
        #expect(HTTPRequest.header("origin", in: post) == "http://localhost:7470")
        #expect(HTTPRequest.header("referer", in: post) == nil)
    }

    @Test func theGameViewSaysWhetherItStarted() {
        var config = BreathTalkEngine.Config.directInput
        config.mode = .game
        let engine = BreathTalkEngine(config: config, composer: Composer(store: InMemoryVocabularyStore()))
        _ = engine.handle(.tick(0))
        let model = LiveViewModel(label: "keys", source: .keys, speed: 1)
        #expect(model.state(engine).game?.started == false)
        _ = engine.start()
        #expect(model.state(engine).game?.started == true)
        #expect(LivePage.html.contains("fetch(\"/go\", { method: \"POST\" })"))
    }
}

/// The server itself, on 127.0.0.1 with a free port.
@Suite(.serialized) struct LiveViewServerTests {
    private func eventually(_ seconds: Double = 5, _ condition: () -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() > deadline { return false }
            try await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    private func startServer() async throws -> (WebServer, URL) {
        let server = WebServer(page: "<html>live</html>")
        server.publish(nil, snapshot: LiveViewMessage("snapshot", ViewText(t: 0, text: "first")))
        let port = try await server.start(port: 0)
        return (server, URL(string: "http://127.0.0.1:\(port)")!)
    }

    /// The `event:` names a stream sends, until `count` have arrived.
    private func events(_ url: URL, count: Int) async throws -> [String] {
        let (bytes, response) = try await URLSession.shared.bytes(from: url.appending(path: "events"))
        #expect((response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Type") == "text/event-stream")
        var names: [String] = []
        for try await line in bytes.lines where line.hasPrefix("event: ") {
            names.append(String(line.dropFirst(7)))
            if names.count == count { break }
        }
        return names
    }

    @Test func servesThePageAndTheStateAndRefusesTheRest() async throws {
        let (server, url) = try await startServer()
        defer { server.stop() }
        let (page, _) = try await URLSession.shared.data(from: url)
        #expect(String(data: page, encoding: .utf8) == "<html>live</html>")
        let (state, _) = try await URLSession.shared.data(from: url.appending(path: "state"))
        #expect(try JSONDecoder().decode(ViewText.self, from: state).text == "first")
        let (_, missing) = try await URLSession.shared.data(from: url.appending(path: "nope"))
        #expect((missing as? HTTPURLResponse)?.statusCode == 404)
    }

    @Test func aStreamGetsTheSnapshotFirstThenWhatIsPublished() async throws {
        let (server, url) = try await startServer()
        defer { server.stop() }
        let first = Task { try await events(url, count: 2) }
        await server.waitForClient()
        #expect(try await eventually { server.streamCount == 1 })
        server.publish(LiveViewMessage("frame", ViewText(t: 1, text: "x")),
                       snapshot: LiveViewMessage("snapshot", ViewText(t: 1, text: "second")))
        #expect(try await first.value == ["snapshot", "frame"])

        // A page that opens later gets the newer snapshot too.
        let second = Task { try await events(url, count: 1) }
        #expect(try await second.value == ["snapshot"])
        let (state, _) = try await URLSession.shared.data(from: url.appending(path: "state"))
        #expect(try JSONDecoder().decode(ViewText.self, from: state).text == "second")
    }

    @Test func postGoCallsTheGoButtonAndIsMissingWithoutOne() async throws {
        let (server, url) = try await startServer()
        defer { server.stop() }
        var request = URLRequest(url: url.appending(path: "go"))
        request.httpMethod = "POST"
        let (_, missing) = try await URLSession.shared.data(for: request)
        #expect((missing as? HTTPURLResponse)?.statusCode == 404, "no Go outside the wave game")

        let pressed = GoMailbox()
        let withGo = WebServer(page: "")
        withGo.onGo = { pressed.press() }
        defer { withGo.stop() }
        let port = try await withGo.start(port: 0)
        request.url = URL(string: "http://127.0.0.1:\(port)/go")!
        let (_, ok) = try await URLSession.shared.data(for: request)
        #expect((ok as? HTTPURLResponse)?.statusCode == 200)
        #expect(pressed.take())
        let (_, get) = try await URLSession.shared.data(from: request.url!)
        #expect((get as? HTTPURLResponse)?.statusCode == 405)
        #expect(!pressed.take())
    }

    @Test func aTakenPortFallsBackToAFreeOne() async throws {
        let (first, url) = try await startServer()
        defer { first.stop() }
        let taken = UInt16(try #require(url.port))
        let second = WebServer(page: "")
        defer { second.stop() }
        let port = try await second.start(port: taken)
        #expect(port != taken)
        #expect(port != 0)
    }
}
