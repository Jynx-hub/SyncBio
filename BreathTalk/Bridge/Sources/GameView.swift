import SwiftUI
import BreathCore

/// The Game tab: each word choice is a wave line on a dark card (a short breath is a narrow hill, a long breath a wide
/// one), a ball that rides your breathing toward the lines that still match, and a ring counting down to new words.
struct GameView: View {
    @Bindable var game: GameModel
    /// Same model as the Bridge tab. Must be `@Bindable` so a band connection (or stream) made on that tab
    /// refreshes this one; a plain `var` kept showing "Pair and connect…" after the band was already connected.
    @Bindable var bridge: BridgeModel
    /// Resets by itself when the system takes the touch away, unlike a flag set in `onChanged`.
    @GestureState private var pressing = false
    @State private var ballMotion = BallMotion()
    /// When the last word was said, for the speaker next to "Said"; cleared after 1.5 s.
    @State private var spokeAt: Date?

    static let palette: [Color] = [
        Color(red: 0.18, green: 0.83, blue: 0.75), Color(red: 0.98, green: 0.57, blue: 0.24),
        Color(red: 0.65, green: 0.55, blue: 0.98), Color(red: 0.96, green: 0.45, blue: 0.71),
        Color(red: 0.22, green: 0.74, blue: 0.97), Color(red: 0.64, green: 0.90, blue: 0.21),
        Color(red: 0.98, green: 0.75, blue: 0.14), Color(red: 0.98, green: 0.44, blue: 0.52),
    ]

    var body: some View {
        VStack(spacing: Theme.Space.stack) {
            header
            controls
            if game.input == .band {
                StatusLine(StatusLine.band(connected: bridge.connected, streaming: bridge.streaming, settling: game.settling,
                                           warning: game.signalWarning, confidence: game.lastConfidence, worn: bridge.worn))
            }
            Text(game.relaxing ? "\(game.message) · relax the exhale, then breathe" : game.message)
                .font(Theme.Font.status)
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if game.isReplyRound {
                ReplyCapsule(game.replyTo.map { "Reply to “\($0)”" } ?? "Replies")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            board
                .frame(minHeight: 240, maxHeight: .infinity)
                .overlay { if game.confirmScan { ConfirmScan(game: game) } }
                // The start guide still draws its own dark panel, so it keeps the dark scheme it was made for.
                .overlay { StartGuide(game: game, streaming: game.input == .hold || bridge.streaming).environment(\.colorScheme, .dark) }
            said
            if game.challenge { scoreRow }
            if game.waitingForStart { goButton }
            if game.waitingForStart && game.isCrossOff && game.input == .band { calibrateButton }
            inputArea
        }
        .padding(.horizontal, Theme.Space.screenH)
        .padding(.vertical, Theme.Space.stack)
        .task { await game.run() }
        .onDisappear { game.cancelPress() }
        .sheet(isPresented: Binding(get: { game.calibration != nil }, set: { if !$0 { game.endCalibration() } })) {
            if let calibration = game.calibration {
                CalibrationView(model: calibration, streaming: bridge.streaming) { game.endCalibration() }
                    .interactiveDismissDisabled()
            }
        }
    }

    /// Cross-off's options and beats, or the wave lines.
    @ViewBuilder
    private var board: some View {
        if game.isCrossOff { CrossOffView(game: game) } else { waves }
    }

    /// The title and the ring counting down to the next words, the ball going back, or the end of the band's settling.
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(game.isCrossOff ? "Cross-off" : "Word Waves")
                .font(Theme.Font.screenTitle)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            ThemeRing(countdown: game.countdown)
        }
    }

    /// Wave mode's colors, on its dark card.
    static let replyTint = Color(red: 0.36, green: 0.86, blue: 0.62)
    static let litTint = Color(red: 1.0, green: 0.8, blue: 0.25)

    /// Redrawn 30 times a second, so the ball glides toward where the game puts it and ruled-out lines fade; not every
    /// ProMotion frame, since the tab stays open with the screen awake for long sessions.
    private var waves: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { context, size in
                let choices = game.choices
                guard !choices.isEmpty else { return }
                let layout = WaveLayout(size: size, breaths: choices[0].pattern.count, lanes: choices.count)
                let labelSize: CGFloat = choices.count > 4 ? 12 : 16
                // Scan mode: the lit word's lane glows, with its dwell filling underneath; brighter on the word a
                // breath is being read for (the one it will pick).
                if let lit = game.reading ?? game.lit, !game.confirmScan, choices.indices.contains(lit) {
                    let y = layout.laneY(lit)
                    let band = CGRect(x: 6, y: y - 30, width: size.width - 12, height: 44)
                    context.fill(Path(roundedRect: band, cornerRadius: 12),
                                 with: .color(Self.litTint.opacity(game.reading == nil ? 0.16 : 0.34)))
                    let fill = CGRect(x: band.minX, y: band.maxY - 4, width: band.width * (game.litFraction ?? 0), height: 4)
                    context.fill(Path(roundedRect: fill, cornerRadius: 2), with: .color(Self.litTint.opacity(0.8)))
                }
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
                    let isLit = i == game.lit && !game.confirmScan
                    let isReading = i == game.reading
                    let label = Text((isLit ? "▶ " : isTarget ? "◎ " : isPreview ? "▸ " : "") + choice.text
                                     + (isReading ? " · reading…" : ""))
                        .font(.system(size: labelSize, weight: isTarget || isPreview || isLit || isReading ? .heavy : .semibold))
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
                // While the start guide covers the card, it says what to do instead, so only the frame shows.
                if let cued = game.cuedAt {
                    let fade = 1 - min(1, max(0, timeline.date.timeIntervalSince(cued) / 3))
                    if fade > 0 {
                        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                        context.stroke(Path(roundedRect: frame, cornerRadius: 20), with: .color(.green.opacity(fade)), lineWidth: 4)
                        if !game.waitingForStart { context.draw(Text("Go").font(.system(size: 56, weight: .heavy)).foregroundStyle(.green.opacity(fade)),
                                     at: CGPoint(x: size.width / 2, y: size.height / 2)) }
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
        // No frame for waves: it stays a dark island, so the white ball and the palette lines read on the light screen.
        .environment(\.colorScheme, .dark)
    }

    private var said: some View {
        VStack(alignment: .leading, spacing: 4) {
            Rectangle().fill(Theme.hairline).frame(height: 1)
                .padding(.bottom, 4)
            HStack(spacing: 6) {
                SectionLabel("Said")
                if spokeAt != nil {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(Theme.Font.sectionLabel)
                        .foregroundStyle(Theme.ink)
                        .accessibilityLabel("Spoken")
                }
            }
            if game.said.isEmpty {
                Text("Your words show up here")
                    .font(Theme.Font.transcript.italic())
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(2)
            } else {
                Text(game.said.joined(separator: " · "))
                    .font(Theme.Font.transcript)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // A speaker shows next to the label for a moment after each new word is said.
        .onChange(of: game.said.count) { old, new in
            if new > old { spokeAt = .now }
        }
        .task(id: spokeAt) {
            guard spokeAt != nil else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { spokeAt = nil }
        }
    }

    private var scoreRow: some View {
        let score = game.score
        var text = "Hit \(score.hits) of \(score.hits + score.misses) · streak \(score.streak) · best \(score.bestStreak)"
        if let seconds = score.secondsPerWord { text += " · \(Int(seconds.rounded())) s a word" }
        return Text(text)
            .font(Theme.Font.caption.monospacedDigit())
            .foregroundStyle(Theme.inkMuted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Picker("Input", selection: $game.input) {
                ForEach(GameModel.Input.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Menu {
                Toggle("Challenge (score a target word)", isOn: $game.challenge)
                Toggle("8 words a round (3 breaths)", isOn: $game.eightWords)
                Picker("Pick by", selection: $game.select) {
                    Text("Cross-off: breathe or hold each beat").tag(SelectMode.crossoff)
                    Text("Scan: one breath on the lit word").tag(SelectMode.scan)
                    Text("Pattern: breathe the word's line").tag(SelectMode.code)
                }
                if game.isCrossOff {
                    Toggle("Inhale / exhale (experimental)", isOn: $game.inhaleExhale)
                    if game.input == .band {
                        Picker("Big breath at", selection: $game.minPeakChoice) {
                            if let calibrated = game.calibratedMinPeak {
                                Text(String(format: "Calibrated (%.1fσ)", calibrated)).tag(GameModel.MinPeakChoice.calibrated)
                            }
                            Text("5σ (more breaths)").tag(GameModel.MinPeakChoice.manual(5))
                            Text("6σ (default)").tag(GameModel.MinPeakChoice.manual(6))
                            Text("7σ (stricter)").tag(GameModel.MinPeakChoice.manual(7))
                        }
                        Button("Calibrate big breath…") { game.beginCalibration() }
                        if game.calibratedMinPeak != nil {
                            Button("Forget calibration", role: .destructive) { game.forgetCalibration() }
                        }
                    }
                }
                Toggle("Band starts from last time", isOn: $game.useProfile)
                if game.useProfile {
                    Button("Forget last time", role: .destructive) { game.forgetProfile() }
                }
                Button("New game") { game.restart() }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: Theme.Size.menuButton, height: Theme.Size.menuButton)
                    .overlay(Circle().strokeBorder(Theme.ink, lineWidth: Theme.Stroke.hairline))
                    .contentShape(Circle())
                    .accessibilityLabel("Settings")
            }
        }
    }


    /// Opens the big-breath calibration sheet (cross-off on the band, before the start).
    private var calibrateButton: some View {
        Button { game.beginCalibration() } label: {
            Text(game.calibratedMinPeak.map { String(format: "Recalibrate (%.1fσ)", $0) } ?? "Calibrate big breath")
        }
        .buttonStyle(OutlineButtonStyle(height: 52))
    }

    /// Starts the game (or the reply round on screen) without a deep breath. The band keeps settling behind it.
    private var goButton: some View {
        Button { game.go() } label: { Text("Go") }
            .buttonStyle(PrimaryButtonStyle())
    }

    @ViewBuilder
    private var inputArea: some View {
        switch game.input {
        case .hold:
            let scan = game.select == .scan && !game.waitingForStart
            let crossOff = game.isCrossOff && !game.waitingForStart
            let text = game.held.map { held in
                crossOff && game.inhaleExhale ? String(format: "Pressed %.1f s → %@", held, held < game.longFrom ? "inhale" : "exhale")
                    : scan || crossOff ? String(format: "Breathing in %.1f s", held)
                    : String(format: "Breathing in %.1f s → %@", held, held < game.longFrom ? "short" : "long")
            } ?? (scan ? "Press while your word is lit" : crossOff ? "Press to breathe on this beat" : "Hold while you breathe in")
            RoundedRectangle(cornerRadius: 18)
                .fill(pressing ? Theme.ink : Theme.fillReading)
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.ink, lineWidth: Theme.Stroke.hairline))
                .overlay(
                    Text(text)
                        .font(.system(size: 17, weight: .semibold).monospacedDigit())
                        .foregroundStyle(pressing ? AnyShapeStyle(Theme.paper) : AnyShapeStyle(Theme.ink))
                )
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
            Text(crossOff ? (game.inhaleExhale
                             ? String(format: "A short press is an inhale, %.1f s or more an exhale; no press repeats the beat.", game.longFrom)
                             : "A press in a beat is a breath (B); no press is a hold (H). 9 s or more takes back a beat.")
                 : scan ? "Any length picks: the word lit when you pressed."
                 : String(format: "Short: let go before %.1f s. Long: keep holding. 9 s or more takes back the last word.", game.longFrom))
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.inkMuted)
        case .band:
            // Streaming: the status line under the controls says how the band is doing.
            if !bridge.streaming {
                Button("Start streaming the band") { bridge.startStreaming() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming))
                if BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming) {
                    Text("Pair and connect the band on the Bridge tab first.")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
        }
    }
}

/// Covers the word card until the game starts, and walks through the start: a circle to breathe along with (in for 4 s,
/// out for 6 s) until a breath begins, a ring that fills as that breath gets deep enough, then "breathe out", and a
/// check once the deep breath counts. The words stay visible, dimmed, behind it.
private struct StartGuide: View {
    var game: GameModel
    /// The band is streaming (always true on the hold button).
    var streaming: Bool

    /// How long the check stays up after the start.
    private static let successSeconds = 2.5
    private static let inhaleSeconds = 4.0
    private static let exhaleSeconds = 6.0
    private static let deepTint = Color(red: 0.36, green: 0.86, blue: 0.62)

    private enum Step: Int { case breatheIn = 1, breatheOut, started }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            let sinceStart = game.startedAt.map { timeline.date.timeIntervalSince($0) }
            if game.waitingForStart {
                guide(at: timeline.date)
                    .transition(.opacity)
            } else if let since = sinceStart, since < Self.successSeconds {
                success
                    .opacity(min(1, (Self.successSeconds - since) / 0.5))
            }
        }
        .animation(.easeInOut(duration: 0.3), value: game.waitingForStart)
    }

    private var panel: some View {
        RoundedRectangle(cornerRadius: 22).fill(Color(red: 0.05, green: 0.07, blue: 0.13).opacity(0.84))
    }

    // MARK: Waiting

    private func guide(at date: Date) -> some View {
        let depth = game.startDepth ?? 0
        let forming = depth > 0.08
        let paced = pacedPhase(at: date)
        let step: Step = depth >= 1 ? .breatheOut : .breatheIn
        // The circle follows the breath once one starts, and the paced guide until then.
        let scale = forming ? 0.5 + 0.5 * depth : paced.scale
        let missed = game.missedStartAt.map { date.timeIntervalSince($0) < 3 } == true
        return VStack(spacing: 12) {
            Text(game.isReplyRound ? "Replies are ready" : "Get ready to start")
                .font(.headline)
                .foregroundStyle(.secondary)
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: depth)
                    .stroke(depth >= 1 ? Self.deepTint : .orange, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle()
                    .fill(RadialGradient(colors: [Self.deepTint.opacity(0.55), Self.deepTint.opacity(0.15)],
                                         center: .center, startRadius: 0, endRadius: 60))
                    .scaleEffect(scale)
                    .padding(14)
                Text(centerWord(depth: depth, forming: forming, paced: paced))
                    .font(.title3.bold())
            }
            .frame(width: 128, height: 128)
            Text(headline(depth: depth, forming: forming, missed: missed, paced: paced))
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            Text(hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            steps(current: step)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panel)
    }

    /// The paced guide's place in its in-out cycle: whether it's the inhale, and how full the circle is.
    private func pacedPhase(at date: Date) -> (inhaling: Bool, scale: Double) {
        let cycle = Self.inhaleSeconds + Self.exhaleSeconds
        let t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle)
        let inhaling = t < Self.inhaleSeconds
        let progress = inhaling ? t / Self.inhaleSeconds : 1 - (t - Self.inhaleSeconds) / Self.exhaleSeconds
        // Eased, so the circle slows at the top and bottom of the breath like the lungs do.
        return (inhaling, 0.5 + 0.5 * (1 - cos(.pi * progress)) / 2)
    }

    private func centerWord(depth: Double, forming: Bool, paced: (inhaling: Bool, scale: Double)) -> String {
        if game.settling || !streaming { return "…" }
        if depth >= 1 { return "Out" }
        if forming { return "\(Int((depth * 100).rounded()))%" }
        return paced.inhaling ? "In" : "Out"
    }

    private func headline(depth: Double, forming: Bool, missed: Bool, paced: (inhaling: Bool, scale: Double)) -> String {
        if !streaming { return "Start streaming the band below" }
        if let warning = game.signalWarning { return warning }
        if game.settling {
            return game.fromLastTime ? "The band is settling (from last time): breathe normally"
                : "The band is settling: breathe normally"
        }
        if depth >= 1 { return game.input == .hold ? "Deep enough! Let go and breathe out" : "Deep enough! Now breathe all the way out" }
        if forming { return game.input == .hold ? "Keep holding and breathing in…" : "Keep breathing in, slow and deep…" }
        if missed { return game.isCrossOff ? "Almost: make it a bigger breath" : "Almost: make it longer and deeper" }
        return paced.inhaling ? "Breathe in slowly…" : "…and all the way out"
    }

    private var hint: String {
        let go = "Or press Go."
        switch game.input {
        case .hold:
            return String(format: "Hold the button below while you breathe in, at least %.0f s, then let go. %@",
                          game.startHoldSeconds, go)
        case .band:
            if game.settling, let left = game.countdown?.seconds {
                let start = game.isCrossOff ? "one big breath starts the game" : "one long, deep breath starts the game"
                return "About \(Int(left.rounded(.up))) s more, then \(start). \(go)"
            }
            return game.isCrossOff
                ? "One big breath, much bigger than a normal one, starts the game. \(go)"
                : "One long, deep breath, much bigger than a normal one, starts the game. \(go)"
        }
    }

    private func steps(current: Step) -> some View {
        HStack(spacing: 14) {
            stepLabel("Breathe in deep", step: .breatheIn, current: current)
            stepLabel("Breathe out", step: .breatheOut, current: current)
            stepLabel("Start", step: .started, current: current)
        }
        .font(.caption.weight(.semibold))
    }

    private func stepLabel(_ text: String, step: Step, current: Step) -> some View {
        // Once started, every step is ticked, the last one included.
        let done = step.rawValue < current.rawValue || current == .started
        let active = step == current
        return HStack(spacing: 4) {
            Image(systemName: done ? "checkmark.circle.fill" : active ? "\(step.rawValue).circle.fill" : "\(step.rawValue).circle")
            Text(text)
        }
        .foregroundStyle(done ? Self.deepTint : active ? .white : .secondary)
    }

    // MARK: Started

    private var success: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(Self.deepTint)
            Text(game.startedByBreath ? "You did it!" : "Started")
                .font(.largeTitle.bold())
            Text(game.settling ? "Breaths count once the band settles"
                 : game.isCrossOff ? "Now breathe or hold on each beat"
                 : game.select == .scan ? "Now breathe once when your \(game.isReplyRound ? "reply" : "word") lights up"
                 : game.isReplyRound ? "Now breathe the line of your reply" : "Now breathe the line of the word you want")
                .font(.headline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            steps(current: .started)
                .opacity(game.startedByBreath ? 1 : 0)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panel)
        .allowsHitTesting(false)
    }
}

/// Scan mode, after the ball reached a reply: Say it and Back light up in turn over the cards, and one breath picks.
private struct ConfirmScan: View {
    var game: GameModel

    var body: some View {
        VStack(spacing: 14) {
            Text(game.previewed.flatMap { game.choices.indices.contains($0) ? "“\(game.choices[$0].text)”" : nil } ?? "")
                .font(Theme.Font.headline)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            ForEach(Array(ScanCursor.confirmLabels.enumerated()), id: \.offset) { i, label in
                let lit = i == game.lit
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                Text((lit ? "▶ " : "") + label)
                    .font(.system(size: 22, weight: lit ? .heavy : .semibold))
                    .foregroundStyle(lit ? Theme.ink : Theme.inkMuted)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(lit ? Theme.fillReading : .clear, in: shape)
                    .overlay(alignment: .bottomLeading) {
                        GeometryReader { geo in
                            Rectangle().fill(Theme.ink)
                                .frame(width: geo.size.width * (lit ? game.litFraction ?? 0 : 0), height: Theme.Size.progressBar)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(lit ? Theme.ink : Theme.line,
                                                lineWidth: lit ? Theme.Stroke.heavy : Theme.Stroke.hairline))
            }
            Text("Breathe once while the one you want is lit")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.inkMuted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper.opacity(0.95), in: RoundedRectangle(cornerRadius: Theme.Radius.overlay, style: .continuous))
        .allowsHitTesting(false)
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
