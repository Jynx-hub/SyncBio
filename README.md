<p align="center">
  <img src="docs/readme/hero.png" width="100%" alt="Beak, a voice in every breath. A heart-rate trace rises past the big-breath level on one deliberate breath, and Beak says: Yes, please.">
</p>

<p align="center">
  <img alt="iOS 18+" src="https://img.shields.io/badge/iOS-18%2B-2B5788?style=flat-square">
  <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-A8501C?style=flat-square">
  <img alt="Python 3.10+" src="https://img.shields.io/badge/Python-3.10%2B-2B6647?style=flat-square">
  <img alt="Sensor Bio SDK 7.0.0" src="https://img.shields.io/badge/Sensor%20Bio%20SDK-7.0.0-545E5B?style=flat-square">
  <img alt="Hack the Waveform, December 2026" src="https://img.shields.io/badge/Hack%20the%20Waveform-Dec%202026-1B2322?style=flat-square">
</p>

Beak is a wearable-assisted communication prototype that turns intentional breathing into spoken language. Built for the Silicon Hills Project × Sensor Bio Hack the Waveform hackathon, it explores a new input method for people with impaired speech who retain voluntary breathing control.

A Sensor Bio wristband supplies cardiac signals. Beak interprets breath-related changes in heartbeat timing, maps deliberate breaths to communication choices, and speaks the selected message. A contextual language engine offers replies based on what a conversation partner has said, while the user retains control over the final selection.

**The wedge:** a wearable that already measures physiological signals can become an active communication interface, rather than simply a passive monitoring device. Breath selection requires no additional mouthpiece or eye-tracking camera.

> [!IMPORTANT]
> This is a research and hackathon repository, not a clinically validated medical device. It includes Sensor Bio wearable data exports (`docs/user data/`) for research on this project; please don't redistribute them. Keep recordings, logs and credentials out of the repository. The product name is Beak; internal directories and executable names still use BreathTalk and BreathCode.

## How it works

<p align="center">
  <img src="docs/readme/how-it-works.png" width="100%" alt="Three steps. 1, wear the band: a Sensor Bio wristband streams heartbeat timing to the iPhone over Bluetooth. 2, breathe on purpose: a deliberate breath lifts the heart rate past your calibrated level. 3, Beak speaks: the phone says the word, phrase or reply out loud.">
</p>

## The app

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/readme/app-bridge.png" width="200" alt="Bridge tab: a checklist shows Band paired, Snug on the wrist and Reading breaths ticked, signal Clear, and a Start talking button."></td>
    <td align="center" width="25%"><img src="docs/readme/app-calibrate.png" width="200" alt="Calibrate tab after breath 5 of 5: Saved, your big-breath level is set. Breaths this big or bigger count as B."></td>
    <td align="center" width="25%"><img src="docs/readme/app-game.png" width="200" alt="Game tab, Cross-off: Yes, No and Help each carry a two-beat breathe or hold code, and the spoken card shows No."></td>
    <td align="center" width="25%"><img src="docs/readme/app-conversation.png" width="200" alt="Conversation tab: they asked How are you feeling today; I feel good is picked and spoken, and the other three replies are crossed off."></td>
  </tr>
  <tr>
    <td align="center" valign="top"><b>Bridge</b><br><sub>Pair the band, check the fit, wait for a clear signal.</sub></td>
    <td align="center" valign="top"><b>Calibrate</b><br><sub>Five big breaths set your own big-breath level.</sub></td>
    <td align="center" valign="top"><b>Game</b><br><sub>Breathe (B) or hold (H) on each beat to cross off words until one is left.</sub></td>
    <td align="center" valign="top"><b>Conversation</b><br><sub>Someone asks a question. Breathe or hold to cross off replies, and Beak says the one left.</sub></td>
  </tr>
</table>

<sub>Captured from one end-to-end simulator run with the app's built-in simulated band (`-fakeBand YES`) and the rules-only reply server, so no real wearer, patient data or cloud AI is involved.</sub>

## What Beak does

| Communication mode | How it works | Status |
|---|---|---|
| Phrase shortcuts | Deliberate breath patterns select common needs, such as asking for water or help. | Implemented |
| Word Waves | Select words from visual paths; pattern mode uses two breaths for four choices. Scan mode highlights options in sequence and accepts a deliberate breath. | Implemented |
| Contextual replies | Record or type a partner's question, receive up to four replies, select a code and confirm before speech. | Integrated; full device flow needs verification |
| Independent free speech | Compose sentences using a word bank, learned vocabulary, dictionary codes and spelling. | Separate `free-speech-language` prototype branch; not integrated into the phone UI |
| Response UI | Pastel SwiftUI redesign with transcript, response cards, breath previews and accessible controls. | Separate `response-ui` branch; Xcode/device verification pending |

The system is intended for communication, not diagnosis or physiological monitoring. It cannot serve everyone who has lost speech; voluntary breath control and a usable sensor signal are prerequisites.

---

## Quick start

### Offline: no wearable or API key required

On a Mac with Swift 6 and the Xcode Command Line Tools, from the repository root:

```bash
cd BreathTalk
swift build
swift test
swift run breathtalk sim "HI"
swift run breathtalk sim "W"
swift run breathtalk sim --game "[..] [-.]"
```

The simulator supplies generated heartbeat data to the same detector and decoder. `W` demonstrates the water phrase shortcut. These are synthetic demonstrations, not recordings of a patient or evidence of real-world accuracy.

To try a keyboard-controlled session:

```bash
swift run breathtalk keys
swift run breathtalk keys --game
```

Use `swift run breathtalk help` for supported flags. The CLI prints speech by default; use `--speak` where supported to enable audible output.

### Offline contextual reply protocol

In another terminal, from the repository root, with Python 3.10 or later:

```bash
cd breathcode
python3 reply_assist_v1.py
python3 -m unittest discover -s tests -v
```

Enter a question, then enter `.` or `-` one symbol at a time. Two symbols preview a reply, and a third short symbol confirms it. A long symbol rejects the preview. This exercise simulates detector events without calling the live AI.

---

## Tech stack and architecture

| Layer | Implementation |
|---|---|
| Wearable | Sensor Bio wristband; beat-to-beat intervals, heart rate and raw optical signals where available |
| Mobile | SwiftUI, iOS 18+, Sensor Bio SDK 7.0.0, XcodeGen |
| Signal processing | Swift BreathCore; adaptive baseline, signal-quality checks, breath detection, pattern and scan selection |
| Transport | Bluetooth to iPhone; BreathLink connection to Mac; HTTP reply service over an explicitly configured network interface |
| Reply generation | OpenAI GPT-5.4 by default in the integrated semantic optimizer; model override via `BREATHTALK_REPLY_MODEL` |
| Semantic ranking | `text-embedding-3-small`, relevance and diversity ranking, duplicate suppression |
| Transcription | Configurable OpenAI transcription; `gpt-4o-mini-transcribe` is a documented alternative |
| Speech | Phone speech synthesis for confirmed conversation replies; CLI speech support |
| Personalization | Local vocabulary and conversation-pick history; prior replies help rank later suggestions |
| Testing | Swift Testing, XCTest, Python unittest, synthetic heartbeat simulation and recorded-signal replay |

### Architecture

```mermaid
flowchart TD
    B[Sensor Bio wristband] -->|Bluetooth| P[iPhone Bridge]
    P --> D[BreathCore signal processing]
    P <-->|BreathLink| M[Mac live session and relay]
    D --> E[Breath symbols / scan selections]
    E --> W[Word and phrase modes]
    E --> R[Contextual reply selection]
    Q[Partner speech or typed question] --> C[Conversation client]
    C --> S[Python reply server]
    S --> F[Immediate rule-based replies]
    S --> A[Optional cloud transcription and GPT-5.4]
    A --> O[Semantic diversity optimizer]
    F --> R
    O --> R
    R --> V[Preview and explicit confirmation]
    V --> T[Phone speech output]
    V --> H[Confirmed reply history]
    H --> S
    W --> T
```

The wearable does not measure individual breaths directly. The detector estimates deliberate breath events from breath-related changes in cardiac signals. Sensor quality, timing and motion all affect reliability. The system uses available cardiac sources rather than treating the wearable's averaged respiratory rate as an individual-breath event stream.

### Contextual intelligence

Beak's conversation service uses a layered approach:

```mermaid
sequenceDiagram
    autonumber
    actor Partner
    participant Phone as Beak on iPhone
    participant Server as Reply server (Mac)
    participant AI as Optional cloud AI
    actor User as Beak user
    Partner->>Phone: Asks a question (spoken or typed)
    Phone->>Server: Question and recent dialogue
    Server-->>Phone: Rule-based reply menu, right away
    Server->>AI: Transcription and candidate replies (--live-ai only)
    AI-->>Server: Candidates, ranked for relevance and diversity
    Server-->>Phone: Up to four replies (only if no pick has started)
    alt Breath / hold (phone default)
        User->>Phone: Breathes or holds on two beats, crossing off replies that don't match
    else Dots & dashes (through breathtalk live)
        User->>Phone: Two short or long breaths pick a reply code
        Phone-->>User: Preview of the chosen reply
        User->>Phone: One more short breath confirms
    end
    Phone->>Partner: Speaks the reply out loud
    Phone->>Server: The pick, to rank later suggestions
```

1. Accept a typed utterance or microphone recording from the conversation partner.
2. Open a rule-based reply menu while optional AI processing is underway.
3. Use recent dialogue and relevant past confirmed exchanges to generate candidate replies.
4. Apply semantic embeddings and relevance/diversity ranking to reduce redundant options and retain meaningful alternatives.
5. Replace the initial menu only if selection has not begun.
6. In Dots & dashes mode, preview the selected response and require a confirming short breath before speech (Breath / hold speaks the reply left after cross-off). A deliberate touch-based Speak action is the fallback.
7. Record the confirmed selection for future ranking; rejected previews are not treated as the user's preferences.

The integrated optimizer defaults to `gpt-5.4`. The standalone historical script uses a different model and is not the source of truth for the integrated reply model.

### Four reply codes

| Slot | Breath / hold (phone default) | Dots & dashes |
|:---:|:---:|---|
| 1 | **B B** | ● ● `..` (short, short) |
| 2 | **B H** | ● ▬ `.-` (short, long) |
| 3 | **H B** | ▬ ● `-.` (long, short) |
| 4 | **H H** | ▬ ▬ `--` (long, long) |

The phone app picks in **Breath / hold** mode by default: each reply carries a two-beat code, every beat is a big breath (B) or a hold (H), and each beat crosses off the replies that no longer match (see the Conversation screenshot above). The reply whose code you give is spoken; this runs on the phone and needs no Mac link. **Dots & dashes** is the other pick mode, set in the Conversation tab: short and long breaths through `breathtalk live`, then the confirm step below.

In contextual reply mode, a further short breath confirms the preview and a long breath rejects it. The displayed words are examples generated for the current exchange, not permanent meanings assigned to these four codes. Word Waves and Morse have their own interaction rules.

---

## Live iPhone and wearable setup

Requirements: a Mac, Xcode 16.3+, iPhone running iOS 18+, permission to pair a Sensor Bio band, and a valid Sensor Bio SDK key. Follow the signing instructions in the [Bridge README](BreathTalk/Bridge/README.md).

```bash
brew install xcodegen
cd BreathTalk/Bridge
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig
# Edit the local signing configuration for your Apple development team.
xcodegen generate
open BreathTalkBridge.xcodeproj
```

Set `SENSORBIO_SDK_KEY` in the private, gitignored `BreathTalk/.env` file. Do not commit a real key. Build and install the Bridge app on a physical iPhone.

From `BreathTalk/` on the Mac:

```bash
swift run breathtalk live
```

In the phone app, allow Bluetooth and local networking, enter the Mac link code, sign in, pair the authorized band and start streaming. Wait for the signal-readiness indicator. The iOS simulator cannot replace real wearable Bluetooth testing.

### Enable contextual AI

From the repository root:

```bash
cd breathcode
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
# Set OPENAI_API_KEY in a private environment; never commit it.
python breath_language_server.py --live-ai --phone-host YOUR_MAC_TAILNET_IP
```

Use your own Mac's authorized tailnet IP, not a teammate's saved address. Set that host and port in the Conversation tab. Keep `breathtalk live` connected for breath-based selections. The reply service is loopback-only by default; do not expose the demo service to the public internet. The explicit phone-host binding is for a trusted demo network.

The Conversation tab supports recording or typed questions. Recording ends after detected silence or a stop tap. A Word Waves reply round can hold the active server menu; close it before testing conversation breath selection. If the server is unavailable, a typed question can receive local rule-based cards and touch-to-speak fallback.

### Configuration

| Setting | Purpose |
|---|---|
| `SENSORBIO_SDK_KEY` | Authorized wearable sign-in via Mac-issued token |
| `OPENAI_API_KEY` | Opt-in cloud transcription and reply generation |
| `BREATHTALK_REPLY_MODEL` | Override integrated reply model (default `gpt-5.4`) |
| `--live-ai` | Enable cloud AI on reply server |
| `--phone-host` | Bind reply service to an explicitly authorized phone-accessible host |
| `--transcribe-model` | Select supported transcription model |

See the linked implementation READMEs for further flags and exact dependencies. Cloud AI requires informed consent from demonstration participants. Do not use patient audio or real patient information in a hackathon demo.

---

## Reproducing the demonstration

| Beat | Demonstrates |
|---|---|
| 1. Connect | Authorized wearable pairing and live heartbeat-signal reception |
| 2. Express a need | Phrase shortcut or Word Waves turns a deliberate selection into speech |
| 3. Hold a conversation | Partner asks a question, contextual responses appear, user previews and confirms a reply |

Example: a partner asks whether the user wants water or juice. Beak offers contextual replies, and the user chooses one. The response generator proposes possible utterances, never decides what the person actually wants.

**Fallback:** rehearse with keyboard/hold inputs, then a consented recorded session if available, then generated heartbeat simulation. Clearly label the input source. The [demo runbook](docs/project/demo-runbook.md) and [hybrid demo notes](docs/project/hybrid-mode-demo.md) contain operator instructions.

---

## Validation and evidence

Run the current branch's test suites rather than assuming a count from another commit:

```bash
(cd BreathTalk && swift test)
(cd breathcode && python3 -m unittest discover -s tests -v)
(cd BreathTalk && Bridge/Typecheck/typecheck.sh)
```

The conversation implementation handoff reports 86 Python tests, 298 Swift Testing cases plus 30 XCTest cases, Bridge typecheck and a successful unsigned iOS build at its original verification point. These are historical reports, not a newly executed test run of the latest branch or the pastel UI.

The detector documentation reports 94% prompted-target accuracy on synthetic beat data and 90% on synthetic per-second heart-rate data at its stated noise and missed-beat settings. Word Waves also has synthetic checks. These numbers are simulation results, not clinical measurements or validated accuracy for intended users.

Live accuracy runs can be collected using the repository's `breathtalk accuracy` workflow; keep the resulting session files private. An end-to-end evaluation should separately measure correct selection, unintended selections, time to spoken response, fatigue and failure recovery. No clinical efficacy or patient outcome is established.

---

## Privacy and safety boundaries

- The wearable exports in `docs/user data/` are here for research on this project; don't redistribute them.
- Keep SDK/API keys, live sessions, recordings, reply logs and local configuration out of public artifacts.
- Cloud transcription and generation may transmit conversation audio or text to OpenAI; disclose this before recording.
- The conversation server records confirmed exchanges locally, and the app has an optional phone-copy setting. Review retention and device backups before use with sensitive information.
- The AI proposes text; speech requires a user selection. A confirmed breath reply follows the preview-confirm protocol.
- The help phrase is spoken locally. It is not an emergency dispatch or nurse-call integration.
- The prototype is not a medical device and is not a replacement for established AAC systems or clinical care.

## Known limitations and next steps

- **Signal reliability:** optical readings can degrade with motion, loose fit or missing beats. Breath classification and scan selection have different tradeoffs.
- **Latency:** cardiac response lags the underlying breath; long phrases and spelling may require substantial effort. Prioritize practical short communication and test fatigue with appropriate oversight.
- **Live integration:** the conversation handoff identifies physical-device testing, real microphone/transcription, AI replacement and speech output as outstanding checks. Do not infer success from an unsigned build.
- **AI errors:** generated options may be incomplete or inaccurate. Preserve the user's ability to reject or initiate a different message.
- **Free speech:** the standalone language prototype needs integration and end-to-end validation before claiming unrestricted phone-based composition.
- **UI:** the pastel response screen is isolated on `response-ui`, pending a full SwiftUI build and device test.
- **Clinical suitability:** voluntary breathing control varies by person. Accessibility, comfort and clinical validation require appropriate partners and user research.

## Repository map

```text
SyncBio/                         # product name Beak
├── BreathTalk/
│   ├── Bridge/                  # SwiftUI iPhone app and wearable integration
│   ├── Sources/BreathCore/      # detector, language engine, conversation types
│   ├── Sources/BreathLink/      # phone/Mac messaging and reply relay
│   ├── Sources/breathtalk/      # CLI, simulation, live and replay workflows
│   └── Tests/                   # Swift test suites
├── breathcode/                  # reply server, context, ranking and Python tests
├── speech_response.py           # historical standalone speech prediction script
├── docs/project/                # design, pitch, demo and engineering documentation
└── .claude/handoffs/             # engineering verification and remaining work
```

Start with [BreathTalk implementation](BreathTalk/README.md), [iPhone setup](BreathTalk/Bridge/README.md), [reply protocol](breathcode/README.md), and [conversation integration handoff](.claude/handoffs/breathtalk-conversation.md).

## Team

**Kamran Merritt · Steven Ortega · Ryan Lane**

Built for the Silicon Hills Project × Sensor Bio Hack the Waveform hackathon, December 2026.

**Beak — A voice in every breath.**
