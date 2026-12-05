import Foundation
import Testing
@testable import BreathCore
@testable import BreathLink

@Suite struct WireTests {
    @Test func everyMessageSurvivesTheWire() throws {
        let messages: [BridgeMessage] = [
            .hello(device: "iPhone 16", sdk: "7.0.0", code: "042917"),
            .hello(device: "old bridge", sdk: "7.0.0", code: nil),
            .status(BandStatus(signedIn: true, band: "connected", streaming: true, battery: 80, worn: true)),
            .status(BandStatus(signedIn: false, band: "no band", streaming: false)),
            .bbi(t: 1_764_900_000_123, ms: 812),
            .ppg(t: 1_764_900_000_140, value: 1203.5),
            .snr(t: 1_764_900_001, db: 9.25),
            .hr(t: 1_764_900_002, bpm: 71),
            .rr(t: 1_764_900_002, perMinute: 14),
            .needToken,
            .note("pairing failed: scanTimeout"),
            .token(sdkToken: "sbst_abc/def", organizationId: "3f7c1a20-9b4e-4c11-a0d2-71f0c9a8e512"),
            .tokenFailed("401"),
            .buzz(seconds: 1),
            .refused("wrong link code"),
            .board(phrases: BoardPhrase.board, emergency: "I need help now"),
            .screen(ScreenState()),
            .screen(ScreenState(symbols: ".-", word: "W", said: ["hi"], spoken: "hi", phrase: "W", speaksIn: 9,
                                breatheWithin: 5, ready: false)),
        ]
        for message in messages {
            let line = message.encodedLine()
            #expect(line.last == 0x0A)
            #expect(line.dropLast().contains(0x0A) == false)
            #expect(try BridgeMessage(line: line.dropLast()) == message)
        }
    }

    @Test func boardAndScreenHaveTheirWireShape() throws {
        let board = String(decoding: BridgeMessage.board(phrases: [BoardPhrase(shortcut: "W", code: ".--", text: "I need water")],
                                                         emergency: "I need help now").encodedLine(), as: UTF8.self)
        #expect(board.contains(#""type":"board""#))
        #expect(board.contains(#""phrases":[{"#) && board.contains(#""shortcut":"W""#) && board.contains(#""code":".--""#))
        #expect(throws: (any Error).self) { try BridgeMessage(line: Data(#"{"type":"board"}"#.utf8)) }
        #expect(throws: (any Error).self) { try BridgeMessage(line: Data(#"{"type":"screen"}"#.utf8)) }
        // The phone's own decoder sees the same line the Mac sent; an older phone sees an unknown type and ignores it.
        let screen = try BridgeMessage(line: Data(#"{"type":"screen","screen":{"symbols":"","word":"W","said":[],"phrase":"W","speaksIn":9,"breatheWithin":5,"ready":true}}"#.utf8))
        #expect(screen == .screen(ScreenState(word: "W", phrase: "W", speaksIn: 9, breatheWithin: 5)))
        #expect(BoardPhrase.board.count == PhraseBoard.phrases.count)
        #expect(BoardPhrase.board(for: Vocabulary()) == BoardPhrase.board)
        #expect(BoardPhrase.board.first { $0.shortcut == "TY" }?.breaths == 5)
    }

    @Test func thePhoneSeesTheBoardTheMacWillSpeak() {
        // The user changed what W says and took H off: the phone shows the edit and no H row.
        var data = VocabularyData.seed()
        if let i = data.entries.firstIndex(where: { $0.shortcut == "W" }) { data.entries[i].text = "Water please" }
        data.entries.removeAll { $0.shortcut == "H" }
        let board = BoardPhrase.board(for: Vocabulary(data: data))
        #expect(board.first { $0.shortcut == "W" }?.text == "Water please")
        #expect(!board.contains { $0.shortcut == "H" })
        #expect(board.count == PhraseBoard.phrases.count - 1)
    }

    @Test func theScreenFollowsAShortcutCountdown() throws {
        let simulation = try BreathSimulation.run(script: "W{PAUSE 12}", seed: 1)
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        var screens: [ScreenState] = []
        var lastSpoken: String?
        for event in simulation.events {
            for case .effect(.speak(let text)) in engine.handle(event) { lastSpoken = text }
            let screen = ScreenState(engine: engine, lastSpoken: lastSpoken)
            if screen != screens.last { screens.append(screen) }
        }
        let counting = screens.filter { $0.phrase != nil }
        #expect(!counting.isEmpty)
        #expect(counting.allSatisfy { $0.phrase == "W" && $0.phraseText == "I need water" && $0.word == "W" })
        #expect(counting.allSatisfy { $0.ready }, "no countdown while a breath is forming")
        #expect(counting.allSatisfy { ($0.breatheWithin ?? 99) <= ($0.speaksIn ?? 0) })
        #expect(counting.first?.speaksIn == 12)
        #expect(counting.first?.breatheWithin == 7, "7.5 s rounds down: a deadline never promises more")
        // About one change a second while counting down, not one per tick.
        #expect(counting.count < 40)
        #expect(screens.contains { $0.spoken == "I need water" && $0.said == ["I need water"] && $0.phrase == nil })
        #expect(screens.last?.spoken == "I need water")
    }

    @Test func unknownTypesAreIgnoredAndMissingFieldsFail() throws {
        #expect(try BridgeMessage(line: Data(#"{"type":"accel","x":1}"#.utf8)) == .unknown("accel"))
        #expect(throws: (any Error).self) { try BridgeMessage(line: Data(#"{"type":"bbi","t":5}"#.utf8)) }
        #expect(throws: (any Error).self) { try BridgeMessage(line: Data("not json".utf8)) }
    }

    @Test func hrAndRrHaveTheirWireShapeAndNeedTheirFields() throws {
        let hr = String(decoding: BridgeMessage.hr(t: 5, bpm: 72).encodedLine(), as: UTF8.self)
        #expect(hr.contains(#""type":"hr""#) && hr.contains(#""bpm":72"#) && hr.contains(#""t":5"#))
        let rr = String(decoding: BridgeMessage.rr(t: 5, perMinute: 12).encodedLine(), as: UTF8.self)
        #expect(rr.contains(#""type":"rr""#) && rr.contains(#""brpm":12"#))
        #expect(throws: (any Error).self) { try BridgeMessage(line: Data(#"{"type":"hr","t":5}"#.utf8)) }
        #expect(throws: (any Error).self) { try BridgeMessage(line: Data(#"{"type":"rr","brpm":12}"#.utf8)) }
    }

    @Test func linesSplitAcrossChunksAndJoinWithinOne() {
        var buffer = LineBuffer()
        #expect(buffer.append(Data("{\"a\":".utf8)).isEmpty)
        #expect(buffer.append(Data("1}\n{\"b\":2}\r\n\n{\"c\"".utf8)) == [Data("{\"a\":1}".utf8), Data("{\"b\":2}".utf8)])
        #expect(buffer.append(Data(":3}\n".utf8)) == [Data("{\"c\":3}".utf8)])
    }

    @Test func anOverlongLineIsDroppedAndTheNextOneStillArrives() {
        var buffer = LineBuffer(maxLine: 8)
        #expect(buffer.append(Data("0123456789".utf8)).isEmpty)
        #expect(buffer.append(Data("abc\nok\n".utf8)) == [Data("ok".utf8)])
    }
}

@Suite struct BandClockTests {
    @Test func learnsMillisecondsAndTheFastestDelivery() {
        var clock = BandClock()
        let epoch: Int64 = 1_764_900_000_000
        var times: [Double?] = []
        // One stamp a second; the Mac started 100 s before the band's first stamp; delivery takes 0.2–0.9 s.
        for i in 0..<20 {
            let latency = [0.2, 0.9, 0.5, 0.3][i % 4]
            times.append(clock.time(of: epoch + Int64(i) * 1000, arrivedAt: 100 + Double(i) + latency))
        }
        #expect(clock.unit == .milliseconds)
        // No time until the unit is known; after, band time plus the fastest delivery.
        #expect(times[0..<5].allSatisfy { $0 == nil })
        for i in 8..<20 { #expect(abs(times[i]! - (100.2 + Double(i))) < 1e-9) }
        #expect(abs(clock.time(ofEarlier: epoch + 2000, arrivedAt: 102.5) - 102.2) < 1e-9)
    }

    @Test(arguments: [(BandClock.Unit.seconds, Int64(1)), (.microseconds, 1_000_000), (.nanoseconds, 1_000_000_000)])
    func learnsOtherUnits(unit: BandClock.Unit, perSecond: Int64) {
        var clock = BandClock()
        for i in 0..<10 { _ = clock.time(of: 5_000 * perSecond + Int64(i) * perSecond, arrivedAt: Double(i) + 0.1) }
        #expect(clock.unit == unit)
    }

    @Test func neverPlacesASampleAfterItArrived() {
        var clock = BandClock()
        var rng = SeededRandom(seed: 3)
        for i in 0..<200 {
            let arrival = Double(i) * 0.5 + Double.random(in: 0.05...1.5, using: &rng)
            if let time = clock.time(of: Int64(i) * 500, arrivedAt: arrival) { #expect(time <= arrival) }
        }
        #expect(clock.unit == .milliseconds)
    }

    @Test func relearnsAfterTheBandClockJumps() {
        var clock = BandClock()
        for i in 0..<10 { _ = clock.time(of: 1_000_000 + Int64(i) * 1000, arrivedAt: Double(i)) }
        // The band rebooted: its clock starts over near zero.
        #expect(clock.time(of: 500, arrivedAt: 40) == 40)
        #expect(abs(clock.time(of: 1500, arrivedAt: 41.4)! - 41) < 1e-9)
    }

    @Test func stampsThatNeverMoveAreIgnored() {
        var clock = BandClock()
        var times: [Double?] = []
        for i in 0..<20 { times.append(clock.time(of: 777, arrivedAt: Double(i))) }
        #expect(clock.ignoringStamps)
        #expect(times[0..<15].allSatisfy { $0 == nil })
        #expect(times[15...].map { $0! } == (15..<20).map(Double.init))
    }
}

@Suite struct LiveSessionTests {
    private func spoken(_ events: [SourceEvent]) -> [String] {
        let engine = BreathTalkEngine(composer: Composer(store: InMemoryVocabularyStore()))
        return events.flatMap(engine.handle).compactMap { if case .effect(.speak(let text)) = $0 { text } else { nil } }
    }

    /// What the bridge would send for a simulated user breathing `script`: the band delivers a packet every
    /// `packet` seconds, each arriving 50–300 ms later (in order, as over one TCP stream) on a Mac clock that started
    /// `macHeadStart` s earlier.
    private func delivered(_ script: String, packet: Double, sharedStamps: Bool, seed: UInt64 = 1,
                           streams: Set<HeartSignal> = [.bbi]) throws -> [SessionLog.Record] {
        var physiology = SyntheticPhysiology.Config()
        physiology.streams = streams
        let simulation = try BreathSimulation.run(script: script, physiology: physiology, seed: seed)
        let epoch: Int64 = 1_764_900_000_000
        let macHeadStart = 42.0
        var rng = SeededRandom(seed: 11)
        var latency: [Double: Double] = [:]
        var records: [SessionLog.Record] = [SessionLog.Record(at: 0.5, message: .hello(device: "test", sdk: "7.0.0", code: nil))]
        for case .sample(let sample) in simulation.events {
            let sent = (sample.time / packet).rounded(.up) * packet
            if latency[sent] == nil { latency[sent] = Double.random(in: 0.05...0.3, using: &rng) }
            let arrival = macHeadStart + sent + latency[sent]! + Double(records.count) * 1e-6
            let stamp = epoch + Int64(((sharedStamps ? sent : sample.time) * 1000).rounded())
            let message: BridgeMessage = switch sample {
            case .bbi(_, let ms): .bbi(t: stamp, ms: Int(ms.rounded()))
            case .snr(_, let db): .snr(t: stamp / 1000, db: db)
            case .ppg(_, let value): .ppg(t: stamp, value: value)
            case .hr(_, let bpm): .hr(t: stamp / 1000, bpm: Int(bpm.rounded()))
            }
            records.append(SessionLog.Record(at: arrival, message: message))
        }
        return records
    }

    @Test func batchedDeliveryStillSpellsHi() throws {
        #expect(spoken(SessionLog.events(try delivered("HI", packet: 1, sharedStamps: false))) == ["hi"])
    }

    @Test func beatsSharingAPacketStampStillSpellHi() throws {
        #expect(spoken(SessionLog.events(try delivered("HI", packet: 1, sharedStamps: true))) == ["hi"])
    }

    @Test func aShortcutWorksThroughTheLink() throws {
        #expect(spoken(SessionLog.events(try delivered("W", packet: 0.5, sharedStamps: false))) == ["I need water"])
    }

    @Test func aShortcutAndAPauseSpeakThroughTheLinkAndAnotherBreathKeepsSpelling() throws {
        #expect(spoken(SessionLog.events(try delivered("W{PAUSE 12}", packet: 1, sharedStamps: false))) == ["I need water"])
        #expect(spoken(SessionLog.events(try delivered("WA", packet: 1, sharedStamps: false))) == ["wa"])
    }

    @Test func beatTimesStayInOrderWithPerBeatStamps() throws {
        var session = LiveSession()
        var last = -Double.infinity
        for record in try delivered("HI", packet: 2, sharedStamps: false) {
            for case .sample(.bbi(let time, _)) in session.receive(record.message, at: record.at) {
                #expect(time > last)
                #expect(time <= record.at + 0.011)
                last = time
            }
        }
        #expect(session.beatClock.unit == .milliseconds)
        #expect(session.device == "test")
    }

    @Test func beatsSharingAStampAreSpacedByTheirIntervals() throws {
        // 3 s packets: several beats per stamp. Each beat after the first lands one interval after the one before.
        var session = LiveSession()
        var beats: [(time: Double, ms: Double, arrival: Double)] = []
        for record in try delivered("HI", packet: 3, sharedStamps: true) {
            for case .sample(.bbi(let time, let ms)) in session.receive(record.message, at: record.at) {
                beats.append((time, ms, record.at))
            }
        }
        #expect(beats.count > 100)
        for (a, b) in zip(beats, beats.dropFirst()) {
            #expect(b.time > a.time)
            #expect(b.time <= b.arrival + session.maxLead)
        }
        // Once the clock has learned its unit, beats are never squeezed together (the old bug put them 10 ms apart).
        let settled = beats.drop { $0.arrival < 60 }
        let squeezed = zip(settled, settled.dropFirst()).filter { $1.time - $0.time < 0.25 }
        #expect(squeezed.isEmpty)
    }

    @Test func threeSecondPacketsWithSharedStampsStillSpellHi() throws {
        #expect(spoken(SessionLog.events(try delivered("HI", packet: 3, sharedStamps: true))) == ["hi"])
    }

    @Test func aRecordedHeartRateOnlySessionSpellsHi() throws {
        // A band that sends no beats, only its once-a-second heart rate: replay picks heart rate by itself.
        let records = try delivered("HI", packet: 1, sharedStamps: false, streams: [.hr])
        #expect(!records.contains { if case .bbi = $0.message { true } else { false } })
        #expect(spoken(SessionLog.events(records)) == ["hi"])
    }

    @Test func heartRateWaitsForTheClockThenMovesForward() {
        var session = LiveSession()
        var times: [Double] = []
        // One `hr` a second, stamped in seconds, arriving 0.1–0.6 s late.
        for i in 0..<20 {
            let arrival = 30 + Double(i) + [0.1, 0.6, 0.3][i % 3]
            for case .sample(.hr(let time, let bpm)) in session.receive(.hr(t: 1_764_900_000 + Int64(i), bpm: 70 + i % 3), at: arrival) {
                #expect(bpm == Double(70 + i % 3))
                #expect(time <= arrival)
                times.append(time)
            }
        }
        #expect(session.hrSamples == 20)
        #expect(session.lastHR == 70 + 19 % 3)
        // Nothing while the clock learns the unit (5 s), then every sample, in order.
        #expect(times.count >= 13 && times.count < 20)
        #expect(zip(times, times.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test func respirationRateIsCountedButNeverReachesTheEngine() {
        var session = LiveSession()
        #expect(session.receive(.rr(t: 1, perMinute: 14), at: 1).isEmpty)
        #expect(session.receive(.rr(t: 2, perMinute: 15), at: 2).isEmpty)
        #expect(session.rrSamples == 2)
        #expect(session.lastRR == 15)
    }

    @Test func aRecordedSessionKeepsHeartRate() throws {
        let records = [SessionLog.Record(at: 1.25, message: .hr(t: 1_764_900_000, bpm: 64)),
                       SessionLog.Record(at: 2.5, message: .rr(t: 1_764_900_001, perMinute: 13))]
        let text = String(decoding: records.flatMap { Array(SessionLog.line($0.message, at: $0.at)) }, as: UTF8.self)
        #expect(try SessionLog.read(text) == records)
    }

    @Test func aRecordedSessionReadsBackExactly() throws {
        let records = try delivered("E", packet: 1, sharedStamps: false)
        let text = String(decoding: records.flatMap { Array(SessionLog.line($0.message, at: $0.at)) }, as: UTF8.self)
        let read = try SessionLog.read(text)
        #expect(read.count == records.count)
        #expect(read.map(\.message) == records.map(\.message))
        for (a, b) in zip(read, records) { #expect(abs(a.at - b.at) < 0.001) }
    }
}

@Suite struct TokenTests {
    private func respond(_ status: Int, _ body: String) -> TokenMinter.Transport {
        { request in
            (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/2", headerFields: nil)!)
        }
    }

    @Test func mintsWithTheKeyInTheHeader() async throws {
        let seen = Box<URLRequest>()
        let minter = TokenMinter(sdkKey: "sbsk_test") { request in
            seen.value = request
            return (Data(#"{"sdk_token":"sbst_1","organization_id":"org-1","sdk_key_id":"k","expires_in_seconds":300}"#.utf8),
                    HTTPURLResponse(url: request.url!, statusCode: 201, httpVersion: "HTTP/2", headerFields: nil)!)
        }
        let token = try await minter.mint()
        #expect(token == SensorBioToken(sdkToken: "sbst_1", organizationId: "org-1", expiresInSeconds: 300))
        #expect(seen.value?.url == TokenMinter.productionURL)
        #expect(seen.value?.httpMethod == "POST")
        #expect(seen.value?.value(forHTTPHeaderField: "Authorization") == "SDKKey sbsk_test")
    }

    @Test func explainsARejectedKeyWithoutShowingIt() async {
        let minter = TokenMinter(sdkKey: "sbsk_secret", transport: respond(401, #"{"status":401,"title":"Unauthorized"}"#))
        do {
            _ = try await minter.mint()
            Issue.record("expected a failure")
        } catch {
            #expect(error as? TokenMinter.MintError == .http(status: 401, detail: "Unauthorized"))
            #expect("\(error)".contains("rejected"))
            #expect(!"\(error)".contains("sbsk_secret"))
        }
    }

    @Test func refusesAReplyWithoutAToken() async {
        let minter = TokenMinter(sdkKey: "sbsk_x", transport: respond(200, #"{"organization_id":"o"}"#))
        await #expect(throws: TokenMinter.MintError.self) { try await minter.mint() }
    }

    @Test func readsDotEnvFiles() {
        let values = DotEnv.parse("""
        # Sensor Bio
        export SENSORBIO_SDK_KEY="sbsk_abc"
        OTHER = 'x y'
        PLAIN=v # comment
        broken line
        """)
        #expect(values == ["SENSORBIO_SDK_KEY": "sbsk_abc", "OTHER": "x y", "PLAIN": "v"])
    }

    @Test func theEnvironmentWinsOverTheFile() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("breathtalk-\(UUID().uuidString).env")
        try "SENSORBIO_SDK_KEY=sbsk_file\n".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(SDKKey.load(environment: [:], envFile: file) == "sbsk_file")
        #expect(SDKKey.load(environment: ["SENSORBIO_SDK_KEY": "sbsk_env"], envFile: file) == "sbsk_env")
        #expect(SDKKey.load(environment: [:], envFile: file.appendingPathExtension("missing")) == nil)
    }
}

/// Real sockets on 127.0.0.1: the phone's client and the Mac's live source, talking.
@Suite(.serialized) struct LoopbackTests {
    private func eventually(_ seconds: Double = 5, _ condition: () -> Bool) async throws -> Bool {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition() {
            if Date() > deadline { return false }
            try await Task.sleep(for: .milliseconds(20))
        }
        return true
    }

    private final class Phone: @unchecked Sendable {
        let client: BridgeClient
        let replies = Box<[BridgeMessage]>([])
        let connected = Box<Bool>(false)

        init(port: UInt16) {
            client = BridgeClient(target: .host("127.0.0.1", port: port))
            client.retryDelay = 0.2
            client.start { [replies, connected] event in
                switch event {
                case .connected: connected.value = true
                case .disconnected: connected.value = false
                case .message(let message): replies.value?.append(message)
                default: break
                }
            }
        }

        func got(_ message: BridgeMessage) -> Bool { replies.value?.contains(message) == true }
        func count(_ match: (BridgeMessage) -> Bool) -> Int { replies.value?.filter(match).count ?? 0 }
    }

    private func startLive(cooldown: Double = 10) async throws -> (LiveSource, Box<[SourceEvent]>, Task<Void, Never>, Box<Int>) {
        var config = LiveSource.Config()
        config.server.port = 0
        config.server.loopbackOnly = true
        config.linkCode = "246810"
        config.tokenCooldown = cooldown
        config.codeCheckInterval = 0
        let mints = Box<Int>(0)
        let source = LiveSource(config: config) {
            mints.value = (mints.value ?? 0) + 1
            return SensorBioToken(sdkToken: "sbst_\(mints.value ?? 0)", organizationId: "org-live")
        }
        let received = Box<[SourceEvent]>([])
        let consumer = Task {
            for await event in source.events() where !(event.isTick) { received.value?.append(event) }
        }
        #expect(try await eventually { source.port != nil })
        return (source, received, consumer, mints)
    }

    @Test func thePhoneLinksSignsInStreamsAndGetsBuzzed() async throws {
        let (source, received, consumer, mints) = try await startLive()
        defer { source.stop(); consumer.cancel() }
        let phone = Phone(port: try #require(source.port))
        defer { phone.client.stop() }
        #expect(try await eventually { phone.connected.value == true })

        phone.client.send(.hello(device: "test phone", sdk: "7.0.0", code: "246810"))
        phone.client.send(.needToken)
        phone.client.send(.bbi(t: 1_764_900_000_000, ms: 800))
        phone.client.send(.bbi(t: 1_764_900_000_800, ms: 810))
        phone.client.send(.snr(t: 1_764_900_001, db: 9.5))
        #expect(try await eventually { phone.got(.token(sdkToken: "sbst_1", organizationId: "org-live")) })
        // Signal quality goes straight through; beats are held for the first seconds while the band clock learns.
        #expect(try await eventually { received.value?.count == 1 })
        #expect(received.value?.first.map { if case .sample(.snr(_, 9.5)) = $0 { true } else { false } } == true)

        source.buzz()
        #expect(try await eventually { phone.got(.buzz(seconds: 1)) })
        #expect(source.statusLine.contains("test phone"))
        #expect(source.statusLine.contains("2 beats"))
        #expect(phone.got(.board(phrases: BoardPhrase.board, emergency: PhraseBoard.emergency)), "the board comes on linking")

        // The talk screen goes out only when it changes.
        let countdown = ScreenState(word: "W", phrase: "W", speaksIn: 9, breatheWithin: 5)
        source.show(countdown)
        source.show(countdown)
        source.show(ScreenState(word: "W", phrase: "W", speaksIn: 8, breatheWithin: 4))
        #expect(try await eventually { phone.count { if case .screen = $0 { true } else { false } } == 2 })
        try await Task.sleep(for: .milliseconds(100))
        #expect(phone.count { if case .screen = $0 { true } else { false } } == 2)
        #expect(mints.value == 1)
        let status = source.linkStatus
        #expect(status.phoneConnected)
        #expect(status.device == "test phone")
        #expect(status.linkCode == "246810")
        #expect(status.beats == 2)
        #expect(status.lastSNR == 9.5)

        phone.client.stop()
        #expect(try await eventually { source.linkStatus.phoneConnected == false })
        #expect(source.linkStatus.device == nil)
    }

    @Test func aWrongLinkCodeGetsNothingAndCantPushThePhoneOff() async throws {
        let (source, received, consumer, mints) = try await startLive()
        defer { source.stop(); consumer.cancel() }
        let port = try #require(source.port)
        let phone = Phone(port: port)
        defer { phone.client.stop() }
        #expect(try await eventually { phone.connected.value == true })
        phone.client.send(.hello(device: "test phone", sdk: "7.0.0", code: "246810"))
        #expect(try await eventually { source.statusLine.contains("test phone") })

        let stranger = Phone(port: port)
        defer { stranger.client.stop() }
        #expect(try await eventually { stranger.connected.value == true })
        // Before any hello: beats and token requests are ignored.
        stranger.client.send(.needToken)
        stranger.client.send(.bbi(t: 1, ms: 700))
        stranger.client.send(.hello(device: "stranger", sdk: "7.0.0", code: "000000"))
        #expect(try await eventually { stranger.count { if case .refused = $0 { true } else { false } } == 1 })
        try await Task.sleep(for: .milliseconds(200))
        #expect(stranger.count { if case .token = $0 { true } else { false } } == 0)
        #expect(mints.value == 0)
        #expect(received.value?.isEmpty == true)
        #expect(source.statusLine.contains("test phone"))
        // The real phone is still linked and still served.
        source.buzz()
        #expect(try await eventually { phone.got(.buzz(seconds: 1)) })
        #expect(stranger.count { $0 == .buzz(seconds: 1) } == 0)
    }

    @Test func aTokenRequestInsideTheCooldownWaitsInsteadOfFailing() async throws {
        let (source, _, consumer, mints) = try await startLive(cooldown: 0.5)
        defer { source.stop(); consumer.cancel() }
        let phone = Phone(port: try #require(source.port))
        defer { phone.client.stop() }
        #expect(try await eventually { phone.connected.value == true })
        phone.client.send(.hello(device: "test phone", sdk: "7.0.0", code: "246810"))
        phone.client.send(.needToken)
        #expect(try await eventually { phone.got(.token(sdkToken: "sbst_1", organizationId: "org-live")) })
        // The phone dropped mid-sign-in and asks again right away, twice: one more token, after the cooldown.
        phone.client.send(.needToken)
        phone.client.send(.needToken)
        #expect(try await eventually { phone.got(.token(sdkToken: "sbst_2", organizationId: "org-live")) })
        try await Task.sleep(for: .milliseconds(700))
        #expect(mints.value == 2)
        #expect(phone.count { if case .tokenFailed = $0 { true } else { false } } == 0)
    }
}

private extension SourceEvent {
    var isTick: Bool { if case .tick = self { true } else { false } }
}

/// A value shared with a callback on another thread.
final class Box<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var _value: T?
    init(_ value: T? = nil) { _value = value }
    var value: T? {
        get { lock.withLock { _value } }
        set { lock.withLock { _value = newValue } }
    }
}
