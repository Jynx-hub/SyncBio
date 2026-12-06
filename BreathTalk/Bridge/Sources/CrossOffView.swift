import SwiftUI
import BreathCore

/// The Game tab in cross-off mode (board 02 Game): a beat card (judged beats as B/H chips, the open beat in a glow ring,
/// "Next beat in N s") over the options, each a 64 pt phrase row with its code of beats (B = breathe, H = hold). After
/// each beat the options whose code doesn't match are struck through and fade; the last one left is spoken.
/// Undo beat / More words live in `CrossOffControls`, under the "You said" card.
struct CrossOffView: View {
    var game: GameModel

    var body: some View {
        let compact = game.choices.count > 4
        VStack(spacing: Theme.Space.s3) {
            if game.inhaleExhale {
                Banner(kind: .caution, title: "Experimental: inhale / exhale",
                       message: "Breathing in or out is guessed from heart rate.")
            }
            beatCard
            if game.choices.isEmpty {
                placeholder
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    // Every row at full height when it fits; otherwise the rows scroll.
                    ViewThatFits(in: .vertical) {
                        options(at: timeline.date, compact: compact)
                        ScrollView { options(at: timeline.date, compact: compact) }
                            .scrollIndicators(.hidden)
                    }
                }
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    // MARK: Options

    private func options(at date: Date, compact: Bool) -> some View {
        VStack(spacing: compact ? Theme.Space.rowGapCompact : Theme.Space.rowGap) {
            ForEach(Array(game.choices.enumerated()), id: \.offset) { i, choice in
                row(i, choice, compact: compact, date: date)
            }
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    private enum Look { case live, highlighted, picked, crossed }

    private func row(_ i: Int, _ choice: WaveChoice, compact: Bool, date: Date) -> some View {
        // 0 while live, rising to 1 over 0.4 s once a beat crosses it off.
        let out = game.remaining.contains(i) ? 0
            : game.eliminatedAt[i].map { min(1, max(0, date.timeIntervalSince($0) / 0.4)) } ?? 1
        let reading = game.readingOptions.contains(i)
        let isTarget = i == game.target
        // The option about to be said (breathe on the next beat to say it), or the last one standing.
        let picked = i == game.previewed || (out == 0 && game.remaining.count == 1 && !game.waitingForStart)
        let look: Look = out > 0 ? .crossed : picked ? .picked : reading || isTarget ? .highlighted : .live
        let shape = RoundedRectangle(cornerRadius: compact ? Theme.Radius.rowCompact : Theme.Radius.row, style: .continuous)
        let symbols = choice.pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: game.inhaleExhale) }
        return HStack(spacing: Theme.Space.s3) {
            if isTarget {
                Image(systemName: "scope")
                    .font(Theme.Font.icon)
                    .foregroundStyle(Theme.breath)
                    .accessibilityHidden(true)
            }
            Text(choice.text)
                .font(compact ? Theme.Font.optionWordCompact : Theme.Font.optionWord)
                .foregroundStyle(Theme.textPrimary)
                .strikethrough(out > 0, color: Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if reading {
                Text("reading…")
                    .themeType(.caption)
                    .foregroundStyle(Theme.breath)
            }
            Spacer(minLength: Theme.Space.s1)
            HStack(spacing: Theme.Space.s1) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { k, symbol in
                    let judged = k < game.beatInputs.count ? game.beatInputs[k] : nil
                    CrossOffLetterChip(letter: symbol.rawValue,
                                       missed: judged.map { $0 != symbol && $0 != .neutral } ?? false,
                                       compact: compact)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, Theme.Space.s4)
        .frame(maxWidth: .infinity, minHeight: compact ? Theme.Size.rowHeightCompact : Theme.Size.rowHeight)
        .background(fill(look), in: shape)
        .overlay { border(look, shape) }
        .opacity(1 - 0.55 * out)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(out > 0 ? "\(choice.text), crossed off"
            : "\(choice.text), code \(symbols.map(GameModel.beatName).joined(separator: " ")), still possible")
        .accessibilityValue(look == .crossed ? "crossed" : look == .picked ? "picked" : "live")
        .accessibilityIdentifier("game.option.\(i)")
    }

    private func fill(_ look: Look) -> Color {
        switch look {
        case .live: Theme.surfaceRaised
        case .highlighted: Theme.breathTint
        case .picked: Theme.glowTint
        case .crossed: Theme.surface
        }
    }

    @ViewBuilder
    private func border(_ look: Look, _ shape: RoundedRectangle) -> some View {
        switch look {
        case .live: shape.strokeBorder(Theme.lineColor, lineWidth: Theme.Stroke.hairline)
        case .highlighted: shape.strokeBorder(Theme.breath, lineWidth: Theme.Stroke.selected)
        case .picked: shape.strokeBorder(Theme.glow, lineWidth: Theme.Stroke.selected)
        case .crossed: shape.strokeBorder(Theme.lineStrong, style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: [5, 4]))
        }
    }

    private var placeholder: some View {
        HStack(spacing: Theme.Space.s3) {
            ProgressView()
            Text("Getting your words…")
                .themeType(.body)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.rowHeight)
        .themeCard()
    }

    // MARK: Beats

    /// `BEAT` over the judged beats as chips, the open one in a glow ring, the beats still to come as numbers; the
    /// countdown and the legend on the right.
    private var beatCard: some View {
        HStack(alignment: .center, spacing: Theme.Space.s3) {
            VStack(alignment: .leading, spacing: Theme.Space.s2) {
                SectionLabel("Beat")
                HStack(spacing: Theme.Space.s2) {
                    ForEach(0..<max(1, game.beatCount), id: \.self) { k in
                        beatChip(k)
                    }
                }
            }
            Spacer(minLength: Theme.Space.s2)
            VStack(alignment: .trailing, spacing: Theme.Space.s2) {
                if let countdown = game.countdown {
                    Text(countdownText(countdown))
                        .font(Theme.Font.caption.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Text(game.inhaleExhale ? "I = in · E = out" : "B = breathe · H = hold")
                    .themeType(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .themeCard()
        .overlay(alignment: .bottom) {
            // How far into the open beat we are.
            if let fraction = game.beatFraction, game.beat != nil, !game.waitingForStart {
                GeometryReader { proxy in
                    Capsule().fill(Theme.breath)
                        .frame(width: proxy.size.width * min(1, max(0, fraction)), height: 3)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .frame(height: 3)
                .padding(.horizontal, Theme.Space.s5)
                .padding(.bottom, Theme.Space.s1)
                .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game.beats")
    }

    private func countdownText(_ countdown: GameModel.Countdown) -> String {
        let seconds = max(1, Int(countdown.seconds.rounded(.up)))
        if countdown.label.hasPrefix("beat") { return "Next beat in \(seconds) s" }
        return "\(countdown.label.prefix(1).uppercased())\(countdown.label.dropFirst()) · \(seconds) s"
    }

    private func beatChip(_ k: Int) -> some View {
        let judged = k < game.beatInputs.count ? game.beatInputs[k] : nil
        let open = k == game.beat && !game.waitingForStart
        let reading = k == game.readingBeat
        let accessibility = judged.map { "Beat \(k + 1), \(GameModel.beatName($0))" }
            ?? (reading ? "Beat \(k + 1), reading"
                : open ? "Beat \(k + 1), now" + (game.countdown.map { ", \(Int($0.seconds.rounded(.up))) seconds left" } ?? "")
                : "Beat \(k + 1)")
        return Group {
            if let judged {
                CrossOffLetterChip(letter: judged.rawValue)
            } else {
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                Text(reading || (open && game.beatHolding) ? "…" : open ? "?" : "\(k + 1)")
                    .font(Theme.Font.code)
                    .foregroundStyle(open || reading ? Theme.textPrimary : Theme.textSecondary)
                    .frame(width: Theme.Size.chip, height: Theme.Size.chip)
                    .background(open || reading ? Theme.surfaceSunken : Theme.surfaceRaised, in: shape)
                    .overlay {
                        if open || reading {
                            shape.strokeBorder(Theme.glow, lineWidth: Theme.Stroke.heavy)
                                .padding(-3)
                        } else {
                            shape.strokeBorder(Theme.lineColor, lineWidth: Theme.Stroke.hairline)
                        }
                    }
                    .padding(open || reading ? 3 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }
}

/// Undo beat and More words, as DS secondary buttons under the cross-off board. Reset round lives in the Game menu.
struct CrossOffControls: View {
    var game: GameModel

    var body: some View {
        HStack(spacing: Theme.Space.s3) {
            Button { game.undoBeat() } label: { Text("Undo beat") }
                .disabled(game.beatInputs.isEmpty || game.isReplyRound || game.waitingForStart)
                .accessibilityIdentifier("game.undoBeat")
            Button { game.nextWords() } label: { Text("More words") }
                .disabled(game.isReplyRound || !game.beatInputs.isEmpty)
                .accessibilityIdentifier("game.moreWords")
        }
        .buttonStyle(OutlineButtonStyle())
    }
}

/// One DS beat chip with its letter: B (or I) is filled breath, H (or E) is hollow with a breath ring. `missed` = this
/// option's beat didn't match what was read, so it fades.
private struct CrossOffLetterChip: View {
    let letter: String
    var missed = false
    var compact = false

    var body: some View {
        let side = compact ? Theme.Size.chipCompact : Theme.Size.chip
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
        let filled = letter == "B" || letter == "I"
        Text(letter)
            .font(compact ? Theme.Font.chipCompact : Theme.Font.chip)
            .foregroundStyle(filled ? Theme.onBreath : Theme.breath)
            .frame(width: side, height: side)
            .background(filled ? Theme.breath : Theme.surfaceRaised, in: shape)
            .overlay { if !filled { shape.strokeBorder(Theme.breath, lineWidth: Theme.Stroke.selected) } }
            .opacity(missed ? 0.4 : 1)
            .accessibilityLabel(letter)
    }
}
