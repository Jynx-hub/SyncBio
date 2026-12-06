import SwiftUI
import BreathCore

/// The Game tab: each word choice is a wave line on a dark card (a short breath is a narrow hill, a long breath a wide
/// one), a ball that rides your breathing toward the lines that still match, and a ring counting down to new words.
struct GameView: View {
    @Bindable var game: GameModel
    var bridge: BridgeModel
    /// Resets by itself when the system takes the touch away, unlike a flag set in `onChanged`.
    @GestureState private var pressing = false
    @State private var ballMotion = BallMotion()

    static let palette: [Color] = [
        Color(red: 0.18, green: 0.83, blue: 0.75), Color(red: 0.98, green: 0.57, blue: 0.24),
        Color(red: 0.65, green: 0.55, blue: 0.98), Color(red: 0.96, green: 0.45, blue: 0.71),
        Color(red: 0.22, green: 0.74, blue: 0.97), Color(red: 0.64, green: 0.90, blue: 0.21),
        Color(red: 0.98, green: 0.75, blue: 0.14), Color(red: 0.98, green: 0.44, blue: 0.52),
    ]

    var body: some View {
        VStack(spacing: 14) {
            header
            waves
                .frame(minHeight: 240, maxHeight: .infinity)
            said
            if game.challenge { scoreRow }
            controls
            if game.waitingForStart { goButton }
            inputArea
        }
        .padding()
        .background(Color(red: 0.06, green: 0.08, blue: 0.14).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { await game.run() }
        .onDisappear { game.cancelPress() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Word Waves").font(.title2.bold())
                if game.isReplyRound { replyTag }
                Text(game.relaxing ? "\(game.message) · relax the exhale, then breathe" : game.message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            ring
        }
    }

    /// The lines are replies to what the caregiver said (Ryan's AI, through the Mac), not vocabulary words.
    private var replyTag: some View {
        Text(game.replyTo.map { "Reply to “\($0)”" } ?? "Replies")
            .font(.footnote.weight(.semibold))
            .lineLimit(2)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Self.replyTint.opacity(0.22)))
            .foregroundStyle(Self.replyTint)
    }

    static let replyTint = Color(red: 0.36, green: 0.86, blue: 0.62)

    /// Counts down to the next words, the ball going back, or the end of the band's settling.
    private var ring: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: 6)
            Circle()
                .trim(from: 0, to: game.countdown?.fraction ?? 0)
                .stroke(Color.orange, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(game.countdown.map { "\(Int($0.seconds.rounded(.up)))" } ?? "–")
                    .font(.title3.monospacedDigit().bold())
                Text(game.countdown?.label ?? "")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 66, height: 66)
    }

    /// Redrawn 30 times a second, so the ball glides toward where the game puts it and ruled-out lines fade; not every
    /// ProMotion frame, since the tab stays open with the screen awake for long sessions.
    private var waves: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { context, size in
                let choices = game.choices
                guard !choices.isEmpty else { return }
                let layout = WaveLayout(size: size, breaths: choices[0].pattern.count, lanes: choices.count)
                let labelSize: CGFloat = choices.count > 4 ? 12 : 16
                for (i, choice) in choices.enumerated() {
                    // 0 while the line is live, rising to 1 over 0.4 s once a breath rules it out.
                    let out = game.remaining.contains(i) ? 0
                        : game.eliminatedAt[i].map { min(1, max(0, timeline.date.timeIntervalSince($0) / 0.4)) } ?? 1
                    let color = Self.palette[i % Self.palette.count]
                    let path = layout.path(for: choice.pattern, lane: i)
                    // The reply the ball reached glows until a short breath says it or a long one cancels it.
                    let isPreview = i == game.previewed
                    if isPreview {
                        context.stroke(path, with: .color(color.opacity(0.45)),
                                       style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
                    }
                    if out < 1 {
                        context.stroke(path, with: .color(color.opacity(0.22 * (1 - out))),
                                       style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                    }
                    context.stroke(path, with: .color(color.opacity(1 - 0.86 * out)),
                                   style: StrokeStyle(lineWidth: 3.5 - 1.5 * out, lineCap: .round, lineJoin: .round))
                    let isTarget = i == game.target
                    let label = Text((isTarget ? "◎ " : isPreview ? "▸ " : "") + choice.text)
                        .font(.system(size: labelSize, weight: isTarget || isPreview ? .heavy : .semibold))
                        .foregroundStyle(color.opacity(1 - 0.7 * out))
                    context.draw(label, at: CGPoint(x: size.width - 8, y: layout.laneY(i) + 5), anchor: .topTrailing)
                }
                let target = layout.ball(game.ball, choices: choices, remaining: game.remaining)
                let (point, swell) = ballMotion.position(toward: target, swell: max(0, game.ball.height),
                                                          at: timeline.date, round: game.roundSerial)
                // The halo breathes with the trace (and swells while the button is held).
                let halo = CGFloat(17 + 7 * swell)
                context.fill(Path(ellipseIn: CGRect(x: point.x - halo, y: point.y - halo, width: 2 * halo, height: 2 * halo)),
                             with: .color(.white.opacity(0.16)))
                context.fill(Path(ellipseIn: CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18)), with: .color(.white))
                // The band just settled: "Go" and a green frame fade out over 3 s, while the band lights green and pulses.
                if let cued = game.cuedAt {
                    let fade = 1 - min(1, max(0, timeline.date.timeIntervalSince(cued) / 3))
                    if fade > 0 {
                        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                        context.stroke(Path(roundedRect: frame, cornerRadius: 20), with: .color(.green.opacity(fade)), lineWidth: 4)
                        context.draw(Text("Go").font(.system(size: 56, weight: .heavy)).foregroundStyle(.green.opacity(fade)),
                                     at: CGPoint(x: size.width / 2, y: size.height / 2))
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 22)
                .fill(LinearGradient(colors: [Color(red: 0.17, green: 0.21, blue: 0.34), Color(red: 0.09, green: 0.11, blue: 0.20)],
                                     startPoint: .top, endPoint: .bottom))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(Self.replyTint.opacity(game.isReplyRound ? 0.7 : 0), lineWidth: 2)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private var said: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Said").font(.caption).foregroundStyle(.secondary)
            Text(game.said.isEmpty ? "Your words show up here" : game.said.joined(separator: " · "))
                .font(.title3.weight(.semibold))
                .foregroundStyle(game.said.isEmpty ? .secondary : .primary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var scoreRow: some View {
        let score = game.score
        var text = "Hit \(score.hits) of \(score.hits + score.misses) · streak \(score.streak) · best \(score.bestStreak)"
        if let seconds = score.secondsPerWord { text += " · \(Int(seconds.rounded())) s a word" }
        return Text(text)
            .font(.footnote.monospacedDigit())
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        HStack {
            Picker("Input", selection: $game.input) {
                ForEach(GameModel.Input.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Menu {
                Toggle("Challenge (score a target word)", isOn: $game.challenge)
                Toggle("8 words a round (3 breaths)", isOn: $game.eightWords)
                Button("New game") { game.restart() }
            } label: {
                Image(systemName: "slider.horizontal.3").font(.title3)
            }
        }
    }

    /// Starts the game (or the reply round on screen) without a deep breath. The band keeps settling behind it.
    private var goButton: some View {
        Button { game.go() } label: {
            Text("Go").font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent)
        .tint(.green)
    }

    @ViewBuilder
    private var inputArea: some View {
        switch game.input {
        case .hold:
            let text = game.held.map { held in
                String(format: "Breathing in %.1f s → %@", held, held < game.longFrom ? "short" : "long")
            } ?? "Hold while you breathe in"
            RoundedRectangle(cornerRadius: 18)
                .fill(pressing ? Color.orange.opacity(0.85) : Color.white.opacity(0.1))
                .overlay(Text(text).font(.headline.monospacedDigit()))
                .frame(height: 76)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .updating($pressing) { _, isPressing, _ in isPressing = true }
                        // A finished press counts as a breath; `pressing` resets after this, so the cancel below
                        // finds nothing left to cancel.
                        .onEnded { _ in game.pressEnded() }
                )
                .onChange(of: pressing) { _, isPressing in
                    if isPressing { game.pressBegan() } else { game.cancelPress() }
                }
            Text(String(format: "Short: let go before %.1f s. Long: keep holding.", game.longFrom))
                .font(.caption)
                .foregroundStyle(.secondary)
        case .band:
            if bridge.streaming {
                Text("Band streaming · " + (game.heartRate.map { String(format: "%.0f bpm", $0) } ?? "waiting for heartbeats")
                     + " · \(game.bandSamples) samples")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            } else {
                Button("Start streaming the band") { bridge.startStreaming() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!bridge.connected)
                if !bridge.connected {
                    Text("Pair and connect the band on the Bridge tab first.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// Moves the drawn ball (and its halo's swell) toward where the game puts it on a critically damped spring, so it glides
/// instead of jumping at each update. The velocity carries over, so a target that keeps moving doesn't restart the ball
/// at full speed each time. A reference type held in `@State`, so drawing a frame can move it without invalidating the
/// view.
final class BallMotion {
    /// Settles in about 0.6 s, and trails a steady climb by 2/ω = 0.25 s.
    private let omega = 8.0
    /// x, y, and the halo's swell.
    private var shown: SIMD3<Double>?
    private var velocity = SIMD3<Double>()
    private var lastDate: Date?
    private var round = -1

    /// Where to draw the ball at `date`, and how far its halo swells, heading for `target` and `swell`; right on them
    /// for a new round.
    func position(toward target: CGPoint, swell: Double, at date: Date, round: Int) -> (point: CGPoint, swell: Double) {
        defer { lastDate = date }
        let goal = SIMD3(Double(target.x), Double(target.y), swell)
        guard let current = shown, let last = lastDate, round == self.round else {
            self.round = round
            shown = goal
            velocity = .zero
            return (target, swell)
        }
        let dt = min(0.1, max(0, date.timeIntervalSince(last)))
        // The spring's exact step, x(t) = (x0 + (v0 + ω·x0)·t)·e^(−ωt), so any frame time is stable.
        let offset = current - goal
        let carry = velocity + omega * offset
        let decay = exp(-omega * dt)
        let next = goal + (offset + carry * dt) * decay
        velocity = (velocity - omega * carry * dt) * decay
        shown = next
        return (CGPoint(x: next.x, y: next.y), next.z)
    }
}

/// Where the lines and the ball go on the card. Lines fan out from the left to one lane per word; each breath gets an
/// equal span, holding a narrow hill (short) or a wide one (long). A held breath moves the ball across a long hill in
/// 6 s, so the short hill ends about where a breath turns long.
struct WaveLayout {
    let size: CGSize
    let breaths: Int
    let lanes: Int

    private let topPadding: CGFloat = 14
    /// Room under the last lane for its label.
    private let bottomPadding: CGFloat = 26
    private let longSeconds = 6.0

    private var origin: CGPoint { CGPoint(x: 18, y: size.height / 2) }
    private var start: CGFloat { origin.x + 46 }
    private var end: CGFloat { size.width - 10 }
    private var span: CGFloat { (end - start) / CGFloat(max(1, breaths)) }
    private var spacing: CGFloat {
        let usable = size.height - topPadding - bottomPadding
        return usable / (CGFloat(max(1, lanes - 1)) + 0.45)
    }
    private var hillHeight: CGFloat { min(46, spacing * 0.45) }

    func laneY(_ lane: Int) -> CGFloat {
        lanes > 1 ? topPadding + hillHeight + spacing * CGFloat(lane) : size.height / 2
    }

    private func hillWidth(_ kind: SymbolKind) -> CGFloat { kind == .dot ? span * 0.5 : span * 0.88 }
    private func hillStart(_ segment: Int) -> CGFloat { start + CGFloat(segment) * span + span * 0.06 }

    /// Height of a raised-cosine hill at `t` (0…1 across it).
    private func lift(_ t: CGFloat) -> CGFloat { hillHeight * (1 - cos(2 * .pi * min(1, max(0, t)))) / 2 }

    func path(for pattern: [SymbolKind], lane: Int) -> Path {
        var path = Path()
        let y = laneY(lane)
        path.move(to: origin)
        path.addCurve(to: CGPoint(x: start, y: y),
                      control1: CGPoint(x: (origin.x + start) / 2, y: origin.y),
                      control2: CGPoint(x: (origin.x + start) / 2, y: y))
        for (segment, kind) in pattern.enumerated() {
            let x0 = hillStart(segment)
            let width = hillWidth(kind)
            path.addLine(to: CGPoint(x: x0, y: y))
            for step in 1...28 {
                let t = CGFloat(step) / 28
                path.addLine(to: CGPoint(x: x0 + width * t, y: y - lift(t)))
            }
        }
        path.addLine(to: CGPoint(x: end, y: y))
        return path
    }

    /// The ball sits between the lines it could still reach (narrowed by which way a held breath leans), so it drifts
    /// toward the word as breaths rule lines out, and sits right on the line once one is left. On the band it rises over
    /// the line as you breathe in and sinks under it as you breathe out, kept on the card.
    func ball(_ ball: WaveGame.Ball, choices: [WaveChoice], remaining: Set<Int>) -> CGPoint {
        let point = unclampedBall(ball, choices: choices, remaining: remaining)
        return CGPoint(x: point.x, y: min(size.height - 10, max(10, point.y)))
    }

    private func unclampedBall(_ ball: WaveGame.Ball, choices: [WaveChoice], remaining: Set<Int>) -> CGPoint {
        let live = remaining.sorted()
        var heading = live
        if let leaning = ball.leaning {
            let leaned = live.filter { ball.segment < choices[$0].pattern.count && choices[$0].pattern[ball.segment] == leaning }
            if !leaned.isEmpty { heading = leaned }
        }
        let laneTarget = heading.isEmpty ? origin.y : heading.map(laneY).reduce(0, +) / CGFloat(heading.count)
        let segment = min(ball.segment, breaths)
        guard segment < breaths else { return CGPoint(x: end - 4, y: laneTarget) }
        let restX = hillStart(segment) - span * 0.04
        guard let forming = ball.forming else {
            // Resting: rise and fall with the breathing trace, on the same scale as a breath forming below, so normal
            // breaths show and the ball doesn't jump when a deliberate one starts.
            return CGPoint(x: restX, y: laneTarget - hillHeight * ball.height)
        }
        let progress = CGFloat(min(1, forming / longSeconds))
        let x = hillStart(segment) + progress * hillWidth(.dash)
        let rise: CGFloat
        if let leaning = ball.leaning {
            // A held breath rides the hill of the lines it leans toward.
            rise = lift((x - hillStart(segment)) / hillWidth(leaning))
        } else {
            // From the band: how far the breathing trace has climbed toward the breath threshold (or fallen under it).
            rise = hillHeight * ball.height
        }
        return CGPoint(x: x, y: laneTarget - rise)
    }
}
