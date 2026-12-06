# Handoff: fused breath signal (`--signal fused`)

**Status:** Phase 1 of 1 complete · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/fusion` · `bt/fusion` (not pushed)
**Next up:** Steven decides whether to merge it as a default-off flag. On the band, try `live --signal fused` with the band loose and compare the accuracy test.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | RespiratoryFusion, pipeline wiring, sim PPG modulation, CLI flag/env, pace-report row, evaluation | ✅ done |

## Phase 1 — build and evaluate (2026-12-05)
**Done:** `RespiratoryFusion` (+ `RespiratoryChannel`, `PPGBaselineTracker`) fuses heart rate, PPG beat rate, pulse size and PPG baseline, quality-weighted. `BreathPipeline` uses it when `Config.fusion` is set: `--signal fused`, or `BREATHTALK_SIGNAL=fused`. With fusion on, PPG beats keep the quality gate fresh. The `fused` default is heart rate alone; `BREATHTALK_FUSION_CHANNELS=all|ppgrate,pulse,baseline` turns PPG channels on. Sim can put breathing on the PPG (`SyntheticPhysiology.Config.addBreathingPPG()`). `pace-report` has a `fused` row and an `rr` sanity line.
**Files touched:** `Sources/BreathCore/Pipeline/{RespiratoryFusion,RespiratoryChannel,BreathPipeline}.swift`, `Signal/PPGBaselineTracker.swift`, `Pace/{FusedSignal,PaceReport}.swift`, `Engine/BreathTalkEngine.swift` (1 field), `Sources/{SyntheticHeartRate,SyntheticPhysiology,BreathScript}.swift`, `breathtalk/{BreathTalkCLI,Accuracy,Demo,Pace}.swift`, `Tests/BreathCoreTests/{FusionTests,PaceTests}.swift`, `README.md`.
**Verified by:** `swift test` (272 pass); `Bridge/Typecheck/typecheck.sh`; replay metric flag off = `/tmp/bt-baseline.json` exactly; flag on 3/20 correct, 6/26 symbols, sim unchanged (README table).
**Decisions:**
- PPG channels are off in `fused`. On the pace runs no PPG channel followed the cues (|r| ≤ 0.30), so they earned about 2% weight. On the accuracy recording, adding any PPG channel dropped it to 0–1/20 and added 80–190 false breaths. "Carry gaps only" (PPG used only while heart rate is missing) was tried and didn't help either (0–2/20), so it was not kept.
- The window is 40 s and `minCorrelation` 0.3, because over 20 s a 1 Hz pulse smoothed at 0.35 Hz reaches chance |r| of about 0.27 (a noise channel scored r 0.44 in a test).
- `fused` is not a `HeartSignal` case: that switch is exhaustive in shared files.
- `rr` is not a `SensorSample` case, for the same reason. It's read from the records in `pace-report` only.
**Gotchas:**
- A channel that starts first used to make the output run ahead and drop every later heart-rate point. Fixed: a late point still marks its channel live, and nothing goes out before heart rate's first point. There's a test for it.
- In the default path, the `.hr` branch skips `detect()` entirely while the gate is bad, so fusion's gate change does change σ slightly on some sessions. That's expected, not a passthrough bug.
- Swift dictionary order is random per process, so fusion iterates `Channel.allCases` to keep its float sums deterministic.
**Open / blocked:** the gain rests on one 20-trial recording. It needs a second accuracy take with `--signal fused` on the real band. The sim's PPG modulation sizes are assumptions.
