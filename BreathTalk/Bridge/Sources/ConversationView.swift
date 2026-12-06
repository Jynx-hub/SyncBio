import SwiftUI
import BreathCore

/// The Conversation tab: tap Record while someone talks to the user, and the Mac suggests replies. Each card shows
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
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.stack) {
                        recordCard

                        if let ex = model.exchange {
                            exchange(ex)
                        }

                        VStack(spacing: 0) {
                            Divider().overlay(Theme.hairline)
                            typeGroup
                                .padding(.vertical, 12)
                            Divider().overlay(Theme.hairline)
                            setupGroup
                                .padding(.vertical, 12)
                            Divider().overlay(Theme.hairline)
                        }
                    }
                    .padding(.horizontal, Theme.Space.screenH)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                // Keep the field being typed in above the keyboard, even near the bottom of the page.
                .onChange(of: typing) { _, now in
                    if now { withAnimation { proxy.scrollTo("typed", anchor: .center) } }
                }
                .onChange(of: editingServer) { _, now in
                    if now { withAnimation { proxy.scrollTo("server", anchor: .center) } }
                }
            }
            .navigationTitle("Conversation")
        }
        .onDisappear { model.discardRecording() }
    }

    // MARK: Record

    private var recordCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            recordButton
            if model.stage == .recording {
                ProgressView(value: levelFraction).tint(Theme.ink)
                    .accessibilityLabel("Sound level")
            }
            if let message = model.message {
                Text(message).font(.callout).foregroundStyle(Theme.inkMuted)
            }
            // Always visible, never tucked into Setup.
            Label("Audio is sent to OpenAI on the Mac for transcription.", systemImage: "lock")
                .font(Theme.Font.caption)
                .foregroundStyle(Theme.inkMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    private var recordButton: some View {
        let sending = model.stage == .sending
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.primary, style: .continuous)
        return Button {
            model.toggleRecording()
        } label: {
            HStack(spacing: 12) {
                Group {
                    if sending {
                        ProgressView()
                    } else {
                        Image(systemName: model.stage == .recording ? "stop.circle.fill" : "mic.circle")
                            .font(.system(size: 30))
                    }
                }
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
                Text(model.stage == .recording ? "Listening — tap to stop"
                     : model.stage == .sending ? "Sending…" : "Tap to record them")
                    .font(.system(size: 20, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                if model.stage == .recording {
                    Text(String(format: "%.1f s", model.seconds))
                        .font(.system(size: 15, weight: .bold))
                        .monospacedDigit()
                }
            }
            .foregroundStyle(Theme.ink.opacity(sending ? 0.45 : 1))
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.recordButton)
            .overlay(shape.strokeBorder(sending ? Theme.disabled : Theme.ink,
                                        style: StrokeStyle(lineWidth: 2, dash: sending ? [5, 4] : [])))
            .contentShape(shape)
        }
        .buttonStyle(PressFill(shape: shape))
        .disabled(model.stage == .sending)
        .accessibilityValue(model.stage == .recording ? "Recording" : model.stage == .sending ? "Sending" : "Ready")
    }

    /// -60 dBFS (quiet) … 0 dBFS, for the bar.
    private var levelFraction: Double {
        guard let level = model.level else { return 0 }
        return min(1, max(0, (level + 60) / 60))
    }

    // MARK: Exchange

    @ViewBuilder
    private func exchange(_ ex: ConversationExchange) -> some View {
        if let transcript = ex.transcript {
            Text("“\(transcript)”")
                .font(Theme.Font.transcript)
                .foregroundStyle(Theme.ink)
                .padding(.top, 4)
        }

        HStack(spacing: 8) {
            SectionLabel("Replies")
            if ex.aiPending == true {
                Text("AI…").font(Theme.Font.sectionLabel).foregroundStyle(Theme.inkMuted)
                ProgressView().controlSize(.mini)
            }
        }

        VStack(spacing: Theme.Space.rowGap) {
            ForEach(ex.cards ?? []) { card in
                cardRow(card, picked: ex.picked)
            }
        }

        if model.crossPickable { crossStrip }

        if model.stage == .cards, model.pickMode == .codes, !(model.pattern.isEmpty) {
            LabeledContent("Breathed", value: ConversationExchange.codeGlyphs(model.pattern))
                .font(.system(.body, design: .monospaced))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .overlay(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                    .strokeBorder(Theme.ink, lineWidth: Theme.Stroke.hairline))
        }

        Text(model.crossPickable
             ? "Take one big breath (or press Go) to start. Then, on each of the two beats, breathe (B) or hold (H): the card with that code is said. Sitting still picks the last code. Tapping a card also works."
             : model.breathPickable
             ? "Breathe the card's code (• short, — long), then one short breath to say it. A long breath goes back."
             : "Tap a card to say it.")
            .font(.system(size: 15))
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Space.cardPad)
            .background(Theme.fillJudged, in: RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous))

        if model.crossPickable {
            HStack(spacing: Theme.Space.rowGap) {
                Button { model.go() } label: { Label("Go", systemImage: "play.fill") }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.cross?.started == true)
                Button { model.resetRound() } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
                    .buttonStyle(OutlineButtonStyle(height: Theme.Size.primaryButton))
                    .disabled(model.cross?.started != true)
            }
        }

        if model.stage == .picked || model.stage == .cards {
            HStack(spacing: 12) {
                if let picked = ex.picked {
                    Label {
                        Text("Said: “\(ex.cards?.first { $0.slot == picked.slot }?.text ?? picked.text)”")
                            .font(.system(size: 17, weight: .bold))
                    } icon: {
                        Image(systemName: "speaker.wave.2.fill")
                    }
                    .foregroundStyle(Theme.ink)
                }
                Spacer(minLength: 0)
                Button("Clear", role: .destructive) { model.clear() }
                    .buttonStyle(OutlineButtonStyle())
                    .frame(width: 96)
            }
        }
    }

    private func cardRow(_ card: ConversationCard, picked: ConversationPick?) -> some View {
        let isPicked = picked?.slot == card.slot
        let isPreview = picked == nil && model.previewSlot == card.slot
        let crossLabel = model.crossPickable ? model.crossLabel(card) : nil
        let forming = model.crossPickable && model.cross?.reading.contains(card.slot) == true
        // Once beats have been judged, a card whose code no longer matches is struck through.
        let crossedOff = model.crossPickable && model.cross.map { $0.started && !$0.inputs.isEmpty && !$0.live.contains(card.slot) } == true
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
        let heavy = isPicked || isPreview || forming
        return Button {
            model.tap(card)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 10) {
                    Text(card.text)
                        .font(Theme.Font.replyText.weight(heavy ? .bold : .semibold))
                        .strikethrough(crossedOff)
                        .foregroundStyle(crossedOff ? Theme.textCrossed : Theme.ink)
                        .multilineTextAlignment(.leading)
                    if forming { Text("reading…").font(Theme.Font.cellSmall).foregroundStyle(Theme.inkMuted) }
                    Spacer(minLength: 4)
                    if card.source == "ai" { TextTag("AI") }
                    codeArea(card, crossLabel: crossLabel, picked: picked, crossedOff: crossedOff)
                    if isPicked { Image(systemName: "speaker.wave.2.fill").foregroundStyle(Theme.ink) }
                }
                if picked == nil {
                    Text("Tap to pick (no band)")
                        .font(Theme.Font.caption)
                        .foregroundStyle(Theme.inkMuted)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.replyCard, alignment: .leading)
            .background(crossedOff ? Theme.fillCrossed : isPreview || forming ? Theme.fillReading : .clear, in: shape)
            .overlay(shape.strokeBorder(crossedOff ? Theme.borderCrossed : Theme.ink,
                                        lineWidth: heavy ? Theme.Stroke.heavy : Theme.Stroke.hairline))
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
            Text("tap").font(Theme.Font.caption).foregroundStyle(Theme.inkMuted)
        } else {
            Text(ConversationExchange.codeGlyphs(card.code))
                .font(.system(.title2, design: .monospaced).bold())
                .foregroundStyle(crossedOff ? Theme.textCrossed : Theme.ink)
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
            Text("tap").font(Theme.Font.caption).foregroundStyle(Theme.inkMuted)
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
            Text(crossStatus).font(Theme.Font.caption).foregroundStyle(Theme.inkMuted)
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
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.ink)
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
            .tint(Theme.ink)
            .padding(.top, 10)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("Setup").font(.system(size: 17, weight: .semibold))
                Text(" · \(macLinkValue) · \(bandValue)")
                    .font(Theme.Font.caption)
                    .foregroundStyle(Theme.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Theme.ink)
        }
    }

    private var fieldBorder: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
            .strokeBorder(Theme.line, lineWidth: Theme.Stroke.hairline)
    }
}

/// A plain button whose pressed state shades its outlined shape, for the record button and reply cards (they draw
/// their own borders and disabled look).
private struct PressFill: ButtonStyle {
    let shape: RoundedRectangle

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Theme.fillReading : .clear, in: shape)
    }
}
