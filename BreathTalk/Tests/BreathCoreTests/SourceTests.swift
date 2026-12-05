import Testing
@testable import BreathCore

@Suite struct ParserTests {
    @Test func readsTheDeviceExportLayout() throws {
        let csv = """
        ts(ns),bbiVal,ppg_green,snr
        1764800000000000000,812,,9.5
        1764800000812000000,--,1203.5,
        1764800001624000000,804,1199.0,--
        ,900,,
        1764800002440000000,,,8.0
        """
        let samples = try RawExportParser.parse(csv)
        let beats = samples.compactMap { if case .bbi(let t, let ms) = $0 { (t, ms) } else { nil } }
        #expect(beats.count == 2)
        #expect(beats[0].0 == 0 && beats[0].1 == 812)
        #expect(abs(beats[1].0 - 1.624) < 1e-6 && beats[1].1 == 804)
        let snrs = samples.filter { if case .snr = $0 { true } else { false } }
        #expect(snrs.count == 2)
        #expect(samples.contains(.ppg(time: 0.812, value: 1203.5)))
    }

    @Test func guessesUnitsAndConvertsSecondsToMilliseconds() throws {
        let csv = "timestamp,ibi_s\n1764800000000,0.85\n1764800000850,0.86\n"
        let samples = try RawExportParser.parse(csv)
        #expect(samples == [.bbi(time: 0, ms: 850), .bbi(time: 0.85, ms: 860)])
    }

    @Test func millisecondsFromZeroArentSeconds() throws {
        let samples = try RawExportParser.parse("time,bbi\n0,850\n850,840\n1690,860\n")
        #expect(samples == [.bbi(time: 0, ms: 850), .bbi(time: 0.85, ms: 840), .bbi(time: 1.69, ms: 860)])
    }

    @Test func skipsAByteOrderMark() throws {
        let samples = try RawExportParser.parse("\u{FEFF}ts(ns),bbi\n0,800\n800000000,810\n")
        #expect(samples == [.bbi(time: 0, ms: 800), .bbi(time: 0.8, ms: 810)])
    }

    @Test func namesTheMissingColumn() {
        #expect(throws: RawExportParser.ParseError.self) { try RawExportParser.parse("ts(ns),heart_rate\n1,60\n") }
        #expect(throws: RawExportParser.ParseError.self) { try RawExportParser.parse("bbi\n800\n") }
    }

    @Test func handlesQuotedCells() {
        #expect(RawExportParser.splitRow(#"1,"a,b",3"#) == ["1", "a,b", "3"])
    }
}

@Suite struct ScriptTests {
    @Test func parsesLettersCommandsAndPauses() throws {
        let tokens = try BreathScript.parse("W A{accept}{PAUSE 3}[.-]")
        #expect(tokens == [
            .code(".--", label: "W"), .wordGap, .code(".-", label: "A"), .code("..--", label: "{ACCEPT}"),
            .pause(3), .code(".-", label: "[.-]"),
        ])
        #expect(BreathScript.expectedText(tokens) == "W A")
    }

    @Test func rejectsUnknownInput() {
        #expect(throws: BreathScript.ParseError.unknownCommand("HURRY")) { try BreathScript.parse("{hurry}") }
        #expect(throws: BreathScript.ParseError.badCode(".x")) { try BreathScript.parse("[.x]") }
        #expect(throws: BreathScript.ParseError.unknownCharacter("?")) { try BreathScript.parse("?") }
    }
}

@Suite struct KeyHoldTrackerTests {
    @Test func holdEndsWhenAutoRepeatStops() {
        var keys = KeyHoldTracker(toggle: false, initialDelay: 0.5, repeatInterval: 0.09)
        #expect(keys.space(at: 0) == [.began(at: 0)])
        var t = 0.4
        while t < 5.5 {
            #expect(keys.space(at: t).isEmpty)
            #expect(keys.check(at: t + 0.05).isEmpty)
            t += 0.09
        }
        let ended = keys.check(at: t + 0.5)
        guard case .ended(let start, let end)? = ended.first else {
            Issue.record("no release")
            return
        }
        #expect(start == 0)
        #expect(abs(end - 5.5) < 0.15)
        #expect(!keys.isHolding)
    }

    @Test func aQuickTapIsAShortBreath() {
        var keys = KeyHoldTracker(toggle: false, initialDelay: 0.5)
        _ = keys.space(at: 10)
        #expect(keys.check(at: 10.6).isEmpty)
        #expect(keys.check(at: 10.7) == [.ended(start: 10, end: 10.3)])
    }

    @Test func toggleTapsStartAndStop() {
        var keys = KeyHoldTracker(toggle: true)
        #expect(keys.space(at: 1) == [.began(at: 1)])
        #expect(keys.check(at: 9).isEmpty)
        #expect(keys.space(at: 6.5) == [.ended(start: 1, end: 6.5)])
    }
}
