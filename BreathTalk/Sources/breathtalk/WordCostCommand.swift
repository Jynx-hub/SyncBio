import Foundation
import BreathCore

/// `breathtalk word-cost`: breaths and picks per word on fixed sample sentences, before (vocabulary ranking alone) and
/// after (with the sentence, sentences said before and the caregiver's question). Local only: no band, network or audio.
enum WordCostCommand {
    static func run(_ options: inout Options) throws {
        let passes = try options.int("passes") ?? 2
        guard passes >= 1 else { throw CLIError("--passes must be at least 1") }
        try options.checkAllUsed()
        let before = WordCost.run(passes: passes, context: false)
        let after = WordCost.run(passes: passes, context: true)
        print("word cost · \(before.sentences) sentences × \(passes) passes · \(before.words) words")
        print("before: \(line(before))")
        print("after:  \(line(after))")
    }

    static func line(_ r: WordCost.Report) -> String {
        func pct(_ x: Double) -> String { "\(Int((x * 100).rounded()))%" }
        let missing = r.notOffered > 0 ? " · \(r.notOffered) not offered" : ""
        return String(format: "morse %.1f breaths/word (spelled %.1f)", r.morsePerWord, r.spelledPerWord)
            + " · game first choice \(pct(r.firstChoiceRate)) · first page \(pct(r.firstPageRate))"
            + String(format: " · %.1f pages waited", r.pagesPerWord) + missing
    }
}
