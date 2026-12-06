# Handoff: cut the Word Waves ball's lag (pace take + the ball leads on the rise)

**Status:** Phase 1 of 4 complete, plus band diagnostics · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/dev` (a worktree of SyncBio) · `dev`, uncommitted
**Next up:** Ask Steven which to start (he hadn't picked when the session ended):
  (a) the phone-mic pace test (recommended), (b) the two detector fixes, or (c) both.
**Plan:** `~/.claude/plans/1-make-it-run-cheeky-newell.md`

## Where things stand (read this first)
The band can't drive the game, continuously or as Morse. Evidence, all from 2026-12-05 (details in the sections below):
- **Pace retake** (cues followed): no signal follows the breath; the best is `hr` at r 0.31 against a 0.6 bar. PPG
  baseline (option 2) is dead.
- **Morse accuracy, live:** 15% (3/20), 17 breaths missed.
- **Detector replay sweep:** at best 7/20 (35%), with settings tuned on the same run. The walls are finding breaths and
  telling dots from dashes.
- **Tighter band:** beat coverage rose 36% → 63%. The retake was aborted: a noisy 40 s settle froze σ at 6.1, giving a
  15 bpm threshold, so the cue stuck on yellow "forming".

**Recommended direction (Steven agreed it's worth testing):** the phone mic moves the ball; the band becomes the
calm/HRV scorecard and confirms real deep breaths. Whether the band stays at all is Steven's product call ("band
showcase" vs "breathing app"), and he hasn't answered.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Pace take + ball-lead code written | ✅ retake confirmed stop; code builds, untested |
| 2 | Ball lead (`ballLeadSeconds`): tests, replay sweep, tune | ⏸ parked. It leads on the `hr` slope, which barely tracks the breath |
| 3 | Mic pace test: Bridge streams a mic loudness signal, `pace-report` gets a row, Steven does one take breathing audibly. Pass = r ≥ 0.6, lag ≤ 1.5 s | 🔜 next (recommended) |
| 4 | Detector fixes that helped in the replay: σ not frozen from the settle (re-estimate between breaths, cap it, warn on a noisy settle), and `reportAtPeak` on for Morse. Later maybe calibrating on 3–4 prompted breaths | ⏳ optional, small |

### Phase 3 starting notes (not yet explored)
- Bridge app: `BreathTalk/Bridge/Sources/` (iOS; typecheck with `bash Bridge/Typecheck/typecheck.sh`). It needs
  AVAudioEngine and a mic permission (`NSMicrophoneUsageDescription`). Send a ~10–20 Hz loudness envelope as a new
  `BridgeMessage` type.
- Mac side: `BreathLink/BridgeMessage.swift` + `LiveSession.swift` (the parsing), `BreathCore/Pace/BreathSignals.swift`
  + `PaceReport.swift` (add the mic as a signal row).
- Steven rebuilds the Bridge app on the iPhone himself after the change.
- If the mic fails, try the phone on the chest (accelerometer) in the same test, with `pace --speak` since he can't see
  the screen.

### Running live tests with Steven
He runs them in his own Terminal (they need the full-screen panel; don't tell him to use `! …`):
`cd /Users/stevenortega/SyncBio-worktrees/dev/BreathTalk && .build/debug/breathtalk pace` (or
`accuracy --name steven`). The Bridge app re-links within ~1 s. Tell him: arm still, the band snug, and for `accuracy`,
no moving or talking during the first 40 s (the settle). If `noise σ` is above ~4.5, press `q` and restart.

## Why
On the band, the ball trails the breath by about 4.5–6.5 s. Where that comes from:

| Source | Lag |
|---|---|
| Heart rate takes time to climb past the detector's threshold | 2–4 s |
| Beats reach the Mac late | 1–1.5 s |
| `traceDelay` (1.75 s, only ~0.5 s past the late beats) | ~0.5 s |
| 0.35 Hz low-pass in `BreathEventDetector` | ~0.6 s |
| Phone `BallMotion` spring | 0.25 s |

**Key research finding:** Saul & Berger's transfer-function study found that heart rate starts rising at the
**start** of the inhale (in phase above 0.15 Hz, and slightly ahead below it). So most of the 2–4 s is the detector
waiting for the level to cross its threshold, not the body. The ball can move sooner by following the rise rate.

**Options researched** (Steven picked 1 now, the pace take to decide 2):
1. The ball leads on the rise (heart-rate slope). **Being built.**
2. PPG baseline instead of heart rate (breathing changes chest pressure, which shifts blood flow to the wrist).
   `breathtalk pace` measures whether it follows fast enough.
3. Phone mic (Breeze, ETH: ~120 ms detection, 75% accurate).
4. Phone resting on the chest (accelerometer).
5. AirPods head motion: rejected (a developer who tried it rated it very poor).

Also: a hybrid where the phone moves the ball and the band confirms, or a design where the game leads with a pacer.

## Phase 1 (2026-12-05)
**Pace take:**
- Stopped the `breathtalk live --plain` (pid 89023) that held :7468, with Steven's OK. Its recording
  `sessions/live-20261205-195420.ndjson` is intact.
- Wrapper `/private/tmp/claude-501/-Users-stevenortega-SyncBio-worktrees-dev/a500faf9-f918-4e5d-b1f4-32f53b88531f/scratchpad/pace-run.sh`
  (it may get cleaned up; it's simple):
  - Slacks Steven a start notice;
  - runs `.build/debug/breathtalk pace --plain > pace.log`, **muted**: Steven asked for no voice, and follows with
    `tail -f pace.log`;
  - Slacks the report (from `session recorded to` on) when it ends.
- The first spoken run was stopped at about 80 s when Steven asked for mute. Its partial report may have reached
  Slack; ignore it. The muted rerun started right away: the phone re-links within ~1 s, so the cues begin almost
  immediately.
- **Pace verdict: stop.** No band signal followed the breath. Recording: `BreathTalk/sessions/live-20261205-213302.ndjson`
  (38 cues, 194 s paced; rescore with `breathtalk pace-report <file>`).

  | signal | data | follows (r) | lag |
  |---|---|---|---|
  | beats | 40% | +0.27 | 1.1 s |
  | ppg beats | 65% | +0.30 | 0.5 s |
  | hr | 98% | −0.08 | 5.0 s |
  | ppg baseline | 98% | +0.01 | 0.0 s |
  | ppg pulse size | 60% | −0.20 | 1.4 s |

  **Caveats:** it's unconfirmed that Steven followed the cues the whole time. He was told mid-run that it had started,
  and muted cues only showed in a log. Beats covered just 40%. Ask him, and consider one more take with the cues
  visible on screen.
  - **If it holds,** option 2 (PPG baseline) is out, and phone sensors (mic / chest) become the way to get under a
    second.
  - **ppg beats** came closest (r 0.30, lag 0.5 s), a hint that heart rate from the raw PPG beats the band's own `hr`
    stream (5 s lag).

**Ball-lead code** (`BreathTalk/Sources/BreathCore/Engine/BreathTalkEngine.swift`, builds, **untested**):
- `Config.ballLeadSeconds` (defaults to `BreathTalkEngine.ballLead` = 1.5, marked `TUNE`); 0 draws the level alone.
- `traceSlope`: a least-squares slope (bpm/s) over the trace points in the 1 s (`slopeWindow`) before the shown time
  (`now - traceDelay`). Only points that have arrived; nil with fewer than 3.
- `ball.height = ballHeight((traceShown + ballLeadSeconds · max(0, slope)) / threshold)`. It leads **only while
  rising**: leading on the fall is what overshot in the earlier extrapolation attempt (`breathtalk-wave-game-speed.md`).
- `forming`, detection, `isDeep`, timers, and `startDepth` are unchanged (`startDepth` still uses the level only).

## Retake (2026-12-05, 21:48)
The first take didn't count: Steven wasn't following the cues (he couldn't see them). He reran it himself in a Terminal
with the full-screen panel (`.build/debug/breathtalk pace`, muted by default) and followed the cues.
Recording: `BreathTalk/sessions/live-20261205-214858.ndjson` (38 cues, 194 s paced). **Verdict: stop, confirmed.**

| signal | data | follows (r) | lag | hold | half |
|---|---|---|---|---|---|
| beats | 65% | −0.35 | 4.3 s | −192% | −12% |
| ppg beats | 97% | +0.23 | 0.0 s | – | – |
| hr | 99% | +0.31 | 0.0 s | 206% | −110% |
| ppg baseline | 100% | −0.13 | 2.2 s | – | – |
| ppg pulse size | 100% | −0.25 | 5.0 s | – | – |
| beats + hr | 65% | +0.24 | 3.4 s | – | – |

Bars (`PaceReport`): `goodR` 0.6, `stopR` 0.4, `fastLag` 1.5 s. Nothing reaches even "weak". Data coverage was good this
time, so it's not missing data. Option 2 (PPG baseline) is out. Getting under a second needs phone sensors (mic / chest).
**Ball lead caveat:** `hr` tracks the breath at only r 0.31 and its holds read erratically, so leading on its slope may
mostly speed up noise. The replay sweep's "above 1.0 with no breath forming" number decides whether it's worth keeping.

## Morse accuracy test (2026-12-05, 21:59)
Is the band good enough for discrete Morse (lag doesn't matter there)? `breathtalk accuracy --name steven`, live:
**15% (3/20)**, 17 breaths missed. Result `BreathTalk/sessions/accuracy/steven-20261205-221149.json`, recording
`sessions/live-20261205-215900.ndjson`.
- The first 6 targets got 6 breaths (3 right). After ~210 s, almost nothing was detected, even on targets where `hr`
  rose 10–16 bpm (#7, #11, #13, #17).
- Beats (`bbi`) covered only 36% (gaps up to 32 s), so auto flipped bbi↔hr 40+ times.
- **Not the switching:** replaying with the source fixed gives auto 2/20, bbi 4/20, hr 3/20, ppg 4/20 (scorer:
  replay `--signal X --plain --speed 0`, breaths matched to the trial window). The deep-breath swing is about the size of
  the background wander (σ 3.9 bpm, threshold 9.8; the `hr` baseline drifted 62–85 bpm between trials).
- Levers left on the band: fit (beats missing 64% of the time is the main symptom) and bigger, slower breaths. The phone
  mic is the stronger path.

## Detector replay sweep (2026-12-05)
The live Morse run (`live-20261205-215900`) replayed through detector variants, scored against its 20 targets. Probe:
scratchpad `ZZReplayProbe.swift` (moved out of Tests; drop it back into `Tests/BreathCoreTests/` and run
`REPLAY_PROBE=1 swift test --filter ZZReplayProbe`). Settings tuned on the same run, so these numbers are a ceiling.
- As shipped: 2/20 exact (the replay doesn't reproduce the live 3/20 exactly).
- **Best:** beats only, fixed σ 3.0–3.9 (threshold 7.5–9.8), reportAtPeak: **7/20 exact**. Auto with σ 2.0 + reportAtPeak:
  6/20 exact, 11/20 right breath count, a breath seen on 16/20 targets.
- A lower threshold finds more breaths but adds false ones. PPG beats alone are worse (30–46 extra breaths), so filling
  gaps with PPG beats won't fix it. Baseline 15/60 s makes no real difference.
- **Two walls:** finding breaths (≤ 16–18/20 even at the best threshold) and telling dots from dashes (about half the
  right-count targets come out with the wrong symbol).
- **Conclusion:** a calibrated, unfrozen threshold roughly doubles the score (15% → ~30–35% at best). That's still not
  playable. Steven's tighter fit raised beat coverage 36% → 63% (`live-20261205-221459`, aborted when a noisy settle
  set σ 6.1).

## Phase 2 to-do
1. **Tests** in `Tests/BreathCoreTests/GameTests.swift`, next to `theBallGoesUpOnTheInhaleAndDownOnTheExhale`:
   - `theBallRisesSoonerWhileHeartRateClimbs`: rising ramp, lead > lead-0 height.
   - `theBallFallsWithoutLeadOnTheExhale`: falling ramp, same as lead 0.
   - The existing glide test (`step < 0.05`) must still pass.
2. **Replay probe** (a throwaway test, delete after). Replay `sessions/live-20261205-195420.ndjson` through a band game
   engine (`Config()` with `mode = .game`, like `GameModel.config(input:)`), pressing `start()`, at 50 ms ticks. Sweep
   `ballLeadSeconds` ∈ {0, 0.75, 1.5, 2.25} and measure:
   - how much earlier the ball reaches 0.5 before each counted breath's peak;
   - the 99th-percentile height step per tick;
   - the share of time above 1.0 with no breath forming.

   Pick the largest lead that stays smooth, then put the numbers in the `ballLead` doc comment.
3. `swift test` in `BreathTalk/` and `bash Bridge/Typecheck/typecheck.sh`. Then Steven rebuilds the Bridge app on the
   iPhone.

## Gotchas
- **Another session's uncommitted work is in the same files:** a start-depth guide (`BreathTalkEngine.startDepth`,
  `GameModel.startDepth/settling/startedAt/missedStartAt/goPressed`) plus changes to `GameView.swift`, `GameTests.swift`
  and `breathtalk-start-gate.md`. Don't revert it, and don't commit it without asking Steven.
- **Don't rebuild while `breathtalk pace`/`live` runs from `.build/debug`.** It survived one rebuild, but relinking a
  running binary is risky. Another SwiftPM may also hold `.build` (seen: "Another instance of SwiftPM").
- A running `breathtalk live` holds :7468. Stop it (with Steven's OK) before `pace`.
- No commit yet; Steven hasn't asked.
