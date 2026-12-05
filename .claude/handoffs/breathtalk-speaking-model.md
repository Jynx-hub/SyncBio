# Handoff: BreathTalk speaking model (breath → Morse → words → speech)

**Status:** Phase 2 of 3 complete (code; the on-device run waits on Steven's setup) · **Last updated:** 2026-12-04
**Repo / branch:** `/Users/stevenortega/SyncBio` · `breathtalk`
**Next up:** Phase 3, the first real band session. Steven first does the setup in "Open / blocked". Then run `breathtalk live`, stream from the Bridge app, and retune the thresholds on the recorded `sessions/live-….ndjson`.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Mac speaking model (`sim`, `keys`, `replay`, `sweep`), no Xcode | ✅ done |
| 2 | Live link: `BreathLink`, `breathtalk live` / `fake-bridge` / `token`, the Bridge iPhone app | ✅ code done, verified on the Mac; not yet built in Xcode |
| 3 | First on-device run: build Bridge, pair, stream, record, retune on real data | 🔜 next (blocked on Xcode, SDK key, band) |

## Phase 1: Mac speaking model (2026-12-04)
**Done:**
- A Swift package `BreathTalk/` with two parts:
  - `BreathCore`, Foundation only, iOS-ready.
  - The `breathtalk` terminal program.
- It runs the whole model: cleans beats, then resamples heart rate at 10 Hz, detects breaths, classifies dot/dash, decodes Morse, builds words, and speaks each word (AVSpeechSynthesizer).
- Phrase shortcuts, suggestions ranked by breaths saved, and ACCEPT/NEXT/SPEAK.
- Uncertain breaths offer alternates, and the word model picks the one that spells a known word.
- Vocabulary learning and persistence, SOS.
- Four inputs:
  - generated heartbeats from a closed-loop simulated user;
  - the spacebar (hold to inhale);
  - CSV replay;
  - sweep.
- `swift run breathtalk help` lists everything; `BreathTalk/README.md` explains it for teammates.

**Files touched:**
- `BreathTalk/**` (new).
- `.gitignore` (adds `BreathTalk/.build/`, `BreathTalk/.swiftpm/`, `sessions/`).
- `docs/project/breathtalk-plan.md`: SDK facts (7.0.0, iOS-only, async `hydrateSession`) and a status update.

**Verified by:**
- `cd BreathTalk && swift test`: 62 tests pass. They cover the filters, cleaner, detector widths within ±0.3 s, decoder gaps, commands, alternates, vocabulary, composer, parser, spacebar timing, and end to end:
  - "HI" → "hi", "W" → "I need water", "WA{ACCEPT}" → "water", "HELP" → "help";
  - clean "HELLO" on 5 seeds;
  - a spacebar "W";
  - replay.
- `breathtalk sim "HI" --volume 0`: real speech synthesis finishes and the program exits (1.7 s).
- The live panel was rendered in a pseudo-terminal (`script`).
- `keys` was driven through a Python pty, holding space 1.5 / 5.5 / 5.5 s: it decoded W and spoke "I need water".
- `breathtalk sweep "HELLO" --trials 10`: clean signal 100%; typical noise (1) 6–8/10 exact with 88–96% letter accuracy; noise 2 and above breaks down.

**Decisions:**
- **SDK is iOS-only** ("cannot run on macOS"). A Mac can't pair with the band, so live data goes iPhone bridge → Mac over local Wi-Fi (Bonjour + NDJSON), and the SDK key stays on the Mac (Steven's choice).
- **Gaps for heart-rate input are 7 s per letter and 16 s per word,** against the plan's 5 s and 10 s, which the spacebar keeps (`MorseDecoder.Config.heartRate` / `.direct`). A slow dash crosses the threshold up to ~4.5 s after it starts: heart lag, the 0.35 Hz filter, and waiting for the next beat.
- **Dot/dash feature is `inhale` = min(climb, 1.5 × rise), cutoff 2.25 s, uncertain band 1.9–2.7 s** (`SymbolClassifier.heartRate`). On ~1,900 labelled synthetic breaths it misclassified 3.2%, against 3.9% for climb, 4.8% for rise and 7.5% for width.
  - `climb` runs from where the final rise starts (20% of peak, or the trough before) to the peak.
- **The detector's baseline learns only between breaths.** Back-to-back deliberate breaths otherwise drag the 30 s median up and erase later dots.
- **The simulation is closed-loop.** The virtual user waits for "ready", for the letter, and for the spoken word, as the plan's workflow says. An open-loop timer tested the wrong thing: letter boundaries depend on that feedback.
- **Not in v1** (Steven didn't pick them): DELETE, CLEAR, calibration, reply assist, PPG fusion. SOS is kept as a phrase.
- **Word suggestions overlap the teammate's Role 4.** The `Language/` module is self-contained so they can take it over.

**Code review (`/code-review medium`), all 10 findings fixed, with regression tests:**
- A lasting rise in heart rate no longer fakes a dash every 25 s: a too-long candidate is learned as the new baseline and the filter restarts there.
- A perfectly steady settle window can't zero σ (floor 0.25 bpm).
- Learned phrases never take initials that spell a word ("go out" → GO).
- Flips are tried in combinations of up to 3 even when more breaths are uncertain.
- The parser guesses time units from beat spacing (ms-from-zero columns) and skips a BOM.
- The first beats after a dropout can't complete a breath.
- The CLI validates `--cutoff`, `--seed` and `--speed`; `--cutoff` works for `keys` (hold length) and `--feature` is rejected there.

**Gotchas:**
- Everything is tuned on the synthetic model only. The first real raw recording decides the real cutoff and gaps:
  1. `breathtalk replay <csv>`;
  2. look at the climb/rise/width values printed per breath;
  3. retune.
- Commands are fragile: a misread dot turns SPEAK `.-.-` into Q `--.-`, and it gets typed as a letter.
- Terminals send no key-up, so `keys` detects release when auto-repeat stops (`KeyHoldTracker`). `--toggle` is the fallback if repeat is off.
- The repo was reorganized mid-session (commit `d6cbb18`): `project/`, `company/` etc. now live under `docs/`.

## Phase 2: Live link (2026-12-04)
**Done:**
- **`BreathLink`, a new library target.** Used by both the terminal program and the iPhone app.
  - `BridgeMessage`: one JSON line per message. Phone→Mac sends `hello` (with link code), `status`, `bbi`, `ppg`, `snr`, `needToken`, `note`. Mac→phone sends `token`, `tokenFailed`, `buzz`, `refused`. Unknown types decode as `.unknown` and are ignored.
  - `LineBuffer`: framing, with overlong lines dropped.
  - `BandClock` + `LiveSession`: band timestamps → the Mac's clock (see Decisions).
  - `SessionRecorder` / `SessionLog` / `SessionReplaySource`: every live run is recorded to `sessions/live-YYYYMMDD-HHMMSS.ndjson`, and `breathtalk replay` reproduces it exactly.
  - `BridgeServer` (NWListener, Bonjour `_breathtalk._tcp`, port 7468, several connections tagged by id) and `BridgeClient` (NWBrowser or a fixed host, auto-reconnect).
  - `TokenMinter`: `POST https://api.sensorbio.com/sdk/v1/token`, `Authorization: SDKKey …`. Errors per the SDK's table; the key never appears in messages.
  - `SDKKey` / `DotEnv`: `SENSORBIO_SDK_KEY` from the environment or `BreathTalk/.env`.
  - `LinkCode`: 6 digits, saved in `~/Library/Application Support/BreathTalk/link-code`.
  - `LiveSource`: ties the above together for the engine.
- **CLI:**
  - `breathtalk live`: the panel gets a `phone` status line. While waiting it shows the link code and the Mac's address. Each letter buzzes the band, `q` quits, and vocabulary is saved by default.
  - `breathtalk fake-bridge ["<script>"] [--host H] [--replay csv]`: plays the phone in real time with the same client code.
  - `breathtalk token`: checks the SDK key by minting one token. It needs Steven's OK before the first run.
  - `replay` accepts `.ndjson` sessions.
  - stdout is line-buffered, so `live --plain` logs stream.
- **`Bridge/`, the xcodegen iPhone app.**
  - SDK pinned at exactly 7.0.0, plus the local package's `BreathLink`.
  - `FX_PLATFORM_UNIX=1`, which the SDK headers need.
  - Info.plist: Bluetooth, Local Network and `NSBonjourServices`; background mode `bluetooth-central`.
  - Signing through a gitignored `Config/Signing.local.xcconfig`.
  - What `BridgeModel` does:
    - finds the Mac and sends the link code;
    - on launch and on every foreground, calls `hydrateSession`; on `.needsRegistration` or `reauthenticationRequired` it asks the Mac for a token, then `registerUser` with a stable random user id;
    - pairs (`beginPairing` / `selectDevice` / `endPairing`);
    - runs `recordActivity` (a Meditation fallback in a picker) and stops by cancelling the task, so no workout is uploaded;
    - forwards `bbi` / `ppg` / `snr` from any thread;
    - on `buzz`, runs `hapticMotor`, with an adjustable strength and a Test buzz button;
    - keeps the screen awake while streaming.
  - `Bridge/README.md` is the setup and day-of checklist.

**Files touched:**
- `BreathTalk/Package.swift`: adds the `BreathLink` target and product.
- `BreathTalk/Sources/BreathLink/{BridgeMessage,BridgeNetwork,LiveSession,LiveSource,TokenMinter}.swift` (new).
- `BreathTalk/Sources/breathtalk/Live.swift` (new). Edited: `BreathTalkCLI.swift`, `Runner.swift` (buzz hook, `StatusReporting`), `Display.swift` (status line, notes), `Options.swift`.
- `BreathTalk/Tests/BreathCoreTests/LinkTests.swift` (new).
- `BreathTalk/Bridge/**` (new): `project.yml`, `Sources/`, `Config/`, `Typecheck/`, `README.md`.
- `BreathTalk/README.md`, `.gitignore` (generated xcodeproj and Info.plist, local signing).

**Verified by:**
- `swift test`: 86 tests pass (62 from phase 1 plus 24 new). The new ones cover:
  - every message round trip; framing (split, joined, CRLF, overlong);
  - clock unit learning (s/ms/µs/ns), fastest-delivery offset, never later than arrival, relearning after a jump, giving up on frozen stamps;
  - **"HI" and "W" decoded through the live mapping with 1 s and 3 s BLE-style packets, with per-beat stamps and with stamps shared per packet**;
  - beats sharing a stamp spaced by their intervals (none closer than 0.25 s);
  - session record and read-back;
  - token minting with a mocked transport (header, 401 text without the key, bad body); `.env` parsing;
  - real 127.0.0.1 sockets: link, sign-in, stream, buzz; a wrong-code device gets no token, its beats are ignored, and it can't replace the phone; a token request inside the cooldown waits and still gets a token.
- **Real time, two processes:** `breathtalk live --local --code 135790 --mute --plain` and `breathtalk fake-bridge "HI" --host 127.0.0.1 --code 135790`.
  - The wrong code is turned away on both ends.
  - With the right code, "hi" is decoded and spoken, and the phone side gets 2 buzzes (H, I).
  - The recorded `.ndjson` replays to "hi" too.
- `Bridge/Typecheck/typecheck.sh`: the Bridge sources type-check against a stand-in built from the SDK's published 7.0.0 interface, compiled with library evolution like the real framework. A planted bad call fails as it should.
- No build warnings.

**Decisions:**
- **SDK facts come from the public binary repo at v7.0.0** (`SDK_INTERFACE.md`, ExampleApp):
  - `SB_SDK.environment = .production` must be set before anything touches `SB_SDK.shared`.
  - `SB_SDK.sdkCredentials = SB_SDKCredentials(organizationId:sdkToken:)`, then `registerUser(userId:)`.
  - `hapticMotor(pulse:intensity:for:)` takes whole seconds. The intensity range isn't documented; 0–100 is assumed and adjustable.
  - `recordActivity(activityName:minDuration:)` is `@MainActor`.
  - `snr` is `(Int, Float)`.
  - The token API requires HTTP/2 (URLSession negotiates it).
- **Link code (from the review).** Without it, anyone on the venue Wi-Fi could mint org tokens and kick the phone off. Code checks are limited to one a second. A connection that doesn't send the code within 10 s is closed. At most 4 connections.
- **Band clock.** The SDK's stamp unit and epoch aren't documented, so:
  - the unit is learned from stamp rate against arrival (nearest power of 1000) after 5 s;
  - beats are **held** until then and released with real times;
  - the offset comes from the fastest delivery (including held beats), so a beat is never placed after it arrived;
  - stamps frozen for 15 s are ignored (arrival times are used instead);
  - a jump of more than 30 s relearns.
  - Three bugs in my first two attempts, all caught by tests: placing beats by arrival during learning or chaining them through an offset change left a lead that never re-synced. Hence: hold, then drop the one beat that lands on top of the previous one when the offset tightens. Beats that share one stamp are spaced by their intervals, up to 4 s ahead of arrival; an out-of-order beat is dropped.
- **Token requests inside the 10 s cooldown are queued, not refused.** A phone that reconnects mid-sign-in still gets a token, and several requests share one.
- **Stopping a recording cancels its task** rather than calling `finishCurrentRecording()`, so nothing is uploaded as a workout.
- `fake-bridge` refuses `--speed`/`--fast`: the live mapping assumes real time, so fast playback would collapse onto arrival times.

**Gotchas:**
- This Mac still has no Xcode, so nothing iOS was compiled. Expect small fixes on the first Xcode build. The likely spots are exact SDK type names in pattern matches (e.g. `SB_DiscoveredDevice.name`) and whether `registerUser` / `hydrateSession` are main-actor isolated.
- `NSBonjourServices` must list `_breathtalk._tcp` or iOS refuses to browse. Venue Wi-Fi with client isolation blocks the link entirely. The fallback is the iPhone hotspot plus the address the panel shows.
- On first run, macOS may ask whether `breathtalk` may find devices on the local network (Bonjour). The firewall is off on this Mac. `--local` skips both (loopback only).
- `live` writes the link code to `~/Library/Application Support/BreathTalk/link-code` on first run. My test runs passed `--code` so they didn't create it.
- The plan's "ignore detection for 1.5 s after each buzz" was **not** built. The band computes beats on-device, so a 1 s buzz probably doesn't disturb them. Check on the first real session.

**Open / blocked (for Phase 3):**
- Steven:
  1. Install Xcode 16.3+ and `brew install xcodegen`.
  2. Create an SDK key on the portal's SDK Keys page and put it in `BreathTalk/.env` as `SENSORBIO_SDK_KEY=sbsk_…`.
  3. Get a band we may pair (ask Joseph or Kish: it may unlink from the study account).
  4. Have an iPhone on iOS 18+ ready, with Developer Mode on.
- **Ask before running `breathtalk token`** or letting the phone sign in. It's the free hackathon-org API, but it's still a call to Sensor Bio.
- First session checklist:
  1. `xcodegen generate`, then build onto the phone.
  2. Link with the code.
  3. Sign in, pair, Start streaming.
  4. **Do beats arrive in an activity recording?** If not, try Meditation.
  5. The Mac's status line shows the learned clock unit (expect `milliseconds`).
  6. Breathe 4 dots and 4 dashes, then "HI". Replay the `.ndjson`, read the climb/rise/width per breath, and retune `SymbolClassifier.heartRate` and `MorseDecoder.Config.heartRate`.
  7. Check the buzz strength.
