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
                        if model.stage == .cards, !(model.pattern.isEmpty) {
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
                        Text(model.breathPickable
                             ? "Breathe the card's code (• short, — long), then one short breath to say it. A long breath goes back."
                             : "Tap a card to say it.")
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
                    Toggle("Short/long buttons (testing without a band)", isOn: $showBreathButtons)
                    if showBreathButtons {
                        HStack {
                            Button("• short") { model.testBreath(".") }
                            Spacer()
                            Button("— long") { model.testBreath("-") }
                        }
                        .buttonStyle(.bordered)
                        .disabled(!model.breathPickable || !macConnected)
                    }
                } header: {
                    Text("Setup")
                } footer: {
                    Text("The Mac runs the reply server with --phone-host (its Tailscale address) and breathtalk live.")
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
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(ConversationExchange.codeGlyphs(card.code))
                    .font(.system(.title2, design: .monospaced).bold())
                    .frame(width: 64, alignment: .leading)
                    .foregroundStyle(.tint)
                Text(card.text).font(.title3.weight(isPicked || isPreview ? .bold : .regular))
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
        .listRowBackground(isPicked ? Color.green.opacity(0.15) : isPreview ? Color.yellow.opacity(0.2) : nil)
    }
}
