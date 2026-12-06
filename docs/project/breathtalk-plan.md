# BreathTalk: breath-Morse to speech on the Sensor Bio band

**Status:** Still researching (2026-12-04). Not approved to build yet. The encoding was decided 2026-12-04 (§2); reply assist was added 2026-12-04 (§7).

**Update 2026-12-04, night:** the speaking model is built first, as a Mac terminal program with no app yet (`BreathTalk/`, phase 1 done; handoff in `.claude/handoffs/breathtalk-speaking-model.md`). The live band comes next through a thin iPhone bridge, because the SDK can't run on macOS. Two numbers changed for heart-rate input, both tuned on synthetic data and due to be retuned on the first real recording:
- Gaps are 7 s per letter and 16 s per word (the spacebar keeps 5 s and 10 s), since heart rate shows a slow dash up to ~4.5 s late.
- Dot vs dash is judged on the "inhale" measure (the shorter of climb and 1.5 × rise), not width.

**Update 2026-12-04, late night:** phase 2's code is done. `breathtalk live` on the Mac and the `BreathTalk/Bridge/` iPhone app (xcodegen, SDK 7.0.0) talk over Wi-Fi. The phone needs a 6-digit link code before the Mac will use it or mint it a token. The Mac side is tested end to end with a fake phone. The app type-checks against the SDK interface but hasn't been built: that waits on Xcode, the SDK key and a band (P0a–c).

## Context
Hackathon (UT Silicon Hills x Sensor Bio). Submissions are due **Sun Dec 6, 4 pm**, judged on novelty, real-world health impact and presentation. Steven wants a way for people who can't speak to **talk by breathing through the band**:
- The user breathes Morse code with deliberate breaths.
- The app shows their breathing live, decodes it into letters and words, and suggests completions from a personal vocabulary that grows as they use it.
- It speaks the result aloud.
- A **follow-along breath game** lets anyone (judges included) try it live (§5).
- **Reply assist:** tap Listen, the app transcribes what the other person says, and suggests replies you answer in 1–2 breaths (§7).
- Platform: an **iOS app** (his choice).
- **Long-term vision (not this hackathon):** a breath language of its own, beyond Morse.

### Facts checked against Sensor Bio's public iOS SDK docs (developers.sensorbio.com/sdk/ios)
- **Install:** SPM `https://github.com/GetSensr-io/mobile_sensorbio_sdk_ios_binary.git`, exact `7.0.0` (released Dec 3; this plan first said 4.3.1). The repo is public. Requires `import SensorBioSDK`, iOS 18+ and Xcode 16.3+.
- **iOS only:** the SDK's README says it "cannot run on macOS" (device and simulator slices only), and the simulator has no Bluetooth. A Mac program can't pair with the band.
- **7.0.0 breaking change:** `hydrateSession()` is now `async` and checks the session with the server. Call it on launch and on every foreground, and re-register on `.needsRegistration`.
- **Live streams** are Combine subjects:
  - `bbi: (Int64, Int)` is the beat-to-beat interval in ms.
  - `ppg: (Int64, Float)` is raw PPG, single channel.
  - `snr: (Int, Float)` is signal quality in dB.
  - There is **no live accelerometer stream**.
- **Streaming happens inside a recording**, `recordMeditation(...)` or the open-ended `recordActivity(...)`. `pauseRecording()` "stops the device's manual PPG stream".
- **Haptics:** `hapticMotor(pulse:intensity:for:)` buzzes the band, which lets us confirm each letter without the user looking at the screen.
- **Auth:** a backend exchanges the SDK key (`sbsk_…`) at `POST /sdk/v1/token`, then the app calls `registerUser(...)`.

### Constraints
- **This Mac has no Xcode**, only the Command Line Tools with Swift 6.0.3. Swift Testing, SwiftUI for macOS, Charts and AVFoundation all build here, but iOS targets don't.
- **Only one paid API:** OpenAI `gpt-5.4-mini` for reply suggestions (Steven's choice, 2026-12-04). Every run gets Steven's approval first. Speech output (`AVSpeechSynthesizer`) and speech-to-text (Apple on-device) stay free and on the phone.

## Approach (key decisions)

### 1. Signal: heart-rate swing is the primary channel, PPG an optional add-on
A deliberate deep inhale raises heart rate by 15 to 25 bpm in young adults, against 3 to 6 bpm for a normal breath. This is the clinical "deep breathing test", so we detect breaths from the `bbi` stream.

**Pipeline** (10 Hz grid, all filters causal):
1. Clean BBI: keep 300 to 2000 ms, reject outliers more than 25% from the recent median, split missed beats.
2. Instantaneous HR, linearly interpolated.
3. Subtract a 30 s running median.
4. 2nd-order low-pass at 0.35 Hz. BBI's Nyquist is about 0.5 Hz, so no 0.7 Hz cutoff.
5. Scale by 1.4826 × MAD measured during the calibration rest. Freeze the scale; no running z-score.

**Detect events** with a hysteresis threshold:
- θ_hi = max(2.5σ, 0.45 × the calibrated deliberate peak); θ_lo = 0.5·θ_hi.
- Measure each event's width at 50% of its own peak, which cancels the fixed lag.
- Split merged events at a dip.

**Encoding:**
- **Symbol = inhale duration, then a relaxed full exhale.** The timing values are in §2.
- Breath holds and forced exhales are unreliable and unsafe.
- Dot/dash boundary is the geometric mean of the calibrated class medians (3.5 s default). Symbols near the boundary are marked "uncertain" and keep alternates.

**PPG fusion** is added only if `ppg` actually streams: low-pass at 0.5 Hz; sign, lag and weight learned in calibration.

**Expected latency:** about 3 to 5 s from the end of an inhale until the dot or dash appears, and about 20 to 25 s per letter. That makes prediction essential.

### 2. Encoding (decided 2026-12-04)

**Breath timing.** Default values; calibration sets each person's own cutoff.

Grounding: across 21 users in the Dec 4 export, waking breathing runs 12 to 18 br/min (p5–p95 11.3–20.2), so a normal inhale lasts about 1.2 to 2 s.

- **Short (dot):** a big, fast inhale of **1 to 2 s**. It's as long as a normal breath, so only its **depth** separates it. The coaching cue is "a real lungful".
- **Long (dash):** a slow, full inhale of **5 to 6 s** ("count to five"). That's at least 2.5× anyone's normal inhale, and close to Morse's 1:3 ratio.
- **Cutoff:** 3.5 s by default. Inhales of 2.5 to 4 s are flagged **uncertain**, not guessed.
- **After every breath:** relax the exhale and wait for the band to buzz ("ready").
- **Gaps:** the letter ends after about 5 s of normal breathing. The word gap, and the shortcut-to-phrase trigger, is about 10 s.

**Phrase board.** 13 phrases plus SOS, used as is and editable in the vocabulary. Screens list the core needs first: Yes, No, I'm in pain, I need water, Please help me, Please call the nurse.

| Shortcut | Morse | Breaths | Says |
|---|---|---|---|
| N | `-.` | 2 | No |
| M | `--` | 2 | Please move me |
| W | `.--` | 3 | I need water |
| U | `..-` | 3 | I'm uncomfortable |
| R | `.-.` | 3 | Can you repeat that? |
| Y | `-.--` | 4 | Yes |
| P | `.--.` | 4 | I'm in pain |
| H | `....` | 4 | Please help me |
| B | `-...` | 4 | I need the bathroom |
| C | `-.-.` | 4 | Please call the nurse |
| F | `..-.` | 4 | Please get my family |
| L | `.-..` | 4 | I love you |
| TY | `- -.--` | 5 | Thank you |

SOS `...---...` speaks "I need help now" twice and buzzes the band.

Excluded as shortcuts: E and T (one breath, so a sigh could trigger them), A and I (real one-letter words) and S (part of SOS). "I need water" spelled out costs about 19 breaths; the shortcut costs 3.

**Picking a phrase vs spelling.** There is no mode switch; three ways in:
1. **Shortcut + pause.** Breathe "W", and the board highlights "I need water" with a countdown ring (10 s on the spacebar, 12 s after the letter shows on beats). Stay still and it speaks. A new deliberate breath cancels the countdown and continues as spelling. The screen says how long you have to *start* that breath, since heart rate shows one up to ~4.5 s late (built 2026-12-05, `bt/phrase-board`).
2. **Suggestions while spelling.** Words and phrases narrow with each letter; `..--` accepts one.
3. **Scan mode (fallback).** The board highlights each phrase in turn, and any deep breath picks it. For tired users, or if dots and dashes don't separate on real data.

Caregiver yes/no mode was considered and dropped.

### 3. Morse and commands
Commands are resolved at the letter gap, so they don't collide with `?`/AR.

| Code | Action |
|---|---|
| `..--` | ACCEPT the highlighted suggestion |
| `---.` | NEXT suggestion |
| `.-.-` | SPEAK |
| `----` | UNDO (built: the last letter, then the last word; a 9 s hold on the spacebar or the phone's hold button also undoes, and there it also clears the symbols being breathed) |
| `........` | CLEAR ALL |
| `...---...` / S·O·S | EMERGENCY: speak "I need help now" twice and buzz the band |

**Timing:**
- Letter gap = 5 s after "ready". After calibration it becomes clamp(1.2 × normal breath period, 4, 8) s.
- Word gap / phrase trigger = 10 s. ACCEPT inserts the space anyway.
- Heart-rate input (2026-12-05): word gap 16 s, phrase trigger 19 s after the last breath (once-a-second heart rate: 24 s / 28 s). The phrase trigger is longer so a breath begun up to ~7.5 s after the letter shows still keeps spelling; at 16 s a breath begun ~6 s in could lose to the phrase.

**UI pacing:** after each event the screen shows "exhale…", then "ready", so two dots can't merge into a dash.

**Idle rule:** after 30 s or more of idle, a lone E or T with no follow-up within 12 s is dropped. This filters sighs and yawns.

**Safety:** if deliberate breaths stay above 8 a minute for 2 minutes, show a rest banner.

**Quick phrases:** with an empty sentence, a shortcut followed by the 10 s phrase trigger speaks its phrase (board in §2). For example "W" (`.--`) speaks "I need water" in about 30 s, which works as a live demo.

### 4. Personal vocabulary (Steven: "a way to create a vocabulary")
**Entry:**
```
VocabEntry { text, shortcut?, useCount, lastUsed, origin(seed/user/learned), pinned }
```
plus a bigram table.

**Matching tiers:** exact shortcut, then shortcut prefix, then phrase initials ("INW" matches "I need water"), then first-word prefix, then any-word prefix. Boosts come from uses, bigram count, pinned status and recency.

**Ranking by breaths saved.** ACCEPT costs 4 breaths, so a suggestion appears only if it saves breaths. The UI shows "saves N breaths", which is also a pitch metric.

**Auto-learning on SPEAK:**
- Count every known word.
- Add unknown words; they surface after 2 uses, so typos don't get learned.
- A sentence spoken twice becomes a phrase with an initials shortcut.

**Seed list:** about 36 core AAC words, about 40 care words, and the 12 board phrases from §2 with their shortcuts. E, T, A, I and S are never used as shortcuts.

**Persistence:** `vocabulary.json` in Application Support, with atomic writes. It falls back to the seed list if the file is corrupt. There is a vocabulary editor screen.

### 5. Follow-the-breath game (demo centerpiece)
A rhythm-game style trainer. The app picks a target word or phrase (for example "WATER", or a board phrase).

**How it plays:**
- Its breath pattern scrolls toward a "now" line: short blocks for dots, long blocks for dashes, and gaps for letter breaks.
- The live breathing waveform is drawn on top.
- Each detected breath that matches its block lights up. A miss or uncertain breath shows why ("too short", "not deep enough").
- When a letter completes, it appears. When the word completes, the app **speaks it**, then moves to the next target.
- Levels: single letters, then board shortcuts, then words, then a short sentence. Score = accuracy plus breaths per minute.

**Why it pulls triple duty:**
- (a) Judges can try it on stage.
- (b) It teaches the code.
- (c) Every round produces **labeled breaths**: the app knows what was asked for. Those feed the calibration and the per-person accuracy table, which covers the multi-person evidence.

It runs on any source: Simulator (hold to inhale), Replay or Live.

### 6. Calibration (about 2 min)
1. Fit check: SNR ≥ 7.5 dB for 10 s.
2. 30 s of normal breathing: σ, baseline HR and normal breath period.
3. 4 prompted dots, then 4 prompted dashes.
4. Grid-search the low-pass cutoff, threshold k and feature (width or area) on that same recording.
5. Check by breathing "A", then SPEAK.

If d′ < 1.5, suggest longer dashes or **scan mode**: any deliberate breath selects the highlighted phrase. Scan mode is also the fallback input if dot/dash fails on real data. The calibration profile is saved as JSON.

### 7. Reply assist: listen, then suggest replies (added 2026-12-04)
**Flow:**
1. Someone (the partner or the user) taps the big **Listen** button.
2. The app transcribes the other person **on the phone**, using Apple's on-device speech recognition: `SpeechAnalyzer`/`SpeechTranscriber` on iOS 26+, otherwise `SFSpeechRecognizer` with `requiresOnDeviceRecognition`. A second tap stops it, or it stops after 1.5 s of silence.
3. The transcript is added to the **conversation log**, alongside everything the user has spoken.
4. Up to **4 reply cards** appear. Each card shows its breath code as dot/dash blocks.
5. There is also a **Suggest** button that works from the conversation so far, without listening.

**Reply slots** cost 1–2 breaths:
- Slots 1–4 use `.`, `-`, `..` and `--`, but only while the reply window is open (60 s after the cards appear).
- They resolve at the letter gap, like the commands, so `.-` is still A (spelling).
- A picked card uses the usual rule: 10 s countdown ring, then speak; breathe again to keep spelling instead.
- Scan mode also works on the cards.

**Engines, in tiers:**
- **Rules (instant, offline, free, always on):**
  - Yes/no questions ("do/are/is/can/will/did you…") offer Yes / No / Not sure / Later.
  - "X or Y?" extracts the options ("water or juice?" → Water / Juice).
  - "How are you / feeling" offers the feelings set.
  - "What do you need" offers top board phrases plus learned usage.

  The rule cards appear at once, then GPT replaces them when it returns.
- **GPT, the tailored tier:** a tiny server, so the OpenAI key never ships in the app, calls `gpt-5.4-mini`. It uses `chat.completions.parse` with `zodResponseFormat`, no `temperature` (GPT-5 rejects it), and a low reasoning effort.
  - **Prompt, static prefix first so it caches:** editable instructions, the **About me** profile (name, family, condition, how they like to talk), the phrase board and top vocabulary.
  - **Dynamic part:** the last ~8 conversation lines, plus up to 5 of the user's own past exchanges (partner line → reply they chose) picked by keyword overlap.
  - **Output schema:** `{ questionType, suggestions: [{ text ≤ 6 words, first person }] }`. It always includes Yes/No for yes/no questions, and never gives medical advice.
- **Retraining on the user's words** (Steven's goal; after the hackathon):
  - **The dataset starts now.** With consent, every exchange is logged as an OpenAI chat fine-tune example: system = profile, user = conversation context, assistant = the reply they actually spoke.
  - It exports as JSONL from Settings.
  - **Fine-tune later.** OpenAI needs at least 10 examples, and more is better. Confirm which models allow fine-tuning at the time.
  - **Until then,** the few-shot past exchanges do the personalizing. Apple's on-device model was ruled out because its retraining toolkit stopped at 26.0.0 and doesn't work on iOS 27.

**Privacy and cost:**
- Conversation lines go to OpenAI only when the Settings toggle "Send conversation for suggestions" is on. The app says so on the Listen screen.
- Audio never leaves the phone; only text does.
- Each suggestion is one call costing fractions of a cent. I'll check current pricing and ask before any run.

**Server:** `BreathTalk/server/`, one TypeScript function (`api/suggest.ts`) for Vercel's free tier.
- Env: `OPENAI_API_KEY`, `APP_TOKEN`. The app sends `APP_TOKEN` in a header so it isn't an open proxy.
- Simple per-IP rate limit, and a request size cap.
- Deploying to Vercel waits for Steven's OK.

## Project layout: new folder `/Users/stevenortega/SyncBio/BreathTalk/`

**`Package.swift`:** tools 6.0, iOS 18 and macOS 15, Swift 5 language mode.

**`Sources/BreathCore/`** (Foundation only, value types, injected clock; everything testable here):
- `Signal/`: Biquad, RunningMedian, RobustStats, BBICleaner, Resampler.
- `Pipeline/`:
  - Inputs and channels: `SensorSample` (bbi/ppg/hr/snr), RSAChannel, PPGChannel, Fusion.
  - Detection: BreathEventDetector, SymbolClassifier, QualityGate.
  - `BreathPipeline` (`ingest(_:)` / `tick(now:)`).
- `Morse/`: MorseTable, MorseDecoder (gap state machine), Command.
- `Language/`: VocabEntry, Vocabulary, SeedVocabulary, VocabularyStore (JSON and in-memory), Composer (emits effects such as `.speak`).
- `Calibration/`: CalibrationProfile, Calibrator.
- `Game/`: GameLevel and target list, FollowAlongEngine (target schedule, match each detected event to its block, score, produce labeled breaths).
- `Reply/`:
  - ConversationLog (partner and user lines, persisted as JSON).
  - ReplyRules (yes/no, X-or-Y and the feeling and need sets).
  - ReplySlots (slot-code mapping and window).
  - `ReplySuggester` protocol, with `RulesSuggester` and `RemoteSuggester` (URLSession to our server, injectable transport for tests).
  - AboutMeProfile.
  - TrainingExport (fine-tune JSONL).
- `Sources/`:
  - `SignalSource` protocol (`AsyncStream<SensorSample>`).
  - Synthetic input: `SyntheticPhysiology` (seeded beat model with RSA lag, Mayer waves and missed beats), `SimulatorSource` (hold to inhale), `ScriptedSource` (Morse string to schedule).
  - Real data: `RawExportParser` (header-driven; `ts(ns)`, `bbiVal`, `ppg_…`; blank and `--` cells), `ReplaySource`, `SessionRecorder`.

**`Sources/BreathUI/`** (SwiftUI, shared by iOS and macOS):
- State and audio: AppModel (`@Observable @MainActor`), Speaker (protocol plus AVSpeechSynthesizer; on iOS the `.playback` session so the mute switch doesn't silence it).
- Talk screen: **WaveformView** (Canvas: live breathing trace, threshold band, shaded events labeled dot/dash), MorseTapeView (with a letter-gap countdown ring), ComposerView, SuggestionBar, QualityBadge.
- Other screens: **PhraseBoardView** (12 phrases with codes, shortcut countdown ring, scan highlight), **GameView** (scrolling breath track plus live waveform, hit/miss feedback, score), **ConversationView** (log, Listen and Suggest buttons, reply cards with breath codes), **AboutMeView** (profile, instructions, consent toggle, export), CalibrationView, CheatSheetView, VocabularyEditorView.

**`Sources/breathtalk/`:** a CLI with `replay` (a raw export CSV, printing decoded text), `eval --labels` (precision, recall and dot/dash accuracy) and `snapshot` (ImageRenderer renders screens to PNG, a headless visual check).

**`Sources/BreathTalkMac/`:** a small macOS SwiftUI app (hold spacebar to inhale, using the Simulator source). The team can use it on this Mac before Xcode is installed, and it doubles as a demo fallback.

**`Tests/BreathCoreTests/`:** Swift Testing (XCTest isn't in the Command Line Tools).

**`App/project.yml`** (xcodegen) generates the iOS target `BreathTalk`:
- `BreathTalkApp.swift`.
- `SensorBioLiveSource.swift`, behind `#if canImport(SensorBioSDK)` with a stub otherwise, so the app builds before SDK access works. It sets `.production` and calls `hydrateSession`, then pairs (`beginPairing` → `$pairingState` → `selectDevice` → `endPairing`) and starts `recordMeditation`. It pipes `bbi`, `ppg` and `snr` into an AsyncStream, buzzes the band after each letter, and ignores detection for 1.5 s after each buzz.
- `SpeechInput.swift`: on-device transcription, iOS only. It pauses while the app is speaking so the app doesn't transcribe its own voice. The audio session is `.playAndRecord` + `.defaultToSpeaker`.
- Info.plist keys: Bluetooth, `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription`, and `UIBackgroundModes: bluetooth-central`.
- Settings fields to paste a dev SDK token, plus the suggest-server URL and `APP_TOKEN`.

**`server/`:** `api/suggest.ts`, `package.json` (`openai`, `zod`), and a local test with a mocked OpenAI client (no network). Local runs go through the `dev` router.

**`scripts/mint-sdk-token.sh`:** `curl --http2 POST /sdk/v1/token` with `SENSORBIO_SDK_KEY` from `.env` (gitignored), `{"expires_in_seconds":900}`. This is the free hackathon-org API, but I'll confirm before the first run.

**`.gitignore`:** add `.build/` and `sessions/`. CI is skipped: macOS Actions minutes can bill on a private repo.

## Phases (each ends by updating `BreathTalk/.claude/handoffs/breathtalk.md`)

### P0, tonight: unblock (Steven, in parallel with my P1)
**a. Install Xcode** from the App Store (free, about 1 hr). That lets me build and run the iOS app on the simulator here.

**b. Get a band you can pair to our app**, a spare or staff-approved. Re-pairing your band to a new SDK user may unlink it from the hackathon study account. Ask Joseph or Kish.

**c. Create an SDK key** in the portal (SDK Keys) and put it in `BreathTalk/.env` as `SENSORBIO_SDK_KEY`.

**d. Record 2 spot checks** in the Sensor Bio app, each:
1. 40 s of normal breathing.
2. 4 dots (1–2 s deep inhales), then 4 dashes (5–6 s slow inhales).
3. "HI" (`.... ..`).

Then request a 1-day **raw** export (Data Download Jobs → Raw sensor data) and drop the ZIP into `user data/`. This is the first real test of whether the band sees deliberate breaths.

**e. Reply assist cost decisions:**
- Whose OpenAI key pays for it.
- An OK to deploy the tiny server on Vercel's free tier.
- A yes before each batch of test calls. I'll state the count and the rough cost.

### P1, Fri night to Sat ~10 am (me): headless core
- Build: DSP, detector, classifier, Morse decoder, synthetic sources, parser, vocabulary, composer, the CLI, and tests.
- **Gate G1:** replay Steven's spot check.
  - Is the deliberate HR swing at least 2.5× normal? Pick width or area as the dot/dash feature.
  - If dot/dash fails, make scan mode the primary input.
  - If BBI shows nothing, try PPG; failing that, demo on Replay plus Simulator honestly.

### P2, Sat ~10 am to ~7 pm: app loop
- Build: BreathUI, AppModel, the macOS app, the xcodegen iOS app, the live SDK source, calibration, speech, persistence, session recorder, phrase board (shortcut countdown plus scan mode), and the basic follow-along game.
- **Gate G2:** on an iPhone with the band, calibrate, breathe "W", hear "I need water", then finish one game round on "WATER".

### P3, Sat evening: robustness and evidence
- Robustness: quality gate (SNR 7.5 / 5 dB thresholds from the cohort's 30 spot checks), merge split, idle rule, uncertain symbols, band haptics, vocabulary editor, game levels and scoring.
- **Reply assist:** conversation log, Listen (on-device speech-to-text), rules suggester, reply slots, the server plus the GPT suggester (after the P0e approvals), the About me profile, and training-data logging and export.
- **Gate G3:** a teammate asks "Do you want water or juice?", and the user answers "Water" in one breath.
- **Evidence:** 3 teammates plus a few consenting volunteers each play calibration plus a few game rounds (about 20 labeled symbols each). That gives a per-person accuracy table and covers the organizers' "use more than one person's data" hint.
- Stretch: Personal Voice, so the app speaks in the user's own banked voice (a real need for people with ALS).

### P4, Sun: freeze
- Feature freeze at 10 am.
- Record a backup demo video (live run plus replay).
- Deck: prior art is sip-and-puff Morse and TALK (2014); what's new is no tube, mic or camera, just a band.
- Rehearse, then submit on DevPost by 3 pm.

**Cut order if behind:** PPG fusion, then game levels beyond the first (keep one round), then the vocabulary editor UI (seed list plus learning stays), then Personal Voice, then the GPT tier (keep rules-only replies), then the snapshot tooling, then live SDK (fall back to Replay plus Simulator).

**Never cut:** waveform, decoding, phrase board, suggestions, speech, one follow-along game round, and a replay of real band data.

## Verification
- **`swift test` (here):**
  - Filter gains at test sine frequencies.
  - BBI cleaner with injected missed or false beats.
  - Detector widths within ±0.3 s on synthetic bumps.
  - Decoder gap timing and command edge cases.
  - Vocabulary ranking and learning; composer effects.
  - Parser on fixture CSVs with blank merged cells.
- **Game:** `ScriptedSource` follows the game's target schedule for "WATER". Expect every block hit, the word spoken, and labeled breaths that match the targets. A schedule with deliberate misses should score them as misses.
- **Phrase board:** "W" plus a 10 s pause speaks "I need water". "W" plus another breath within 10 s continues spelling. Scan mode picks the highlighted phrase.
  - Built (2026-12-05): `sim "W{PAUSE 12}"` speaks "I need water" during the pause, `sim "WA"` spells "wa", and `W{PAUSE 6}A` never speaks the phrase on seeds 1–10. Also checked through replay, recorded-session replay, heart rate alone and the live link with `fake-bridge`. Scan mode isn't built.
- **Reply assist:**
  - Rules tests: yes/no detection; "water or juice?" → Water / Juice; slot codes resolve only inside the reply window, and `.-` still spells A.
  - Training-export JSONL matches OpenAI's chat fine-tune format.
  - The server test uses a mocked OpenAI client (no network, no cost) and checks schema validation and the `APP_TOKEN` check.
  - One live call to `gpt-5.4-mini` only after Steven approves.
- **End-to-end synthetic:** `ScriptedSource` breathes "HELLO" plus ACCEPT plus SPEAK. It must decode correctly across a sweep of noise and missed-beat rates; the sweep gives a robustness curve for the deck.
- **Real data:** `breathtalk replay` and `eval --labels` on Steven's raw spot check, reporting detection recall and precision, dot/dash accuracy and latency.
- **UI, headless:** `breathtalk snapshot` writes PNGs of the Talk, Calibration and Vocabulary screens. I check those images instead of opening windows.
- **iOS:** once Xcode is installed, run `xcodegen` and `xcodebuild` for the iOS Simulator (Simulator source; headless `simctl` screenshots). On device, Steven runs a checklist: pair, calibrate, type "W", speech with the mute switch on, and backgrounding.
- **Before calling it done:** run `/code-review` on the diff.

## Risks to watch
1. Whether the band's heart-rate swing shows deliberate breaths clearly. Answered at G1 from the spot-check replay.
2. Whether `bbi` and `ppg` emit only inside a recording, and how often. Checked on the first device connection.
3. Pairing exclusivity with the official app and the study account (P0b).
4. RSA is weak or absent with heart pacing, a heart transplant or autonomic neuropathy. Say so in Q&A, and offer scan mode.
5. All work happens on `main` in the working tree. If Steven asks to commit, I'll create a branch first.
6. **Reply assist:**
   - Conversation text leaves the phone for OpenAI. Mitigations: a disclosure on the Listen screen and the consent toggle.
   - The venue Wi-Fi could fail during the demo; the rule cards still appear instantly.
   - Each call costs money and needs approval first.
