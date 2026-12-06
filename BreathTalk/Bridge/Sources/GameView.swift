import SwiftUI
import BreathCore

/// The Game tab (end-state board 05 Word Waves): each word choice is a wave line on a white panel (a short breath is a
/// narrow hill, a long breath a wide one) ending at a chip with the word, a ball that rides your breathing toward the
/// lines that still match, a ring counting down to new words, and a pink YOU SAID card.
struct GameView: View {
    @Bindable var game: GameModel
    /// Same model as the Bridge tab. Must be `@Bindable` so a band connection (or stream) made on that tab
    /// refreshes this one; a plain `var` kept showing "Pair and connect…" after the band was already connected.
    @Bindable var bridge: BridgeModel
    /// Opens the Calibrate tab, which owns the big-breath calibration run (one screen only, so two views never
    /// tick one run and a finished run can't be left holding the band's samples).
    var openCalibrate: () -> Void = {}
    /// Resets by itself when the system takes the touch away, unlike a flag set in `onChanged`.
    @GestureState private var pressing = false
    @State private var ballMotion = BallMotion()
    /// When the last word was said, for the speaker next to "Said"; cleared after 1.5 s.
    @State private var spokeAt: Date?

    var body: some View {
        VStack(spacing: 10) {
            header
            controls
            // The badge carries the short state; the full line only shows when something needs attention.
            if game.input == .band, bandState.level != .good {
                StatusLine(bandState)
            }
            ringRow
            Text(game.relaxing ? "\(game.message) · relax the exhale, then breathe" : game.message)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            board
                .frame(minHeight: 220, maxHeight: .infinity)
                .overlay { if game.confirmScan { ConfirmScan(game: game) } }
                // The start guide holds Go (and Calibrate) itself; it shows exactly while the game waits to start.
                .overlay { StartGuide(game: game, streaming: game.input == .hold || bridge.streaming, openCalibrate: openCalibrate) }
            said
            if game.challenge { scoreRow }
            inputArea
        }
        .padding(.horizontal, Theme.Space.screenH)
        .padding(.vertical, Theme.Space.stack)
        .themeScreen()
        .task { await game.run() }
        .onDisappear { game.cancelPress() }
    }

    /// Cross-off's options and beats, or the wave lines.
    @ViewBuilder
    private var board: some View {
        if game.isCrossOff { CrossOffView(game: game) } else { waves }
    }

    private var bandState: StatusLine.Band {
        StatusLine.band(connected: bridge.connected, streaming: bridge.streaming, settling: game.settling,
                        warning: game.signalWarning, confidence: game.lastConfidence, worn: bridge.worn)
    }

    /// The title, what the round follows on from, and a badge saying how the input is doing (text only).
    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(game.isCrossOff ? "Cross-off" : "Word Waves")
                    .themeType(.title)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if game.input == .band {
                SignalBadge(text: bandState.badgeText, level: bandState.level)
            } else {
                SignalBadge(text: "Hold button", level: .good)
            }
        }
    }

    private var subtitle: String {
        if game.isReplyRound { return game.replyTo.map { "Reply to “\($0)”" } ?? "Replies" }
        if let last = game.said.last { return "after “\(last)”" }
        return "New round"
    }

    /// The ring counting down to the next words, the ball going back, or the end of the band's settling; in cross-off,
    /// the beats judged so far underneath.
    private var ringRow: some View {
        VStack(spacing: 8) {
            ThemeRing(countdown: game.countdown, size: game.choices.count > 4 ? .s : .m)
                .frame(maxWidth: .infinity)
            if game.isCrossOff { beatLine }
        }
    }

    /// `Beat 1 ● breath ✓ · now beat 2`, or `Beat 1 of 2` before any beat is judged.
    @ViewBuilder
    private var beatLine: some View {
        if game.beatInputs.isEmpty {
            Text("Beat 1 of \(max(1, game.beatCount))")
                .themeType(.footnote)
                .foregroundStyle(Theme.textSecondary)
        } else {
            let judged = Array(game.beatInputs.enumerated())
            // Every judged beat when it fits; otherwise just the latest.
            ViewThatFits(in: .horizontal) {
                beatLine(judged)
                beatLine(Array(judged.suffix(1)))
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func beatLine(_ judged: [(offset: Int, element: BeatSymbol)]) -> some View {
        HStack(spacing: 8) {
            ForEach(judged, id: \.offset) { k, symbol in
                Text("Beat \(k + 1)")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                if let kind = symbol.kind {
                    MorseGlyph(kind: kind == .dot ? .dot : .dash, size: .m)
                }
                Text("\(GameModel.beatName(symbol)) ✓")
                    .themeType(.subheadStrong)
                    .foregroundStyle(symbol.kind == .dash ? Theme.dash : Theme.dot)
            }
            if let beat = game.beat, beat < game.beatCount {
                Text("· now beat \(beat + 1)")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    /// Redrawn 30 times a second, so the ball glides toward where the game puts it and ruled-out lines fade; not every
    /// ProMotion frame, since the tab stays open with the screen awake for long sessions.
    private var waves: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { context, size in
                let choices = game.choices
                guard !choices.isEmpty else { return }
                let layout = WaveLayout(size: size, breaths: choices[0].pattern.count, lanes: choices.count)
                let compact = choices.count > 4
                // Scan mode: the lit word's lane glows pink, with its dwell filling underneath; stronger on the word a
                // breath is being read for (the one it will pick).
                if let lit = game.reading ?? game.lit, !game.confirmScan, choices.indices.contains(lit) {
                    let y = layout.laneY(lit)
                    let band = CGRect(x: 6, y: y - 30, width: size.width - 12, height: 44)
                    context.fill(Path(roundedRect: band, cornerRadius: 12),
                                 with: .color(Theme.highlight.opacity(game.reading == nil ? 0.6 : 1)))
                    let fill = CGRect(x: band.minX, y: band.maxY - 4, width: band.width * (game.litFraction ?? 0), height: 4)
                    context.fill(Path(roundedRect: fill, cornerRadius: 2), with: .color(Theme.dot))
                }
                var fades: [Double] = []
                for (i, choice) in choices.enumerated() {
                    // 0 while the line is live, rising to 1 over 0.4 s once a breath rules it out.
                    let out = game.remaining.contains(i) ? 0
                        : game.eliminatedAt[i].map { min(1, max(0, timeline.date.timeIntervalSince($0) / 0.4)) } ?? 1
                    fades.append(out)
                    let color = Theme.wave[i % Theme.wave.count]
                    let path = layout.path(for: choice.pattern, lane: i)
                    // The reply the ball reached glows until a short breath says it or a long one cancels it.
                    if i == game.previewed {
                        context.stroke(path, with: .color(color.opacity(0.3)),
                                       style: StrokeStyle(lineWidth: 18, lineCap: .round, lineJoin: .round))
                    }
                    if out < 1 {
                        context.stroke(path, with: .color(color.opacity(0.14 * (1 - out))),
                                       style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                    }
                    context.stroke(path, with: .color(color.opacity(1 - 0.8 * out)),
                                   style: StrokeStyle(lineWidth: 3.5 - 1.5 * out, lineCap: .round, lineJoin: .round))
                }
                // Labels on top of every line, each on a chip at the end of its lane.
                for (i, choice) in choices.enumerated() {
                    drawChip(choice, lane: i, out: fades[i], compact: compact, layout: layout, size: size, in: &context)
                }
                let target = layout.ball(game.ball, choices: choices, remaining: game.remaining)
                let (point, swell) = ballMotion.position(toward: target, swell: max(0, game.ball.height),
                                                          at: timeline.date, round: game.roundSerial)
                // The halo breathes with the trace (and swells while the button is held).
                let halo = CGFloat(17 + 7 * swell)
                context.fill(Path(ellipseIn: CGRect(x: point.x - halo, y: point.y - halo, width: 2 * halo, height: 2 * halo)),
                             with: .color(Theme.dot.opacity(0.18)))
                let ball = Path(ellipseIn: CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18))
                context.fill(ball, with: .color(Theme.ballFill))
                context.stroke(ball, with: .color(Theme.dot), lineWidth: Theme.Stroke.heavy)
                // The band just settled: "Go" and a green frame fade out over 3 s, while the band lights green and pulses.
                // While the start guide covers the card, it says what to do instead, so only the frame shows.
                if let cued = game.cuedAt {
                    let fade = 1 - min(1, max(0, timeline.date.timeIntervalSince(cued) / 3))
                    if fade > 0 {
                        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                        context.stroke(Path(roundedRect: frame, cornerRadius: Theme.Radius.panel - 2),
                                       with: .color(Theme.good.opacity(fade)), lineWidth: 4)
                        if !game.waitingForStart {
                            context.draw(Text("Go").font(.system(size: 56, weight: .heavy, design: .rounded))
                                            .foregroundStyle(Theme.good.opacity(fade)),
                                         at: CGPoint(x: size.width / 2, y: size.height / 2))
                        }
                    }
                }
            }
        }
        .background {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
            ZStack {
                shape.fill(Theme.card)
                // The design's soft ambient light behind the lines.
                shape.fill(RadialGradient(colors: [Theme.dotSoft.opacity(0.75), Theme.accentSoft.opacity(0.35), Theme.card.opacity(0)],
                                          center: UnitPoint(x: 0.58, y: 0.55), startRadius: 0, endRadius: 190))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                .strokeBorder(game.isReplyRound ? Theme.accent : Theme.strokeSubtle,
                              lineWidth: game.isReplyRound ? Theme.Stroke.selected : Theme.Stroke.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
    }

    /// One word's label on a chip under the end of its lane: a lane-coloured dot, the word (with its ▶ ◎ ▸ prefix and
    /// "· reading…"), and, with room, its breaths as glyphs. Live words sit on soft blue; ruled-out ones go white and grey.
    private func drawChip(_ choice: WaveChoice, lane i: Int, out: Double, compact: Bool, layout: WaveLayout,
                          size: CGSize, in context: inout GraphicsContext) {
        let isTarget = i == game.target
        let isPreview = i == game.previewed
        let isLit = i == game.lit && !game.confirmScan
        let isReading = i == game.reading
        let strong = isTarget || isPreview || isLit || isReading
        let ruledOut = out >= 0.5
        let label = Text((isLit ? "▶ " : isTarget ? "◎ " : isPreview ? "▸ " : "") + choice.text
                         + (isReading ? " · reading…" : ""))
            .font(.system(size: compact ? 13 : 17, weight: strong ? .heavy : .semibold))
            .foregroundStyle(ruledOut ? Theme.textTertiary : Theme.textPrimary)
        let resolved = context.resolve(label)
        let textSize = resolved.measure(in: CGSize(width: size.width * 0.7, height: 40))
        let glyphH: CGFloat = 8, glyphGap: CGFloat = 4, dashW: CGFloat = 20
        // Glyphs only when the lanes leave room for a two-line chip.
        let laneGap = layout.lanes > 1 ? layout.laneY(1) - layout.laneY(0) : size.height
        let showGlyphs = !compact && laneGap >= textSize.height + glyphGap + glyphH + 18
        let glyphsW = choice.pattern.reduce(CGFloat(0)) { $0 + ($1 == .dot ? glyphH : dashW) }
            + glyphGap * CGFloat(max(0, choice.pattern.count - 1))
        let dot: CGFloat = compact ? 6 : 8
        let padV: CGFloat = compact ? 3 : 7
        let contentW = max(textSize.width, showGlyphs ? glyphsW : 0)
        let contentH = textSize.height + (showGlyphs ? glyphGap + glyphH : 0)
        let chipW = 9 + dot + 7 + contentW + 11
        let chipH = contentH + 2 * padV
        // Centred on the end of its lane, like the design, kept inside the card.
        let chipY = min(size.height - chipH - 4, max(4, layout.laneY(i) - chipH / 2))
        let chip = CGRect(x: size.width - 6 - chipW, y: chipY, width: chipW, height: chipH)
        let shape = Path(roundedRect: chip, cornerRadius: compact ? 10 : Theme.Radius.wordChip, style: .continuous)
        context.fill(shape, with: .color(Theme.card))
        context.fill(shape, with: .color(Theme.accentSoft.opacity(1 - out)))
        context.stroke(shape, with: .color(ruledOut ? Theme.strokeSubtle : Theme.strokeStrong), lineWidth: Theme.Stroke.hairline)
        let dotColor = Theme.wave[i % Theme.wave.count].opacity(1 - 0.5 * out)
        context.fill(Path(ellipseIn: CGRect(x: chip.minX + 9, y: chip.midY - dot / 2, width: dot, height: dot)),
                     with: .color(dotColor))
        let textX = chip.minX + 9 + dot + 7
        context.draw(resolved, at: CGPoint(x: textX, y: chip.minY + padV), anchor: .topLeading)
        guard showGlyphs else { return }
        var x = textX
        let y = chip.minY + padV + textSize.height + glyphGap
        for kind in choice.pattern {
            let w = kind == .dot ? glyphH : dashW
            context.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: glyphH), cornerRadius: glyphH / 2),
                         with: .color((kind == .dot ? Theme.dot : Theme.dash).opacity(1 - 0.6 * out)))
            x += w + glyphGap
        }
    }

    private var said: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                SectionLabel("You said")
                if spokeAt != nil {
                    Image(systemName: "speaker.wave.2.fill")
                        .font(Theme.Font.overline)
                        .foregroundStyle(Theme.dot)
                        .accessibilityLabel("Spoken")
                }
            }
            if game.said.isEmpty {
                Text("Your words show up here")
                    .font(Theme.Font.displayComposer.italic())
                    .tracking(Theme.TextStyle.displayComposer.tracking)
                    .foregroundStyle(Theme.textTertiary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            } else {
                Text(game.said.joined(separator: " · "))
                    .themeType(.displayComposer)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .highlightCard()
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
        return HStack(spacing: 6) {
            Image(systemName: "target")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.dot)
                .accessibilityHidden(true)
            Text(text)
                .font(Theme.Font.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Theme.cardStrong, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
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
                        Button("Calibrate big breath…") { game.beginCalibration(); openCalibrate() }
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
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: Theme.Size.menuButton, height: Theme.Size.menuButton)
                    .background(Theme.card, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
                    .contentShape(Circle())
                    .accessibilityLabel("Settings")
            }
        }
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
            Capsule()
                .fill(pressing ? Theme.dot : Theme.accent)
                .overlay(
                    HStack(spacing: 8) {
                        Image(systemName: "hand.raised")
                            .font(.system(size: 20, weight: .semibold))
                            .accessibilityHidden(true)
                        Text(text)
                            .font(Theme.Font.headline.monospacedDigit())
                            .tracking(Theme.TextStyle.headline.tracking)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 20)
                    .foregroundStyle(pressing ? Theme.card : Theme.onAccent)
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
                .themeType(.footnote)
                .foregroundStyle(Theme.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .band:
            // Streaming: the status line under the controls says how the band is doing.
            if !bridge.streaming {
                Button("Start streaming the band") { bridge.startStreaming() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming))
                if BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming) {
                    Text("Pair and connect the band on the Bridge tab first.")
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }
}

/// Covers the word card until the game starts (frame 02), and walks through the start: a circle to breathe along with
/// (in for 4 s, out for 6 s) until a breath begins, a ring that fills as that breath gets deep enough, then "breathe
/// out", and a check once the deep breath counts. The words stay visible, dimmed, behind it. Go (and Calibrate) live
/// here, since the guide shows exactly while the game waits to start.
private struct StartGuide: View {
    var game: GameModel
    /// The band is streaming (always true on the hold button).
    var streaming: Bool
    /// Opens the Calibrate tab so the run happens on one screen only.
    var openCalibrate: () -> Void = {}

    /// How long the check stays up after the start.
    private static let successSeconds = 2.5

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
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
        return shape.fill(Theme.card.opacity(0.96))
            .overlay(shape.strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
            .overlayShadow()
    }

    // MARK: Waiting

    private func guide(at date: Date) -> some View {
        let depth = game.startDepth ?? 0
        let forming = depth > 0.08
        let paced = PacedBreath.phase(at: date)
        let step: Step = depth >= 1 ? .breatheOut : .breatheIn
        // The circle follows the breath once one starts, and the paced guide until then.
        let scale = forming ? 0.5 + 0.5 * depth : 0.5 + 0.5 * paced.eased
        let missed = game.missedStartAt.map { date.timeIntervalSince($0) < 3 } == true
        let headline = headline(depth: depth, forming: forming, missed: missed, paced: paced)
        return VStack(spacing: 10) {
            SectionLabel(game.isReplyRound ? "Replies are ready" : "Get ready to start", color: Theme.dot)
            Text(headline)
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(game.signalWarning != nil ? 3 : 2)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            PacedCircle(scale: scale, word: centerWord(depth: depth, forming: forming, paced: paced),
                        arc: depth, heavy: forming)
                .layoutPriority(-1)
            Text(hint)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
            steps(current: step)
            goButton
            if game.isCrossOff && game.input == .band { calibrateButton }
        }
        .padding(Theme.Space.cardInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(panel)
        // The idle pace alternates every few seconds; only the real changes are worth announcing.
        .onChange(of: announced(headline, depth: depth, forming: forming, missed: missed)) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    /// The headline to read out, or nil while it only follows the idle pace (`Breathe in slowly…` / `…and all the way
    /// out`).
    private func announced(_ headline: String, depth: Double, forming: Bool, missed: Bool) -> String? {
        let paced = streaming && game.signalWarning == nil && !game.settling && depth < 1 && !forming && !missed
        return paced ? nil : headline
    }

    private func centerWord(depth: Double, forming: Bool, paced: (inhaling: Bool, eased: Double)) -> String {
        if game.settling || !streaming { return "…" }
        if depth >= 1 { return "Out" }
        if forming { return "\(Int((depth * 100).rounded()))%" }
        return paced.inhaling ? "In" : "Out"
    }

    private func headline(depth: Double, forming: Bool, missed: Bool, paced: (inhaling: Bool, eased: Double)) -> String {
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
                // Never "0 s more", and no flicker in the last second.
                return "About \(max(1, Int(left.rounded(.up)))) s more, then \(start). \(go)"
            }
            return game.isCrossOff
                ? "One big breath, much bigger than a normal one, starts the game. \(go)"
                : "One long, deep breath, much bigger than a normal one, starts the game. \(go)"
        }
    }

    private func steps(current: Step) -> some View {
        HStack(spacing: 4) {
            stepTick("Breathe in deep", step: .breatheIn, current: current)
            arrow
            stepTick("Breathe out", step: .breatheOut, current: current)
            arrow
            stepTick("Start", step: .started, current: current)
        }
    }

    private var arrow: some View {
        Text("→").font(Theme.Font.caption).foregroundStyle(Theme.textTertiary).accessibilityHidden(true)
    }

    private func stepTick(_ text: String, step: Step, current: Step) -> some View {
        // Once started, every step is ticked, the last one included.
        let done = step.rawValue < current.rawValue || current == .started
        return StepTick(text: text, state: done ? .done : step == current ? .active : .pending, number: step.rawValue)
    }

    /// Starts the game (or the reply round on screen) without a deep breath. The band keeps settling behind it.
    private var goButton: some View {
        Button { game.go() } label: { Text("Go") }
            .buttonStyle(PrimaryButtonStyle())
    }

    /// Opens the Calibrate tab and starts the big-breath calibration (cross-off on the band, before the start).
    private var calibrateButton: some View {
        Button { game.beginCalibration(); openCalibrate() } label: {
            Text(game.calibratedMinPeak.map { String(format: "Recalibrate (%.1fσ)", $0) } ?? "Calibrate big breath")
        }
        .buttonStyle(OutlineButtonStyle(height: 52))
    }

    // MARK: Started

    private var success: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(Theme.good)
                .accessibilityHidden(true)
            Text(game.startedByBreath ? "You did it!" : "Started")
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
            Text(game.settling ? "Breaths count once the band settles"
                 : game.isCrossOff ? "Now breathe or hold on each beat"
                 : game.select == .scan ? "Now breathe once when your \(game.isReplyRound ? "reply" : "word") lights up"
                 : game.isReplyRound ? "Now breathe the line of your reply" : "Now breathe the line of the word you want")
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            steps(current: .started)
                .opacity(game.startedByBreath ? 1 : 0)
        }
        .padding(Theme.Space.cardInset)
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
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            ForEach(Array(ScanCursor.confirmLabels.enumerated()), id: \.offset) { i, label in
                let lit = i == game.lit
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.replyCard, style: .continuous)
                Text((lit ? "▶ " : "") + label)
                    .font(.system(size: 22, weight: lit ? .heavy : .semibold, design: .rounded))
                    .foregroundStyle(lit ? Theme.textPrimary : Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(lit ? Theme.accentSoft : Theme.card, in: shape)
                    .overlay(alignment: .bottomLeading) {
                        GeometryReader { geo in
                            Rectangle().fill(Theme.accent)
                                .frame(width: geo.size.width * (lit ? game.litFraction ?? 0 : 0), height: Theme.Size.progressBar)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(lit ? Theme.accent : Theme.strokeSubtle,
                                                lineWidth: lit ? Theme.Stroke.heavy : Theme.Stroke.hairline))
            }
            Text("Breathe once while the one you want is lit")
                .themeType(.footnote)
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
            shape.fill(Theme.card.opacity(0.97))
                .overlay(shape.strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
                .overlayShadow()
        }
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
