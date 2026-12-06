# Handoff: per-user breathing profile (`--profile`)

**Status:** built, not yet merged · **Last updated:** 2026-12-05
**Repo / branch:** `SyncBio-worktrees/profile` · `bt/profile` (from dev `759ee35`; not pushed)
**Next up:** merge into dev after signal-confidence, breath-select and fusion, then try it on the real band (steps below).

## What it does
A run can start from a person's saved noise level (σ), breath size and dot/dash timing instead of 30 clean seconds:
- **Breaths count after 10 s.** The settle keeps measuring and refines σ to within 0.5–1.5× the saved value.
- **Caps keep a bad profile from hurting a run.** A saved σ is used up to 3 bpm. The threshold is capped at 0.6× the breath size, within 4–8 bpm.
- **It saves only after a clean warm-up:** measured σ ≤ 3.0 bpm, and ≥ 50% of samples over the stretch it was measured on. Each update is blended half and half with what was saved.
- **Without `--profile`, the output is byte-identical to today** (metric below).

## Where the code is
- **Core:**
  - `Sources/BreathCore/Profile/UserProfile.swift`: the model, `ProfileCaps` and `apply`.
  - `ProfileStore.swift`: the JSON store at `~/Library/Application Support/BreathTalk/profiles/<name>.json`.
  - `ProfileLearner.swift`: the clean-warm-up check, blending, and the labelled-cutoff rules.
- **Detector** (`Pipeline/BreathEventDetector.swift`):
  - `Config.prior`, `priorRange` and `maxThresholdBpm`.
  - `measuredSigma`, `settleCoverage` and `effectiveSettleSeconds`.
  - The prior gate at the top of `push()` (settle runs while `sigma == nil || (prior != nil && measuredSigma == nil)`), and the prior and clamp inside `settle()`.
- **CLI:**
  - `Sources/breathtalk/ProfileCommand.swift`: `ProfileRun`, `ProfileTap` and `breathtalk profile list|show|reset|learn`.
  - Hooks: about 5 lines in `BreathTalkCLI.play()` plus one dispatch line, about 7 lines in `Accuracy.swift`, and 2 flags in `Options.swift`.
- **Bridge:** `Bridge/Sources/PhoneProfile.swift` (the profile "phone"; it only refreshes σ; opt-in via the `UserDefaults` bool `usePhoneProfile`, off by default) and `GameModel.useProfile` / `forgetProfile()` / `fromLastTime`, plus a toggle, a "Forget last time" button and the "settling (from last time)" headline in `GameView.swift`. Countdowns use `effectiveSettleSeconds` in `Display.swift`, `LiveViewModel.swift` and `GameModel.swift`.

## Decisions (changed from the plan, from the recordings)
- **The clean warm-up is σ ≤ 3.0 bpm and coverage ≥ 50%, not the plan's 4.0 and 70%.**
  - On the Dec 5 recordings, clean settles measured 1.5, 1.7, 2.0 and 2.6 bpm; noisy ones 3.9, 5.8, 6.1 and 6.8.
  - The cleanest settle (19:54) read 55% coverage, because auto flips hr ↔ bbi during the settle.
- **Coverage counts only the stretch σ was measured on.** Auto starts on `hr` and switches, which otherwise read as gaps (21:59 had fewer than 20 samples in 10–30 s).
- **The entry kind comes from the source active when the settle ends,** not at the end of the run. Every clean recording settled on `hr`, so profiles learned from them are `hr` entries, and auto falls back to them.
- **The refinement line says "noise level refined", never "noise level set",** so the metric script's parse is unchanged.
  - With a profile, the "noise level set" line prints the prior σ at about 10 s.
  - The metric's per-session `sigma` column therefore shows the prior on profile runs.
- **The phone saves σ only,** not breath size or timing.
- **The phone's profile is opt-in, off by default** (review blocker: it changed the demo app's default). The menu toggle **Band starts from last time** turns it on; changing it, or **Forget last time**, starts the band's settle over on a fresh pipeline. With it off, the Bridge behaves as on dev: nothing is read or written, the ring says "settling" for the full 30 s.
- **With a profile in use** the headline reads "The band is settling (from last time)" and the ring's label is "from last time".

## Replay counts (read-only; the profile comes from a different recording than the one replayed)
| Recording | No profile | Profile from 19:54 (σ 1.5, breath 7.5) | Profile from 21:33 (σ 2.0, no size) |
|---|---|---|---|
| 22:14 (noisy settle) | σ 6.1, thr 15.1, 1 breath, 1 letter | thr 4.0→4.5, 12 breaths (5·/7–), 1 letter | thr 5.0→7.4, 12 breaths (6·/6–), 3 letters |
| 21:59 accuracy, scored | 2/20 correct, 4/26 symbols | 2/20, 10/26 symbols | **4/20**, 7/26 symbols |
| All 23 sessions | 126 breaths, 90 letters | 191 breaths, 98 letters | 171 breaths, 108 letters |

Sim with a profile built from `sim HI`:
- `sim HI` and `sim YES` decode.
- `accuracy sim` seeds 7, 11 and 23 score 19, 20 and 19 (unchanged).
- σ is set at 15.2 s instead of 34.8 s.

## Gotchas
- **Counting from 10 s has a price.** A fidget during 10–30 s now reads as breaths, where before it raised σ. For example, 14:32 gets 7 dots with the 19:54 profile, and 19:26 gets 3; neither has ground truth. The unit test `aProfileFindsBreathsANoisySettleHides` states this.
- **The trace changes during the settle.** With a prior, detection runs while settling, and the baseline doesn't learn during candidates. So the measured σ can differ from a no-prior run (21:59: 3.9 → 3.1).
- **`accuracy` has no ProfileTap.** It learns from labelled trials at the end and prints no refinement line. Its kind comes from the source at the end of the run.

## Merge notes (re-apply by hand if a conflict hits)
- **`BreathEventDetector`:**
  - The prior goes where σ is first set (the first settle sample after `settleSkipSeconds`).
  - The clamp goes where the settle ends.
  - The cap goes in `thresholdHigh`.
  - `settleProgress` divides by `effectiveSettleSeconds`.
- **`BreathTalkCLI.play()`:**
  - `var config = config` and the `ProfileRun` lines go before `checkAllUsed`.
  - The `ProfileTap` wrap goes after the web tee.
  - `print(profile.finish(...))` goes after the vocabulary save check.
