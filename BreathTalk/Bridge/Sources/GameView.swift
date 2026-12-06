import SwiftUI
import BreathCore

/// The Game tab (board 02 Game): the status row (signal, and what to do with your breath), the title with the input
/// and game menus, then either the start card (one deep breath, or Go) or the board, cross-off rows or Word Waves lines,
/// with the "You said" card under it.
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
    /// When the last word was said, for the Spoken card; cleared after 1.5 s.
    @State private var spokeAt: Date?

    /// The band is streaming (always true on the hold button).
    private var streaming: Bool { game.input == .hold || bridge.streaming }

    /// The start card replaces the board while the game waits to start.
    private var showsStart: Bool { game.waitingForStart && !game.confirmScan }

    var body: some View {
        VStack(spacing: Theme.Space.s3) {
            statusRow
            header
            Text(game.message)
                .themeType(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("game.message")
            if game.input == .band, bandState.isWarning {
                Banner(kind: .caution, title: bandState.badgeText, message: bandState.text)
            }
            if showsStart {
                StartGuide(game: game, streaming: streaming)
                    .frame(maxHeight: .infinity)
            } else {
                if !game.isCrossOff {
                    ThemeRing(countdown: game.countdown, size: game.choices.count > 4 ? .s : .m)
                        .frame(maxWidth: .infinity)
                }
                board
                    .frame(minHeight: 200, maxHeight: .infinity)
                    .overlay { if game.confirmScan { ConfirmScan(game: game) } }
                    .overlay { StartedFlash(game: game) }
            }
            if !showsStart || !game.said.isEmpty { said }
            if game.isCrossOff && !showsStart { CrossOffControls(game: game) }
            if game.challenge { scoreRow }
            inputArea
            if showsStart { startActions }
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

    // MARK: Status row and header

    /// Signal on the left (or "Hold button" on the hold input), the breath prompt on the right.
    @ViewBuilder
    private var statusRow: some View {
        if game.input == .band {
            StatusRow(band: bandState) { prompt }
        } else {
            HStack(spacing: Theme.Space.s3) {
                SignalBadge(text: "Hold button", level: .idle)
                Spacer(minLength: 0)
                prompt
            }
            .frame(minHeight: Theme.Size.statusRow)
        }
    }

    /// What to do with your breath right now, from the game's own state and wording.
    @ViewBuilder
    private var prompt: some View {
        let message = game.message.lowercased()
        if game.relaxing {
            BreathPrompt(text: "Relax the exhale", kind: .exhale)
        } else if message.contains("unsure") || message.contains("unclear") {
            BreathPrompt(text: "Not sure", kind: .unsure)
        } else if game.waitingForStart {
            if streaming && !game.settling { BreathPrompt(text: "Ready", kind: .ready) }
        } else if game.isCrossOff {
            if game.beat != nil { BreathPrompt(text: "Breathe or hold", kind: .breathe) }
        } else if !game.settling {
            BreathPrompt(text: game.select == .scan ? "Breathe on your word" : "Breathe", kind: .breathe)
        }
    }

    /// The title, what the round follows on from, the input picker and the game menu.
    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.s3) {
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
            Spacer(minLength: Theme.Space.s2)
            inputPicker
            menu
        }
    }

    private var subtitle: String {
        if game.isReplyRound { return game.replyTo.map { "Reply to “\($0)”" } ?? "Replies" }
        if let last = game.said.last { return "after “\(last)”" }
        return "New round"
    }

    /// `Input: Band ▾`, a compact menu.
    private var inputPicker: some View {
        Menu {
            Picker("Input", selection: $game.input) {
                ForEach(GameModel.Input.allCases) { Text($0.rawValue).tag($0) }
            }
        } label: {
            HStack(spacing: Theme.Space.s1) {
                Text("Input: \(game.input.rawValue)")
                    .themeType(.subheadStrong)
                    .lineLimit(1)
                    .fixedSize()
                Image(systemName: "chevron.down")
                    .font(Theme.Font.caption)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(Theme.breath)
            .frame(minHeight: Theme.Size.menuButton)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Input")
        .accessibilityValue(game.input.rawValue)
        .accessibilityIdentifier("game.inputPicker")
    }

    /// Game controls only; band sensitivity, calibration and the saved profile live in the Bridge tab's Setup sheet.
    private var menu: some View {
        Menu {
            Toggle("Challenge (score a target word)", isOn: $game.challenge)
            Toggle("8 words a round (3 breaths)", isOn: $game.eightWords)
            Picker("Pick by", selection: $game.select) {
                Text("Cross-off: breathe or hold each beat").tag(SelectMode.crossoff)
                Text("Scan: one breath on the lit word").tag(SelectMode.scan)
                Text("Pattern: breathe the word's line").tag(SelectMode.code)
            }
            if game.isCrossOff {
                Button("Reset round") { game.resetRound() }
                    .disabled(game.isReplyRound || game.waitingForStart)
                    .accessibilityIdentifier("game.reset")
            }
            Button("New game") { game.restart() }
        } label: {
            Image(systemName: "ellipsis")
                .font(Theme.Font.icon)
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Theme.Size.menuButton, height: Theme.Size.menuButton)
                .background(Theme.surfaceRaised, in: Circle())
                .overlay(Circle().strokeBorder(Theme.lineColor, lineWidth: Theme.Stroke.hairline))
                .contentShape(Circle())
        }
        .accessibilityLabel("Settings")
        .accessibilityIdentifier("game.menu")
    }

    // MARK: Word Waves

    /// Redrawn 30 times a second, so the ball glides toward where the game puts it and ruled-out lines fade; not every
    /// ProMotion frame, since the tab stays open with the screen awake for long sessions.
    private var waves: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            Canvas { context, size in
                let choices = game.choices
                guard !choices.isEmpty else { return }
                let layout = WaveLayout(size: size, breaths: choices[0].pattern.count, lanes: choices.count)
                let compact = choices.count > 4
                // Scan mode: the lit word's lane glows, with its dwell filling underneath; stronger on the word a
                // breath is being read for (the one it will pick).
                if let lit = game.reading ?? game.lit, !game.confirmScan, choices.indices.contains(lit) {
                    let y = layout.laneY(lit)
                    let band = CGRect(x: 6, y: y - 30, width: size.width - 12, height: 44)
                    context.fill(Path(roundedRect: band, cornerRadius: Theme.Radius.md),
                                 with: .color(Theme.glowTint.opacity(game.reading == nil ? 0.6 : 1)))
                    let fill = CGRect(x: band.minX, y: band.maxY - 4, width: band.width * (game.litFraction ?? 0), height: 4)
                    context.fill(Path(roundedRect: fill, cornerRadius: 2), with: .color(Theme.breath))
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
                             with: .radialGradient(Gradient(colors: [Theme.breathTint, Theme.breathTint.opacity(0)]),
                                                   center: point, startRadius: 0, endRadius: halo))
                let ball = Path(ellipseIn: CGRect(x: point.x - 9, y: point.y - 9, width: 18, height: 18))
                context.fill(ball, with: .color(Theme.ballFill))
                context.stroke(ball, with: .color(Theme.breath), lineWidth: Theme.Stroke.selected)
                // The band just settled: "Go" and a glow frame fade out over 3 s, while the band lights and pulses.
                // While the start card shows, it says what to do instead, so only the frame shows.
                if let cued = game.cuedAt {
                    let fade = 1 - min(1, max(0, timeline.date.timeIntervalSince(cued) / 3))
                    if fade > 0 {
                        let frame = CGRect(origin: .zero, size: size).insetBy(dx: 2, dy: 2)
                        context.stroke(Path(roundedRect: frame, cornerRadius: Theme.Radius.panel - 2),
                                       with: .color(Theme.glow.opacity(fade)), lineWidth: 4)
                        if !game.waitingForStart {
                            context.draw(Text("Go").font(Theme.Font.voiceXL)
                                            .foregroundStyle(Theme.glow.opacity(fade)),
                                         at: CGPoint(x: size.width / 2, y: size.height / 2))
                        }
                    }
                }
            }
        }
        .background {
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
            ZStack {
                shape.fill(Theme.surfaceRaised)
                // A soft ambient light behind the lines.
                shape.fill(RadialGradient(colors: [Theme.breathTint.opacity(0.75), Theme.surfaceRaised.opacity(0)],
                                          center: UnitPoint(x: 0.58, y: 0.55), startRadius: 0, endRadius: 190))
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous)
                .strokeBorder(game.isReplyRound ? Theme.breath : Theme.lineColor,
                              lineWidth: game.isReplyRound ? Theme.Stroke.selected : Theme.Stroke.hairline)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
    }

    /// One word's label on a chip under the end of its lane: a lane-coloured dot, the word (with its ▶ ◎ ▸ prefix and
    /// "· reading…"), and, with room, its breaths as glyphs. Live words sit on breath tint; ruled-out ones go plain.
    private func drawChip(_ choice: WaveChoice, lane i: Int, out: Double, compact: Bool, layout: WaveLayout,
                          size: CGSize, in context: inout GraphicsContext) {
        let isTarget = i == game.target
        let isPreview = i == game.previewed
        let isLit = i == game.lit && !game.confirmScan
        let isReading = i == game.reading
        let ruledOut = out >= 0.5
        let label = Text((isLit ? "▶ " : isTarget ? "◎ " : isPreview ? "▸ " : "") + choice.text
                         + (isReading ? " · reading…" : ""))
            .font(compact ? Theme.Font.footnote : Theme.Font.optionWordCompact)
            .foregroundStyle(ruledOut ? Theme.textSecondary : Theme.textPrimary)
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
        // Centred on the end of its lane, kept inside the card.
        let chipY = min(size.height - chipH - 4, max(4, layout.laneY(i) - chipH / 2))
        let chip = CGRect(x: size.width - 6 - chipW, y: chipY, width: chipW, height: chipH)
        let shape = Path(roundedRect: chip, cornerRadius: compact ? Theme.Radius.chip : Theme.Radius.wordChip, style: .continuous)
        context.fill(shape, with: .color(Theme.surfaceRaised))
        context.fill(shape, with: .color(Theme.breathTint.opacity(1 - out)))
        context.stroke(shape, with: .color(ruledOut ? Theme.lineColor : Theme.lineStrong), lineWidth: Theme.Stroke.hairline)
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
                         with: .color(Theme.breath.opacity(1 - 0.6 * out)))
            x += w + glyphGap
        }
    }

    // MARK: You said

    /// What was said so far; for a moment after a word is spoken, the word itself in a big glow voice card.
    @ViewBuilder
    private var said: some View {
        Group {
            if spokeAt != nil, let last = game.said.last {
                VStack(alignment: .leading, spacing: Theme.Space.s2) {
                    SectionLabel("Spoken", color: Theme.glow)
                    Text(last)
                        .themeType(.voiceXL)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(game.said.joined(separator: " "))
                        .themeType(.callout)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                        .accessibilityIdentifier("game.youSaid")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .highlightCard()
                .accessibilityElement(children: .contain)
            } else {
                VStack(alignment: .leading, spacing: Theme.Space.s1) {
                    SectionLabel("You said")
                    Text(game.said.isEmpty ? "Your words show up here" : game.said.joined(separator: " "))
                        .themeType(.voiceMedium)
                        .foregroundStyle(game.said.isEmpty ? Theme.textSecondary : Theme.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .accessibilityIdentifier("game.youSaid")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .themeCard()
            }
        }
        // The Spoken card shows for a moment after each new word is said.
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
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, Theme.Space.s3)
            .padding(.vertical, Theme.Space.s1 + 2)
            .background(Theme.surfaceSunken, in: Capsule())
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Input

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
            let shape = RoundedRectangle(cornerRadius: Theme.Radius.primary, style: .continuous)
            shape
                .fill(Theme.breath)
                .overlay(Theme.inkColor.opacity(pressing ? 0.3 : 0), in: shape)
                .overlay(
                    HStack(spacing: Theme.Space.s2) {
                        Image(systemName: "hand.raised")
                            .font(Theme.Font.icon)
                            .accessibilityHidden(true)
                        Text(text)
                            .font(Theme.Font.primaryButton.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, Theme.Space.s5)
                    .foregroundStyle(Theme.onBreath)
                )
                .frame(height: Theme.Size.holdButton)
                .contentShape(shape)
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
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("game.hold")
            Text(crossOff ? (game.inhaleExhale
                             ? String(format: "Short press: breathe in (I). %.1f s or more: breathe out (E).", game.longFrom)
                             : "Press during a beat to breathe (B). Don't press to hold (H).")
                 : scan ? "Press while your word is lit."
                 : String(format: "Short: let go before %.1f s. Long: keep holding.", game.longFrom))
                .themeType(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .band:
            if !bridge.streaming {
                Button("Start reading breaths") { bridge.startStreaming() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(!BandStreamStatus.canStart(connected: bridge.connected, streaming: bridge.streaming))
                    .accessibilityIdentifier("game.startStreaming")
                if BandStreamStatus.showsPairPrompt(connected: bridge.connected, streaming: bridge.streaming) {
                    Text("Connect the band on the Bridge tab first.")
                        .themeType(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    /// Go (starts without the deep breath; the band keeps settling behind it) and, for cross-off on the band, the
    /// quiet way to the big-breath calibration. Go stays secondary while "Start reading breaths" is the primary.
    @ViewBuilder
    private var startActions: some View {
        if streaming {
            Button { game.go() } label: { Text("Go") }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("game.go")
        } else {
            Button { game.go() } label: { Text("Go") }
                .buttonStyle(OutlineButtonStyle(height: Theme.Size.bedside))
                .accessibilityIdentifier("game.go")
        }
        if game.isCrossOff && game.input == .band {
            Button { game.beginCalibration(); openCalibrate() } label: { Text("Breaths not landing? Calibrate") }
                .buttonStyle(QuietButtonStyle())
                .accessibilityIdentifier("game.calibrateLink")
        }
    }
}

/// The start card, shown instead of the board while the game waits to start: a circle to breathe along with (in for
/// 4 s, out for 6 s) until a breath begins, then filling as that breath gets deep enough, over what to do and a line
/// saying that first breath only starts the game.
private struct StartGuide: View {
    var game: GameModel
    /// The band is streaming (always true on the hold button).
    var streaming: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            guide(at: timeline.date)
        }
    }

    private func guide(at date: Date) -> some View {
        let depth = game.startDepth ?? 0
        let forming = depth > 0.08
        let paced = PacedBreath.phase(at: date)
        // The circle follows the breath once one starts, and the paced guide until then.
        let scale = forming ? 0.5 + 0.5 * depth : 0.5 + 0.5 * paced.eased
        let missed = game.missedStartAt.map { date.timeIntervalSince($0) < 3 } == true
        let headline = headline(depth: depth, forming: forming, missed: missed)
        return VStack(spacing: Theme.Space.s4) {
            if game.isReplyRound { SectionLabel("Replies are ready", color: Theme.glow) }
            PacedCircle(scale: scale, word: centerWord(depth: depth, forming: forming, paced: paced),
                        arc: depth, heavy: forming)
                .layoutPriority(-1)
            Text(headline)
                .themeType(.headline)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Text(hint)
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.s3)
        .themeCard()
        .frame(maxHeight: .infinity, alignment: .top)
        // Only the real changes are worth announcing, not the idle pace.
        .onChange(of: headline) { _, text in
            AccessibilityNotification.Announcement(text).post()
        }
    }

    private func centerWord(depth: Double, forming: Bool, paced: (inhaling: Bool, eased: Double)) -> String {
        if game.settling || !streaming { return "…" }
        if depth >= 1 { return "Out" }
        if forming { return "\(Int((depth * 100).rounded()))%" }
        return paced.inhaling ? "In" : "Out"
    }

    private func headline(depth: Double, forming: Bool, missed: Bool) -> String {
        if !streaming { return "Start reading breaths below" }
        if let warning = game.signalWarning { return warning }
        if game.settling { return "The band is settling. Breathe normally." }
        if depth >= 1 { return game.input == .hold ? "Deep enough! Let go and breathe out" : "Deep enough! Now breathe out" }
        if forming { return game.input == .hold ? "Keep holding and breathing in…" : "Keep breathing in, slow and deep…" }
        if missed { return "Almost. Make it a bigger breath." }
        return "Take one deep breath to start"
    }

    private var hint: String {
        let only = "That first breath only starts the game. It doesn’t pick a word."
        switch game.input {
        case .hold:
            return String(format: "Hold the button while you breathe in, at least %.0f s. ", game.startHoldSeconds) + only
        case .band:
            if game.settling, let left = game.countdown?.seconds {
                // Never "0 s more", and no flicker in the last second.
                return "About \(max(1, Int(left.rounded(.up)))) s more. Or press Go."
            }
            return only
        }
    }
}

/// A check over the board for a moment after the game starts, on an opaque card.
private struct StartedFlash: View {
    var game: GameModel

    /// How long the check stays up after the start.
    private static let seconds = 2.5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
            if !game.waitingForStart, let since = game.startedAt.map({ timeline.date.timeIntervalSince($0) }),
               since < Self.seconds {
                VStack(spacing: Theme.Space.s3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(Theme.Font.iconLarge)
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
                }
                .padding(Theme.Space.cardInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
                .overlayShadow()
                .opacity(min(1, (Self.seconds - since) / 0.5))
                .allowsHitTesting(false)
            }
        }
    }
}

/// Scan mode, after the ball reached a reply: Say it and Back light up in turn over the cards, and one breath picks.
private struct ConfirmScan: View {
    var game: GameModel

    var body: some View {
        VStack(spacing: Theme.Space.s3) {
            Text(game.previewed.flatMap { game.choices.indices.contains($0) ? "“\(game.choices[$0].text)”" : nil } ?? "")
                .themeType(.voiceLarge)
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            ForEach(Array(ScanCursor.confirmLabels.enumerated()), id: \.offset) { i, label in
                let lit = i == game.lit
                let shape = RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                Text((lit ? "▶ " : "") + label)
                    .font(Theme.Font.optionWord)
                    .foregroundStyle(lit ? Theme.textPrimary : Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.rowHeight)
                    .background(lit ? Theme.breathTint : Theme.surfaceRaised, in: shape)
                    .overlay(alignment: .bottomLeading) {
                        GeometryReader { geo in
                            Rectangle().fill(Theme.breath)
                                .frame(width: geo.size.width * (lit ? game.litFraction ?? 0 : 0), height: Theme.Size.progressBar)
                                .frame(maxHeight: .infinity, alignment: .bottom)
                        }
                    }
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(lit ? Theme.breath : Theme.lineColor,
                                                lineWidth: lit ? Theme.Stroke.selected : Theme.Stroke.hairline))
            }
            Text("Breathe once while the one you want is lit")
                .themeType(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(Theme.Space.cardInset)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.surfaceRaised, in: RoundedRectangle(cornerRadius: Theme.Radius.panel, style: .continuous))
        .overlayShadow()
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
