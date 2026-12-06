import SwiftUI
import BreathCore

/// The Game tab in cross-off mode: the options, each with its code of beats (B = breathe, H = hold), a strip with one
/// cell per beat that pulses through the open beat, and Undo beat / Reset round. After each beat the options whose code
/// doesn't match are struck through and fade; the last one left is spoken.
struct CrossOffView: View {
    var game: GameModel

    var body: some View {
        VStack(spacing: 10) {
            if game.inhaleExhale {
                Label("EXPERIMENTAL: inhale / exhale is guessed from heart rate", systemImage: "flask")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                VStack(spacing: 10) {
                    options(at: timeline.date)
                    beatStrip
                }
            }
            buttons
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(colors: [Color(red: 0.17, green: 0.21, blue: 0.34), Color(red: 0.09, green: 0.11, blue: 0.20)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(GameView.replyTint.opacity(game.isReplyRound ? 0.7 : 0), lineWidth: 2)
        )
    }

    // MARK: Options

    private func options(at date: Date) -> some View {
        let compact = game.choices.count > 4
        return VStack(spacing: compact ? 4 : 8) {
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
        let color = GameView.palette[i % GameView.palette.count]
        let reading = game.readingOptions.contains(i)
        let isPreview = i == game.previewed
        let isTarget = i == game.target
        return HStack(spacing: 10) {
            Text((isTarget ? "◎ " : isPreview ? "▸ " : "") + choice.text)
                .font(.system(size: compact ? 16 : 22, weight: reading || isPreview || isTarget ? .heavy : .semibold))
                .strikethrough(out > 0, color: .white.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if reading {
                Text("reading…").font(.caption.weight(.bold)).foregroundStyle(GameView.litTint)
            }
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(Array(choice.pattern.enumerated()), id: \.offset) { k, kind in
                    chip(BeatSymbol.symbol(for: kind, inhaleExhale: game.inhaleExhale), done: k < game.beatInputs.count,
                         current: k == game.beat, color: color, compact: compact)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, compact ? 4 : 8)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(reading ? GameView.litTint.opacity(0.28) : isPreview ? color.opacity(0.3) : color.opacity(0.12 * (1 - out)))
        )
        .foregroundStyle(color.opacity(1 - 0.75 * out))
        .opacity(1 - 0.45 * out)
    }

    private func chip(_ symbol: BeatSymbol, done: Bool, current: Bool, color: Color, compact: Bool) -> some View {
        let filled = symbol == .breath || symbol == .inhale
        return Text(symbol.rawValue)
            .font(.system(size: compact ? 11 : 14, weight: .heavy, design: .rounded))
            .frame(width: compact ? 20 : 26, height: compact ? 20 : 26)
            .background(Circle().fill(filled ? color.opacity(done ? 0.35 : 0.85) : .clear))
            .overlay(Circle().stroke(color.opacity(done ? 0.35 : 0.9), lineWidth: current ? 3 : 1.5))
            .foregroundStyle(filled ? Color.black.opacity(done ? 0.5 : 0.85) : color.opacity(done ? 0.4 : 1))
    }

    // MARK: Beats

    /// One cell per beat: judged beats show what they read, the open one pulses (and says "holding" while a breath
    /// that began in it may be forming), and a beat a breath is being read for glows.
    private var beatStrip: some View {
        HStack(spacing: 8) {
            ForEach(0..<max(1, game.beatCount), id: \.self) { k in
                beatCell(k)
            }
        }
        .frame(height: 64)
    }

    private func beatCell(_ k: Int) -> some View {
        let judged = k < game.beatInputs.count ? game.beatInputs[k] : nil
        let open = k == game.beat && !game.waitingForStart
        let reading = k == game.readingBeat
        let fraction = open ? game.beatFraction ?? 0 : 0
        return ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(reading ? GameView.litTint.opacity(0.3) : .white.opacity(open ? 0.12 : 0.05))
            if open {
                // The pulse: swells through the beat, so "breathe now" is the start of each swell.
                Circle()
                    .fill(Color.orange.opacity(0.25 + 0.35 * (1 - fraction)))
                    .scaleEffect(0.35 + 0.6 * fraction)
                    .padding(6)
            }
            VStack(spacing: 2) {
                Text(judged.map(\.rawValue) ?? (reading ? "…" : open ? "now" : "\(k + 1)"))
                    .font(.headline.weight(.heavy))
                Text(judged.map(GameModel.beatName) ?? (reading ? "reading…" : open && game.beatHolding ? "holding" : open ? "beat \(k + 1)" : ""))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .overlay(alignment: .bottomLeading) {
            GeometryReader { geo in
                Capsule().fill(Color.orange.opacity(0.85))
                    .frame(width: geo.size.width * fraction, height: 4)
                    .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Buttons

    private var buttons: some View {
        HStack(spacing: 8) {
            Button { game.undoBeat() } label: { Label("Undo beat", systemImage: "arrow.uturn.backward") }
                .disabled(game.beatInputs.isEmpty || game.isReplyRound || game.waitingForStart)
            Button { game.resetRound() } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
                .disabled(game.isReplyRound || game.waitingForStart)
            Button { game.nextWords() } label: { Label("More words", systemImage: "rectangle.stack") }
                .disabled(game.isReplyRound || !game.beatInputs.isEmpty)
        }
        .buttonStyle(.bordered)
        .font(.footnote.weight(.semibold))
    }
}
