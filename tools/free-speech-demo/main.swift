import Foundation
var composer = FreeSpeechComposer()
func show() {
    print("\nDraft: \(composer.draft.isEmpty ? "(empty)" : composer.draft)")
    if !composer.prefix.isEmpty { print("Search prefix: \(composer.prefix)") }
    if composer.directDictionaryEntry { print("Enter a permanent dictionary code; then . to confirm or - to reject") }
    else { for card in composer.cards { print("  \(card.code)  \(card.label)") } }
    if let candidate = composer.candidate { print("Preview: \(candidate)  [. confirm / - reject]") }
    else if !composer.pattern.isEmpty { print("Pending: \(composer.pattern)") }
}
print("Free speech prototype (keyboard simulation, no audio output).")
print("go / stop / quit / search PREFIX / code WORD / . and - (one or more symbols)")
while true {
    show()
    print("> ", terminator: "")
    guard let line = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines) else { break }
    if line == "quit" { break }
    if line == "go" { composer.start(); continue }
    if line == "stop" { composer.stop(); continue }
    if line.hasPrefix("search ") {
        for entry in composer.search(String(line.dropFirst(7))) { print("\(entry.word): \(entry.code) (\(entry.instruction))") }
        continue
    }
    if line.hasPrefix("code ") {
        if let entry = composer.dictionary.lookup(String(line.dropFirst(5))) { print("\(entry.word): \(entry.code) (\(entry.instruction))") }
        else { print("Not in the word bank; use Search / spell.") }
        continue
    }
    guard !line.isEmpty, line.allSatisfy({ $0 == "." || $0 == "-" }) else { print("Unknown input"); continue }
    for symbol in line {
        let event = composer.feed(symbol)
        switch event {
        case .spoken(let text): print("SPEAK: \(text)")
        case .ignored: print("Not armed: enter go")
        case .invalid: print("Invalid input; try again")
        default: break
        }
        // Require a separate command after a preview so the demo cannot confirm unseen text.
        if case .preview = event { break }
    }
}
