import Foundation
import Testing
@testable import BreathCore

// The Conversation tab's breath / hold picking, end to end on timed breaths (7 s beats from the start at 0; a breath
// counts for the beat it began in), and the board the panel draws from. Small copies of CardCrossOffTests' helpers.

private let B = BeatSymbol.breath, H = BeatSymbol.hold

private func cards(_ texts: [String]) -> [ConversationCard] {
    texts.enumerated().map { ConversationCard(slot: $0.offset + 1, code: ConversationExchange.slotCodes[$0.offset % 4], text: $0.element, source: "rules") }
}

/// A big detected breath (well over the 6σ filter) that began at `start`.
private func big(_ start: Double, length: Double = 2) -> SourceEvent {
    .breath(BreathEvent(start: start, end: start + length, width: length, rise: length / 2, climb: length / 2, peak: 12, origin: .detected))
}

/// A normal breath, under the filter: left out, so it reads as a hold.
private func normal(_ start: Double) -> SourceEvent {
    .breath(BreathEvent(start: start, end: start + 2, width: 2, rise: 1, climb: 1, peak: 2.5, origin: .detected))
}

/// Runs the round like the phone: ticks every 0.1 s from `from` to `to`, with the breaths that arrive (each reported at
/// its end), and the board following along. The board takes the first breath pick, as `choose` does. Returns it.
@discardableResult
private func run(_ round: CardCrossOff, from: Double, to: Double, breaths: [SourceEvent] = [],
                 board: inout CardCrossOffBoard) -> CardCodes.Assignment? {
    var pending = breaths.compactMap { event -> (Double, SourceEvent)? in
        if case .breath(let b) = event { return (b.end, event) } else { return nil }
    }.sorted { $0.0 < $1.0 }
    var picked: CardCodes.Assignment?
    func take(_ update: CardCrossOff.Update, at t: Double) {
        board.observe(round.assignments, state: round.state, at: t)
        guard picked == nil, let pick = update.picked else { return }
        picked = pick
        board.pick(slot: pick.slot, via: "breathhold", at: t)
    }
    for t in stride(from: from, through: to + 1e-9, by: 0.1) {
        while let next = pending.first, next.0 <= t {
            pending.removeFirst()
            take(round.handle(next.1), at: t)
        }
        take(round.handle(.tick(t)), at: t)
    }
    return picked
}

@discardableResult
private func run(_ round: CardCrossOff, from: Double, to: Double, breaths: [SourceEvent] = []) -> CardCodes.Assignment? {
    var board = CardCrossOffBoard()
    return run(round, from: from, to: to, breaths: breaths, board: &board)
}

/// A round on `texts`, started with Start at 0.
private func started(_ texts: [String]) -> CardCrossOff {
    let round = CardCrossOff(cards: cards(texts))!
    round.handle(.tick(0))
    round.go()
    return round
}

private let four = ["Yes", "No", "Help", "Water"]

@Suite struct ConversationCrossOffFlowTests {
    // MARK: Cards

    @Test func twoCardsTakeOneBeat() {
        #expect(run(started(["Coffee", "Tea"]), from: 0, to: 25, breaths: [big(2)])?.slot == 1, "B picks card 1")
        #expect(run(started(["Coffee", "Tea"]), from: 0, to: 25)?.slot == 2, "H picks card 2")
        let round = started(["Coffee", "Tea"])
        #expect(round.state.beatCount == 1)
        #expect(round.assignments.map(\.label) == ["B", "H"])
    }

    @Test func threeCardsPickByTheirCodesAndHoldHoldGoesBack() {
        #expect(run(started(["A", "B", "C"]), from: 0, to: 30, breaths: [big(2), big(9)])?.slot == 1, "B·B")
        #expect(run(started(["A", "B", "C"]), from: 0, to: 30, breaths: [big(2)])?.slot == 2, "B·H")
        #expect(run(started(["A", "B", "C"]), from: 0, to: 30, breaths: [big(9)])?.slot == 3, "H·B")
        let round = started(["A", "B", "C"])
        #expect(run(round, from: 0, to: 20) == nil, "no card has H·H")
        #expect(round.pickedSlot == nil)
        #expect(round.state.inputs.isEmpty, "back at the first beat")
        #expect(round.state.live == [1, 2, 3])
    }

    @Test func fourCardsEachCodePicksItsCard() {
        #expect(run(started(four), from: 0, to: 30, breaths: [big(2), big(9)])?.text == "Yes")
        #expect(run(started(four), from: 0, to: 30, breaths: [big(2)])?.text == "No")
        #expect(run(started(four), from: 0, to: 30, breaths: [big(9)])?.text == "Help")
        #expect(run(started(four), from: 0, to: 30)?.text == "Water")
        #expect(run(started(four), from: 0, to: 30, breaths: [normal(2), normal(9)])?.text == "Water", "normal breaths read as holds")
    }

    @Test func fiveOrMoreCardsCodeOnlyTheFirstFour() {
        let texts = ["Yes", "No", "Help", "Water", "Later", "Maybe"]
        let round = started(texts)
        #expect(round.assignments.map(\.slot) == [1, 2, 3, 4])
        #expect(round.assignments.map(\.label) == ["B·B", "B·H", "H·B", "H·H"])
        #expect(run(started(texts), from: 0, to: 30, breaths: [big(2), big(9)])?.slot == 1)
        #expect(run(started(texts), from: 0, to: 30, breaths: [big(2)])?.slot == 2)
        #expect(run(started(texts), from: 0, to: 30, breaths: [big(9)])?.slot == 3)
        #expect(run(started(texts), from: 0, to: 30)?.slot == 4, "H·H picks card 4, not a 5th")
    }

    // MARK: Start / Reset

    @Test func nothingCountsBeforeStart() {
        let round = CardCrossOff(cards: cards(four))!
        #expect(run(round, from: 0, to: 30, breaths: [normal(2), normal(9)]) == nil)
        #expect(round.state.started == false)
        #expect(round.state.inputs.isEmpty)
        round.go()
        #expect(round.state.started, "Start runs the round")
        #expect(round.state.beat == 0)
    }

    @Test func resetClearsTheBeatsAndRestartsTheClockFromTheReset() {
        let round = started(four)
        run(round, from: 0, to: 11)
        #expect(round.state.inputs == [H])
        #expect(round.state.live == [3, 4])
        round.reset()
        #expect(round.state.inputs.isEmpty)
        #expect(round.state.live == [1, 2, 3, 4], "every card is back in play")
        #expect(round.state.started)
        // Beats now run from 11: [11, 18) and [18, 25). A breath in each is B·B.
        #expect(run(round, from: 11.1, to: 40, breaths: [big(13), big(20)])?.text == "Yes")
    }

    @Test func startAndResetDoNothingOncePicked() {
        let round = started(four)
        #expect(run(round, from: 0, to: 30, breaths: [big(2)])?.slot == 2)
        let before = round.state
        #expect(round.go() == CardCrossOff.Update())
        #expect(round.reset() == CardCrossOff.Update())
        #expect(round.state == before)
        #expect(round.pickedSlot == 2)
    }

    // MARK: Board

    @Test func theBoardStampsCrossedOffCardsAndFadesThemOverPointFourSeconds() {
        let round = started(four)
        var board = CardCrossOffBoard()
        run(round, from: 0, to: 11, board: &board)
        #expect(board.crossedOff == [1, 2], "a hold in beat 1 crosses off B·B and B·H")
        #expect(board.inputs == [H])
        #expect(board.beatCount == 2)
        let crossed = board.crossedAt[1]!
        #expect(crossed > 6 && crossed < 11)
        #expect(board.fade(1, at: crossed) == 0)
        #expect(abs(board.fade(1, at: crossed + 0.2) - 0.5) < 1e-9, "half faded at 0.2 s")
        #expect(board.fade(1, at: crossed + 0.4) == 1, "fully faded at 0.4 s")
        #expect(board.fade(1, at: crossed + 5) == 1)
        #expect(board.fade(3, at: crossed + 5) == 0, "a card in play doesn't fade")
    }

    @Test func nothingIsCrossedOffBeforeTheStart() {
        let round = CardCrossOff(cards: cards(four))!
        var board = CardCrossOffBoard()
        run(round, from: 0, to: 20, board: &board)
        #expect(board.crossedOff.isEmpty)
        #expect(board.assignments == round.assignments)
    }

    @Test func resetClearsTheStampsAndNewCardsStartAFreshBoard() {
        let round = started(four)
        var board = CardCrossOffBoard()
        run(round, from: 0, to: 11, board: &board)
        #expect(!board.crossedOff.isEmpty)
        round.reset()
        board.observe(round.assignments, state: round.state, at: 11.05)
        #expect(board.crossedOff.isEmpty, "Reset puts every card back")
        #expect(board.inputs.isEmpty)

        run(round, from: 11.1, to: 22, board: &board)
        board.pick(slot: 3, via: "tap", at: 22)
        let fresh = started(["Coffee", "Tea"])
        board.observe(fresh.assignments, state: fresh.state, at: 23)
        #expect(board.assignments.map(\.text) == ["Coffee", "Tea"])
        #expect(board.crossedOff.isEmpty && board.pickedSlot == nil && board.pickedVia == nil)
        #expect(board.beatCount == 1)
    }

    @Test func aTapPickFadesTheOthersAndALaterBreathPickIsRejected() {
        let round = started(four)
        var board = CardCrossOffBoard()
        run(round, from: 0, to: 3, board: &board)
        let took1 = board.pick(slot: 2, via: "tap", at: 3)
        #expect(took1)
        #expect(board.pickedSlot == 2 && board.pickedVia == "tap")
        #expect(board.crossedOff == [1, 3, 4])
        #expect(board.fade(2, at: 10) == 0, "the picked card stays")
        #expect(board.fade(1, at: 3.5) == 1)
        let took2 = board.pick(slot: 1, via: "breathhold", at: 4)
        #expect(!took2, "the first pick wins")
        #expect(board.pickedSlot == 2 && board.pickedVia == "tap")
        // The board holds still once picked, whatever the round does next.
        board.observe(round.assignments, state: round.state, at: 5)
        #expect(board.crossedOff == [1, 3, 4])
    }

    @Test func aFifthCardCanBeTapped() {
        let round = started(["Yes", "No", "Help", "Water", "Later"])
        var board = CardCrossOffBoard()
        run(round, from: 0, to: 2, board: &board)
        #expect(board.label(slot: 5) == nil, "no code: a tap card")
        let took3 = board.pick(slot: 5, via: "tap", at: 2)
        #expect(took3)
        #expect(board.pickedSlot == 5)
        #expect(board.crossedOff == [1, 2, 3, 4])
    }

    @Test func aBreathPickFlowsThroughTheBoard() {
        let round = started(four)
        var board = CardCrossOffBoard()
        let picked = run(round, from: 0, to: 30, breaths: [big(2), big(9)], board: &board)
        #expect(picked?.slot == 1)
        #expect(board.pickedSlot == 1 && board.pickedVia == "breathhold")
        #expect(board.crossedOff == [2, 3, 4])
        #expect(board.inputs == [B, B], "the beats read when the pick came, got \(board.inputs)")
        let took4 = board.pick(slot: 4, via: "tap", at: 31)
        #expect(!took4, "a tap after the breath pick sends nothing")
    }
}
