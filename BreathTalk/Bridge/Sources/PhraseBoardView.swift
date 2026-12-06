import SwiftUI
import BreathLink

/// What the Mac is spelling: the word, the dots and dashes of the letter being breathed, and what's been said.
struct TalkSection: View {
    let screen: ScreenState?
    /// The phrase about to be said has a board card, and the board shows its banner; otherwise (a learned phrase) this
    /// does.
    let onBoard: Bool

    var body: some View {
        Section("Talk") {
            if let screen {
                HStack(alignment: .center, spacing: 12) {
                    Text(screen.word.isEmpty ? "–" : screen.word)
                        .themeType(.title)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    MorseCode(screen.symbols, size: .m)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Morse.glyphs(screen.symbols))
                        .accessibilityHidden(screen.symbols.isEmpty)
                    Spacer()
                    Label(screen.ready ? "Ready" : "Breathing in…", systemImage: screen.ready ? "checkmark.circle" : "wind")
                        .foregroundStyle(screen.ready ? Theme.textPrimary : Theme.textSecondary)
                        .themeType(.callout)
                }
                if let signal = screen.signal {
                    WarningLabel(text: signal)
                }
                if !screen.said.isEmpty {
                    LabeledContent("Said", value: screen.said.joined(separator: " · "))
                }
                if !onBoard, let shortcut = screen.phrase, let speaksIn = screen.speaksIn {
                    SpeakingSoonBanner(title: screen.phraseText ?? shortcut,
                                       line: "\(shortcut) → “\(screen.phraseText ?? shortcut)” in \(speaksIn) s",
                                       caption: PhraseBoardSection.caption(screen),
                                       seconds: speaksIn, from: speaksIn)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                if let spoken = screen.spoken {
                    LabeledContent("Spoke", value: "“\(spoken)”")
                }
            } else {
                Text("Waiting for the Mac…").foregroundStyle(Theme.textSecondary)
            }
        }
        .listRowBackground(Theme.card)
    }
}

/// Every phrase shortcut: breathe it, stay still, and the Mac says the phrase. The one about to be said is highlighted,
/// with the Mac's countdown in a "speaking soon" banner above the grid.
struct PhraseBoardSection: View {
    let board: [BoardPhrase]
    let emergency: String
    let screen: ScreenState?
    let countdownFrom: Int?

    var body: some View {
        Section {
            VStack(spacing: 10) {
                if let screen, let active = board.first(where: { $0.shortcut == screen.phrase }),
                   let speaksIn = screen.speaksIn {
                    SpeakingSoonBanner(title: active.text, line: nil, caption: Self.caption(screen),
                                       seconds: speaksIn, from: max(countdownFrom ?? speaksIn, speaksIn))
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 8) {
                    ForEach(board, id: \.shortcut) { phrase in
                        card(phrase, active: screen?.phrase == phrase.shortcut)
                    }
                }
                if !emergency.isEmpty {
                    sosRow
                }
            }
            .padding(.vertical, 4)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        } header: {
            Text("Phrase board")
        } footer: {
            Text("Breathe a shortcut with nothing said yet, then stay still: the Mac says the phrase. Breathe again before the countdown says to and you keep spelling instead.")
        }
    }

    private func card(_ phrase: BoardPhrase, active: Bool) -> some View {
        PhraseCard(text: phrase.text, code: phrase.code, letter: phrase.shortcut, selected: active)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(phrase.shortcut), \(phrase.text)")
            .accessibilityValue("\(Morse.glyphs(phrase.code)) · \(phrase.breaths) breath\(phrase.breaths == 1 ? "" : "s")"
                                + (active ? ", about to be said" : ""))
    }

    private var sosRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("SOS").themeType(.subheadStrong)
                HStack(spacing: 3) {
                    ForEach(Array("...---...".enumerated()), id: \.offset) { _, symbol in
                        Capsule().frame(width: symbol == "." ? 8 : 20, height: 8)
                    }
                }
            }
            .padding(.leading, 12)
            .padding(.trailing, 14)
            .padding(.vertical, 8)
            .background(Theme.dangerSoft, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.danger, lineWidth: Theme.Stroke.hairline))
            Text("“\(emergency)”, twice · 9 breaths in one run")
                .themeType(.footnote)
        }
        .foregroundStyle(Theme.danger)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("SOS")
        .accessibilityValue("“\(emergency)”, twice. \(Morse.glyphs("...---...")) · 9 breaths in one run")
    }

    static func caption(_ screen: ScreenState) -> String {
        guard let within = screen.breatheWithin, within > 0 else { return "Stay still to say it" }
        return "Stay still to say it · breathe within \(within) s to keep spelling"
    }
}

/// The phrase about to be said: a soft blue banner with the Mac's countdown in a small ring.
private struct SpeakingSoonBanner: View {
    let title: String
    /// The shortcut line for a phrase that isn't on the board.
    let line: String?
    let caption: String
    let seconds: Int
    let from: Int

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.highlightCard, style: .continuous)
        HStack(spacing: 14) {
            RingTimer(value: "\(seconds)", fraction: from > 0 ? Double(seconds) / Double(from) : 0, size: .s)
                .animation(.linear(duration: 1), value: seconds)
                .accessibilityLabel("\(seconds) seconds")
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .themeType(.headline)
                    .foregroundStyle(Theme.textPrimary)
                if let line {
                    Text(line)
                        .themeType(.subheadStrong)
                        .foregroundStyle(Theme.textPrimary)
                }
                Text(caption)
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .background(Theme.accentSoft, in: shape)
        .overlay(shape.strokeBorder(Theme.accent, lineWidth: Theme.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }
}

private enum Morse {
    /// ".- " → "· –", easier to read than ASCII dots and dashes.
    static func glyphs(_ code: String) -> String {
        String(code.map { $0 == "." ? "·" : $0 == "-" ? "–" : $0 })
    }
}
