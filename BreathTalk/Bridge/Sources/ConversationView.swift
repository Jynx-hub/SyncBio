import SwiftUI
import BreathCore

/// The Conversation tab: tap Record while someone talks to the user, and the Mac suggests replies. Each card shows
/// the breaths that pick it; the band does the rest. The phone says the picked reply.
struct ConversationView: View {
    @Bindable var model: ConversationModel
    let macConnected: Bool
    @State private var showBreathButtons = false
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    recordButton
                    if let message = model.message {
                        Text(message).font(.callout).foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Audio is sent to OpenAI on the Mac for transcription.")
                }

                if let ex = model.exchange {
                    Section {
                        if let transcript = ex.transcript {
                            Text("“\(transcript)”").font(.title3)
                        }
                        ForEach(ex.cards ?? []) { card in
                            cardRow(card, picked: ex.picked)
                        }
                        if model.crossPickable { crossStrip }
                        if model.stage == .cards, model.pickMode == .codes, !(model.pattern.isEmpty) {
                            LabeledContent("Breathed", value: ConversationExchange.codeGlyphs(model.pattern))
                                .font(.system(.body, design: .monospaced))
                        }
                    } header: {
                        HStack {
                            Text("Replies")
                            Spacer()
                            if ex.aiPending == true { ProgressView().controlSize(.mini); Text("AI…") }
                        }
                    } footer: {
                        Text(model.crossPickable
                             ? "Take one big breath (or press Go) to start. Then, on each of the two beats, breathe (B) or hold (H): the card with that code is said. Sitting still picks the last code. Tapping a card also works."
                             : model.breathPickable
                             ? "Breathe the card's code (• short, — long), then one short breath to say it. A long breath goes back."
                             : "Tap a card to say it.")
                    }
                    if model.crossPickable {
                        Section {
                            HStack {
                                Button { model.go() } label: { Label("Go", systemImage: "play.fill") }
                                    .disabled(model.cross?.started == true)
                                Spacer()
                                Button { model.resetRound() } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
                                    .disabled(model.cross?.started != true)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    if model.stage == .picked || model.stage == .cards {
                        Section {
                            Button("Clear", role: .destructive) { model.clear() }
                        }
                    }
                }

                Section("Or type what they said") {
                    TextField("Do you want water or juice?", text: $model.typed)
                        .focused($typing)
                        .submitLabel(.send)
                        .onSubmit { model.sendTyped() }
                    Button("Ask") { typing = false; model.sendTyped() }
                        .disabled(model.typed.trimmingCharacters(in: .whitespaces).isEmpty
                                  || model.stage == .recording || model.stage == .sending)
                }

                Section {
                    LabeledContent("Mac link", value: macConnected ? "linked: breath picks on" : "not linked: taps only")
                    Picker("Pick a reply with", selection: $model.pickMode) {
                        ForEach(ConversationModel.PickMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    LabeledContent("Band", value: model.bandSamples == 0 ? "no samples"
                                   : model.bandSettled ? "reading breaths" : "settling…")
                    TextField("Reply server", text: $model.serverAddress)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.numbersAndPunctuation)
                        #endif
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                    Toggle("Keep a copy of picks on this phone", isOn: $model.keepPhoneLog)
                    Toggle(model.pickMode == .breathHold ? "Breath button (testing without a band)"
                           : "Short/long buttons (testing without a band)", isOn: $showBreathButtons)
                    if showBreathButtons {
                        if model.pickMode == .breathHold {
                            // One big breath, as the band would report it: press during a beat for B, leave it for H.
                            Button("Breathe (B) now") { model.testBigBreath() }
                                .buttonStyle(.bordered)
                                .disabled(!model.crossPickable)
                        } else {
                            HStack {
                                Button("• short") { model.testBreath(".") }
                                Spacer()
                                Button("— long") { model.testBreath("-") }
                            }
                            .buttonStyle(.bordered)
                            .disabled(!model.breathPickable || !macConnected)
                        }
                    }
                } header: {
                    Text("Setup")
                } footer: {
                    Text(model.pickMode == .breathHold
                         ? "Breath / hold reads the band on the phone (the Game tab's detection and big-breath setting). The Mac runs the reply server with --phone-host (its Tailscale address)."
                         : "The Mac runs the reply server with --phone-host (its Tailscale address) and breathtalk live.")
                }
            }
            .navigationTitle("Conversation")
        }
        .onDisappear { model.discardRecording() }
    }

    private var recordButton: some View {
        Button {
            model.toggleRecording()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: model.stage == .recording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(model.stage == .recording ? .red : .accentColor)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.stage == .recording ? "Listening — tap to stop"
                         : model.stage == .sending ? "Sending…" : "Tap to record them")
                        .font(.headline)
                    if model.stage == .recording {
                        ProgressView(value: levelFraction).tint(.red)
                        Text(String(format: "%.1f s", model.seconds)).font(.caption).monospacedDigit()
                    }
                }
            }
        }
        .disabled(model.stage == .sending)
    }

    /// -60 dBFS (quiet) … 0 dBFS, for the bar.
    private var levelFraction: Double {
        guard let level = model.level else { return 0 }
        return min(1, max(0, (level + 60) / 60))
    }

    private func cardRow(_ card: ConversationCard, picked: ConversationPick?) -> some View {
        let isPicked = picked?.slot == card.slot
        let isPreview = picked == nil && model.previewSlot == card.slot
        let crossLabel = model.crossPickable ? model.crossLabel(card) : nil
        let forming = model.crossPickable && model.cross?.reading.contains(card.slot) == true
        // Once beats have been judged, a card whose code no longer matches is struck through.
        let crossedOff = model.crossPickable && model.cross.map { $0.started && !$0.inputs.isEmpty && !$0.live.contains(card.slot) } == true
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if model.pickMode == .breathHold, picked == nil, model.crossPickable {
                    codeChips(crossLabel, doneBeats: model.cross?.inputs.count ?? 0, current: model.cross?.beat ?? 0)
                        .frame(width: 76, alignment: .leading)
                } else if model.pickMode == .breathHold, picked == nil {
                    Text("tap").font(.caption).foregroundStyle(.secondary).frame(width: 76, alignment: .leading)
                } else {
                    Text(ConversationExchange.codeGlyphs(card.code))
                        .font(.system(.title2, design: .monospaced).bold())
                        .frame(width: 64, alignment: .leading)
                        .foregroundStyle(.tint)
                }
                Text(card.text).font(.title3.weight(isPicked || isPreview || forming ? .bold : .regular))
                    .strikethrough(crossedOff)
                    .foregroundStyle(crossedOff ? Color.secondary : Color.primary)
                if forming { Text("reading…").font(.caption.bold()).foregroundStyle(.orange) }
                Spacer()
                if card.source == "ai" {
                    Text("AI").font(.caption2.bold()).padding(.horizontal, 5).padding(.vertical, 2)
                        .background(.purple.opacity(0.15), in: Capsule())
                }
                if isPicked { Image(systemName: "speaker.wave.2.fill").foregroundStyle(.green) }
            }
            if picked == nil {
                Button("Tap to pick (no band)") { model.tap(card) }
                    .font(.caption)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .opacity(crossedOff ? 0.5 : 1)
        .listRowBackground(isPicked ? Color.green.opacity(0.15) : isPreview || forming ? Color.yellow.opacity(0.2) : nil)
    }

    /// A card's code as chips: B is a filled circle, H an empty one; judged beats dim and the open beat is ringed.
    @ViewBuilder
    private func codeChips(_ label: String?, doneBeats: Int, current: Int) -> some View {
        if let label {
            HStack(spacing: 4) {
                ForEach(Array(label.split(separator: "·").enumerated()), id: \.offset) { k, letter in
                    let filled = letter == "B"
                    Text(String(letter))
                        .font(.system(size: 14, weight: .heavy, design: .rounded))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(filled ? Color.accentColor.opacity(k < doneBeats ? 0.3 : 0.85) : .clear))
                        .overlay(Circle().stroke(Color.accentColor.opacity(k < doneBeats ? 0.35 : 0.9), lineWidth: k == current ? 3 : 1.5))
                        .foregroundStyle(filled ? Color.white : Color.accentColor)
                }
            }
        } else {
            Text("tap").font(.caption).foregroundStyle(.secondary)
        }
    }

    /// One cell per beat: what each judged beat read, the open one pulsing through its length, "holding" while a breath
    /// that began in it may still be forming.
    private var crossStrip: some View {
        let state = model.cross
        let count = max(1, state?.beatCount ?? 2)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ForEach(0..<count, id: \.self) { k in
                    let judged = state.flatMap { k < $0.inputs.count ? $0.inputs[k] : nil }
                    let open = state?.started == true && state?.beat == k
                    VStack(spacing: 2) {
                        Text(judged?.rawValue ?? (open ? "now" : "\(k + 1)")).font(.headline.weight(.heavy))
                        Text(judged.map { $0 == .breath ? "breath" : $0 == .hold ? "hold" : "unclear" }
                             ?? (open ? (state?.holding == true ? "holding" : "beat \(k + 1)") : ""))
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 10)
                        .fill(open ? Color.orange.opacity(0.2 + 0.3 * (state?.beatFraction ?? 0)) : Color.secondary.opacity(0.12)))
                }
            }
            Text(crossStatus).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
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
}
