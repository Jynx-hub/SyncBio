# Handoff: make Word Waves faster and smoother

**Status:** Phase 3 of 3 complete (Phases 1–2 committed in `4003e48`; Phase 3 uncommitted) · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio` · `breathtalk` (last commit `4497f38`, not pushed)
**Next up:** Steven checks the ball on a phone with the band streaming (Phase 3), and that the band lights green and pulses when settling ends (start cue, below). Then commit through `ship` when he asks. Open item: the pre-existing LAN rate-limit issue (below).
**Background:** `.claude/handoffs/breathtalk-wave-game.md` covers how the game works (rounds of 4 words, each a 2-breath wave line, the ball moving along the lines that still match).

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | **Faster:** count a breath at its peak; new words after 15 s instead of 25 s | ✅ done (each breath counts about 2 s sooner; steady-state words per minute unchanged, see the results) |
| 2 | **Smoother:** iPhone ball glides and lines fade; terminal redraws at 20 Hz | ✅ done (simulator build and screenshots; the glide still needs a look on a device) |
| 3 | **The ball follows the breath:** one height scale at rest and mid-breath, trace read 1.75 s back and interpolated, spring motion, breathing halo | ✅ done (tests, replay of real sessions, simulator build; band motion needs a device) |

## Start cue: the band says "go" when settling ends (2026-12-05, uncommitted)
**Why:** Steven asked for something on the band that signals the start. Before this, the 30 s settle ring ran out with no cue on the band or the screen.

**Done**
- **`Effect.cueStart`** (BreathCore): the engine emits it once, on the sample where the detector's σ is first set. It fires in both modes, never with `fixedSigma`, and never on timed input.
- **Phone, Game tab, Band input:** `BridgeModel.cueStart()` runs `userLED(green: true, for: 3)` and `hapticMotor(pulse: true, for: 2)` side by side. The steady buzz still means a picked word. The card shows a green frame and "Go", fading over 3 s, and the header reads "Go: breathe the line of the word you want".
- **Mac live path:** a new `BridgeMessage.cueStart` (wire type `cueStart`; an older Bridge ignores it). `Runner` sends it through `LiveSource.cueStart()`, and the Bridge runs the same light and pulse. The terminal, the web live screen and `fake-bridge` log "settled, start breathing".
- **Docs:** `README.md` (wire protocol) and `Bridge/README.md` (Band input).

**Verified by**
- **`swift test`:** 224 pass. New: `theBandCuesTheStartOnceItSettles` (Morse and game: one cue, on the sample that ends settling, before the first breath) and `nothingToSettleNoCue`. `cueStart` was added to the wire round-trip test.
- **`Bridge/Typecheck/typecheck.sh`:** passes.
- **`xcodebuild`** against the real SDK, generic iOS Simulator: BUILD SUCCEEDED.
- **Live link test:** `live --local --game --port 7568` with `fake-bridge "[..]"`. The fake bridge got `cue start` at 39.9 s, then the pick buzz at 51.2 s.

**Open:** `userLED` has never run on the band. If the band rejects a light and a buzz at the same moment, the Bridge log shows "Start light failed" or "Start buzz failed".

## Phase 3: what was built (2026-12-05)
**Why:** Steven asked for the ball to *be* his breathing and move more smoothly. With band input, the ball stepped about once a beat, because the trace arrives a beat at a time (`BeatResampler` emits all of a beat's 10 Hz grid points at once, and `hr` comes once a second) and `ball.height` read `trace.last`. At rest it showed only 25% of the trace, then jumped to 100% when a breath started forming.

**Done**
- **`BreathTalkEngine.traceShown`** (BreathCore): the trace as it was `traceDelay` (1.75 s) before `now`, interpolated between its 10 Hz points. When the newest point is older than that, it holds that point. `ball.height` uses it. Detection still runs on the newest data; only the drawn height reads back. The terminal's `WaveRows` doesn't use `height`.
  - **Tried first and dropped:** carrying the newest point forward along its slope for up to 1 s. `/code-review` flagged that it overshoots, and that beats land late. A replay of 6 real sessions at the phone's 50 ms tick (a temporary probe test, deleted) confirmed both. The newest point is already a median 1.0–1.5 s old when it lands (p90 1.5–6 s; `bbi` has 3–5 s gaps), so the 1 s cap is reached almost at once. Extrapolating also added 42–71% wiggle over the real trace.
  - **Delay sweep** (99th-percentile height step per 50 ms tick, in hill heights):

    | Delay | Step size |
    |---|---|
    | Newest point (before) | 0.33–1.30 |
    | 1.25 s | 0.19–0.67 |
    | 1.5 s | 0.12–0.40 |
    | **1.75 s** | **0.04–0.21** |
    | 2.0 s | 0.04–0.20 |

  - Every delay matched the real trace's wiggle (×0.90–1.03). 1.75 s adds about 0.5 s of lag against the newest point.
- **`WaveLayout.ball`** (Bridge): the resting branch uses `hillHeight × min(1.2, height)`, the same scale as the forming branch. Normal breaths now lift the ball part of the way up a hill, it no longer jumps when a breath starts, and it sinks back while "relax the exhale" shows. Hold input is unchanged (it rides the hill by hold time).
- **`BallMotion`:** an exact critically damped spring (ω = 8/s: settles in about 0.6 s and trails a steady climb by 0.25 s) on x, y and the halo's swell. Velocity carries over between frames. It still snaps on `roundSerial` and keeps the 0.1 s `dt` clamp.
- **Halo:** radius `17 + 7 × min(1.2, height)`, smoothed by the same spring, so it breathes with the trace and swells while the hold button is down. The ball itself stays 18 pt.

**Files touched:** `Sources/BreathCore/Engine/BreathTalkEngine.swift`, `Game/WaveGame.swift` (`Ball.height` doc), `Bridge/Sources/GameView.swift`, `Tests/BreathCoreTests/GameTests.swift`.

**Verified by**
- **`swift test`:** 222 pass. The new test is `theBallRidesTheTraceBetweenBeats`. Between once-a-second `hr` samples:
  - the height climbs at every tick;
  - the next beat doesn't change it;
  - with no new beat, it stops at the newest point.
- **`Bridge/Typecheck/typecheck.sh`:** passes.
- **`xcodegen` + `xcodebuild`** for the iPhone 18 Pro simulator: BUILD SUCCEEDED. A headless `simctl` launch on the Game tab showed it drawing normally, with the halo at rest size. The simulator was shut down afterwards.
- **Spring check** (scratch script, not kept): on a target that steps once a beat at 30 px/s, the biggest speed change between frames went from 297 to 49 px/s, with lag unchanged. On a smooth target both are smooth, and the spring trails by 7 px instead of 2.
- **Review findings not acted on:**
  - *A dropout freezes the ball high:* it holds the newest point, as before. At rest the trace is under the low threshold, so the ball stays under half a hill. Mid-breath it already used the full scale.
  - *The spring can overshoot once when the target jumps:* the y target no longer jumps between the resting and forming branches, and x jumps only forward, the way the ball is already moving.

**Gotchas**
- At rest the ball now shows the trace's full wander, about ±σ, which is up to ~40% of a hill. That is the intent ("the ball is my breathing"). If it reads as too busy on the band, scale only the resting branch down (for example to 0.6), not the forming one, or the lurch at the low-threshold crossing comes back.
- The ball trails the actual inhale by 2–4 s, because heart rate peaks after the breath, plus about 0.5 s from `traceDelay`. If it feels too late on the band, lower `traceDelay` toward 1.25 s (steppier, but still about twice as smooth as before). Breaths still count on the newest data either way.

**Open:** Steven should check it on a device with the band. The things to watch are the resting bob, the climb over a hill, and the sink during "relax the exhale".

## Phase 1: what was built (2026-12-05)
**Done**
- **`BreathEventDetector.Config.reportAtPeak`:** a breath is reported once the trace falls below `splitDipRatio` (0.6) of its peak.
  - That ratio is deliberate. `/code-review` found that confirming at 0.75 let a small bump just before a deep breath count *instead of* that breath (15 of 324 bump shapes in a probe; 0 at 0.6). Confirming at the split ratio means anything that end-of-breath detection would split off still splits off.
  - The candidate stays open, so `isPending` holds until the trace is under the low threshold, as before.
  - A second breath inside one candidate counts only after a dip that passes `split`'s rule (`dip < splitDipRatio × min(peaks)`), so a breath is never reported twice.
- **`peakConfirmSeconds` (6 s):** a peak still unconfirmed 6 s after it (an overshoot that levels off, as on sitting up) waits for the candidate to close and is measured as before. A lasting rise therefore still drops out. Synthetic breaths confirm 1.5 s after their peak (median); the 99th percentile is 3 s, with beats and with once-a-second heart rate.
- **`isRelaxing`:** true while the trace falls after a breath that already counted. `pendingSince` is nil then, so the ball doesn't ride up the *next* hill during the tail.
- **Engine:** turns `reportAtPeak` on in game mode only, and not when a classifier uses width (`--feature width` needs the whole breath).
  - Morse's letter gap counts from `breath.end`, and "ready" still waits for the trace to fall, so an earlier `end` would close letters about 2 s sooner.
  - While relaxing, it calls the new `WaveGame.relax(now:)`, which holds the step and page timers so they count from "ready", as they did before. Without it, the 2–4 s tail would have eaten into `stepTimeout` and the new 15 s page timer.
- **`WaveGame.tick`:** checks idle before paging. With 15 s pages, the third page after a word was due on the 45 s idle exactly and flashed for one frame.
- **Terminal panel (game):** status says `counted, relax the exhale` while `engine.isRelaxing`.
- **Simulated user (game):** after a word is picked, it also waits for `!engine.isPending`. A pick now lands at the peak, and without the wait the next word's first breath landed on the tail. Morse keeps its old wait, so `sweep` stays byte-identical.
- **`WaveGame.Timing.refreshAfter`:** 25 → 15 (`.heartRate`), 35 → 22 (`.perSecondHeartRate`), 15 → 10 (`.direct`). `README.md` updated: 15 s from "ready", so start a breath within about 10 s, because heart rate shows it up to about 4.5 s later.
- **Tests:** 136 → 144.
  - New: `reportsABreathAtItsPeak`, `aBreathAtItsPeakCountsOnce`, `twoBreathsThatRunTogetherCountAtTheirPeaks`, `aBumpJustBeforeADeepBreathDoesntStandInForIt` (3 shapes, each fails at 0.75), `sittingUpIsNotABreath` (fails without the 6 s window), `onlyTheGameCountsBreathsAtTheirPeak` (including width), `relaxingAfterABreathHoldsTheStepAndPageTimers`, and `theSentenceEndsInsteadOfFlashingAPageDueAtTheSameMoment`.
  - `aLastingRiseInHeartRateIsNotABreath` now runs in both modes. The page-timer tests moved to 15 s.

**Files touched:** `Sources/BreathCore/Pipeline/BreathEventDetector.swift`, `Pipeline/SensorSample.swift` (`end`/`width` docs), `Engine/BreathTalkEngine.swift`, `Game/WaveGame.swift`, `Sources/BreathScript.swift`, `Sources/breathtalk/Display.swift`, `Tests/BreathCoreTests/DetectorTests.swift`, `GameTests.swift`, `README.md`.

**Results** (`sim --game "[..] [-.]"`, seed vocabulary, "first" = settle → first pick, "second" = first pick → second pick)

| | noise 0 | noise 1 | noise 2 |
|---|---|---|---|
| before: correct · first / second | 10/10 · 14.6 / 19.2 s | 10/10 · 16.7 / 20.7 s | 2/10 · 15.6 / 17.5 s |
| after | 10/10 · 13.5 / 19.3 s | 10/10 · 14.6 / 21.3 s | 2/10 · 14.3 / 17.5 s |

- **30 seeds:** at noise 1, 27/30 correct both before and after; first 15.5 → 13.9 s, second 20.0 → 20.5 s. At noise 1.5, 16/30 both.
- **Once-a-second heart rate (`--signal hr`, 20 seeds):** at noise 0.5, 20/20 both, first 21.4 → 20.3 s. At noise 1, 15/20 both, first 22.1 → 20.8 s.
- **Unchanged:** `climb`, `rise` and `peak` match the old values, and `breathtalk sweep` (Morse) is byte-identical.

**What that means:** every breath and every pick now lands about 2 s sooner after the breath that makes it (the first word is 1–2 s quicker). But **steady-state words per minute didn't change.** The next breath still has to wait for heart rate to come back down, or it merges with the last one, so the time saved moves into "counted, relax the exhale". The 20 s → 14 s estimate below assumed that wait was dead time; it isn't. In real use it should still help, because the next round's words appear during the tail and can be read while relaxing (the sim's 0.8 s reaction doesn't model reading time).

**Tried and dropped:** a "ready" that comes earlier, once the trace falls below k × the high threshold, leaning on the second-peak split. At k = 1.5 or 1.0 it saved about 2 s a word, but noise 1 fell to 9/10. At k = 0.75 (30 seeds) it saved 0.6 s a word, with noise 1.5 at 15/30 against 16/30. Not worth it.

**Gotchas**
- `breath.width` on a peak report runs short (it is measured only as far as the trace had fallen). The engine keeps end reporting when a classifier uses width. The panel's "width" in the log line is that short value in game mode.
- The 6 s confirm window is tuned on synthetic data. On the real band, check that real breaths aren't falling back to end reporting (they'd show as "counted" arriving late, not as wrong picks).
- `measure.sh` (scratchpad, not kept) parsed `[  t s]` timestamps from `--plain`. The loop in "Measure before and after" below still works for accuracy.

## Phase 2: what was built (2026-12-05)
**Done**
- **Game tab:** the wave Canvas is wrapped in `TimelineView(.animation(minimumInterval: 1/30))`. 30 Hz instead of every ProMotion frame, because the tab stays open with the screen awake for long sessions.
- **`BallMotion`** (a reference type in `@State`) eases the drawn ball toward `WaveLayout.ball(...)` with `1 − exp(−12·dt)` per frame (`dt` clamped to 0.1 s). It snaps when `GameModel.roundSerial` changes, which happens on every `.round` event, picks and pages alike.
- **Fading lines:** `GameModel.eliminatedAt: [Int: Date]` is set when a line leaves `remaining`, and cleared when it comes back (the ball went back) or on a new round. A ruled-out line fades over 0.4 s: main stroke opacity 1 → 0.14 and width 3.5 → 2, glow opacity 0.22 → 0, label opacity 1 → 0.3.
- **Relax cue on the phone:** `GameModel.relaxing` mirrors `engine.isRelaxing`, and the header reads "<message> · relax the exhale, then breathe". This came from `/code-review`: with band input, the step message alone invited the next breath too early.
- **Skipped** the optional "picked line grows" effect, which needs a picked state in the model.
- **Terminal:** `PanelDisplay.frame` throttle changed from 0.1 s to 0.05 s. `WaveRows.ballColumn` rounds instead of truncating.

**Files touched:** `Bridge/Sources/GameModel.swift`, `Bridge/Sources/GameView.swift`, `Sources/breathtalk/Display.swift`, `Sources/breathtalk/WaveRows.swift`.

**Verified by**
- **`Bridge/Typecheck/typecheck.sh`:** passes.
- **`xcodegen generate` and `xcodebuild`** for the iPhone 18 Pro simulator, with derived data in the scratchpad: **BUILD SUCCEEDED**.
- **Headless `simctl`:**
  - Booted, installed and launched on the Game tab.
  - Screenshots at about 3 s and 12 s show the lines drawing as before, and the page turning on the new 10 s hold-button timer.
  - A 12 s `recordVideo` was captured. `simctl` can't tap, so ruled-out lines and the glide weren't exercised.
  - The simulator was shut down afterwards.
- **Terminal:** `script -q` capture of `sim --game "[..] [-.]" --speed 15` went from 12 to 21 frames a second of wall time. The stripped frames show the status cycle `breathing in… → counted, relax the exhale → ready`.

**Open**
- **Device check:** Steven should check the glide and fade by eye on a phone with Hold to breathe.
- **Pre-existing, not touched here:** `/code-review` flagged that `LiveSource`'s link-code rate limit is one global `lastCodeCheck`, updated by every hello. A LAN device sending wrong codes about once a second can lock the real phone out, and the Bridge doesn't retry after a refusal. The fix is to rate-limit per peer and retry after a rate-limit refusal. It's worth its own change.

Approved in principle by Steven. Ask before changing anything not listed here. Nothing here costs money.

---

## Phase 1: faster

### Where the time goes today (heart rate from the band, `--game`)
- A word takes about **20 s**: the live link test picked words at 54.1 s and 74.2 s.
- Each breath takes about 8–10 s from the start of the inhale until it counts:
  1. the inhale itself (1.5 s short, 5.5 s long);
  2. the heart-rate rise, which peaks a few seconds after the inhale;
  3. **the detector waiting for heart rate to come back down.** `BreathEventDetector.push` only reports a breath once the filtered trace falls below the *low* threshold. That's 2.5–4.5 s after the peak (from the sim logs, width − rise plus the fall from half height to the low threshold).
- Short vs long is already decidable at the peak. Both classifiers for detected breaths use `inhale = min(climb, 1.5 × rise)`, and climb and rise are both measured up to the peak.

### 1a. Count each breath at its peak (the big win, about 20 s → about 14 s a word)
**File:** `BreathTalk/Sources/BreathCore/Pipeline/BreathEventDetector.swift`.

**Today:** in `push(time:bpm:)`, `candidate` collects points while the value ≥ low. When the value drops below low (or the candidate runs past `maxEventSeconds`), the candidate goes to `measure(_:high:)`, which splits merged breaths at dips (`split`) and builds one `BreathEvent` per peak: start, end, width at half height, rise, climb, and peak in σ.

**Change**
- **Report at the peak.** Report a breath as soon as its peak is confirmed: the candidate has crossed `high`, and the value has since fallen to ≤ `peakConfirmRatio` × the candidate's max (start with 0.75, and make it a `Config` field).
- **Keep the candidate open** after the early report, until the value drops below low as it does today, so the same breath is never reported twice. `isPending` stays true until then, so the game's timers still wait.
- **Second peak:** if the trace rises again inside the same candidate past `high`, after a dip below `splitDipRatio` × the smaller peak (the same rule `split` uses), report it as a new breath when its own peak is confirmed.
- **Width can't be known at the peak** (its right-hand half crossing comes later). Report it as measured so far, and say so in the `BreathEvent.width` doc. Nothing that classifies detected breaths uses width. `SymbolClassifier.heartRate` and `.perSecondHeartRate` use `.inhale`, and only `--feature width` would notice.
- **Make it a switch:** `Config.reportAtPeak` (default `true` if the sweep below holds up, otherwise game-only). `DetectorTests` check width to within ±0.3 s on finished breaths, so either keep those tests on `reportAtPeak = false` or re-baseline them on purpose.

**Cue for the next breath:** once a breath has counted, the panel shows "ready" only when `!engine.isPending`. With early reports, show "counted" as soon as the breath counts.
- In `Display.swift` `gameLines`, show "counted, relax the exhale" while the last breath has counted but the trace is still up.
- Keep the simulated user (`BreathSimulation.perform` in `Sources/BreathCore/Sources/BreathScript.swift`) waiting for `!engine.isPending` before the next breath. Starting the next breath into the tail of the last one would merge them. That's the safe default; try a shorter wait only if the numbers say so.

**Measure before and after.** Use the seed vocabulary for repeatable picks.
```bash
cd BreathTalk && swift build
S=$(mktemp -d)   # empty dir, so --vocab points at a file that doesn't exist (seed vocabulary)
for noise in 0 1 2; do ok=0; for seed in 1 2 3 4 5 6 7 8 9 10; do
  out=$(.build/debug/breathtalk sim --game "[..] [-.]" --seed $seed --noise $noise --plain --speed 0 --vocab $S/none.json | grep '^spoken')
  [ "$out" = 'spoken: "Yes", "help"' ] && ok=$((ok+1)); done; echo "noise $noise: $ok/10"; done
```
- **Baseline:** noise 1 gives 10/10, noise 2 gives 2/10.
- **Time per word:** add `--challenge` and read "s a word" in the panel, or diff the `picked` timestamps in `--plain` output.
- **Morse:** also run `swift run breathtalk sweep` (Morse) before and after. It reports dot/dash separation, which shows whether early reporting hurts classification.
- **Keep it** only if noise 1 stays at 10/10 and the time per word drops.

### 1b. New words after 15 s instead of 25 s
**File:** `BreathTalk/Sources/BreathCore/Game/WaveGame.swift`, `Timing` presets.

| Preset | Today | New |
|---|---|---|
| `.heartRate` | `refreshAfter` 25 | **15** |
| `.perSecondHeartRate` | 35 | **22** |
| `.direct` | 15 | **10** |

- **Why it's safe:** `tick(now:pending:)` never fires while a breath may be forming (`pending`), and the countdown restarts from the last breath (`refreshRemaining` uses `max(dealtAt, lastBreath)`). The user only needs to *start* breathing within the window.
- **Leave alone:** `stepTimeout` (16 / 24 / 10) and `idleAfter` (45).
- **Tests to update** in `BreathTalk/Tests/BreathCoreTests/GameTests.swift`, which hard-code 25 s:
  - `aQuietRoundShowsTheNextPageAndWrapsAround` (ticks at 24.9 / 25 / 50);
  - `settlingHoldsTheTimers` (`refreshRemaining(now: 54) == 1`);
  - `aLongQuietAfterAWordEndsTheSentence`, which relies on paging not landing exactly on the 45 s idle;
  - `wordTimesIncludeEarlierPages`.
- **Docs that quote the numbers:**
  - `BreathTalk/README.md` (Word Waves: "After 25 s (15 s on the spacebar)");
  - `BreathTalk/Bridge/README.md` (Game tab);
  - the doc comments on `Timing`.

---

## Phase 2: smoother

### 2a. iPhone: the ball glides and ruled-out lines fade
**Files:** `BreathTalk/Bridge/Sources/GameView.swift` (the `waves` Canvas and `WaveLayout`) and `GameModel.swift`.

**Today:** `GameModel` refreshes its state on every 50 ms tick and every band sample, and the Canvas redraws from it. The ball jumps to `WaveLayout.ball(...)` each update, and its y snaps when lines drop out (it sits at the mean lane of the lines still live). Lines go dim in a single frame.

**Change**
- **Wrap the Canvas** in `TimelineView(.animation)` so it draws every display frame.
- **Ball:** keep the shown position in a small reference-type `@State` smoother. Each frame, move it toward the target from `WaveLayout.ball` with a critically damped step, `pos += (target - pos) * (1 - exp(-dt * 12))`. Snap without easing when a new round is dealt (the ball goes back to the start).
- **Lines:** record when each line dropped out. Add `eliminatedAt: [Int: Double]` to `GameModel`, set when `remaining` shrinks and cleared on a new round. Draw opacity as `lerp(1, 0.14, min(1, elapsed / 0.4))`, and fade the glow stroke the same way.
- **Optional:** grow the picked line for about 0.3 s before the next round draws. Only if it reads well; picks deal the next round at once, so this needs a short "picked" state in `GameModel`.

**Verify**
- `Bridge/Typecheck/typecheck.sh`. It compiles for **macOS**, so iOS-only APIs need `#if os(iOS)`.
- `cd BreathTalk/Bridge && xcodegen generate && xcodebuild -scheme BreathTalkBridge -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`
- Headless simulator, with no Simulator window:
  ```bash
  xcodebuild … -destination 'platform=iOS Simulator,id=<udid>' -derivedDataPath <scratch>/dd CODE_SIGNING_ALLOWED=NO build
  xcrun simctl boot <udid>
  xcrun simctl install <udid> <app>
  xcrun simctl spawn <udid> defaults write com.syncbio.breathtalk.bridge tab game
  xcrun simctl launch <udid> com.syncbio.breathtalk.bridge
  xcrun simctl io <udid> screenshot <file>
  xcrun simctl shutdown <udid>
  ```
  `simctl` can't tap, so check the motion by eye on a device, or record a short `simctl io recordVideo` while the round turns its page.

### 2b. Terminal: redraw at 20 Hz
**Files:** `BreathTalk/Sources/breathtalk/Display.swift` and `WaveRows.swift`.
- `PanelDisplay.frame` limits redraws to every 0.1 s (`guard Date().timeIntervalSince(lastDraw) >= 0.1`). Make it 0.05.
- `Runner` calls `frame` after every source event. `keys` ticks every 20 ms, so it gets the full rate. `sim` at `--speed 1` emits a tick every 0.2 s of sim time, so the sim stays at about 5 Hz unless its tick spacing is reduced too (`BreathSimulation.step`, `if steps % 2 == 0`). Don't change sim timing for this alone.
- **Optional:** sub-column ball movement in `WaveRows.ballColumn`, by rounding instead of truncating `progress * (width - 1)`. Partial-block characters would be finer, but aren't worth it for a dev tool.
- **Verify:** capture under a pseudo-terminal and look at the frames:
  ```bash
  script -q out.txt .build/debug/breathtalk sim --game "[..] [-.]" --speed 15 --vocab <missing>
  ```
  Split on `\x1b[H` and strip ANSI codes.

---

## Ground rules (from CLAUDE.md and earlier sessions)
- The terminal is **silent by default** for now. `--speak` says the words out loud, and `--mute` is still accepted.
- Keep all existing tests passing: `swift test` in `BreathTalk/` is at 136 now. Add tests for new detector behaviour (an early report happens at the peak, and one breath is never reported twice).
- Commit only when Steven asks, using the `ship` skill (conventional commits).
- Run `/code-review` on the diff before calling it done.
- Update this file at the end of each phase.
