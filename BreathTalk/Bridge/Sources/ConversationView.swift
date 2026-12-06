import SwiftUI
import BreathCore

/// Presentation only: recording, AI replacement, breath picks and TTS are
/// owned by the existing ConversationModel. Codes always come from the server.
struct ConversationView: View {
    @Bindable var model: ConversationModel
    let macConnected: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var showBreathButtons = false
    @State private var showSetup = false
    @FocusState private var typing: Bool

    private var dark: Bool { scheme == .dark }
    private func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }
    private var canvas: Color { dark ? rgb(0.10, 0.14, 0.21) : rgb(0.96, 0.97, 0.985) }
    private var surface: Color { dark ? rgb(0.15, 0.20, 0.29) : .white }
    private var ink: Color { dark ? rgb(0.94, 0.96, 1) : rgb(0.13, 0.19, 0.28) }
    private var muted: Color { dark ? rgb(0.72, 0.78, 0.87) : rgb(0.30, 0.38, 0.49) }
    private var blue: Color { rgb(0.65, 0.79, 0.92) }
    private var blueWash: Color { dark ? rgb(0.19, 0.28, 0.39) : rgb(0.90, 0.94, 0.99) }
    private var rose: Color { dark ? rgb(0.98, 0.72, 0.85) : rgb(0.62, 0.23, 0.43) }
    private var pink: Color { dark ? rgb(0.30, 0.18, 0.29) : rgb(0.97, 0.87, 0.91) }
    private var lavender: Color { dark ? rgb(0.25, 0.21, 0.37) : rgb(0.92, 0.88, 0.97) }
    private var border: Color { dark ? rgb(0.29, 0.36, 0.46) : rgb(0.84, 0.89, 0.95) }
    private var busy: Bool { model.stage == .sending || model.stage == .recording }
    private var breathReady: Bool { macConnected && model.breathPickable }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let ex = model.exchange, model.stage == .cards || model.stage == .picked {
                        transcript(ex)
                        replies(ex)
                    } else {
                        welcome
                    }
                    if let message = model.message {
                        Label(message, systemImage: "info.circle")
                            .font(.subheadline)
                            .foregroundStyle(muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityLabel("Status: \(message)")
                    }
                    controls
                    typedInput
                    setup
                    Text("Audio and conversation text are sent to the Mac for OpenAI processing. Record only with consent.")
                        .font(.footnote).foregroundStyle(muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(20)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .background(canvas.ignoresSafeArea())
            .foregroundStyle(ink)
            .navigationTitle("Reply")
            .tint(rose)
        }
        .onDisappear { model.discardRecording() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("BreathTalk", systemImage: "waveform.path")
                    .font(.headline).foregroundStyle(rose)
                Spacer()
                Label(macConnected ? "Mac linked" : "Mac not linked",
                      systemImage: macConnected ? "link" : "link.badge.plus")
                    .font(.footnote.weight(.semibold))
                    .padding(9)
                    .background(blueWash, in: Capsule())
            }
            Text("Your voice, your choice.")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Label(model.bandSamples == 0 ? "Band: no samples"
                  : model.bandSettled ? "Band: reading breaths" : "Band: settling",
                  systemImage: "waveform")
                .font(.footnote).foregroundStyle(muted)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: model.stage == .recording ? "waveform" : "bubble.left.and.bubble.right")
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(rose)
                .padding(16)
                .background(lavender, in: RoundedRectangle(cornerRadius: 22))
                .accessibilityHidden(true)
            Text(model.stage == .recording ? "Listening"
                 : model.stage == .sending ? "Preparing replies" : "Start a conversation")
                .font(.title2.bold())
            Text(model.stage == .recording ? "Stop when the other person finishes, or wait for the silence detector."
                 : model.stage == .sending ? "Transcribing or requesting response options."
                 : "Record what someone says, or type their question below. Choose a reply using your breath or touch.")
                .font(.body).foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
            if model.stage == .sending { ProgressView().tint(rose) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(surface, in: RoundedRectangle(cornerRadius: 24))
        .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(border) }
    }

    private func transcript(_ ex: ConversationExchange) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("They said", systemImage: "person.wave.2")
                .font(.subheadline.weight(.semibold)).foregroundStyle(muted)
            Text(ex.transcript.map { "“\($0)”" } ?? "No transcript available")
                .font(.title3.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            if let notice = ex.notice, !notice.isEmpty {
                Text(notice).font(.footnote).foregroundStyle(muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(blueWash, in: RoundedRectangle(cornerRadius: 22))
    }

    private func replies(_ ex: ConversationExchange) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(model.stage == .picked ? "Your reply" : "Choose a reply")
                    .font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                if ex.aiPending == true && model.stage == .cards {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small).tint(rose)
                        Text("AI refining").font(.footnote.weight(.semibold))
                    }.foregroundStyle(rose)
                } else if ex.source == "ai" {
                    Label("AI suggestions", systemImage: "sparkles")
                        .font(.footnote.weight(.semibold)).foregroundStyle(rose)
                }
            }
            if model.stage == .cards {
                Text(breathReady
                     ? "Follow the displayed code. Short confirms the preview; long goes back."
                     : "Touch a Speak button to choose a reply.")
                    .font(.subheadline).foregroundStyle(muted)
                if !model.pattern.isEmpty {
                    HStack {
                        Text("Breathed").font(.subheadline.weight(.medium))
                        Spacer()
                        breathCode(model.pattern)
                    }
                    .padding(12)
                    .background(lavender, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            ForEach(ex.cards ?? []) { card in
                replyCard(card, exchange: ex)
            }
            if (ex.cards ?? []).isEmpty {
                Text("No replies available. Ask again.").foregroundStyle(muted)
            }
        }
    }

    private func replyCard(_ card: ConversationCard, exchange ex: ConversationExchange) -> some View {
        let picked = (model.stage == .picked && model.previewSlot == card.slot) || ex.picked?.slot == card.slot
        let preview = model.stage == .cards && model.previewSlot == card.slot
        let matching = model.pattern.isEmpty || card.code.hasPrefix(model.pattern)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                breathCode(card.code)
                    .padding(10)
                    .background(lavender, in: RoundedRectangle(cornerRadius: 12))
                Text(card.text)
                    .font(.title3.weight(picked || preview ? .semibold : .medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if picked {
                    Image(systemName: "speaker.wave.2.fill").foregroundStyle(rose)
                        .accessibilityLabel("Spoken")
                } else if preview {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(rose)
                        .accessibilityLabel("Previewed")
                }
            }
            if picked {
                Label("Spoken", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(rose)
            } else if preview {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Ready to say").font(.headline).foregroundStyle(rose)
                    Text("● Short to confirm   /   ━ Long to reject")
                        .font(.subheadline).foregroundStyle(ink)
                }
            }
            if model.stage == .cards && ex.picked == nil {
                Button {
                    // A server refresh may replace cards. Never speak a stale card.
                    guard model.stage == .cards,
                          model.exchange?.exchangeID == ex.exchangeID,
                          model.exchange?.menuID == ex.menuID,
                          model.exchange?.cards?.contains(card) == true else { return }
                    model.tap(card)
                } label: {
                    Label("Speak", systemImage: "speaker.wave.2")
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                        .padding(.horizontal, 14)
                        .foregroundStyle(Color(red: 0.13, green: 0.19, blue: 0.28))
                        .background(blue, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Speak \(card.text)")
            }
            if card.source == "ai" && !picked {
                Text("AI suggestion").font(.caption).foregroundStyle(muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(preview || picked ? pink : surface, in: RoundedRectangle(cornerRadius: 20))
        .overlay {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(preview || picked ? rose : border, lineWidth: preview || picked ? 2 : 1)
        }
        // Keep the text readable even when a pattern rules a card out.
        .overlay(alignment: .topTrailing) {
            if !matching && model.stage == .cards {
                Image(systemName: "minus.circle").font(.caption).foregroundStyle(muted)
                    .padding(5).accessibilityLabel("Does not match the current breath pattern")
            }
        }
    }

    private func breathCode(_ code: String) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(code.enumerated()), id: \.offset) { item in
                if item.element == "." {
                    Circle().fill(rose).frame(width: 10, height: 10)
                } else if item.element == "-" {
                    Capsule().fill(rose).frame(width: 24, height: 10)
                } else {
                    Text(String(item.element)).foregroundStyle(rose)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(code.map { $0 == "." ? "short" : $0 == "-" ? "long" : String($0) }.joined(separator: ", "))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                typing = false
                model.toggleRecording()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: model.stage == .recording ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.system(size: 28))
                    Text(model.stage == .recording ? "Stop listening"
                         : model.stage == .sending ? "Preparing replies…" : "Listen to conversation")
                        .font(.headline)
                    Spacer()
                }
                .padding(16)
                .frame(minHeight: 56)
                .foregroundStyle(model.stage == .recording ? ink : Color(red: 0.13, green: 0.19, blue: 0.28))
                .background(model.stage == .recording ? pink : blue, in: RoundedRectangle(cornerRadius: 18))
            }
            .buttonStyle(.plain)
            .disabled(model.stage == .sending)
            if model.stage == .recording {
                ProgressView(value: levelFraction).tint(rose)
                Text(String(format: "%.1f s recorded", model.seconds))
                    .font(.footnote.monospacedDigit()).foregroundStyle(muted)
            }
            if model.stage == .cards || model.stage == .picked {
                Button {
                    model.clear()
                } label: {
                    Label("Clear conversation", systemImage: "xmark.circle")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }.buttonStyle(.bordered)
            }
        }
    }

    private var levelFraction: Double {
        guard let level = model.level else { return 0 }
        return min(1, max(0, (level + 60) / 60))
    }

    private var typedInput: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Or type what they said").font(.subheadline.weight(.semibold))
            TextField("Do you want water or juice?", text: $model.typed, axis: .vertical)
                .focused($typing)
                .submitLabel(.send)
                .onSubmit { model.sendTyped() }
                .lineLimit(1...4)
                .padding(12)
                .frame(minHeight: 44)
                .background(canvas, in: RoundedRectangle(cornerRadius: 12))
            Button {
                typing = false
                model.sendTyped()
            } label: {
                Label("Get replies", systemImage: "sparkles")
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .font(.headline)
            }
            .buttonStyle(.bordered)
            .disabled(busy || model.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(16)
        .background(surface, in: RoundedRectangle(cornerRadius: 20))
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup("Connection & settings", isExpanded: $showSetup) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Reply server").font(.subheadline.weight(.medium))
                    TextField("Reply server address", text: $model.serverAddress)
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.numbersAndPunctuation)
                        #endif
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                    Toggle("Keep a copy of picks on this phone", isOn: $model.keepPhoneLog)
                    Toggle("Test short/long buttons", isOn: $showBreathButtons)
                    Text("The Mac runs the reply server with --phone-host and breathtalk live.")
                        .font(.footnote).foregroundStyle(muted)
                }
                .padding(.top, 12)
            }
            if showBreathButtons {
                HStack {
                    Button("● Short") { model.testBreath(".") }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    Button("━ Long") { model.testBreath("-") }
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(!breathReady || busy)
            }
        }
        .padding(16)
        .background(surface, in: RoundedRectangle(cornerRadius: 20))
    }
}
