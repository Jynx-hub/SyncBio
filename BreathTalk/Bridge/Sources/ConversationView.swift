import SwiftUI
import BreathCore

/// The Conversation tab (Reply): tap Listen while someone talks to the user (or type their question), and the reply
/// helper suggests up to four replies. The user picks one breath-first with the cross-off panel, or taps it; the phone
/// says the pick. The reply-server address lives in the Bridge tab's Setup sheet.
struct ConversationView: View {
    @Bindable var model: ConversationModel
    let macConnected: Bool
    @State private var showTyping = false
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.stack) {
                statusRow
                header

                switch model.stage {
                case .recording:
                    listeningCard
                case .sending:
                    sendingCard
                case .cards, .picked:
                    if let ex = model.exchange {
                        exchange(ex)
                    } else {
                        emptyState
                    }
                case .idle:
                    emptyState
                    if let message = model.message {
                        problem(title: "Didn't get that", message: message)
                    }
                }

                // Always visible, never tucked into a menu.
                Label("Audio is sent to OpenAI on the Mac for transcription.", systemImage: "lock")
                    .themeType(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, Theme.Space.s2)
            }
            .padding(.horizontal, Theme.Space.screenH)
            .padding(.top, Theme.Space.s2)
            .padding(.bottom, Theme.Space.s5)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .themeScreen()
        .onDisappear { model.discardRecording() }
    }

    // MARK: Top

    private var band: StatusLine.Band {
        StatusLine.band(connected: model.bandSamples > 0, streaming: model.bandSamples > 0, settling: !model.bandSettled,
                        warning: model.cross?.signalWarning, confidence: nil, worn: nil)
    }

    private var statusRow: some View {
        StatusRow(band: band) {
            if model.crossPickable {
                BreathPrompt(text: "Breathe or hold", kind: .breathe)
            } else {
                Text(helperCaption)
                    .themeType(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    /// The reply helper (the Mac's reply server) as far as this screen knows it.
    private var helperCaption: String {
        if model.stage == .sending { return "Asking the reply helper…" }
        if let ex = model.exchange, model.stage == .cards || model.stage == .picked {
            return ex.exchangeID == nil ? "Reply helper not reached" : "Reply helper connected"
        }
        // Breath / hold picks run on this phone; only the Morse picks go through the Mac.
        if model.pickMode == .breathHold { return "Pick by breath or tap" }
        return macConnected ? "Mac linked" : "Mac not linked · taps only"
    }

    private var header: some View {
        HStack(alignment: .center, spacing: Theme.Space.s3) {
            Text("Reply")
                .themeType(.title)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            optionsMenu
        }
    }

    /// User choices that don't belong on the bedside screen: how a reply is picked, and the phone's own log.
    private var optionsMenu: some View {
        Menu {
            Picker("Pick a reply with", selection: $model.pickMode) {
                ForEach(ConversationModel.PickMode.allCases) { Text($0.rawValue).tag($0) }
            }
            Toggle("Keep a copy of picks on this phone", isOn: $model.keepPhoneLog)
            #if DEBUG
            Section("Testing without a band") {
                if model.pickMode == .breathHold {
                    // One big breath, as the band would report it: press during a beat for B, leave it for H.
                    Button("Breathe (B) now") { model.testBigBreath() }
                        .disabled(!model.crossPickable)
                } else {
                    Button("• short") { model.testBreath(".") }
                        .disabled(!model.breathPickable || !macConnected)
                    Button("— long") { model.testBreath("-") }
                        .disabled(!model.breathPickable || !macConnected)
                }
            }
            #endif
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(Theme.Font.icon)
                .foregroundStyle(Theme.textPrimary)
                .frame(width: Theme.Size.menuButton, height: Theme.Size.menuButton)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Reply options")
        .accessibilityIdentifier("conv.menu")
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Text("When someone talks to you")
                .themeType(.headline)
                .foregroundStyle(Theme.textPrimary)
            Text("Tap Listen while they speak. BreathTalk hears the question and offers up to four replies you can pick with your breath.")
                .themeType(.callout)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    // MARK: Listening

    private var listeningCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s3) {
            HStack {
                SectionLabel("Listening", color: Theme.breath)
                Spacer(minLength: Theme.Space.s2)
                Text(String(format: "%d:%02d", Int(model.seconds) / 60, Int(model.seconds) % 60))
                    .font(Theme.Font.code)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityLabel("\(Int(model.seconds)) seconds")
            }
            ProgressView(value: levelFraction)
                .tint(Theme.breath)
                .accessibilityLabel("Sound level")
            Text("Stops after 1.5 s of quiet.")
                .themeType(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    /// -60 dBFS (quiet) … 0 dBFS, for the bar.
    private var levelFraction: Double {
        guard let level = model.level else { return 0 }
        return min(1, max(0, (level + 60) / 60))
    }

    private var sendingCard: some View {
        VStack(alignment: .leading, spacing: Theme.Space.rowGap) {
            SectionLabel("Your replies")
                .frame(minHeight: Theme.Size.hitTarget)
            loadingRow("Finding replies…")
        }
    }

    // MARK: Bottom actions

    private var actions: some View {
        VStack(spacing: Theme.Space.rowGap) {
            if showTyping {
                HStack(spacing: Theme.Space.s2) {
                    TextField("Do you want water or juice?", text: $model.typed)
                        .focused($typing)
                        .submitLabel(.send)
                        .onSubmit { model.sendTyped() }
                        .themeType(.body)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, Theme.Space.s3)
                        .frame(minHeight: Theme.Size.hitTarget)
                        .background(Theme.surfaceRaised, in: fieldShape)
                        .overlay(fieldShape.strokeBorder(Theme.lineStrong, lineWidth: Theme.Stroke.hairline))
                        .accessibilityIdentifier("conv.typedField")
                    Button("Ask") { typing = false; model.sendTyped() }
                        .buttonStyle(OutlineButtonStyle())
                        .fixedSize(horizontal: true, vertical: false)
                        .disabled(model.typed.trimmingCharacters(in: .whitespaces).isEmpty
                                  || model.stage == .recording || model.stage == .sending)
                        .accessibilityIdentifier("conv.ask")
                }
            }
            listenButton
            Button(showTyping ? "Hide typing" : "Type their question") {
                withAnimation { showTyping.toggle() }
                typing = showTyping
            }
            .buttonStyle(OutlineButtonStyle())
            .accessibilityValue(showTyping ? "Open" : "Closed")
            .accessibilityIdentifier("conv.type")
        }
        .padding(.horizontal, Theme.Space.screenH)
        .padding(.top, Theme.Space.s3)
        .padding(.bottom, Theme.Space.s3)
        .background(Theme.bg)
    }

    private var fieldShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.wordChip, style: .continuous)
    }

    private var listenButton: some View {
        let recording = model.stage == .recording
        let sending = model.stage == .sending
        return Button {
            model.toggleRecording()
        } label: {
            HStack(spacing: Theme.Space.s2) {
                if sending {
                    ProgressView().tint(Theme.textSecondary).accessibilityHidden(true)
                }
                Text(recording ? "Stop & send" : sending ? "Sending…" : "Listen")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(sending)
        .accessibilityValue(recording ? "Recording" : sending ? "Sending" : "Ready")
        .accessibilityIdentifier("conv.listen")
    }

    // MARK: Exchange

    @ViewBuilder
    private func exchange(_ ex: ConversationExchange) -> some View {
        if let transcript = ex.transcript {
            ChatBubble(text: transcript, meta: "They asked", who: .partner)
                .accessibilityLabel(transcript)
                .accessibilityHint("They asked")
                .accessibilityIdentifier("conv.question")
        }

        replyHeader(ex)

        let pickSlot = pickedSlot(ex)
        if ex.cards == nil {
            loadingRow("Finding replies…")
        } else if model.crossPanelVisible {
            // Breathe / hold: the cards with their beat codes, the round's status, Start and Reset.
            ConversationCrossOffView(model: model, cards: ex.cards ?? [], picked: ex.picked)
            if ex.aiPending == true, pickSlot == nil { loadingRow("Finding better replies…") }
        } else {
            VStack(spacing: Theme.Space.rowGap) {
                ForEach(Array((ex.cards ?? []).enumerated()), id: \.element.id) { index, card in
                    cardRow(card, index: index, ex: ex, pickedSlot: pickSlot)
                }
                if ex.aiPending == true, pickSlot == nil { loadingRow("Finding better replies…") }
            }
            if pickSlot == nil {
                Text(model.breathPickable ? "Breathe a reply's code · or tap a reply" : "Tap a reply")
                    .themeType(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
            }
            if model.stage == .cards, model.pickMode == .codes, !model.pattern.isEmpty {
                breathedPattern
            }
        }

        if ex.exchangeID == nil, let error = ex.error {
            problem(title: "Couldn't reach the reply helper", message: error)
        } else if ex.heard == false {
            problem(title: "Didn't catch that", message: ex.error.map { "\($0). Ask again, or tap a reply." }
                    ?? "Ask again, or tap a reply.")
        }

        if let slot = pickSlot, let text = (ex.cards?.first { $0.slot == slot }?.text ?? ex.picked?.text) {
            Divider().overlay(Theme.strokeSubtle).padding(.vertical, Theme.Space.s1)
            youSaid(text, saying: model.stage != .picked)
        } else if model.stage == .cards {
            HStack {
                Spacer(minLength: 0)
                clearButton
            }
        }
    }

    /// The card being said or already said: the server's pick, the phone's own (offline) pick, or a breath / hold pick
    /// still on its way to the server.
    private func pickedSlot(_ ex: ConversationExchange) -> Int? {
        ex.picked?.slot ?? (model.stage == .picked ? model.previewSlot : nil) ?? model.board.pickedSlot
    }

    private func replyHeader(_ ex: ConversationExchange) -> some View {
        HStack(spacing: Theme.Space.s2) {
            SectionLabel("Your replies")
            Spacer(minLength: Theme.Space.s2)
            if ex.aiPending == true, ex.cards != nil, pickedSlot(ex) == nil {
                Text("Finding better replies…")
                    .themeType(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            if model.crossPickable {
                ReplyBeatChips(model: model)
            }
        }
        .frame(minHeight: Theme.Size.hitTarget)
    }

    private func cardRow(_ card: ConversationCard, index: Int, ex: ConversationExchange, pickedSlot: Int?) -> some View {
        let isPicked = pickedSlot == card.slot
        let isPreview = pickedSlot == nil && model.previewSlot == card.slot
        let code: ReplyRow.Code = model.pickMode == .codes ? .morse(card.code) : .none
        return ReplyRow(index: index, card: card,
                        look: isPicked ? .picked : isPreview ? .highlighted : .normal,
                        code: code, aiPending: ex.aiPending == true && pickedSlot == nil,
                        enabled: pickedSlot == nil) {
            model.tap(card)
        }
    }

    /// The dots and dashes breathed so far on the server's code.
    private var breathedPattern: some View {
        HStack(spacing: Theme.Space.s3) {
            Text("Breathed").themeType(.subheadStrong).foregroundStyle(Theme.textPrimary)
            Spacer(minLength: Theme.Space.s2)
            MorseCode(model.pattern, size: .m)
        }
        .padding(.horizontal, Theme.Space.s4)
        .frame(minHeight: Theme.Size.pillCompact)
        .background(Theme.surfaceSunken, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Breathed")
        .accessibilityValue(ConversationExchange.codeGlyphs(model.pattern))
    }

    /// A dashed placeholder row while replies are on their way.
    private func loadingRow(_ text: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: Theme.Radius.phraseCard, style: .continuous)
        return VStack(alignment: .leading, spacing: Theme.Space.s2) {
            Capsule()
                .fill(Theme.surfaceSunken)
                .frame(height: Theme.Space.s5)
                .padding(.trailing, Theme.Space.s8 * 2)
            Text(text).themeType(.caption).foregroundStyle(Theme.textSecondary)
        }
        .padding(.horizontal, Theme.Space.s4)
        .padding(.vertical, Theme.Space.s3)
        .frame(maxWidth: .infinity, minHeight: Theme.Size.replyCard, alignment: .leading)
        .overlay(shape.strokeBorder(Theme.lineStrong, style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: [4, 4])))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityIdentifier("conv.loading")
    }

    /// A failure: what went wrong, and Retry on the same path that failed (the typed question, or Listen).
    private func problem(title: String, message: String) -> some View {
        Banner(kind: .problem, title: title, message: ConversationCrossOffView.startWording(message)) {
            Button("Retry") {
                if model.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    model.toggleRecording()
                } else {
                    model.sendTyped()
                }
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityHint("Asks the reply helper again")
        }
        .accessibilityIdentifier("conv.error")
    }

    /// What the user said, in their own voice: glow tint, Literata.
    private func youSaid(_ text: String, saying: Bool) -> some View {
        HStack(alignment: .bottom, spacing: Theme.Space.s3) {
            clearButton
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Theme.Space.s1) {
                Text(saying ? "You picked · saying it…" : "You said · spoken")
                    .themeType(.subheadStrong)
                    .foregroundStyle(Theme.glow)
                Text(text)
                    .themeType(.voiceMedium)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .accessibilityLabel("Said: \(text)")
                    .accessibilityIdentifier("conv.picked")
            }
            .highlightCard()
        }
    }

    private var clearButton: some View {
        Button("Clear") { model.clear() }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier("conv.clear")
    }
}
