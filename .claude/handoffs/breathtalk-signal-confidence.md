# Handoff — signal confidence, start gate, hold, undo, port check

**Status:** Phase 1 of 1 complete · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/signal-confidence` · `bt/signal-confidence` (from dev `759ee35`; not pushed)
**Next up:** merge into dev after `bt/signal-confidence`'s turn in the order. Then verify on the real band (below).

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Confidence, weak-signal hold, start gate, noisy restart, threshold cap, undo, port check, SNR unknown | ✅ done |

## Phase 1 (2026-12-05)
**Done:** everything in README › Signal checks, plus Undo under "How to breathe it". New logic sits in new files:
- `Signal/BeatCoverage.swift`, `Signal/BreathConfidence.swift`, `Signal/SignalWatch.swift` (start gate and hold, plus the `SignalNotice` texts), `Signal/SNR.swift`;
- `Engine/SignalWarning.swift`, `Engine/UndoGesture.swift`;
- `BreathLink/PortCheck.swift`;
- `breathtalk/SignalOptions.swift`.

**Verified by:**
- `swift test --scratch-path /tmp/bt-signal-confidence-build`: 293 tests pass (dev had 258). `Bridge/Typecheck/typecheck.sh` passes.
- The replay metric script (`.bt-replay-metric.py`), base `759ee35` against this branch, on the same 24 recordings. One new recording, `232900`, appeared during the run.

| | base | branch |
|---|---|---|
| breaths / letters (all recordings) | 129 / 93 | 121 / 81 |
| accuracy replay (`215900`) | 2/20 correct, 4/26 symbols | **3/20, 6/26** |
| sim HI / YES | "hi" / "yes" | "hi" / "yes" |
| simulated accuracy, seeds 7/11/23 | 19/20/19 | 19/20/19 |

Accuracy take, each check toggled (correct trials / symbols matched):

| Settings | Result |
|---|---|
| All checks off, no cap (equals base) | 2 / 4 |
| Only the 6 bpm cap | 5 / 8 |
| Default without the hold | 5 / 8 |
| Default | 3 / 6 |
| Default with the hold at 50% | 3 / 4 |
| Default, cap 5 | 3 / 7 |
| Default, cap 7 | 3 / 6 |
| Default, cap 8 | 4 / 7 |

Per recording, base → branch (counts only):

| Recording | Breaths base → branch | Letters base → branch | σ bpm base → branch | Threshold bpm base → branch |
|---|---|---|---|---|
| 20261205-000749 | 3 → 1 | 1 → 1 | 1.4 → 4.4 | 4.0 → 6.0 |
| 20261205-140730 | 0 → 0 | 0 → 0 | – → – | – → – |
| 20261205-143242 | 0 → 4 | 0 → 2 | 4.3 → 4.3 | 10.9 → 6.0 |
| 20261205-150318 | 1 → 1 | 1 → 1 | 2.6 → 2.6 | 6.5 → 6.0 |
| 20261205-151436 | 8 → 10 | 3 → 2 | 2.4 → 2.0 | 5.9 → 5.0 |
| 20261205-170825 | 4 → 2 | 3 → 2 | 1.0 → 1.0 | 4.0 → 4.0 |
| 20261205-171101 | 1 → 1 | 1 → 1 | 3.6 → 3.6 | 9.0 → 6.0 |
| 20261205-171456 | 0 → 0 | 0 → 0 | 2.1 → 2.1 | 5.1 → 5.1 |
| 20261205-171621 | 0 → 0 | 0 → 0 | – → – | – → – |
| 20261205-171736 | 5 → 1 | 3 → 1 | 0.8 → 8.1 | 4.0 → 6.0 |
| 20261205-171930 | 4 → 4 | 2 → 1 | 5.4 → 3.2 | 13.5 → 6.0 |
| 20261205-174719 | 2 → 2 | 2 → 2 | 1.6 → 0.9 | 4.0 → 4.0 |
| 20261205-184200 | 0 → 0 | 0 → 0 | – → – | – → – |
| 20261205-192610 | 0 → 0 | 0 → 0 | 5.8 → 4.3 | 14.4 → 6.0 |
| 20261205-194429 | 3 → 4 | 3 → 4 | 1.7 → 0.5 | 4.2 → 4.0 |
| 20261205-195420 | 78 → 58 | 55 → 46 | 1.5 → 3.7 | 4.0 → 6.0 |
| 20261205-213133 | 0 → 0 | 0 → 0 | 2.6 → 1.1 | 6.5 → 4.0 |
| 20261205-213302 | 3 → 3 | 3 → 3 | 2.0 → 2.0 | 5.0 → 5.0 |
| 20261205-214111 | 0 → 0 | 0 → 0 | – → – | – → – |
| 20261205-214858 | 3 → 13 | 3 → 3 | 6.8 → 0.5 | 17.0 → 4.0 |
| 20261205-215900 | 10 → 12 | 9 → 8 | 3.9 → 4.1 | 9.8 → 6.0 |
| 20261205-221459 | 1 → 4 | 1 → 3 | 6.1 → 3.3 | 15.1 → 6.0 |
| 20261205-221922 | 0 → 0 | 0 → 0 | – → – | – → – |
| 20261205-232900 | 3 → 1 | 3 → 1 | 5.0 → 0.9 | 12.6 → 4.0 |

**Decisions:**
- **Threshold cap 6 bpm.**
  - Cap 8 scored one more trial, but 7–8 still misses the 3–8 bpm swings the cap is for.
  - Cap 5 added 6 breaths to `143242`; cap 6 adds 4 (2 letters). We have no ground truth for whether `143242` had deliberate breaths.
- **Hold weak mark 40%, not 50%.**
  - At 50% the accuracy take ties the symbol bar (4/26). Beat coverage on the accuracy take had a 63% median over 10 s and was under 50% over 20 s a quarter of the time.
  - While holding, a breath with confidence ≥ 0.5 still counts. Holding every breath cost 3 of 5 correct trials.
- **Start gate bounded to the first 30 s after the first beat; once open, it closes again only under 50%.**
  - With one 70% threshold both ways it flapped, because coverage hovers around 70%. Unbounded, the accuracy take didn't settle until 480 s; its trials start at 46 s.
- **A grid gap pauses the settle's σ collection for 5 s and doesn't lengthen the settle.**
  - Restarting the settle, or making the time up, never let `215900` finish: bbi stops for 6–12 s about every 20 s, and the source flips to hr.
- **SNR 255 clears the last reading.**
  - Ignoring it left an older low reading in charge and changed detection.
- **Undo.**
  - A 9 s hold on timed input.
  - On the band in Morse, the `----` UNDO command, which the original plan already reserved.
  - No single-breath undo on the band. Heart rate saturates at about 7 s, so length doesn't separate. Height doesn't either: with σ 0.5 (threshold at the 4 bpm floor) Steven's ordinary dashes rose about 5× the threshold, the same as simulated deep inhales.
  - `UndoGesture.depthFactor` keeps the height rule, off by default.

**Gotchas:**
- **Beat coverage counts only the active source.** A bbi→hr switch (the selector holds 5 s) shows as a gap.
- **Coverage windows end 1.5 s back** (`deliveryLag`), for live delivery lag.
- **An undo breath prints no breath line.** Any analysis of breath lines must use `--no-undo`, or it misses exactly the deep breaths. That bit the first undo calibration.
- **The start gate often lands the settle later.** On the Dec 5 loose-band recordings that sometimes gives a worse σ (`195420`: 1.5 → 3.7, 78 → 58 breaths; `171730`: 0.8 → 8.1). `--no-start-gate` gives 142 breaths in total and the same accuracy score (3/6).

**Open / blocked:**
- **Verify on the real band.**
- **Consider `allowLocalEndpointReuse = false` in `BridgeServer`.** The pre-check covers it for now.
- **Band undo in the wave game.** There is none: the game on the band has no undo except waiting for the ball to go back.

**Hand check on the real band:**
1. Snug band, `swift run breathtalk live --web`. Settling starts within a few seconds, with no "adjust the band" line. The noise level is set about 30 s in, and the threshold is 6 bpm or less.
2. Loosen the band during settling. You should see "adjust the band: waiting for steady beats", and the web settle banner says the same. Re-snug: "beats steady… warming up".
3. After settling, slide the band off for 15 s. You should see "weak signal, adjust the band" (panel signal row red, web red banner, phone red line); the game words stop paging. Put it back: "signal back… reading breaths again".
4. The breath lines end in `confidence 0.xx`. Snug should read 0.8–1.0; loose, low.
5. Morse: spell `HE`, then breathe `----`. You should see "command UNDO" and "undo: removed letter E".
6. Phone game on Hold: once started, hold 10 s. "Undone: the ball went back…" or "Undone: removed…".
7. Start a second `breathtalk live` while one runs. It refuses, naming the first one's pid.
