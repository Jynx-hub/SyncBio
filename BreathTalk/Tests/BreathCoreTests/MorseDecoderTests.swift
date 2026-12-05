import Testing
@testable import BreathCore

@Suite struct MorseDecoderTests {
    private let dot = Symbol(kind: .dot)
    private let dash = Symbol(kind: .dash)

    /// Feeds symbols at the given times, then ticks every 0.1 s until `end`. Returns outputs with their times.
    private func decode(_ breaths: [(Symbol, Double)], until end: Double, config: MorseDecoder.Config = .heartRate,
                        pending: (Double) -> Bool = { _ in false }) -> [(DecoderOutput, Double)] {
        var decoder = MorseDecoder(config: config)
        var out: [(DecoderOutput, Double)] = []
        var queue = breaths
        var t = 0.0
        while t <= end {
            while let next = queue.first, next.1 <= t {
                decoder.receive(next.0, at: next.1)
                queue.removeFirst()
            }
            out += decoder.tick(now: t, pending: pending(t)).map { ($0, t) }
            t = (t * 10 + 1).rounded() / 10
        }
        return out
    }

    @Test func lettersCloseAfterTheLetterGap() {
        let out = decode([(dot, 1), (dot, 3)], until: 12)
        #expect(out.count == 1)
        #expect(out[0].0 == .letter("I"))
        #expect(abs(out[0].1 - 10) < 0.05)  // 3 + 7 s
    }

    @Test func wordGapFollowsALetter() {
        let out = decode([(dot, 1), (dash, 4)], until: 25)
        #expect(out.map(\.0) == [.letter("A"), .wordGap])
        #expect(abs(out[1].1 - 20) < 0.05)  // 4 + 16 s
    }

    @Test func spacebarGapsAreShorter() {
        let out = decode([(dot, 1), (dash, 4)], until: 25, config: .direct)
        #expect(out.map(\.0) == [.letter("A"), .wordGap])
        #expect(abs(out[0].1 - 9) < 0.05)
        #expect(abs(out[1].1 - 14) < 0.05)
    }

    @Test func aBreathInProgressHoldsTheGap() {
        // Something is forming from 9 to 12 s; the letter waits for it.
        let out = decode([(dot, 1), (dot, 3)], until: 15, pending: { (9...12).contains($0) })
        #expect(out.first?.0 == .letter("I"))
        #expect(abs((out.first?.1 ?? 0) - 12.1) < 0.05)
    }

    @Test func commandsAndSOS() {
        #expect(MorseDecoder.resolve([dot, dot, dash, dash]) == .command(.accept))
        #expect(MorseDecoder.resolve([dash, dash, dash, dot]) == .command(.next))
        #expect(MorseDecoder.resolve([dot, dash, dot, dash]) == .command(.speak))
        #expect(MorseDecoder.resolve([dot, dot, dot, dash, dash, dash, dot, dot, dot]) == .sos)
        #expect(MorseDecoder.resolve([dot, dash, dot, dash, dot, dash]) == .invalid(".-.-.-"))
    }

    @Test func uncertainBreathsOfferAlternates() {
        let shaky = Symbol(kind: .dash, uncertain: true)
        // .-.. is L as typed; flipping the uncertain dash gives .... = H.
        #expect(MorseDecoder.resolve([dot, shaky, dot, dot]) == .letter("L", alternates: ["H"]))
        // --..- isn't a code; flipping the uncertain last breath gives --... = 7.
        #expect(MorseDecoder.resolve([dash, dash, dot, dot, shaky]) == .letter("7", alternates: []))
    }

    @Test func manyUncertainBreathsStillGetFlipped() {
        let shakyDot = Symbol(kind: .dot, uncertain: true), shakyDash = Symbol(kind: .dash, uncertain: true)
        // All four breaths of H were uncertain and one read as a dash: ..-. is F, and one flip gives H.
        guard case .letter(let letter, let alternates) = MorseDecoder.resolve([shakyDot, shakyDot, shakyDash, shakyDot]) else {
            Issue.record("expected a letter")
            return
        }
        #expect(letter == "F")
        #expect(alternates.contains("H"))
    }

    @Test func idleEndsTheSentence() {
        let out = decode([(dot, 1)], until: 40)
        #expect(out.map(\.0) == [.letter("E"), .wordGap, .idle])
        #expect(abs(out[2].1 - 31) < 0.05)
    }
}
