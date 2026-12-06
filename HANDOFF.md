# HANDOFF — BreathTalk demo polish + 50 simulated-band E2E runs

**Goal (/goal, Steven):** all 4 tabs reworked in a Claude Design project built from the Figma DS (new DS look, decided) and rebuilt in SwiftUI; typecheck + `swift test` green; 50 simulated-band XCUITest runs (live AI, gpt-5.4-mini) at **≥90% pass (≥45/50)** with a report; committed + pushed to `origin/demo`; then a line containing only DONE at the end of this file, **only when ALL of that is true**.

**Status:** ALL DONE. Batch 2 = 48/50 (96%). 7b d598ae5, 7c b545957, 7d 7e90a76 pushed; 7e on local branch `demo-judges-walkthrough` (5fce018, not pushed). · **Last updated:** 2026-12-06 ~14:45 CST
**Repo / branch:** `~/SyncBio-worktrees/demo` (a worktree) · `demo` → `origin/demo` (github.com/Jynx-hub/SyncBio) · HEAD `d96e5db` (pushed)
**Plan:** `~/.claude/plans/delegated-doodling-scroll.md` (approved) · KroweOS task `5f918e39-8a89-4e15-adf4-f8b74021686f`

## Steven's decisions (do not re-ask)
- **2026-12-06 13:06 CST, Steven:** after batch 2 + background-Game fix, and BEFORE DONE: (1) real-device bug, Calibrate gets only 1/3 big breaths; (2) real-device bug, Game and Conversation picks miss breaths on the real band. Root-cause, fix, test, free tests only, push to origin/demo. (3) a separate LOCAL branch `demo-judges-walkthrough` with a can't-fail guided judges walkthrough (fallbacks + presenter script). Commit it, but NEVER push it. Then DONE.
- **2026-12-06 12:11 CST, Steven:** after batch 2 is reported and pushed, fix the background-tab bug (the Game tab acts on band input and speaks while Conversation is on screen; only the on-screen tab should act). Add a test, free E2E runs only, commit, push, THEN DONE.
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
| 4b | σ-scaling fix (free re-check) | ✅ d96e5db · re-check 5/5 PASS |
| 4c | Live batch 2 (approved) + report | ✅ 48/50 (96%) · runs 9, 26 missed the beat-2 breath of H·B (threshold margin) |
| 5 | Background-Game fix (Steven) | ✅ d598ae5 · free E2E 4/4 |
| 6 | Real-device bugs: Calibrate 1/3, picks miss breaths (Steven 13:06) | ✅ b545957, 7e90a76 · 509/509, free E2E 4/4 |
| 7 | Local-only `demo-judges-walkthrough` branch (Steven 13:06) | ✅ 5fce018 (local only) · walkthrough UITest passes |

## Done
- 4 tabs in the new DS, in SwiftUI (Phase 2 commits above). Claude Design project **BreathTalk**: https://claude.ai/design/p/880ff054-3aaa-491a-bec8-73ad0de53d2e (boards renders in `docs/ui-polish/0N-*.png`, final app shots in `docs/ui-polish/app/`).
- E2E harness: `FakeBand.swift` (DEBUG simulated band and wearer), `BridgeFlowUITests.swift`, `scripts/e2e.sh` (per-sim reply servers, resume, `E2E_SKIP_SERVER` for a free rules-only server).
- Batch 1: `BreathTalk/Bridge/e2e-results/batch-live-50/results.tsv` (gitignored). Failures: 10 and 11 (harness, fixed), 25/29/45 (reply round never started), 33/42 (B beat read as H).
- Root cause, confirmed free: **Calibrate shares the Game tab's pipeline, but the Conversation round runs its own `bandPipeline`**. Each settles its own σ, and the calibrated minimum peak was shared **in σ units**. Seed 29: calibration saved 9.1σ, and the Conversation pipeline measured the same breaths at 5.5–8σ (10–15σ in the calibration pipeline's units). Offline check: σ does not drift inside one pipeline. Breaths 9 s apart also fade 20–30%.
- Tried and not adopted: calibrating from the smallest big breath fixed 3/5 seeds. It's kept as `docs/ui-polish/proposals/calibration-smallest-big-breath.patch`.
- `swift test` 503/503 green; `Bridge/Typecheck/typecheck.sh` green (both re-run with the σ fix in the tree).
- Report `docs/ui-polish/e2e-report.md` covers batch 1: per-run table, causes, offline sweep, fix-A result, σ cause.

## In progress RIGHT NOW
- Nothing. All steps done; DONE written at the end of this file.
- **7e:** local branch `demo-judges-walkthrough` (5fce018, NEVER push): `Bridge/Sources/Walkthrough.swift` (5-step guide card, fallbacks: hold-to-breathe, use suggested level / skip calibration, sample question, phone's own replies after 6 s or on error via `ConversationExchange.canned`, tap a reply), "Judges walkthrough" button on Bridge or `-walkthrough YES`; presenter script `docs/judges-walkthrough.md`; UITest `testJudgesWalkthroughWithNoBandAndNoMac` passes on the simulator. The card shrinks itself while reply cards are up (it covered them and a tap missed).
- **7b fix:** each tab knows if it's on screen (`BridgeModel.tabChanged`); off screen, Game/Conversation only settle their pipeline (`BreathTalkEngine.settle`), never act or speak; leaving Game pauses its round (`WaveGame.stop`). Tests `OffScreenBandTests`; the UITest checks the Game stayed quiet during the conversation. `-tab` launch arg overrode @AppStorage, so the tab is now `@State` in BridgeApp.
- **7c root cause:** the real band's heart response comes 3–5 s after the breath, plus ~1 s band latency, so big-breath peaks landed after their 8 s window, in the rest, where they were dropped; the last big breath had no rest at all. Fix: a peak in the rest counts for the window before it, and the last window gets a rest too. Test `PhoneCalibrationRealBandTests` (fails on the old code).
- **7d root causes (simulated wearer on the real band's timing, 12.5 Hz PPG, heart lag 3–5 s, 1 s latency):** (a) calibration failed (7c), leaving 6σ, above most real deliberate breaths; (b) the calibrated level leaned toward big breaths (0.6) and rested calibrations can land above in-use breaths (seed 10: 9.2σ); (c) a start breath shows 8.5–12 s after it begins, so a repeated start breath was read as beat 0's B. Fixes: `bigWeight` 0.3 + a ceiling at the default; default 6σ → 5σ. Picks: lag 3 s 18/48 → 35/48, lag 5 s 6/48 → 34/48, simulated band 48/48. Test `RealBandPickTests`. **Tried, NOT adopted: a 6 s lead-in before beat 0** (offline 48/41 of 48, but in free E2E seeds 3/4 failed 3 of 4: it overrode `relaxCrossOff`'s wait for HR to settle; composing the two lost the offline gain). Removed before pushing.
- Earlier: nothing running. Batch 2 finished 48/50 (`BreathTalk/Bridge/e2e-results/batch-live-50-b/results.tsv`), report section "Batch 2" in `docs/ui-polish/e2e-report.md`. Servers on 8775/8776 are down.
- Free replay of seeds 9 and 26 (rules-only, traced): both PASS (scratchpad `2fe8ac69-…/scratchpad/hb/`). Temporary trace + sweep test edits were reverted.

## Exact next steps
1–3. ✅ Done: re-check 5/5, fix committed d96e5db and pushed.
4. ✅ DONE (48/50). Batch 2 (approved, ONE only), in the background with output to the scratchpad:
   `cd BreathTalk/Bridge && E2E_ENV_FILE=~/SyncBio-worktrees/conversation/.env bash scripts/e2e.sh 50 2 "$(pwd)/e2e-results/batch-live-50-b" > <scratchpad>/batch-b.out 2>&1`
   Watch it with a Monitor on `^run |DONE|failed|didn't start`. Takes about 80 min. If the session dies: resume with `E2E_FROM=<last+1>` on the SAME dir (same approved batch; never more than 50 runs total).
5. ✅ Report: add a "Batch 2 (after the σ fix)" section to `docs/ui-polish/e2e-report.md` (table + any failures root-caused), keep batch 1 as history, update the Result line and the "Findings" bullets (the calibration lockout is now fixed).
6. ✅ Re-verify (503/503, typecheck green): `cd BreathTalk && swift test` and `bash Bridge/Typecheck/typecheck.sh`.
7. Commit the report and this file, then push `origin demo`. Slack Steven the pass rate (KroweOS jarvis command in ~/CLAUDE.md).
7b. **NEW (Steven, 2026-12-06 ~12:10): fix the background-Game bug, AFTER the batch 2 report is committed + pushed. Do NOT touch the app while batch 2 runs.**
   - Bug: while the Conversation tab is up, the Game tab keeps reading the same band in the background and speaks reply texts aloud. **Only the tab on screen may act on band input**: pause or ignore the off-screen tab's detection and speech.
   - Add a test for it (BreathCore / model-level, in `BreathTalk/Tests`).
   - Verify: `cd BreathTalk && swift test`, `bash Bridge/Typecheck/typecheck.sh`, the iOS simulator build (DEBUG, so FakeBand compiles), and **a few FREE E2E runs only** (rules-only server, `env -u OPENAI_API_KEY`, no `--live-ai`, `E2E_SKIP_SERVER=1`; see Gotchas). **No new paid batch.**
   - Commit, push to origin/demo, update the report's "Findings" (background Game: fixed) and this file.
   - Run 9 (batch 2) was a hold read as a breath (B·H → B·B): root-cause it free too (suspect: the σ-scaled level is computed once at arm time from a σ that may still be settling).
7c. **(Steven 13:06) REAL-DEVICE BUG 1: Calibrate gets only 1 of 3 big breaths** on his iPhone + real band (build of d96e5db). Root-cause (recorded `live-*.ndjson` sessions / phone Documents logs if reachable, else code + simulated band with real-band noise/timing), fix, add a test. Free tests only.
7d. **(Steven 13:06) REAL-DEVICE BUG 2: Game and Conversation reply picks miss breaths on the real band.** Same approach: root-cause, fix, test. Free only. Commit + push 7c and 7d to origin/demo.
7e. **(Steven 13:06) Separate LOCAL branch `demo-judges-walkthrough` off demo:** a can't-fail guided, scripted judges walkthrough through Bridge, Calibrate, Game, Conversation that still looks live, with fallbacks (tap/hold, a canned reply if the AI or network is slow, forgiving/guided calibration) + a short presenter script in docs. Commit locally, **NEVER push it**, then switch the worktree back to `demo`.
8. **Only if batch 2 ≥ 45/50 AND steps 7b–7e are all done (7b–7d pushed, 7e committed locally only):** append a line containing only `DONE` at the very end of this file (after the auto-snapshot block is fine), commit and push. If it's under 45, do NOT write DONE: root-cause it free and ask Steven before any more spend.
9. Tell Steven: the Claude Design MCP sunsets 2026-12-14; "Sitting still says Water" (finding). The background-Game finding is fixed by step 7b.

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
- **Game tab acts in the background: FIXED** (d598ae5).
- **Real band: Calibrate 1/3 and missed picks: FIXED in code** (b545957, 7e90a76), checked offline on the real band's timing; worth one real-device try. **Open:** a start breath shows 8.5–12 s late on the real band, and a breath taken again meanwhile reads as beat 1's B; for now, one big breath then wait for "Started".
- **Sitting still says "Water":** quiet breathing reads H·H, which is the 4th word on the Game board. By design (Help is kept off all-hold). Not changed.
- **Back-to-back B beats are hardest:** the second breath comes with HR still up; at high noise it can peak just under threshold.

## Design check (2026-12-06)
Compared `docs/ui-polish/app/all.png` (final SwiftUI app, all 4 tabs) against the Claude Design boards `docs/ui-polish/01-04-*.png`. The app matches the boards: the paper background, the navy primary button, Literata headings with Atkinson body text, the signal chip, the Input: Band menu, the "Breaths not landing? Calibrate" link and the four-tab bar.

The Claude Design project files are `01 Bridge`, `02 Game`, `03 Calibrate` and `04 Conversation` (`.dc.html`), plus `tokens.css` built from Figma `BrYNMssD1Aq2T2ki6pXoRX` (Day theme). All 14 colour tokens in `tokens.css` are the same hex values as `Bridge/Sources/Theme.swift`: surface f4f1eb/fdfcf9/e9e4db, ink 1b2322/545e5b, line d8d1c5/857f74, breath 2b5788/dbe5f0, glow a8501c/f5e1d2, signal 2b6647/7a5d00, danger b0261b. The three type families match too: Atkinson Hyperlegible Next for interface text, Literata for spoken words, Atkinson Mono for codes.

<!-- AUTO-SNAPSHOT:BEGIN (written by .claude/hooks/precompact-snapshot.sh — do not edit by hand) -->
## Auto-snapshot before context refresh (2026-12-06 14:39 CST, trigger: auto)
**Branch:** `demo` · **HEAD:** `c39856f HANDOFF: 7b-7e done, DONE`
**Unpushed commits:**
```
```
**Uncommitted changes:**
```
```
<!-- AUTO-SNAPSHOT:END -->

DONE
