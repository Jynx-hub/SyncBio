# HANDOFF — BreathTalk demo polish + 50 simulated-band E2E runs

**Goal (/goal, Steven):** all 4 tabs reworked in a Claude Design project built from the Figma DS (new DS look, decided) and rebuilt in SwiftUI; typecheck + `swift test` green; 50 simulated-band XCUITest runs (live AI, gpt-5.4-mini) at **≥90% pass (≥45/50)** with a report; committed + pushed to `origin/demo`; then a line containing only DONE at the end of this file, **only when ALL of that is true**.

**Status:** Phases 1–3 done + pushed. Batch 1 = **43/50 (86%)**, root-caused, report pushed. σ-scaling detection fix **written, uncommitted, free re-check 3/3 so far** (seeds 42, 25, 29 PASS; 45 and 33 running). Next: commit the fix → the approved batch 2 → report → DONE. · **Last updated:** 2026-12-06 ~11:50 CST
**Repo / branch:** `~/SyncBio-worktrees/demo` (a worktree) · `demo` → `origin/demo` (github.com/Jynx-hub/SyncBio) · HEAD `78bedf9` (pushed)
**Plan:** `~/.claude/plans/delegated-doodling-scroll.md` (approved) · KroweOS task `5f918e39-8a89-4e15-adf4-f8b74021686f`

## Steven's decisions (do not re-ask)
- **User:** patient who can't speak but can use their hands. **Breath-first** input (band + cross-off), tap as fallback.
- **Scope:** keep all 4 tabs (Bridge, Game, Calibrate, Conversation); polish only.
- **Design:** new Claude Design project from Figma DS `BrYNMssD1Aq2T2ki6pXoRX` → SwiftUI. New DS look (warm paper, breath/glow, Atkinson + Literata).
- **E2E:** XCUITest on headless simulators + simulated band; `BridgeUITests` target approved.
- **AI spend:** batch 1 (50 runs) approved and done. **Batch 2: Steven approved ONE fresh 50-run live batch, gpt-5.4-mini (~$0.25–$1), in session ~11:40, conditional on the free 5-seed re-check of the σ fix looking good.** Nothing beyond that one batch without a new yes from him (Slack the cost first).
- **σ-scaling fix:** approved by Steven: commit it once the free re-check passes.
- **Git:** commit per screen/suite on `demo`, push.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Figma DS → Claude Design project + render/critique loop | ✅ done |
| 2 | SwiftUI, one commit per tab | ✅ a54b1b4 (Theme) 53c1fff (Bridge) 2e604b3 (Game) 508fbb9 (Calibrate) 70e25b1 (Conversation) |
| 3 | FakeBand + BridgeUITests + e2e.sh | ✅ d0595d8, 9d55e25, 6dfa032, e0552a3 |
| 4a | Live batch 1 + report | ✅ 43/50 (86%) · report b60ac10, 0e798ef, 78bedf9 |
| 4b | σ-scaling fix (free re-check) | 🔄 code written, uncommitted · re-check 3/3 PASS so far |
| 4c | Live batch 2 (approved) + report + DONE | 🔜 next |

## Done
- 4 tabs in the new DS, in SwiftUI (Phase 2 commits above). Claude Design project **BreathTalk**: https://claude.ai/design/p/880ff054-3aaa-491a-bec8-73ad0de53d2e (boards renders in `docs/ui-polish/0N-*.png`, final app shots in `docs/ui-polish/app/`).
- E2E harness: `FakeBand.swift` (DEBUG simulated band and wearer), `BridgeFlowUITests.swift`, `scripts/e2e.sh` (per-sim reply servers, resume, `E2E_SKIP_SERVER` for a free rules-only server).
- Batch 1: `BreathTalk/Bridge/e2e-results/batch-live-50/results.tsv` (gitignored). Failures: 10 and 11 (harness, fixed), 25/29/45 (reply round never started), 33/42 (B beat read as H).
- Root cause, confirmed free: **Calibrate shares the Game tab's pipeline, but the Conversation round runs its own `bandPipeline`**. Each settles its own σ, and the calibrated minimum peak was shared **in σ units**. Seed 29: calibration saved 9.1σ, and the Conversation pipeline measured the same breaths at 5.5–8σ (10–15σ in the calibration pipeline's units). Offline check: σ does not drift inside one pipeline. Breaths 9 s apart also fade 20–30%.
- Tried and not adopted: calibrating from the smallest big breath fixed 3/5 seeds. It's kept as `docs/ui-polish/proposals/calibration-smallest-big-breath.patch`.
- `swift test` 503/503 green; `Bridge/Typecheck/typecheck.sh` green (both re-run with the σ fix in the tree).
- Report `docs/ui-polish/e2e-report.md` covers batch 1: per-run table, causes, offline sweep, fix-A result, σ cause.

## In progress RIGHT NOW
- **σ-scaling fix (uncommitted, in the tree):**
  - `Bridge/Sources/PhoneCalibration.swift`: saves `bigBreathSigma` (the calibration pipeline's σ) with the level, and `forget()` clears both.
  - `Bridge/Sources/GameModel.swift`: `calibratedSigma`; `minPeak(forSigma:)` returns `minPeak × σ_cal / σ` when the choice is calibrated and both σ are known, otherwise `minPeak`; `onResult` saves σ from `calibration?.pipeline.detector.sigma`.
  - `Bridge/Sources/ConversationModel.swift`: `minPeak` is now `(Double?) -> Double`; `armCross` passes `bandPipeline.detector.sigma`.
  - `Bridge/Sources/BridgeModel.swift`: wires `conversation.minPeak` to `game.minPeak(forSigma:)`.
- **Free re-check running** (background, rules-only server on 8775 with `OPENAI_API_KEY` unset): seeds 42, 25, 29, 45, 33 into `/private/tmp/claude-501/-Users-stevenortega-SyncBio-worktrees-demo/c4df4ae5-7f22-42fb-afbe-967d6e574763/scratchpad/fixSigma/results.tsv` (derived data in `…/scratchpad/fixA/dd`). So far: **42 PASS, 25 PASS, 29 PASS**; 45 and 33 pending. The script kills its server on exit.

## Exact next steps
1. Read `…/scratchpad/fixSigma/results.tsv`. If all 5 PASS (or at worst one misread that's clearly the documented B·B margin), continue. If a "never started" comes back, trace it (gotchas: free debug path) before spending anything.
2. Confirm 8775/8776 are free (`lsof -nP -iTCP:8775 -iTCP:8776 -sTCP:LISTEN`) and no stray `xcodebuild test-without-building` is running.
3. Commit the fix: `git add BreathTalk/Bridge/Sources/{PhoneCalibration,GameModel,ConversationModel,BridgeModel}.swift` → "Calibration: scale the calibrated big-breath level to each pipeline's σ (Conversation round no longer locks out)". Push.
4. Batch 2 (approved, ONE only), in the background with output to the scratchpad:
   `cd BreathTalk/Bridge && E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env bash scripts/e2e.sh 50 2 "$(pwd)/e2e-results/batch-live-50-b" > <scratchpad>/batch-b.out 2>&1`
   Watch it with a Monitor on `^run |DONE|failed|didn't start`. Takes about 80 min. If the session dies: resume with `E2E_FROM=<last+1>` on the SAME dir (same approved batch; never more than 50 runs total).
5. Report: add a "Batch 2 (after the σ fix)" section to `docs/ui-polish/e2e-report.md` (table + any failures root-caused), keep batch 1 as history, update the Result line and the "Findings" bullets (the calibration lockout is now fixed).
6. Re-verify: `cd BreathTalk && swift test` and `bash Bridge/Typecheck/typecheck.sh`.
7. Commit the report and this file, then push `origin demo`. Slack Steven the pass rate (KroweOS jarvis command in ~/CLAUDE.md).
8. **Only if batch 2 ≥ 45/50:** append a line containing only `DONE` at the very end of this file (after the auto-snapshot block is fine), commit and push. If it's under 45, do NOT write DONE: root-cause it free and ask Steven before any more spend.
9. Tell Steven: the Claude Design MCP sunsets 2026-12-14; the Game tab acts on the band in the background during Conversation (finding, not changed); "Sitting still says Water" (finding).

## Files touched (all under `BreathTalk/Bridge/` unless noted)
- `Sources/Theme.swift`: DS tokens (old names aliased), fonts, StatusRow/BreathPrompt/Banner/SignalBadge, button styles.
- `Resources/Fonts/*` (Atkinson Hyperlegible Next/Mono, Literata, OFL) · `project.yml` (fonts, `BridgeUITests` target + scheme).
- `Sources/BridgeView.swift`, `PhraseBoardView.swift`, new `SetupSheet.swift`: Bridge + Setup sheet ("Start talking" once a level is saved).
- `Sources/GameView.swift`, `CrossOffView.swift`: Game.
- `Sources/CalibrationTabView.swift`, `CalibrationView.swift`: Calibrate.
- `Sources/ConversationView.swift`, `ConversationCrossOffView.swift`: Conversation (shared `ReplyRow`).
- `Sources/BridgeModel.swift`: DEBUG fake-band hooks (skips SDK `subscribe()` in fake mode); **σ-scaled minPeak wiring (uncommitted)**.
- `Sources/GameModel.swift`, `ConversationModel.swift`, `PhoneCalibration.swift`: **σ-scaling fix (uncommitted)**.
- New `Sources/FakeBand.swift` (DEBUG, `-fakeBand YES`; `attempt()` reset handling), `UITests/BridgeFlowUITests.swift`, `scripts/e2e.sh`.
- `BreathTalk/Tests/BreathCoreTests/SimulatedWearerCrossOffTests.swift`: offline twin of the fake wearer.
- Repo root: `HANDOFF.md`, `.gitignore` (+`BreathTalk/Bridge/e2e-results/`), `.claude/hooks/precompact-snapshot.sh`, `.claude/hooks/resume-context.sh`, `docs/ui-polish/*` (board renders, figma-ds refs, `e2e-report.md`, `app/*.png`, `proposals/calibration-smallest-big-breath.patch`).

## Gotchas (each one bit us)
- **Steven's own live server owns port 8765** (`--live-ai --phone-host …`, from the `conversation` worktree). Never kill it; e2e uses 8775+.
- **Live server needs the venv** `~/SyncBio-worktrees/.venv-breathcode` (e2e.sh auto-uses it). **OpenAI key** comes from `<worktree>/.env`, and the demo worktree has none, so pass `E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env` (sourced into the server process only; never copy or print it).
- **Free debugging path (no spend):** start `breath_language_server.py` WITHOUT `--live-ai` and with `env -u OPENAI_API_KEY`, then `E2E_SKIP_SERVER=1 E2E_FROM=<seed> bash scripts/e2e.sh <seed> 1 <scratch dir>` (seed = run number, so the same config as the live run). Rule cards replace AI cards, but the band and detection behave identically.
- **App logs never reach the xcodebuild log.** To see the wearer's view: add a temporary `NSLog("E2E-TRACE …")` in FakeBand and `xcrun simctl spawn <udid> log stream --style compact --predicate 'eventMessage CONTAINS "E2E-TRACE"' > file &`. Remove the trace before committing.
- **The xcresult has the failure-time UI tree:** `xcrun xcresulttool export attachments --path logs/run-N.xcresult --output-path <dir>`, then grep the "App UI hierarchy" txt.
- **Thresholds are in σ of a specific pipeline.** Calibrate shares the Game's pipeline; Conversation has its own `bandPipeline`. Any level moved between pipelines must be rescaled (the σ fix).
- **Fixing it in the wrong place:** "calibrate from the smallest breath" looked plausible and only fixed 3/5. Measure where the units come from before tuning thresholds.
- **One reply server per simulator:** a server holds one current exchange, so a shared one gives crosstalk.
- **Bash `wait` with no args waits on the background servers forever**, so wait on the run pids.
- **`Typecheck/typecheck.sh` is not enough:** it has no DEBUG define (FakeBand unchecked) and isn't an iOS build. Always also build for the simulator (e2e.sh does).
- **Fake band timing lessons:** SDK `@Published` initial values land a beat late (skip `subscribe()` in fake mode); reply codes are keyed by **slot**; act on `state.beat`; breathe 20–50% into a beat; step simulation to **wall clock**; one task at a time; key reply decisions by the **card set** and by **attempt** (when the beat goes back, it's a new attempt).
- **Simulator data persists between runs** (calibration saved), so Bridge shows "Start talking" from run 2 on a sim; the test accepts both.
- **Server logs every phone pick as `"via": "tap"`**, which isn't a real tap.
- **Two Monitors on the same batch output** = duplicate notifications. Stop the old one.
- Game board is `CrossOffOptions.fallback` (Yes, No, Help, Water). Claude Design writes need `finalize_plan(scope:"project")`; its MCP sunsets 2026-12-14. Bash here is 3.2: for complex quoting, write a Python patch file.
- Session `.ndjson` files are heart data: never commit or post them.
- Reading Steven's Slack replies: `jarvis channel` can only send. Read the DM with the bot token: `conversations.open?users=$SLACK_ALLOWED_USER_ID` then `conversations.history` (free, read-only).
- Scratchpads under `/private/tmp/claude-501/-Users-stevenortega-SyncBio-worktrees-demo/`: `792725ee-…/scratchpad` (batch 1 output `batch4.out`, `shots/`) and `c4df4ae5-…/scratchpad` (`trace/`, `trace42/`, `fixA/`, `fixSigma/`).

## Product findings for Steven
- **Calibration lockout (FIXED by the σ fix once committed):** a level saved from one pipeline could sit above every in-use breath on another, so breath picking never started.
- **Game tab acts in the background:** during a Conversation round the Game tab keeps reading the band and says reply texts. Not changed.
- **Sitting still says "Water":** quiet breathing reads H·H, which is the 4th word on the Game board. By design (Help is kept off all-hold). Not changed.
- **Back-to-back B beats are hardest:** the second breath comes with HR still up; at high noise it can peak just under threshold.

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
