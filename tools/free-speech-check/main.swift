import Foundation
func check(_ condition: @autoclosure () -> Bool, _ name: String) { precondition(condition(), name); print("PASS", name) }
func choose(_ label: String, _ model: inout FreeSpeechComposer, confirm: Character = ".") -> FreeSpeechComposer.Event {
    guard let card = model.cards.first(where: {$0.label == label}) else { fatalError("Missing \(label): \(model.cards)") }
    for ch in card.code { _ = model.feed(ch) }
    return model.feed(confirm)
}
func type(_ character: Character, _ model: inout FreeSpeechComposer) {
    _ = choose("Add letter", &model)
    while let group = model.cards.first(where: {$0.label != "Search controls" && $0.label.contains(character)}) {
        _ = choose(group.label, &model)
        if group.label.count == 1 { return }
    }
    fatalError("No group")
}
let bank = BreathDictionary()
check(bank.entries.count > 250, "curated word count \(bank.entries.count)")
check(Set(bank.entries.map(\.code)).count == bank.entries.count, "unique codes")
check(bank.entries.allSatisfy { e in !bank.entries.contains { $0.code != e.code && $0.code.hasPrefix(e.code) } }, "prefix-free codes")
check(bank.entries.allSatisfy { bank.decode($0.code) == $0 && bank.lookup($0.word.uppercased()) == $0 }, "dictionary round-trip")
check(bank.lookup("i")?.code == "...." && bank.lookup("water") != nil, "frozen word codes")
check(bank.search("WA").allSatisfy { $0.word.hasPrefix("wa") } && bank.search("WA").contains { $0.word == "water" }, "case-insensitive prefix search")
var m = FreeSpeechComposer()
check(m.feed(".") == .ignored, "explicit arm")
m.start()
let menu = m.cards
_ = m.feed("."); check(m.cards == menu && m.draft.isEmpty, "menu stays frozen")
check(m.feed(".") == .preview("i") && m.draft.isEmpty, "preview is silent")
check(m.feed("-") == .rejected && m.draft.isEmpty, "reject preview")
_ = choose("i", &m); _ = choose("want", &m); _ = choose("to", &m); _ = choose("go", &m)
check(m.draft == "i want to go", "independent draft")
_ = choose("Controls", &m); _ = choose("Undo word", &m)
check(m.draft == "i want to", "undo")
_ = choose("Controls", &m); _ = choose("Search / spell", &m)
for ch in "water" { type(ch, &m) }
check(m.prefix == "water" && m.cards.contains { $0.label == "water" }, "breath prefix search")
_ = choose("water", &m)
_ = choose("Controls", &m); _ = choose("Search / spell", &m)
for ch in "zara" { type(ch, &m) }
_ = choose("Search controls", &m); _ = choose("Use spelling", &m)
check(m.draft == "i want to water zara", "out-of-bank spelling")
_ = choose("Controls", &m); _ = choose("More controls", &m); _ = choose("Dictionary code", &m)
for ch in bank.lookup("home")!.code { _ = m.feed(ch) }
check(m.candidate == "home" && !m.draft.hasSuffix("home"), "direct code preview")
_ = m.feed("."); check(m.draft.hasSuffix("home"), "direct code confirmation")
_ = choose("Controls", &m); let expected = m.draft
check(choose("Speak", &m) == .spoken(expected) && m.draft.isEmpty, "explicit speech")
_ = m.feed("."); check(m.feed("-", reliable:false) == .invalid && m.pattern.isEmpty, "uncertain input resets")
m.stop(); check(m.feed(".") == .ignored, "stop disarms")
