# HANDOFF — BreathTalk demo polish + 50 simulated-band E2E runs

**Goal (/goal, Steven):** all 4 tabs reworked in a Claude Design project built from the Figma DS (new DS look — decided) and rebuilt in SwiftUI; typecheck + `swift test` green; 50 simulated-band XCUITest runs (live AI, gpt-5.4-mini) at ≥90% pass with a report; committed + pushed to `origin/demo`; then a line containing only DONE at the end of this file (only when ALL of that is true).

**Status:** Phases 1–3 done + pushed · Phase 4 (the 50-run batch) **in progress: 22/50 recorded, 20 pass** · **Last updated:** 2026-12-06 ~09:30 CST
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
| 3 | FakeBand + BridgeUITests + e2e.sh | ✅ d0595d8 |
| 4 | 50 live E2E runs + report | 🔄 batch running (runs 23–50 left) |

## In progress RIGHT NOW
- Background batch: `cd BreathTalk/Bridge && E2E_FROM=15 E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env bash scripts/e2e.sh 50 2 "$(pwd)/e2e-results/batch-live-50"`; stdout → `<scratchpad>/batch3.out`. Results append to `BreathTalk/Bridge/e2e-results/batch-live-50/results.tsv` (gitignored). Two sims (BT-E2E-1/2), two reply servers on 127.0.0.1:8775/8776. ~185 s/run, 2 in parallel → ~45 min for runs 23–50.
- Recorded so far: runs 1–22 → 20 PASS. Runs 10 and 11 FAIL = harness bug (round restart, see Gotchas), fixed from run 15 on. Runs 15–22 all pass.
- **If the session died mid-batch:** check `results.tsv` for the last run number N, kill stray `xcodebuild test-without-building` and anything on 8775/8776, then resume with `E2E_FROM=<N+1>` (same command). That continues the SAME approved batch — do not exceed 50 runs total.

## Exact next steps
1. Wait for the batch to print `DONE x/50`. Need ≥45/50 (90%).
2. Fill `docs/ui-polish/e2e-report.md` (draft exists; replace `__RESULT__`, `__TABLE__`, `__FAILURES__`): per-run table from results.tsv (run, seed, noise, target, reply, question, result, secs), failure root causes. Include: runs 1–2 shared one server (run 1 saw run 2's cards — passed but crosstalk); runs 10/11 harness round-restart bug (fixed in d0595d8+1); the "Start talking" step from run 3 on; any new failures root-caused from `logs/run-N.log` + `conversation-log-<port>.json`.
3. Copy final screenshots into the repo for reference: `<scratchpad>/shots/final-*.png` → `docs/ui-polish/app/` (bridge/game/calibrate/conversation).
4. Commit (uncommitted now): `BridgeView.swift` ("Start talking" next step once a level is saved), `FakeBand.swift` (round-keyed reply decisions), `BridgeFlowUITests.swift` (accepts "Start talking"), `scripts/e2e.sh` (venv python, E2E_ENV_FILE, per-sim servers, targeted wait, E2E_FROM resume, Help/Water targets), `docs/ui-polish/e2e-report.md`, `HANDOFF.md`. Suggested: one "Bridge: Start talking…" commit, one "E2E harness fixes" commit, one "E2E report" commit. Push `origin demo`.
5. Re-verify before DONE: `cd BreathTalk && swift test` (503 tests green last run) and `bash Bridge/Typecheck/typecheck.sh` (green); the batch rebuild already proved the iOS DEBUG build.
6. Slack the pass rate (KroweOS jarvis command in ~/CLAUDE.md).
7. Tell Steven: Claude Design MCP sunsets 2026-12-14; the context-refresh hooks may need `/hooks` opened once; the two product findings below.
8. Only then append a line containing only `DONE` at the very end of this file (after the auto-snapshot block is fine), commit + push.
9. Optional: `kos_link_commit` the commits to the KroweOS task, `kos_set_task_branch(demo)`. Don't mark done.

## Files touched (all under `BreathTalk/Bridge/` unless noted)
- `Sources/Theme.swift` — DS tokens (old names aliased), fonts, StatusRow/BreathPrompt/Banner/SignalBadge, button styles.
- `Resources/Fonts/*` (Atkinson Hyperlegible Next/Mono, Literata, OFL) · `project.yml` (fonts, `BridgeUITests` target + scheme).
- `Sources/BridgeView.swift`, `PhraseBoardView.swift`, new `SetupSheet.swift` — Bridge + Setup sheet.
- `Sources/GameView.swift`, `CrossOffView.swift` — Game.
- `Sources/CalibrationTabView.swift`, `CalibrationView.swift` — Calibrate.
- `Sources/ConversationView.swift`, `ConversationCrossOffView.swift` — Conversation (shared `ReplyRow`).
- `Sources/BridgeModel.swift` — DEBUG fake-band hooks (skips SDK `subscribe()` in fake mode).
- New `Sources/FakeBand.swift` (DEBUG, `-fakeBand YES`), `UITests/BridgeFlowUITests.swift`, `scripts/e2e.sh`.
- `BreathTalk/Tests/BreathCoreTests/SimulatedWearerCrossOffTests.swift` — offline twin of the fake wearer.
- Repo root: `HANDOFF.md`, `.gitignore` (+`BreathTalk/Bridge/e2e-results/`), `.claude/hooks/precompact-snapshot.sh`, `.claude/hooks/resume-context.sh`, `docs/ui-polish/*` (boards renders, figma-ds refs, e2e-report.md).

## Gotchas (each one bit us)
- **Steven's own live server owns port 8765** (`--live-ai --phone-host …`, from the `conversation` worktree). Never kill it; e2e uses 8775+.
- **Live server needs the venv** `~/SyncBio-worktrees/.venv-breathcode` (openai, sounddevice, scipy, dotenv) — e2e.sh auto-uses it. **OpenAI key** is read from `<worktree>/.env`; the demo worktree has none → `E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env` (sourced into the server process only; never copy/print it).
- **One reply server per simulator**: a server holds one current exchange; shared → crosstalk.
- **Bash `wait` with no args waits on the background servers forever** → wait on the run pids.
- **`Typecheck/typecheck.sh` is not enough**: no DEBUG define (FakeBand unchecked) and not an iOS build (missed a non-escaping `@ViewBuilder` closure). Always do the simulator `xcodebuild`.
- **Fake band timing lessons:** SDK `@Published` initial values land a beat late (skip `subscribe()` in fake mode); reply codes are keyed by **slot** (sorted+deduped), not screen index; act on `state.beat` (code position), verdicts lag; breathe 20–50% into a beat (engine's 0.5 s `beatLookback`); step simulation to **wall clock**; one task at a time (one band feeds both tabs); key reply decisions by the **card set**, because AI cards replacing rule cards restart the round under the same exchange ID.
- **Simulator data persists between runs** (calibration saved) → Bridge shows "Start talking" from run 2 on a sim; the test accepts both.
- **Server logs every phone pick as `"via": "tap"`** — not a real tap.
- Game board is `CrossOffOptions.fallback` (Yes, No, Help, Water), not the phrase list. Claude Design writes need `finalize_plan(scope:"project")`; its MCP sunsets 2026-12-14. Bash here is 3.2: complex heredoc/quoting → write a Python patch file in the scratchpad.
- Session `.ndjson` files are heart data: never commit/post. Scratchpad: `/private/tmp/claude-501/-Users-stevenortega-SyncBio-worktrees-demo/792725ee-5a27-4bce-9821-f190be32af45/scratchpad` (`simshots.sh`, `shots/`, `batch*.out`).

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
