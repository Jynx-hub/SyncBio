# Handoff: steer the Word Waves ball live with your breathing (band only)

**Status:** Phase 1 of 3 built; waiting for Steven's recording · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio` · `breathtalk` (uncommitted, on top of the earlier uncommitted ball work and start cue)
**Next up:** Steven records 1–2 takes with `breathtalk pace`, then the gate decides what Phase 2 builds on.
**Plan:** `~/.claude/plans/atomic-whistling-otter.md`

## Why
On the band, Steven found:
- the ball doesn't match his breathing;
- he dislikes waiting between breaths ("relax the exhale");
- the ball doesn't follow easily.

The cause is the signal. Breaths are counted from the heart-rate response, which lags 2–4 s, needs recovery between breaths, and is patchy on this band: session 174719 had 115 beats in 13 min. No accuracy has ever been measured on real band data; every number is from the simulator.

**Steven's answers (2026-12-05):**
- band only;
- steer the ball live, **ride and land** (the lane the ball ends in is the word);
- 4 lanes;
- the ride starts on a deliberate breath, so resting does nothing;
- about 20 s of calibration, replacing the 30 s settle;
- **replace** the 2-breath pattern game;
- **measure first**.

**What the SDK offers:**
- No live accelerometer or breathing waveform. The IMU and multi-channel PPG come only as offline CSVs through `getDevicePackets`.
- The V2 band has no ECG.
- Live candidates: `bbi`, `hr`, and `ppg` (12.5 Hz, zero-mean).

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | **Measure:** `breathtalk pace` + `pace-report` score each band signal against breathing cues | 🔜 built and tested; needs Steven's take |
| 2 | **Steering game in BreathCore:** `BreathLevel`, 20 s calibration, ride-and-land `WaveGame`, terminal, sim | ⏳ after the gate |
| 3 | **Phone Game tab:** lanes, ride progress, calibration cues, hold-to-steer, device check | ⏳ |

## Phase 1: measure (2026-12-05)
**Built**
- **`breathtalk pace`** (`Sources/breathtalk/Pace.swift`): uses live's link options and always records.
  - **Start:** 2 s after the band's first sample reaches the Mac, the band gets `cueStart` and the cues begin.
  - **Schedule** (`PaceSchedule.standard`, 224 s):
    - 30 s rest;
    - 6 × (in 4, out 4);
    - 4 × (in 6, out 6);
    - 2 × (in 4, hold 8, out 4, rest 8);
    - 2 × (in halfway 3, hold 6, out 3, rest 8);
    - 10 s rest.
  - **Recording:** each cue is written as `event pace <kind> <seconds> <depth>` through `LiveSource.mark(_:)`, and `event pace.end` at the end.
  - **Panel:** the cue in spaced capitals, a bar running out, the next cue, and the phone's line. `--plain` prints a line per cue, and `--speak` says "in / out / hold / relax".
  - **After the run:** it scores the recording right away. A run stopped with q is still scored.
- **`breathtalk pace-report <file> [--csv FILE]`:** scores a recording again, and optionally writes every conditioned signal next to the cue volume for plotting.
- **BreathCore `Pace/`:**
  - **`PaceSchedule` / `PaceCue` / `PaceTimeline`:** the cues, and the lung volume they ask for (a ramp on in and out, flat on hold and rest).
  - **`BreathSignals`:** five candidates on a 10 Hz grid:
    - beats (`bbi` → `BBICleaner` → `BeatResampler`);
    - ppg beats (`PPGBeatDetector` → the same);
    - `hr` (`HRCleaner` → `BeatResampler`);
    - ppg baseline (low-pass 0.5 Hz, no high-pass);
    - ppg pulse size (a new `PPGBeatDetector.Beat.amplitude`).

    Each then gets a causal 30 s running median taken off, then a 0.5 Hz low-pass (`condition`).
  - **`PaceFit`:**
    - **Method:** the cue volume goes through the same `condition`, then it finds the lag (0–5 s) with the best |r|.
    - **`r`, `lag`, `gain`, `offset`:** from a least-squares line at that lag.
    - **`holdKept`:** the level over the second half of full holds, as a share of what a perfect follower reads there.
    - **`halfReads`:** the same over half holds, times 0.5.
  - **`PaceReport`:** the rows, the best averaged pair (both |r| ≥ 0.3), and a `decision`:
    - `endPosition`: |r| ≥ 0.6, lag ≤ 1.5 s, hold kept ≥ 60%;
    - `latePeak`: the same, but the hold isn't kept;
    - `borderline`: |r| ≥ 0.4;
    - `stop`: below that.
- **BreathLink:**
  - `SessionLog.paceTimeline(records)`;
  - `replay` and `demo` show pace notes as "cue: …" instead of "phone: event pace …".

**Verified**
- **`swift test`:** 236 pass (12 new in `PaceTests`):
  - a known lag and gain come back exact;
  - a flipped signal reads;
  - noise lowers r;
  - sparse data gives no fit;
  - synthetic PPG baseline, PPG pulse size and beats are each found by their own kind;
  - decision rules;
  - cues read back from a recording.
- **Error paths:** `pace-report` on a session with no cues, and `pace --no-record`.
- **Dry run** (twice, about 4 min each): `pace --local --port 7568` with `fake-bridge "{PAUSE 245}" --streams bbi,hr,snr,ppg`. The second ran under `script` to capture the panel.
  - All 38 cues landed in the recording, and all five signals had 99–100% data.
  - The fake phone ignores the cues, so every row read "doesn't follow" (|r| ≤ 0.14) and the verdict was **stop**, as it should be.
  - The panel showed the waiting screen, the cue in spaced capitals with its bar, the next cue, step N of 38, and the log.
  - The report printed on its own at the end.
- **Bugs the dry runs caught:**
  - The report didn't print, because stopping the source drops its recorder and with it `recordingURL`. It is now read while the run is on.
  - Hold and half read 400–2000% on a fit that barely matched. They now show "–" when |r| < 0.3.

**Decisions**
- **Same processing for the cues as for the signals:** without it, the running median eats the slow on/off envelope of the breathing blocks. That held clean synthetic beats to r = 0.79, and a 0.05 Hz high-pass on the PPG baseline drained every 8 s hold. With it, the lag is the signal's own plus Steven's reaction to each cue.
- **Mac-side run:** the phone's Game tab doesn't record sessions, and the Mac's `live` recorder already captures every stream with arrival times.

**Gotcha:** a `breathtalk live` already running holds port 7468. Quit it before `pace`, or the phone links to the wrong one.

**Open:** Steven's take. Then fill in the gate result here, and Phase 2's design follows the decision.

**Keep for Phase 2 (2026-12-05):** Word Waves now takes AI reply rounds (`WaveGame.dealReplies`/`resolveReply`, `BreathTalkEngine.dealReplies`/`resolveReply`, phone `GameModel.reply`). The ride-and-land rewrite must keep that API. A reply round is 4 lanes whose landing has to equal the server's 2-symbol code, so the server still gets one `.`/`-` per breath. See `breathtalk-replies-game.md`.
