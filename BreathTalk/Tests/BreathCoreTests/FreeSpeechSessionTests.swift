import Foundation
import Testing
@testable import BreathCore

@MainActor private final class FreeSpeechDriver {
    let session: FreeSpeechSession
    var time = 0.0
    var sequence: UInt64 = 0
    init(_ session: FreeSpeechSession) { self.session = session }
    @discardableResult func breath(_ char: Character, uncertain: Bool = false) -> FreeSpeechSession.Outcome {
        time += 1; sequence += 1
        return session.receive(Symbol(kind: SymbolKind(rawValue: char)!, uncertain: uncertain), sequence: sequence,
                               capturedAt: time, now: time, signalOK: true)
    }
    @discardableResult func choose(_ label: String, confirmation: Character = ".") -> FreeSpeechSession.Outcome {
        guard let card = session.composer.cards.first(where: { $0.label == label }) else { fatalError("Missing \(label)") }
        for char in card.code { _ = breath(char) }
        return breath(confirmation)
    }
    func spell(_ word: String) {
        choose("Controls"); choose("Search / spell")
        for char in word {
            choose("Add letter")
            while let group = session.composer.cards.first(where: { $0.label != "Search controls" && $0.label.contains(char) }) {
                choose(group.label)
                if group.label.count == 1 { break }
            }
        }
        choose("Search controls"); choose("Use spelling")
    }
    @discardableResult func speak() -> FreeSpeechSession.Outcome { choose("Controls"); return choose("Speak") }
}
private func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    #expect(condition(), Comment(rawValue: name))
}

struct FreeSpeechSessionTests {
    @Test @MainActor func learningRoutingAndDictionary() {
        let store = InMemoryVocabularyStore()
        let session = FreeSpeechSession(store: store, timing: .direct, clock: { Date(timeIntervalSince1970: 1000) })
        let d = FreeSpeechDriver(session)
        check(!session.arm(at: 0, cleanBoundary: false, signalReady: true), "reject unsafe mode boundary")
        check(!session.arm(at: 0, cleanBoundary: true, signalReady: false), "reject unready signal")
        check(session.arm(at: 0, cleanBoundary: true, signalReady: true), "arm at clean boundary")
        check(session.waveChoices.map(\.code) == session.composer.cards.map(\.code), "Steven wave choice patterns")
        check(session.search("WA").contains { $0.word == "water" && $0.permanentCode != nil && $0.morseCode == ".-- .- - . .-." }, "dictionary and standard Morse lookup")
        check(session.instruction(for: "a-b").morseCode == nil, "do not silently drop unsupported punctuation")
        check(d.breath(".") == .composition(.pending) && session.remaining == [0,1], "wave narrowing")
        check(session.receive(Symbol(kind: .dot), sequence: 1, capturedAt: 1, now: 1, signalOK: true) == .ignored && session.composer.pattern == ".", "duplicate ignored")
        check(d.breath(".") == .composition(.preview("i")) && session.composer.draft.isEmpty, "silent preview")
        check(d.breath("-") == .composition(.rejected) && store.saved == nil, "reject does not learn")
        d.choose("i"); d.choose("want")
        check(store.saved == nil && session.composer.draft == "i want", "draft does not learn")
        check(d.speak() == .composition(.spoken("i want")), "only Speak emits sentence")
        check(store.saved?.bigrams["i"]?["want"] == 1, "Steven word-pair learning")
        d.choose("i")
        check(session.composer.cards.first?.label == "want", "personalized next word")
        d.choose("Controls"); d.choose("Undo word")
        d.spell("zara"); check(d.speak() == .composition(.spoken("zara")), "new word spoken")
        check(session.search("zara").isEmpty, "first use not yet learned")
        d.spell("zara"); d.speak()
        check(session.search("zara").first?.word == "zara" && session.search("zara").first?.permanentCode == nil, "second use searchable without altering stable dictionary")
        let reloaded = FreeSpeechSession(store: store)
        check(reloaded.search("zara").first?.morseCode == "--.. .- .-. .-", "local vocabulary reload")
        let frozen = session.composer.dictionary.entries.map(\.code)
        check(frozen == BreathDictionary().entries.map(\.code), "all permanent codes unchanged")
        d.breath("."); d.time += 9
        check(session.tick(at: d.time, signalOK: true, pending: true) == .ignored && session.composer.pattern == ".", "forming breath holds step timer")
        d.time += 10
        check(session.tick(at: d.time, signalOK: true) == .reset && session.composer.pattern.isEmpty, "step timeout resets")
        d.breath("."); check(d.breath("-", uncertain: true) == .composition(.invalid) && session.composer.pattern.isEmpty, "uncertain breath resets")
        d.time += 45
        check(session.tick(at: d.time, signalOK: true) == .disarmed && !session.composer.armed, "idle disarms")
        check(session.arm(at: d.time, cleanBoundary: true, signalReady: true), "explicit re-arm")
        check(session.receive(Symbol(kind: .dot), sequence: d.sequence + 1, capturedAt: d.time - 1, now: d.time + 1, signalOK: true) == .ignored, "stale pre-arm breath ignored")
        d.time += 2
        check(session.tick(at: d.time, signalOK: false) == .disarmed, "signal loss disarms")
        check(session.arm(at: d.time, cleanBoundary: true, signalReady: true), "re-arm after loss")
        session.changeTiming(.perSecondHeartRate)
        check(!session.composer.armed && d.breath(".") == .ignored, "source change disarms")
        let fresh = FreeSpeechSession(timing: .direct)
        let f = FreeSpeechDriver(fresh)
        check(fresh.arm(at: 0, cleanBoundary: true, signalReady: true), "memory-only session arms")
        f.choose("i")
        fresh.stop()
        check(fresh.composer.draft == "i" && !fresh.composer.armed, "stop preserves confirmed draft")
        check(fresh.arm(at: f.time, cleanBoundary: true, signalReady: true), "resume preserves draft")
        check(f.speak() == .composition(.spoken("i")), "memory-only confirmed speech")
        var core = FreeSpeechComposer()
        core.start()
        let before = core.cards
        _ = core.feed(".")
        core.personalize(preferred: ["zara"], known: ["zara"])
        check(core.cards == before && core.pattern == ".", "personalization cannot relabel in-flight code")
        core.resetInput()
        core.personalize(preferred: ["zara"], known: ["zara"])
        check(core.cards.first?.label == "zara" && core.searchWords("za").contains("zara"), "personalize only at clean boundary")
    }
}
