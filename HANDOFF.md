# HANDOFF — BreathTalk demo polish + 50 simulated-band E2E runs

**Goal (/goal):** all 4 tabs reworked in a Claude Design project built from the Figma DS (new DS look — decided), rebuilt in SwiftUI; typecheck + swift test green; 50 simulated-band XCUITest runs (live AI, gpt-5.4-mini) ≥90% pass with report; committed + pushed to origin/demo; then a line with only DONE here.

**Status:** Phase 1 of 4 done · Phase 2 in progress · **Last updated:** 2026-12-06
**Repo / branch:** `~/SyncBio-worktrees/demo` · `demo` (commit + push to origin/demo per screen)
**Plan:** `~/.claude/plans/delegated-doodling-scroll.md` (approved by Steven, synced to KroweOS Plans)
**Next up:** Phase 2. Re-skin `Theme.swift` to the new DS (keep the token names as aliases), bundle the fonts, then do each tab.

## Steven's decisions (do not re-ask)
- **User:** a patient who can't speak but can use their hands. Input is **breath-first** (band + cross-off), with tap as the fallback.
- **Scope:** keep all 4 tabs (Bridge, Game, Calibrate, Conversation). Polish only, no structural cuts.
- **Design loop:** a new Claude Design project seeded from the Figma DS file, iterated per screen, then built in SwiftUI.
- **E2E:** XCUITest on a headless iOS simulator with a fake band. Adding a `BridgeUITests` target to project.yml is approved.
- **AI spend:** ONE batch of 50 live-AI runs approved (~$0.25–$1). Pin `BREATHTALK_REPLY_MODEL=gpt-5.4-mini`, because the server defaults to gpt-5.4. Any re-run needs a fresh yes.
- **Git:** commit per screen or suite on `demo`, and push.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Figma DS → Claude Design project + per-screen render/critique loop | ✅ done |
| 2 | SwiftUI implementation, one commit per tab | 🔄 in progress |
| 3 | FakeBand.swift + BridgeUITests harness | 🔜 |
| 4 | 50 E2E runs + report | 🔜 |

## Phase 1 — Claude Design (2026-12-06)
**Done:**
- Claude Design project **BreathTalk**: https://claude.ai/design/p/880ff054-3aaa-491a-bec8-73ad0de53d2e
  - `tokens.css` holds the DS tokens and components.
  - The boards are `01 Bridge`, `02 Game`, `03 Calibrate` and `04 Conversation`, 3 states each.
- Two render/critique passes: headless Chrome one-shot screenshots, scored against the rubric.
- Renders are saved in `docs/ui-polish/0N-*.png`. Figma component references are in `docs/ui-polish/figma-ds/`.

**Design rules carried into Swift:**
- **Status row on every tab:** SignalBadge on the left (Clear, Weak — hold still, or No signal), BreathPrompt pill on the right (Ready = glow, Breathe = breath fill).
- **Words:** spoken and option words use Literata (voice). Everything else uses Atkinson. Codes use Atkinson Mono.
- **Option and reply cards:** 64 pt PhraseCards.
  - Highlighted: breath-tint with a breath border.
  - Counting or spoken: glow-tint with a glow border.
  - Crossed off: 45% opacity, dashed border, struck through.
- **B/H beat chips:**
  - B: filled breath.
  - H: hollow with a breath ring.
  - Current beat: glow ring.
- **Buttons:**
  - One Bedside (64) primary per screen.
  - Secondary buttons are outlined with line-strong.
  - Quiet text buttons are for the tap fallback and other rare actions.
- **Danger red is for emergencies only.** "Forget calibration" uses ink, not red.
- **Developer controls** move into a Setup sheet: Mac link code, band battery and buzz, reply-helper server, and Advanced (breath sensitivity, diagnostics and log, forget).
- **Gotchas:**
  - Claude Design writes need `finalize_plan(scope:"project")` first.
  - This Claude Design MCP server stops working on 2026-12-14. Claude Design is moving into Claude.

## Findings so far
### Figma DS file `BrYNMssD1Aq2T2ki6pXoRX` (session `707d09a3-b000-484b-82f5-05787fc53705`)
- **This differs from the end-state spec the app uses today.** The app's current Theme (blue/purple, SF stand-ins for Inter/Manrope) comes from the screens file `rEKttvPTX17eWslC57GBng`. The DS file is a newer "bedside" system:
  - **Font:** Atkinson Hyperlegible Next.
    - Interface styles: title Bold 28/34, body 18/26, body-sm 16/22, label Bold 15/20 (+1 tracking), caption 14/20.
    - Voice styles: xl, lg and md, for the spoken message.
    - Code styles: code-lg and code.
  - **Colours (Day):**
    - ink #1b2322, ink-muted #545e5b
    - surface #f4f1eb (warm paper), surface-raised #fdfcf9, surface-sunken #e9e4db, line-strong #857f74
    - breath #2b5788 (the listening channel and primary button), on-breath #fff, breath-tint #dbe5f0
    - glow #a8501c (the person's own voice: chosen phrase, countdown, ready), glow-tint #f5e1d2
    - focus-ring #2b5788
    - Not yet read: line, signal-good, signal-weak, danger, on-danger.
  - **Night ward theme:** a near-black version exists in the table.
  - **Space:** 4/8/12/16/24/32/48/64. 48 = the minimum hit target, 64 = bedside button height. radius-md is 14, and there are also sm, lg and pill radii plus a shadow-card.
- **Components page `3:45`:**
  - Button: Primary, Speak or Secondary × Default (48) or Bedside (64) × Default, Pressed, Focused or Disabled (`6:134`)
  - Breath glyph (`4:50`), BreathCode (`4:121`), BreathPrompt (Breathe in, Exhale, Ready or Not sure; `5:28`)
  - SignalBadge (Clear, Weak or No signal; `5:52`), Banner (Rest or SOS; `7:41`), PhraseCard (Default, Highlight or Counting; `7:81`)
  - Composer (`8:107`), Waveform (`8:114`), Icons (`4:7`)
- **Foundations page `3:44`:** Colour (`11:2`), Type (`11:177`), Spacing (`11:250`), Radius & shadow (`11:304`).
- `get_variable_defs` needs a node id. Calling it on the page errors, but it works on a section (e.g. `6:2`).

### App audit (Bridge/Sources)
- **No `.accessibilityIdentifier`s anywhere.**
- **Developer UI on patient screens:**
  - Bridge: Log, Diagnostics, recording mode, the CLI footer
  - Game menu: σ thresholds, inhale/exhale, "band starts from last time"
  - Calibrate: σ wording
  - Conversation: server IP field, test buttons
- **Dead code:** `crossStrip`/`crossStatus` in ConversationView.
- **Theme bypassed:** hard-coded `.font(.system(size:))` in many places (see the plan).

### Test infra
- **No fake band exists in the phone app.** Inject `BridgeMessage` into `game.band(_:)` and `conversation.band(_:)` (`BridgeModel.swift:408-417`).
- **Phone cross-off is fixed to PPG** (`CrossOffOptions.swift:11-27`), so a fake band must send `.ppg` with breathing on it, plus `.bbi`, `.hr` and `.snr`.
- **Generator:** `SessionLog.synthetic` (`BreathLink/DemoSource.swift:9-35`) with `addBreathingPPG` (`BreathTalkCLI.swift:582-587`). BreathSimulation waits for the Mac engine's "ready", so B/H beats on the 7 s clock need custom scheduling.
- **Simulator build:** the SDK xcframeworks have simulator slices. Run `xcodegen generate` first; no .xcodeproj is checked in.
- **Reply server:** `python3 breathcode/breath_language_server.py --live-ai` runs on 127.0.0.1:8765, which the simulator shares. It uses typed `/hear {"transcript"}`, and `/pick` takes `{exchange_id, slot}`.
- **Launch args through UserDefaults:**
  ```
  -tab conversation -conversationServer 127.0.0.1:8765 -conversationPickMode "Breath / hold"
  ```
- **Recorded takes (heart data, never commit):** `~/SyncBio-worktrees/game-crossoff/BreathTalk/sessions/*.ndjson`.
- **Existing tests:**
  - `cd BreathTalk && swift test`: 501 tests.
  - `cd breathcode && python3 -m unittest discover -s tests`: about 86 tests.

## Open questions for Steven
- (resolved) Design: **new Figma DS** look — Steven, 2026-12-06.

<!-- AUTO-SNAPSHOT:BEGIN (written by .claude/hooks/precompact-snapshot.sh — do not edit by hand) -->
## Auto-snapshot before context refresh (2026-12-06 06:24 CST, trigger: manual)
**Branch:** `demo` · **HEAD:** `dd808a8 Merge bt/conversation-crossoff into demo: breathe/hold cross-off panel in the end-state look`
**Unpushed commits:**
```
(no upstream)
```
**Uncommitted changes:**
```
?? HANDOFF.md
?? .claude/hooks/
```
<!-- AUTO-SNAPSHOT:END -->
