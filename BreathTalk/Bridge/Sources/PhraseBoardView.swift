import SwiftUI
import BreathLink

/// What the Mac is saying: the word being spelled (or the last thing spoken) in the voice face, with the dots and
/// dashes of the letter being breathed under it.
struct SayingCard: View {
    let screen: ScreenState?
    /// The phrase about to be said has a board card, and the board shows its countdown; otherwise (a learned phrase)
    /// this does.
    let onBoard: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s3) {
            SectionLabel("Saying")
            if let screen {
                Text(Self.headline(screen))
                    .themeType(.voiceLarge)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier("bridge.saying")
                HStack(spacing: Theme.Space.s3) {
                    PhraseCode(code: screen.symbols, tint: Theme.breath)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Morse.glyphs(screen.symbols))
                        .accessibilityHidden(screen.symbols.isEmpty)
                    Spacer(minLength: Theme.Space.s2)
                    Text(Self.status(screen))
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, Theme.Space.s4)
                .frame(minHeight: Theme.Size.hitTarget + Theme.Space.s3)
                .background(Theme.surfaceSunken, in: RoundedRectangle(cornerRadius: Theme.Radius.md, style: .continuous))
                .accessibilityElement(children: .combine)
                if !screen.said.isEmpty {
                    Text("Said: \(screen.said.joined(separator: " · "))")
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                if let signal = screen.signal {
                    Banner(kind: .caution, title: signal)
                }
                if !onBoard, let shortcut = screen.phrase, let speaksIn = screen.speaksIn {
                    let text = screen.phraseText ?? shortcut
                    VStack(alignment: .leading, spacing: Theme.Space.s1) {
                        Text(text)
                            .themeType(.voiceMedium)
                            .foregroundStyle(Theme.textPrimary)
                        Text("\(shortcut) · speaking in \(speaksIn) s · \(PhraseBoard.caption(screen))")
                            .themeType(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .highlightCard()
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text("Waiting for the Mac…")
                    .themeType(.body)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("bridge.saying")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    /// The word being spelled; between words, the last thing spoken.
    private static func headline(_ screen: ScreenState) -> String {
        if !screen.word.isEmpty { return screen.word }
        if let spoken = screen.spoken { return spoken }
        return "–"
    }

    private static func status(_ screen: ScreenState) -> String {
        if !screen.ready { return "Breathing in…" }
        if screen.word.isEmpty, screen.spoken != nil { return "Spoken just now" }
        return "Ready"
    }
}

/// Every phrase shortcut: breathe it, stay still, and the Mac says the phrase. The one about to be said turns glow,
/// with the Mac's countdown on its card.
struct PhraseBoard: View {
    let board: [BoardPhrase]
    let emergency: String
    let screen: ScreenState?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s3) {
            HStack(alignment: .firstTextBaseline) {
                SectionLabel("Phrases")
                Spacer(minLength: Theme.Space.s2)
                Text("Breathe a letter, then rest")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(board, id: \.shortcut) { phrase in
                card(phrase)
            }
            if !emergency.isEmpty {
                sosRow
                    .padding(.top, Theme.Space.s1)
            }
        }
    }

    private func card(_ phrase: BoardPhrase) -> some View {
        let active = screen?.phrase == phrase.shortcut
        let speaksIn = active ? screen?.speaksIn : nil
        let counting = speaksIn != nil
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.phraseCard, style: .continuous)
        return VStack(alignment: .leading, spacing: Theme.Space.s2) {
            HStack(alignment: .firstTextBaseline) {
                Text(phrase.text)
                    .themeType(.voiceMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Theme.Space.s2)
                Text(phrase.shortcut)
                    .font(Theme.Font.code)
                    .foregroundStyle(counting ? Theme.glow : Theme.textSecondary)
            }
            HStack(spacing: Theme.Space.s3) {
                PhraseCode(code: phrase.code, tint: counting ? Theme.glow : Theme.breath)
                Spacer(minLength: Theme.Space.s2)
                if let speaksIn, let screen {
                    Text("Speaking in \(speaksIn) s · \(Self.caption(screen))")
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.horizontal, Theme.Space.s4)
        .padding(.vertical, Theme.Space.s3)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.phraseCard, alignment: .leading)
        .background(counting ? Theme.glowTint : active ? Theme.breathTint : Theme.card, in: shape)
        .overlay(shape.strokeBorder(counting ? Theme.glow : active ? Theme.breath : Theme.strokeSubtle,
                                    lineWidth: active ? Theme.Stroke.selected : Theme.Stroke.hairline))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(phrase.shortcut), \(phrase.text)")
        .accessibilityValue("\(Morse.glyphs(phrase.code)) · \(phrase.breaths) breath\(phrase.breaths == 1 ? "" : "s")"
                            + (active ? ", about to be said" : "")
                            + (speaksIn.map { ", in \($0) seconds" } ?? ""))
    }

    private var sosRow: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            HStack(spacing: Theme.Space.s2) {
                Text("SOS").themeType(.subheadStrong)
                PhraseCode(code: "...---...", tint: Theme.danger)
            }
            .padding(.leading, Theme.Space.s3)
            .padding(.trailing, Theme.Space.s4)
            .padding(.vertical, Theme.Space.s2)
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
        guard let within = screen.breatheWithin, within > 0 else { return "stay still to say it" }
        return "breathe within \(within) s to cancel"
    }
}

/// A "." / "-" code as dots and capsules in one tint: breath on the board, glow on the phrase being counted down.
private struct PhraseCode: View {
    let code: String
    let tint: Color

    var body: some View {
        HStack(spacing: Theme.Space.s1) {
            ForEach(Array(code.enumerated()), id: \.offset) { _, char in
                if char == "." || char == "-" {
                    Capsule()
                        .fill(tint)
                        .frame(width: char == "." ? Theme.Space.s3 - 2 : Theme.Space.s5 + 2, height: Theme.Space.s3 - 2)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private enum Morse {
    /// ".- " → "· –", easier to read than ASCII dots and dashes.
    static func glyphs(_ code: String) -> String {
        String(code.map { $0 == "." ? "·" : $0 == "-" ? "–" : $0 })
    }
}
