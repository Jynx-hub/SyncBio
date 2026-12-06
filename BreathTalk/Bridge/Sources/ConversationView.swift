import SwiftUI
import BreathCore

/// The Conversation tab (07 Reply): tap Listen while someone talks to the user, and the Mac suggests replies. Each card shows
/// the breaths that pick it; the band does the rest. The phone says the picked reply.
struct ConversationView: View {
    @Bindable var model: ConversationModel
    let macConnected: Bool
    @State private var showBreathButtons = false
    @State private var showTyping = false
    @State private var showSetup = false
    @FocusState private var typing: Bool
    @FocusState private var editingServer: Bool

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Space.stack) {
                    header

                    if let ex = model.exchange {
                        exchange(ex)
                    } else {
                        emptyState
                    }

                    actions

                    typeGroup
                        .themeCard()
                    setupGroup
                        .themeCard()
                }
                .padding(.horizontal, Theme.Space.screenH)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .themeScreen()
            // Keep the field being typed in above the keyboard, even near the bottom of the page.
            .onChange(of: typing) { _, now in
                if now { withAnimation { proxy.scrollTo("typed", anchor: .center) } }
            }
            .onChange(of: editingServer) { _, now in
                if now { withAnimation { proxy.scrollTo("server", anchor: .center) } }
            }
            // The Type pill opens the typing card; bring it into view.
            .onChange(of: showTyping) { _, now in
                if now { withAnimation { proxy.scrollTo("typed", anchor: .center) } }
            }
        }
        .onDisappear { model.discardRecording() }
    }

    // MARK: Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Reply")
                .themeType(.displayLarge)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(macLinkValue.prefix(1).uppercased() + macLinkValue.dropFirst())
                .themeType(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.bottom, 4)
    }

    private var emptyState: some View {
        Label {
            Text("Tap Listen while they talk; replies show up here.")
        } icon: {
            Image(systemName: "bubble.left.and.bubble.right")
        }
        .themeType(.callout)
        .foregroundStyle(Theme.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    // MARK: Listen, Type, privacy

    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                listenButton
                Button {
                    withAnimation { showTyping.toggle() }
                } label: {
                    Label("Type", systemImage: "keyboard")
                        .padding(.horizontal, 10)
                }
                .buttonStyle(OutlineButtonStyle(height: Theme.Size.pill))
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityValue(showTyping ? "Open" : "Closed")
            }
            if model.stage == .recording {
                ProgressView(value: levelFraction).tint(Theme.accent)
                    .accessibilityLabel("Sound level")
            }
            if let message = model.message {
                Text(message).themeType(.footnote).foregroundStyle(Theme.textSecondary)
            }
            // Always visible, never tucked into Setup.
            Label("Audio is sent to OpenAI on the Mac for transcription.", systemImage: "lock")
                .themeType(.caption)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private var listenButton: some View {
        let recording = model.stage == .recording
        let sending = model.stage == .sending
        return Button {
            model.toggleRecording()
        } label: {
            HStack(spacing: 8) {
                Group {
                    if sending {
                        ProgressView()
                    } else {
                        Image(systemName: recording ? "stop.fill" : "mic")
                    }
                }
                .accessibilityHidden(true)
                Text(recording ? "Stop · \(String(format: "%.1f s", model.seconds))"
                     : sending ? "Sending…" : "Listen")
                    .monospacedDigit()
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(sending)
        .accessibilityValue(recording ? "Recording" : sending ? "Sending" : "Ready")
    }

    /// -60 dBFS (quiet) … 0 dBFS, for the bar.
    private var levelFraction: Double {
        guard let level = model.level else { return 0 }
        return min(1, max(0, (level + 60) / 60))
    }

    // MARK: Exchange

    @ViewBuilder
    private func exchange(_ ex: ConversationExchange) -> some View {
        if ex.transcript != nil || ex.picked != nil {
            VStack(spacing: 8) {
                if let transcript = ex.transcript {
                    ChatBubble(text: transcript, meta: "Them · transcribed on the Mac", who: .partner)
                }
                if let picked = ex.picked {
                    ChatBubble(text: saidText(ex, picked), meta: "You · \(picked.via)", who: .me,
                               glyph: "speaker.wave.2.fill")
                }
            }
        }

        replyHeader(ex)

        VStack(spacing: Theme.Space.rowGap) {
            ForEach(ex.cards ?? []) { card in
                cardRow(card, picked: ex.picked)
            }
        }

        if model.crossPickable { crossStrip }

        if model.stage == .cards, model.pickMode == .codes, !(model.pattern.isEmpty) {
            HStack(spacing: 12) {
                Text("Breathed").themeType(.subheadStrong).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                MorseCode(model.pattern, size: .m)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: Theme.Size.pillCompact)
            .background(Theme.cardStrong, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Breathed")
            .accessibilityValue(ConversationExchange.codeGlyphs(model.pattern))
        }

        Label {
            Text(model.crossPickable
                 ? "Take one big breath (or press Go) to start. Then, on each of the two beats, breathe (B) or hold (H): the card with that code is said. Sitting still picks the last code. Tapping a card also works."
                 : model.breathPickable
                 ? "Breathe the card's code (• short, — long), then one short breath to say it. A long breath goes back."
                 : "Tap a card to say it.")
        } icon: {
            Image(systemName: "sparkles")
        }
        .themeType(.footnote)
        .foregroundStyle(Theme.textTertiary)
        .frame(maxWidth: .infinity, alignment: .leading)

        if model.crossPickable {
            HStack(spacing: 10) {
                Button { model.go() } label: { Label("Go", systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.cross?.started == true)
                Button { model.resetRound() } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(OutlineButtonStyle(height: Theme.Size.primaryButton))
                    .disabled(model.cross?.started != true)
            }
        }

        if model.stage == .picked || model.stage == .cards {
            if let picked = ex.picked {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        SectionLabel("You said", color: Theme.textSecondary)
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.dot)
                            .accessibilityHidden(true)
                    }
                    HStack(alignment: .center, spacing: 12) {
                        Text(saidText(ex, picked))
                            .themeType(.displayComposer)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityLabel("Said: \(saidText(ex, picked))")
                        clearButton
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .highlightCard()
            } else {
                HStack {
                    Spacer(minLength: 0)
                    clearButton
                }
            }
        }
    }

    private var clearButton: some View {
        Button("Clear", role: .destructive) { model.clear() }
            .buttonStyle(OutlineButtonStyle())
            .frame(width: 96)
    }

    private func saidText(_ ex: ConversationExchange, _ picked: ConversationPick) -> String {
        ex.cards?.first { $0.slot == picked.slot }?.text ?? picked.text
    }

    // MARK: Reply header

    private func replyHeader(_ ex: ConversationExchange) -> some View {
        HStack(spacing: 8) {
            SectionLabel(replyHeading(ex.cards ?? []))
            if ex.aiPending == true {
                Text("AI…").themeType(.overline).foregroundStyle(Theme.textSecondary)
                ProgressView().controlSize(.mini)
            }
            Spacer(minLength: 8)
            if model.crossPickable, let state = model.cross {
                Text("beat \(min((state.beat ?? 0) + 1, state.beatCount)) of \(state.beatCount)")
                    .themeType(.caption)
                    .foregroundStyle(Theme.textTertiary)
                RingTimer(value: model.crossRemaining.map { "\(Int($0.rounded(.up)))" } ?? "–",
                          fraction: 1 - (state.beatFraction ?? 0),
                          size: .s)
            }
        }
        .frame(minHeight: 48)
    }

    /// Breaths a card takes to pick, when a code picks it: the dots and dashes, or the B/H beats.
    private func breaths(_ card: ConversationCard) -> Int? {
        switch model.pickMode {
        case .codes:
            let count = card.code.filter { $0 == "." || $0 == "-" }.count
            return count > 0 ? count : nil
        case .breathHold:
            guard model.crossPickable, let label = model.crossLabel(card) else { return nil }
            return label.split(separator: "·").count
        }
    }

    /// "Reply in 1–2 breaths" from the cards on screen; "Tap a reply" when no code picks them.
    private func replyHeading(_ cards: [ConversationCard]) -> String {
        let counts = cards.compactMap(breaths)
        guard let low = counts.min(), let high = counts.max() else { return "Tap a reply" }
        if low == high { return "Reply in \(low) breath\(low == 1 ? "" : "s")" }
        return "Reply in \(low)–\(high) breaths"
    }

    // MARK: Cards

    private func cardRow(_ card: ConversationCard, picked: ConversationPick?) -> some View {
        let isPicked = picked?.slot == card.slot
        let isPreview = picked == nil && model.previewSlot == card.slot
        let crossLabel = model.crossPickable ? model.crossLabel(card) : nil
        let forming = model.crossPickable && model.cross?.reading.contains(card.slot) == true
        // Once beats have been judged, a card whose code no longer matches is struck through.
        let crossedOff = model.crossPickable && model.cross.map { $0.started && !$0.inputs.isEmpty && !$0.live.contains(card.slot) } == true
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.replyCard, style: .continuous)
        let count = breaths(card)
        return Button {
            model.tap(card)
        } label: {
            ReplyCardLayout(look: isPicked ? .picked : isPreview || forming ? .reading : .normal) {
                codeArea(card, crossLabel: crossLabel, picked: picked, crossedOff: crossedOff)
            } content: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(card.text)
                            .themeType(.headline)
                            .strikethrough(crossedOff)
                            .foregroundStyle(crossedOff ? Theme.textTertiary : Theme.textPrimary)
                            .multilineTextAlignment(.leading)
                        if forming {
                            Text("reading…").themeType(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    if picked == nil {
                        Text("Tap to pick (no band)")
                            .themeType(.caption)
                            .foregroundStyle(Theme.textTertiary)
                    }
                }
            } trailing: {
                HStack(spacing: 8) {
                    if card.source == "ai" { TextTag("AI") }
                    if let count {
                        Text("\(count) breath\(count == 1 ? "" : "s")")
                            .themeType(.caption)
                            .foregroundStyle(Theme.textTertiary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    if isPicked {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(Theme.dot)
                    }
                }
            }
            .opacity(crossedOff ? 0.5 : 1)
            .contentShape(shape)
        }
        .buttonStyle(PressFill(shape: shape))
        .disabled(picked != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.source == "ai" ? "\(card.text). Suggested by AI." : card.text)
        .accessibilityValue(isPicked ? "Said" : crossedOff ? "Crossed off" : forming ? "Reading" : "")
        .accessibilityHint(picked == nil ? "Double-tap to say it." : "")
    }

    /// The code area keeps the three-way switch: B/H chips while breath / hold can pick, "tap" when it can't, and the
    /// dots-and-dashes code otherwise.
    @ViewBuilder
    private func codeArea(_ card: ConversationCard, crossLabel: String?, picked: ConversationPick?, crossedOff: Bool) -> some View {
        if model.pickMode == .breathHold, picked == nil, model.crossPickable {
            codeChips(crossLabel)
        } else if model.pickMode == .breathHold, picked == nil {
            Text("tap").themeType(.caption).foregroundStyle(Theme.textTertiary)
        } else {
            MorseCode(card.code, size: .m)
                .opacity(crossedOff ? 0.3 : 1)
        }
    }

    /// A card's code as chips: a judged beat that matched fills in ink; the beat that ruled the card out is struck.
    @ViewBuilder
    private func codeChips(_ label: String?) -> some View {
        if let label {
            let inputs = model.cross?.inputs ?? []
            HStack(spacing: 4) {
                ForEach(Array(label.split(separator: "·").enumerated()), id: \.offset) { k, letter in
                    let letter = String(letter)
                    BeatChip(letter: letter,
                             filled: k < inputs.count && inputs[k].rawValue == letter,
                             struck: k < inputs.count && inputs[k].rawValue != letter,
                             compact: true)
                }
            }
        } else {
            Text("tap").themeType(.caption).foregroundStyle(Theme.textTertiary)
        }
    }

    /// One cell per beat: what each judged beat read, the open one pulsing through its length, "holding" while a breath
    /// that began in it may still be forming.
    private var crossStrip: some View {
        let state = model.cross
        let count = max(1, state?.beatCount ?? 2)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Theme.Space.stripGap) {
                ForEach(0..<count, id: \.self) { k in
                    let judged = state.flatMap { k < $0.inputs.count ? $0.inputs[k] : nil }
                    let open = state?.started == true && state?.beat == k
                    let small = judged.map { $0 == .breath ? "breath" : $0 == .hold ? "hold" : "unclear" }
                        ?? (open ? (state?.holding == true ? "holding" : "beat \(k + 1)") : "")
                    BeatCell(big: judged?.rawValue ?? (open ? "now" : "\(k + 1)"),
                             small: small,
                             state: judged != nil ? .judged : open ? .open : .future,
                             fraction: state?.beatFraction ?? 0,
                             compact: true)
                        .accessibilityLabel(small.isEmpty ? "Beat \(k + 1)" : "Beat \(k + 1), \(small)")
                }
            }
            Text(crossStatus).themeType(.footnote).foregroundStyle(Theme.textSecondary)
        }
    }

    private var crossStatus: String {
        guard let state = model.cross else { return "" }
        if let warning = state.signalWarning { return warning }
        if !state.started {
            if state.settling { return "Band settling: press Go, or one big breath once it's done" }
            return "Waiting for the start: one big breath, or press Go"
        }
        if let left = model.crossRemaining { return String(format: "Beat %d of %d · %.0f s left", min((state.beat ?? 0) + 1, state.beatCount), state.beatCount, left) }
        return ""
    }

    // MARK: Type and Setup

    private var typeGroup: some View {
        DisclosureGroup(isExpanded: $showTyping) {
            VStack(spacing: 10) {
                TextField("Do you want water or juice?", text: $model.typed)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { model.sendTyped() }
                    .font(.system(size: 17))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .overlay(fieldBorder)
                    .id("typed")
                Button("Ask") { typing = false; model.sendTyped() }
                    .buttonStyle(OutlineButtonStyle())
                    .disabled(model.typed.trimmingCharacters(in: .whitespaces).isEmpty
                              || model.stage == .recording || model.stage == .sending)
            }
            .padding(.top, 10)
        } label: {
            Text("Or type what they said")
                .themeType(.headline)
                .foregroundStyle(Theme.textPrimary)
        }
    }

    private var macLinkValue: String { macConnected ? "linked: breath picks on" : "not linked: taps only" }

    private var bandValue: String {
        model.bandSamples == 0 ? "no samples" : model.bandSettled ? "reading breaths" : "settling…"
    }

    private var setupGroup: some View {
        DisclosureGroup(isExpanded: $showSetup) {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("Mac link", value: macLinkValue)
                Picker("Pick a reply with", selection: $model.pickMode) {
                    ForEach(ConversationModel.PickMode.allCases) { Text($0.rawValue).tag($0) }
                }
                LabeledContent("Band", value: bandValue)
                TextField("Reply server", text: $model.serverAddress)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.numbersAndPunctuation)
                    #endif
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
                    .focused($editingServer)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .overlay(fieldBorder)
                    .id("server")
                Toggle("Keep a copy of picks on this phone", isOn: $model.keepPhoneLog)
                Toggle(model.pickMode == .breathHold ? "Breath button (testing without a band)"
                       : "Short/long buttons (testing without a band)", isOn: $showBreathButtons)
                if showBreathButtons {
                    if model.pickMode == .breathHold {
                        // One big breath, as the band would report it: press during a beat for B, leave it for H.
                        Button("Breathe (B) now") { model.testBigBreath() }
                            .buttonStyle(OutlineButtonStyle())
                            .disabled(!model.crossPickable)
                    } else {
                        HStack(spacing: Theme.Space.rowGap) {
                            Button("• short") { model.testBreath(".") }
                            Button("— long") { model.testBreath("-") }
                        }
                        .buttonStyle(OutlineButtonStyle())
                        .disabled(!model.breathPickable || !macConnected)
                    }
                }
                Text(model.pickMode == .breathHold
                     ? "Breath / hold reads the band on the phone (the Game tab's detection and big-breath setting). The Mac runs the reply server with --phone-host (its Tailscale address)."
                     : "The Mac runs the reply server with --phone-host (its Tailscale address) and breathtalk live.")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.inkMuted)
            }
            .font(.system(size: 17))
            .tint(Theme.dot)
            .padding(.top, 10)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("Setup").themeType(.headline)
                Text(" · \(macLinkValue) · \(bandValue)")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Theme.textPrimary)
        }
    }

    private var fieldBorder: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.wordChip, style: .continuous)
            .strokeBorder(Theme.strokeSubtle, lineWidth: Theme.Stroke.hairline)
    }
}

/// A plain button whose pressed state shades its outlined shape, for the reply cards (they draw their own borders and
/// disabled look).
private struct PressFill: ButtonStyle {
    let shape: RoundedRectangle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(configuration.isPressed ? Theme.accent.opacity(0.18) : .clear, in: shape)
    }
}
