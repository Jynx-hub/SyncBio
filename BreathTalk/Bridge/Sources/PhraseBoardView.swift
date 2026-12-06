import SwiftUI
import BreathLink

/// What the Mac is spelling: the word, the dots and dashes of the letter being breathed, and what's been said.
struct TalkSection: View {
    let screen: ScreenState?
    /// The phrase about to be said has a board row, which shows its countdown; otherwise (a learned phrase) this does.
    let onBoard: Bool

    var body: some View {
        Section("Talk") {
            if let screen {
                HStack(alignment: .firstTextBaseline) {
                    Text(screen.word.isEmpty ? "–" : screen.word)
                        .font(.system(.largeTitle, design: .monospaced).bold())
                    Text(Morse.glyphs(screen.symbols))
                        .font(.system(.title2, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Label(screen.ready ? "Ready" : "Breathing in…", systemImage: screen.ready ? "checkmark.circle" : "wind")
                        .foregroundStyle(screen.ready ? .green : .orange)
                        .font(.callout)
                }
                if let signal = screen.signal {
                    Label(signal, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                }
                if !screen.said.isEmpty {
                    LabeledContent("Said", value: screen.said.joined(separator: " · "))
                }
                if !onBoard, let shortcut = screen.phrase, let speaksIn = screen.speaksIn {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(shortcut) → “\(screen.phraseText ?? shortcut)” in \(speaksIn) s").fontWeight(.semibold)
                        Text(PhraseBoardSection.caption(screen)).font(.caption)
                    }
                    .foregroundStyle(.tint)
                }
                if let spoken = screen.spoken {
                    LabeledContent("Spoke", value: "“\(spoken)”")
                }
            } else {
                Text("Waiting for the Mac…").foregroundStyle(.secondary)
            }
        }
    }
}

/// Every phrase shortcut: breathe it, stay still, and the Mac says the phrase. The one about to be said is highlighted
/// with the Mac's countdown.
struct PhraseBoardSection: View {
    let board: [BoardPhrase]
    let emergency: String
    let screen: ScreenState?
    let countdownFrom: Int?

    var body: some View {
        Section {
            ForEach(board, id: \.shortcut) { phrase in
                row(phrase, active: screen?.phrase == phrase.shortcut)
            }
            if !emergency.isEmpty {
                HStack(spacing: 12) {
                    Text("SOS").font(.system(.headline, design: .monospaced)).frame(width: 44, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("“\(emergency)”, twice")
                        Text("\(Morse.glyphs("...---...")) · 9 breaths in one run")
                            .font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }
                .foregroundStyle(.red)
            }
        } header: {
            Text("Phrase board")
        } footer: {
            Text("Breathe a shortcut with nothing said yet, then stay still: the Mac says the phrase. Breathe again before the countdown says to and you keep spelling instead.")
        }
    }

    private func row(_ phrase: BoardPhrase, active: Bool) -> some View {
        HStack(spacing: 12) {
            Text(phrase.shortcut)
                .font(.system(.headline, design: .monospaced))
                .frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(phrase.text).fontWeight(active ? .semibold : .regular)
                Text("\(Morse.glyphs(phrase.code)) · \(phrase.breaths) breath\(phrase.breaths == 1 ? "" : "s")")
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                if active, let screen {
                    Text(Self.caption(screen))
                        .font(.caption)
                        .foregroundStyle(.tint)
                }
            }
            Spacer()
            if active, let speaksIn = screen?.speaksIn {
                CountdownRing(seconds: speaksIn, from: max(countdownFrom ?? speaksIn, speaksIn))
            }
        }
        .listRowBackground(active ? Color.accentColor.opacity(0.15) : nil)
        .accessibilityElement(children: .combine)
    }

    static func caption(_ screen: ScreenState) -> String {
        guard let within = screen.breatheWithin, within > 0 else { return "Stay still to say it" }
        return "Stay still to say it · breathe within \(within) s to keep spelling"
    }
}

/// The seconds left, in a ring that empties as the phrase gets closer.
private struct CountdownRing: View {
    let seconds: Int
    let from: Int

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 4)
            Circle()
                .trim(from: 0, to: from > 0 ? CGFloat(seconds) / CGFloat(from) : 0)
                .stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: seconds)
            Text("\(seconds)").font(.callout.monospacedDigit().bold())
        }
        .frame(width: 40, height: 40)
        .accessibilityLabel("\(seconds) seconds")
    }
}

private enum Morse {
    /// ".- " → "· –", easier to read than ASCII dots and dashes.
    static func glyphs(_ code: String) -> String {
        String(code.map { $0 == "." ? "·" : $0 == "-" ? "–" : $0 })
    }
}
