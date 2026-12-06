# HANDOFF — BreathTalk demo polish + 50 simulated-band E2E runs

**Goal (/goal, Steven):** all 4 tabs reworked in a Claude Design project built from the Figma DS (new DS look — decided) and rebuilt in SwiftUI; typecheck + `swift test` green; 50 simulated-band XCUITest runs (live AI, gpt-5.4-mini) at ≥90% pass with a report; committed + pushed to `origin/demo`; then a line containing only DONE at the end of this file (only when ALL of that is true).

**Status:** Phases 1–3 done + pushed · Phase 4 batch 1 **finished 43/50 (86%) — below 90%**, root-caused, report committed · **BLOCKED on Steven** (fix choice + paid re-run) · **Last updated:** 2026-12-06 ~10:10 CST
**Repo / branch:** `~/SyncBio-worktrees/demo` (a worktree) · `demo` → `origin/demo` (github.com/Jynx-hub/SyncBio)
**Plan:** `~/.claude/plans/delegated-doodling-scroll.md` (approved, synced to KroweOS Plans) · KroweOS task `5f918e39-8a89-4e15-adf4-f8b74021686f`

## Steven's decisions (do not re-ask)
- **User:** patient who can't speak but can use their hands. **Breath-first** input (band + cross-off), tap as fallback.
- **Scope:** keep all 4 tabs (Bridge, Game, Calibrate, Conversation); polish only.
- **Design:** new Claude Design project from Figma DS `BrYNMssD1Aq2T2ki6pXoRX` → SwiftUI. New DS look (warm paper, breath/glow, Atkinson + Literata).
- **E2E:** XCUITest on headless simulators + simulated band; `BridgeUITests` target approved.
- **AI spend:** ONE batch of 50 live-AI runs approved (~$0.25–$1), `BREATHTALK_REPLY_MODEL=gpt-5.4-mini`. **Any re-run beyond these 50 needs Steven's fresh yes** (Slack him the cost estimate first).
- **Git:** commit per screen/suite on `demo`, push.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Figma DS → Claude Design project + render/critique loop | ✅ done |
| 2 | SwiftUI, one commit per tab | ✅ a54b1b4 (Theme) 53c1fff (Bridge) 2e604b3 (Game) 508fbb9 (Calibrate) 70e25b1 (Conversation) |
| 3 | FakeBand + BridgeUITests + e2e.sh | ✅ d0595d8, 9d55e25, 6dfa032, e0552a3 |
| 4 | 50 live E2E runs + report | ⚠️ batch 1 = 43/50 (86%), report b60ac10; needs a fix + batch 2 (Steven's yes) |

## Where it stands (2026-12-06 10:10)
- **Batch 1 done: 43/50.** Failures 10, 11 (harness, fixed), 25/29/45 (reply round never started), 33/42 (B beat read as H).
- **Root cause (confirmed free):** seed 29 re-run vs a rules-only server (no `--live-ai`, no key) with a temporary NSLog trace in FakeBand (removed): calibration saved minPeak **9.1σ**; in-use start breaths peaked **5.5–8.0σ** → every one "Small breath ignored". Calibration's 3 big breaths are taken from a rested baseline (`BigBreathCalibration.compute`: 0.4·normal + 0.6·median(big)); in use, HR is still raised → lower peaks. A real patient can be locked out. Misreads = same gap, smaller margin.
- Offline sweep (600 trials/row, noise 1, fixed threshold): 3.2 L @6σ 4.5% miss · 3.6 L 1.8% · 4.0 L 0.7% · 3.2 L @5σ 1.2% · @4.5σ 0.2%. (Done with a temporary sweep test in `SimulatedWearerCrossOffTests`, reverted.)
- Also seen: the Game tab keeps saying reply texts in the background during the Conversation round (one band, both tabs act). In the report; not changed.
- **Fix A tried free (10:10–10:40), not adopted:** patch saved at `docs/ui-polish/proposals/calibration-smallest-big-breath.patch` (reverted from the tree). Seeds 29/45/33 pass, 25 (H·B→H·H) and 42 (never started: calibrated 10.0σ = range cap vs in-use 5.6–9.5σ) still fail. **Deeper cause (offline, 11:15):** σ does NOT drift inside one pipeline; Calibrate and the Conversation round use SEPARATE pipelines with different settled σ, and minPeak is shared in σ units → mismatch. Suggested fix: store σ_cal with the level and scale per round (minPeak·σ_cal/σ_round). Detection design → Steven.
- **Slacked Steven 10:05** asking: (1) fix A = calibration uses the SMALLEST of the 3 big breaths instead of the median (recommended; product change to his tuning, commit aa5997e) or B = wearer breathes deeper (test-only, doesn't fix the lockout); (2) ONE fresh 50-run live batch (~$0.25–$1). **No answer yet. Do not change calibration or spend without his yes.**

## Exact next steps
1. Read Steven's Slack/session reply.
2. (A alone only fixes 3/5 failing seeds; see above.) If **A**: in `BreathTalk/Sources/BreathCore/Game/BigBreathCalibration.swift` use `bigPeaks.min()` for the weighted level (keep `bigLevel` = median for display/separation), update `BigBreathCalibrationTests` expectations, `swift test`. Verify free first: rules-only server on 8775 (`env -u OPENAI_API_KEY ~/SyncBio-worktrees/.venv-breathcode/bin/python3 breathcode/breath_language_server.py --port 8775`) + `E2E_SKIP_SERVER=1 E2E_FROM=29 bash scripts/e2e.sh 29 1 <scratch>` (and 25, 45, 33, 42) — all should pass. If **B**: raise `breatheDeliberately` depth in FakeBand.
3. With his yes: fresh batch into a NEW dir: `cd BreathTalk/Bridge && E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env bash scripts/e2e.sh 50 2 "$(pwd)/e2e-results/batch-live-50-b"`. Need ≥45/50.
4. Add a "Batch 2" section to `docs/ui-polish/e2e-report.md` (keep batch 1 as history), set the Result line.
5. `swift test` + `bash Bridge/Typecheck/typecheck.sh`, commit, push, Slack the pass rate, then append `DONE`.
6. If he says **no re-run**: the ≥90% goal can't be met; tell him, leave DONE off.

## Files touched (all under `BreathTalk/Bridge/` unless noted)
- `Sources/Theme.swift` — DS tokens (old names aliased), fonts, StatusRow/BreathPrompt/Banner/SignalBadge, button styles.
- `Resources/Fonts/*` (Atkinson Hyperlegible Next/Mono, Literata, OFL) · `project.yml` (fonts, `BridgeUITests` target + scheme).
- `Sources/BridgeView.swift`, `PhraseBoardView.swift`, new `SetupSheet.swift` — Bridge + Setup sheet.
- `Sources/GameView.swift`, `CrossOffView.swift` — Game.
- `Sources/CalibrationTabView.swift`, `CalibrationView.swift` — Calibrate.
- `Sources/ConversationView.swift`, `ConversationCrossOffView.swift` — Conversation (shared `ReplyRow`).
- `Sources/BridgeModel.swift` — DEBUG fake-band hooks (skips SDK `subscribe()` in fake mode).
- New `Sources/FakeBand.swift` (DEBUG, `-fakeBand YES`), `UITests/BridgeFlowUITests.swift`, `scripts/e2e.sh`.
- `docs/ui-polish/e2e-report.md` (filled, batch 1), `docs/ui-polish/app/*.png` (final screenshots).
- `BreathTalk/Tests/BreathCoreTests/SimulatedWearerCrossOffTests.swift` — offline twin of the fake wearer.
- Repo root: `HANDOFF.md`, `.gitignore` (+`BreathTalk/Bridge/e2e-results/`), `.claude/hooks/precompact-snapshot.sh`, `.claude/hooks/resume-context.sh`, `docs/ui-polish/*` (boards renders, figma-ds refs, e2e-report.md).

## Gotchas (each one bit us)
- **Steven's own live server owns port 8765** (`--live-ai --phone-host …`, from the `conversation` worktree). Never kill it; e2e uses 8775+.
- **Live server needs the venv** `~/SyncBio-worktrees/.venv-breathcode` (openai, sounddevice, scipy, dotenv) — e2e.sh auto-uses it. **OpenAI key** is read from `<worktree>/.env`; the demo worktree has none → `E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env` (sourced into the server process only; never copy/print it).
- **One reply server per simulator**: a server holds one current exchange; shared → crosstalk.
- **Bash `wait` with no args waits on the background servers forever** → wait on the run pids.
- **`Typecheck/typecheck.sh` is not enough**: no DEBUG define (FakeBand unchecked) and not an iOS build (missed a non-escaping `@ViewBuilder` closure). Always do the simulator `xcodebuild`.
- **Fake band timing lessons:** SDK `@Published` initial values land a beat late (skip `subscribe()` in fake mode); reply codes are keyed by **slot** (sorted+deduped), not screen index; act on `state.beat` (code position), verdicts lag; breathe 20–50% into a beat (engine's 0.5 s `beatLookback`); step simulation to **wall clock**; one task at a time (one band feeds both tabs); key reply decisions by the **card set**, because AI cards replacing rule cards restart the round under the same exchange ID; and by **attempt** (beat going back = reset/undo), or the wearer goes silent after a reset.
- **Simulator data persists between runs** (calibration saved) → Bridge shows "Start talking" from run 2 on a sim; the test accepts both.
- **Server logs every phone pick as `"via": "tap"`** — not a real tap.
- Game board is `CrossOffOptions.fallback` (Yes, No, Help, Water), not the phrase list. Claude Design writes need `finalize_plan(scope:"project")`; its MCP sunsets 2026-12-14. Bash here is 3.2: complex heredoc/quoting → write a Python patch file in the scratchpad.
- **Debug the E2E for free:** `log stream` on the sim (`xcrun simctl spawn <udid> log stream --predicate 'eventMessage CONTAINS "E2E-TRACE"'`) + an NSLog in FakeBand + a rules-only server. App stdout never reaches the xcodebuild log.
- Session `.ndjson` files are heart data: never commit/post. Scratchpads: `…/792725ee-…/scratchpad` (batch 1) and `…/c4df4ae5-…/scratchpad/trace` (seed-29 trace) under `/private/tmp/claude-501/-Users-stevenortega-SyncBio-worktrees-demo/` (`simshots.sh`, `shots/`, `batch*.out`).

## Product findings for Steven (not changed)
- **Sitting still says "Water"**: quiet breathing = H·H = 4th word on the Game board (by design, Help kept off all-hold) → a resting wearer says Water every ~14 s.
- **Back-to-back B beats are hardest**: the second breath comes with HR still up; at high noise its peak can fall just under threshold (6.6σ vs 6.9σ) → B·B read as B·H.

## Claude Design
Project **BreathTalk**: https://claude.ai/design/p/880ff054-3aaa-491a-bec8-73ad0de53d2e — `tokens.css` + boards 01 Bridge / 02 Game / 03 Calibrate / 04 Conversation; renders in `docs/ui-polish/0N-*.png`.

<!-- AUTO-SNAPSHOT:BEGIN (written by .claude/hooks/precompact-snapshot.sh — do not edit by hand) -->
## Auto-snapshot before context refresh (2026-12-06 06:53 CST, trigger: auto)
**Branch:** `demo` · **HEAD:** `a54b1b4 Theme: re-skin to the new Figma design system (warm paper, breath/glow, Atkinson + Literata) and add DS components`
**Unpushed commits:**
```
```
**Uncommitted changes:**
```
 M .gitignore
 M BreathTalk/Bridge/Sources/BridgeModel.swift
 M BreathTalk/Bridge/Sources/BridgeView.swift
 M BreathTalk/Bridge/Sources/CalibrationTabView.swift
 M BreathTalk/Bridge/Sources/CalibrationView.swift
 M BreathTalk/Bridge/Sources/ConversationCrossOffView.swift
 M BreathTalk/Bridge/Sources/ConversationView.swift
 M BreathTalk/Bridge/Sources/CrossOffView.swift
 M BreathTalk/Bridge/Sources/GameView.swift
 M BreathTalk/Bridge/Sources/PhraseBoardView.swift
 M BreathTalk/Bridge/project.yml
?? BreathTalk/Bridge/Sources/FakeBand.swift
?? BreathTalk/Bridge/Sources/SetupSheet.swift
?? BreathTalk/Bridge/UITests/
?? BreathTalk/Bridge/scripts/
```
<!-- AUTO-SNAPSHOT:END -->
