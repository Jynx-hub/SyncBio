import Foundation
import Testing
@testable import BreathCore

private let B = BeatSymbol.breath, H = BeatSymbol.hold

private func cards(_ texts: [String]) -> [ConversationCard] {
    texts.enumerated().map { ConversationCard(slot: $0.offset + 1, code: ConversationExchange.slotCodes[$0.offset % 4], text: $0.element, source: "rules") }
}

/// A big detected breath (well over the 5σ filter) that began at `start`.
private func big(_ start: Double, length: Double = 2) -> SourceEvent {
    .breath(BreathEvent(start: start, end: start + length, width: length, rise: length / 2, climb: length / 2, peak: 12, origin: .detected))
}

/// A normal breath, under the filter: left out, so it reads as a hold.
private func normal(_ start: Double) -> SourceEvent {
    .breath(BreathEvent(start: start, end: start + 2, width: 2, rise: 1, climb: 1, peak: 2.5, origin: .detected))
}

@Suite struct CardCodesTests {
    @Test func fourCardsTakeTheGameTabsTwoBeatCodesInCardOrder() {
        let codes = CardCodes.assign(cards(["Yes", "No", "Help", "Water"]))
        #expect(codes.map(\.text) == ["Yes", "No", "Help", "Water"])
        #expect(codes.map(\.code) == [[B, B], [B, H], [H, B], [H, H]])
        #expect(codes.map(\.label) == ["B·B", "B·H", "H·B", "H·H"])
        #expect(codes.map(\.slot) == [1, 2, 3, 4])
        #expect(CardCodes.assign(cards(["Yes", "No", "Help", "Water"])).map(\.code) == CrossOffCodes.assign(count: 4))
    }

    @Test func fewerCardsUseFewerBeats() {
        #expect(CardCodes.assign(cards(["A", "B", "C"])).map(\.label) == ["B·B", "B·H", "H·B"], "no card on H·H")
        #expect(CardCodes.assign(cards(["A", "B"])).map(\.label) == ["B", "H"])
        #expect(CardCodes.assign(cards(["A"])).map(\.label) == ["B"])
        #expect(CardCodes.assign([]).isEmpty)
        #expect(CardCrossOff.beats(for: 2) == 1 && CardCrossOff.beats(for: 3) == 2 && CardCrossOff.beats(for: 4) == 2)
    }

    @Test func moreThanFourAreCappedAndRepeatsAndBlanksTakeNoCode() {
        #expect(CardCodes.assign(cards(["A", "B", "C", "D", "E", "F"])).map(\.text) == ["A", "B", "C", "D"])
        let odd = CardCodes.assign(cards(["Yes", " yes ", "", "No", "Help"]))
        #expect(odd.map(\.text) == ["Yes", "No", "Help"])
        #expect(odd.map(\.slot) == [1, 4, 5], "a card keeps its own slot for the server")
        #expect(odd.map(\.label) == ["B·B", "B·H", "H·B"])
    }

    @Test func cardsAreCodedInSlotOrderWhateverOrderTheyArrive() {
        let shuffled = Array(cards(["Yes", "No", "Help", "Water"]).reversed())
        #expect(CardCodes.assign(shuffled).map(\.text) == ["Yes", "No", "Help", "Water"])
    }
}

@Suite struct CardCrossOffTests {
    /// Runs the round like the phone: ticks every 0.1 s from `from` to `to`, with the breaths that arrive (each reported
    /// at its end). Returns the first pick.
    private func run(_ round: CardCrossOff, from: Double, to: Double, breaths: [SourceEvent] = []) -> CardCodes.Assignment? {
        var pending = breaths.compactMap { event -> (Double, SourceEvent)? in
            if case .breath(let b) = event { return (b.end, event) } else { return nil }
        }.sorted { $0.0 < $1.0 }
        var picked: CardCodes.Assignment?
        for t in stride(from: from, through: to + 1e-9, by: 0.1) {
            while let next = pending.first, next.0 <= t {
                pending.removeFirst()
                picked = picked ?? round.handle(next.1).picked
            }
            picked = picked ?? round.handle(.tick(t)).picked
        }
        return picked
    }

    private func started(_ texts: [String] = ["Yes", "No", "Help", "Water"]) -> CardCrossOff {
        let round = CardCrossOff(cards: cards(texts))!
        round.handle(.tick(0))
        round.go()
        return round
    }

    @Test func onlyTheCardsAreOptions() {
        let round = started(["Coffee", "Tea"])
        #expect(round.engine.game.choices.map(\.text) == ["Coffee", "Tea"], "the fixed Yes/No/Help list isn't added")
        #expect(round.engine.game.choices.map { $0.pattern.count } == [1, 1])
        #expect(round.state.live == [1, 2])
        #expect(CardCrossOff(cards: []) == nil)
    }

    @Test func theGameLinesMatchTheShownCodes() {
        let round = started()
        let codes = round.engine.game.choices.map { $0.pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: false) } }
        #expect(codes == round.assignments.map(\.code))
        #expect(round.engine.game.choices.map(\.text) == round.assignments.map(\.text))
        let three = started(["A", "B", "C"])
        #expect(three.engine.game.choices.map(\.text) == ["A", "B", "C"])
    }

    @Test func detectionIsTheGameTabs() {
        let config = CardCrossOff.config()
        #expect(config.signal == .fixed(.ppg))
        #expect(config.detector.maxThresholdBpm == 4)
        #expect(config.watch.weakCoverage == 0.3)
        #expect(config.watch.hold == false)
        #expect(config.gameTiming.beatSeconds == 7)
        #expect(config.crossOffMinPeak == 5)
        #expect(config.game.select == .crossoff)
        #expect(CardCrossOff.config(beats: 1).game.breathsPerWord == 1)
    }

    @Test func nothingCountsUntilARoundStartsAndABigBreathStartsIt() {
        let round = CardCrossOff(cards: cards(["Yes", "No", "Help", "Water"]))!
        round.handle(.tick(0))
        #expect(round.state.started == false)
        #expect(round.handle(normal(2)).picked == nil)
        #expect(round.state.started == false, "a normal breath doesn't start it")
        round.handle(big(5))
        #expect(round.state.started)
    }

    /// A breath counts for the beat it began in (7 s beats, started at 10): B in beat 0 and B in beat 1 is the first card.
    @Test func breatheBreatheSelectsTheFirstCard() {
        let round = started()
        let picked = run(round, from: 0, to: 40, breaths: [big(2), big(9)])
        #expect(picked?.text == "Yes" && picked?.slot == 1)
        #expect(round.pickedSlot == 1)
    }

    @Test func breatheThenHoldSelectsTheSecondCard() {
        let round = started()
        #expect(run(round, from: 0, to: 40, breaths: [big(2)])?.text == "No")
    }

    @Test func holdThenBreatheSelectsTheThirdCard() {
        let round = started()
        #expect(run(round, from: 0, to: 40, breaths: [big(9)])?.text == "Help")
    }

    @Test func sittingStillSelectsTheFourthCard() {
        let round = started()
        #expect(run(round, from: 0, to: 40)?.text == "Water")
    }

    @Test func normalBreathingReadsAsHold() {
        let round = started()
        #expect(run(round, from: 0, to: 40, breaths: [normal(2), normal(9)])?.text == "Water")
    }

    @Test func aTwoCardRoundNeedsOneBeat() {
        let breathe = started(["Coffee", "Tea"])
        #expect(run(breathe, from: 0, to: 25, breaths: [big(2)])?.text == "Coffee")
        let hold = started(["Coffee", "Tea"])
        #expect(run(hold, from: 0, to: 25)?.text == "Tea")
    }

    @Test func aCodeWithNoCardGoesBackToTheStart() {
        // Three cards: H·H has none. The round restarts instead of picking anything.
        let round = started(["A", "B", "C"])
        let picked = run(round, from: 0, to: 20)
        #expect(picked == nil)
        #expect(round.pickedSlot == nil)
        #expect(round.state.inputs.isEmpty, "back at the first beat")
    }

    @Test func theFormingPickIsShownWhileTheBeatRuns() {
        let round = started()
        _ = run(round, from: 0, to: 7.5, breaths: [big(2)])
        #expect(round.state.beat == 1, "the second beat is open after the first read B")
        #expect(round.state.inputs.isEmpty || round.state.inputs == [B])
        // After B in the first beat only the codes that start with B are still live.
        _ = run(round, from: 7.6, to: 11)
        #expect(round.state.live == [1, 2])
    }

    @Test func holdingAfterTheFirstBeatCrossesOutTheB_Cards() {
        let round = started()
        _ = run(round, from: 0, to: 11)
        #expect(round.state.live == [3, 4], "a hold in beat 1 leaves H·B and H·H")
        #expect(round.state.inputs == [H])
    }

    @Test func oncePickedNothingMoves() {
        let round = started()
        _ = run(round, from: 0, to: 40, breaths: [big(2), big(9)])
        let again = round.handle(big(50))
        #expect(again == CardCrossOff.Update())
        #expect(round.go() == CardCrossOff.Update())
    }

    @Test func sameCardsKeepsTheRoundOnlyForTheSameTexts() {
        let round = started()
        #expect(round.sameCards(as: cards(["Yes", "No", "Help", "Water"])))
        #expect(!round.sameCards(as: cards(["Yes", "No", "Help", "Thirsty"])))
        #expect(!round.sameCards(as: cards(["Yes", "No"])))
    }
}
