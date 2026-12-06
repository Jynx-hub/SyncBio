import SwiftUI
import BreathCore

/// The Game tab in cross-off mode: a strip with one cell per beat that pulses through the open beat, the options, each
/// with its code of beats (B = breathe, H = hold), and Undo beat / Reset round. After each beat the options whose code
/// doesn't match are struck through and fade; the last one left is spoken.
struct CrossOffView: View {
    var game: GameModel

    var body: some View {
        let compact = game.choices.count > 4
        VStack(spacing: Theme.Space.stack) {
            if game.inhaleExhale {
                Label("EXPERIMENTAL: inhale / exhale is guessed from heart rate", systemImage: "flask")
                    .font(Theme.Font.caption.weight(.semibold))
                    .foregroundStyle(Theme.dash)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity)
                    .background(Theme.dashSoft, in: Capsule())
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                VStack(spacing: Theme.Space.stack) {
                    beatStrip(compact: compact)
                    options(at: timeline.date, compact: compact)
                }
            }
            buttons
        }
        .themePanel(heavy: game.isReplyRound)
    }

    // MARK: Options

    private func options(at date: Date, compact: Bool) -> some View {
        VStack(spacing: compact ? Theme.Space.rowGapCompact : Theme.Space.rowGap) {
            ForEach(Array(game.choices.enumerated()), id: \.offset) { i, choice in
                row(i, choice, compact: compact, date: date)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func row(_ i: Int, _ choice: WaveChoice, compact: Bool, date: Date) -> some View {
        // 0 while live, rising to 1 over 0.4 s once a beat crosses it off.
        let out = game.remaining.contains(i) ? 0
            : game.eliminatedAt[i].map { min(1, max(0, date.timeIntervalSince($0) / 0.4)) } ?? 1
        let reading = game.readingOptions.contains(i)
        let isPreview = i == game.previewed
        let isTarget = i == game.target
        let heavy = reading || isPreview
        let shape = RoundedRectangle(cornerRadius: compact ? Theme.Radius.rowCompact : Theme.Radius.wordChip, style: .continuous)
        let symbols = choice.pattern.map { BeatSymbol.symbol(for: $0, inhaleExhale: game.inhaleExhale) }
        let crossed = out >= 0.5
        return HStack(spacing: 10) {
            Text((isTarget ? "◎ " : isPreview ? "▸ " : "") + choice.text)
                .font((compact ? Theme.Font.optionWordCompact : Theme.Font.optionWord)
                    .weight(heavy || isTarget ? .heavy : .semibold))
                .tracking(compact ? Theme.TextStyle.subheadStrong.tracking : Theme.TextStyle.headline.tracking)
                .strikethrough(out > 0)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if reading {
                Text("reading…").font(Theme.Font.cellSmall).foregroundStyle(Theme.dot)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(Array(symbols.enumerated()), id: \.offset) { k, symbol in
                    let judged = k < game.beatInputs.count ? game.beatInputs[k] : nil
                    BeatChip(letter: symbol.rawValue,
                             filled: judged == symbol,
                             struck: judged.map { $0 != symbol && $0 != .neutral } ?? false,
                             compact: compact)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: compact ? Theme.Size.rowHeightCompact : Theme.Size.rowHeight)
        .foregroundStyle(crossed ? Theme.textTertiary : Theme.textPrimary)
        // Live rows are soft blue; a crossed-off row turns white as it fades.
        .background {
            ZStack {
                shape.fill(Theme.card)
                shape.fill(Theme.accentSoft.opacity(1 - out))
            }
        }
        .overlay(shape.strokeBorder(heavy ? Theme.accent : crossed ? Theme.strokeSubtle : Theme.strokeStrong,
                                    lineWidth: heavy ? Theme.Stroke.selected : Theme.Stroke.hairline))
        .opacity(1 - 0.55 * out)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(out > 0 ? "\(choice.text), crossed off"
            : "\(choice.text), code \(symbols.map(GameModel.beatName).joined(separator: " ")), still possible")
    }

    // MARK: Beats

    /// One cell per beat: judged beats show what they read, the open one pulses (and says "holding" while a breath
    /// that began in it may be forming), and a beat a breath is being read for goes dashed.
    private func beatStrip(compact: Bool) -> some View {
        HStack(spacing: Theme.Space.stripGap) {
            ForEach(0..<max(1, game.beatCount), id: \.self) { k in
                beatCell(k, compact: compact)
            }
        }
    }

    private func beatCell(_ k: Int, compact: Bool) -> some View {
        let judged = k < game.beatInputs.count ? game.beatInputs[k] : nil
        let open = k == game.beat && !game.waitingForStart
        let reading = k == game.readingBeat
        let fraction = open ? game.beatFraction ?? 0 : 0
        let state: BeatCell.State = judged != nil ? .judged : reading ? .reading : open ? .open : .future
        let accessibility = judged.map { "Beat \(k + 1), \(GameModel.beatName($0))" }
            ?? (reading ? "Beat \(k + 1), reading"
                : open ? "Beat \(k + 1), now" + (game.countdown.map { ", \(Int($0.seconds.rounded(.up))) seconds left" } ?? "")
                : "Beat \(k + 1)")
        return BeatCell(
            big: judged.map(\.rawValue) ?? (reading ? "…" : open ? "now" : "\(k + 1)"),
            small: judged.map(GameModel.beatName) ?? (reading ? "reading…" : open && game.beatHolding ? "holding" : open ? "beat \(k + 1)" : ""),
            state: state,
            fraction: fraction,
            compact: compact
        )
        .accessibilityLabel(accessibility)
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: 8) {
            Button { game.undoBeat() } label: { Text("Undo beat") }
                .disabled(game.beatInputs.isEmpty || game.isReplyRound || game.waitingForStart)
            Button { game.resetRound() } label: { Text("Reset") }
                .disabled(game.isReplyRound || game.waitingForStart)
            Button { game.nextWords() } label: { Text("More words") }
                .disabled(game.isReplyRound || !game.beatInputs.isEmpty)
        }
        .buttonStyle(OutlineButtonStyle())
    }
}
