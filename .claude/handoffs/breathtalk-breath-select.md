# Handoff — BreathTalk breath-select (scanning selection)

**Status:** Phase 1 of 1 complete · **Last updated:** 2026-12-05
**Repo / branch:** `~/SyncBio-worktrees/breath-select` · `bt/breath-select` (not pushed; merges into dev after signal-confidence)
**Next up:** Steven tries Scan on the phone's Game tab with the band (rebuild the Bridge app), then tunes `scanLookback` and `scanDwell` from what he sees.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Scan selection: core, sim, CLI, web, Bridge | ✅ done |

## Phase 1 — scan selection (2026-12-05)
**Done:**
- `ScanCursor` (`Sources/BreathCore/Game/ScanCursor.swift`) is a highlight that steps every dwell, wraps around, and holds while a breath may be forming. It keeps a history so a breath is looked up at its start time.
- `WaveGame.Config.select` (`.code` default, or `.scan`). In scan mode, a breath picks the choice lit at `breath.start − Timing.scanLookback` by feeding that choice's line through the usual `receive` path. Picks, previews and scores therefore come out as the existing `GameEvent`s; there are no new cases.
- Reply rounds: the lit card's code goes to the server symbol by symbol. Then Say it / Back are scanned, and a breath on one sends `.replyBreath(.dot)` or `.replyBreath(.dash)`.
- Engine: one argument changed. `accept` now passes `startedAt: breath.start`.
- Sim: new `{PICK n}` and `{BREATHE}` tokens. A scan script starts with the simulated user's deep breath, retried up to 3 times, so the CLI's own engine, which never gets Go, starts too.
- CLI: new `--select code|scan` and `--dwell S`. The plain output adds `scan: …` and `lit i/N "text"` lines; existing line formats are unchanged. The panel shows the lit status and a ▶ on the lit row.
- Web: `ViewGame` gains optional `select/lit/litRemaining/dwell/confirm` fields. `LivePage` lights the row and shows a dwell bar and the Say it / Back rows.
- Bridge: the Game tab has Pick by Scan (the default) or Pattern in the settings menu. It adds the lit lane glow with a dwell underline, a "next"/"holding" ring, a Say it / Back overlay, and a reply-symbol queue: the server takes one symbol per answer, and the queue is cleared on restart, end and link loss.

**Files touched:** `Sources/BreathCore/Game/{ScanCursor,WaveGame}.swift`, `Sources/BreathCore/Engine/BreathTalkEngine.swift`, `Sources/BreathCore/Sources/BreathScript.swift`, `Sources/breathtalk/{BreathTalkCLI,Display,WaveRows}.swift`, `Sources/BreathView/{LiveViewMessage,LiveViewModel,LivePage}.swift`, `Bridge/Sources/{GameModel,GameView}.swift`, `Tests/BreathCoreTests/{ScanTests,LiveViewTests}.swift`, `README.md`.

**Verified by:**
- `swift test --scratch-path /tmp/bt-breath-select-build`: 278 tests pass (258 before).
- `Bridge/Typecheck/typecheck.sh` passes.
- `.bt-replay-metric.py`: identical to `/tmp/bt-baseline.json`.
- Web smoke test on a free port: `/state` carries `game.lit`, and `node --check` passes on the page script.

**Decisions:**
- The CLI default stays `code`, so the baseline doesn't change. The phone defaults to Scan, because the demo runs there on the band.
- Scan applies to Word Waves rounds only. Morse never scans, and `--select scan` without `--game` is an error.
- Timing presets:

  | preset | dwell | lookback |
  |---|---|---|
  | beats | 5 s | 1.5 s |
  | per-second HR | 6 s | 3 s |
  | direct (spacebar, hold button) | 2.5 s | 0.3 s |

  Scanning moves to the next page after 2 quiet cycles. In scan mode the idle stop is max(45 s, 2 pages + 1 dwell), because scanning takes only one breath per word.
- The cursor's hold doesn't use up the lit option's dwell: after a hold, that option gets the rest of its dwell.

**Evaluation (synthetic, seeds 1–10, `{PICK 1}{PICK 3}`):**

| signal | scan | code (Go pressed in-library) |
|---|---|---|
| beats, noise 1 | 20/20 | 20/20 |
| `--signal hr` | 18/20 | 18/20 |
| noise 1.5 | 14/20, 5 extra picks | 16/20, 1 extra |

- Scan takes about 22–30 s a word; code about 17–20 s.
- The sim's short/long classification doesn't fail the way the real band's does, so these numbers show what scanning costs, not what it gains.
- Dec 5 recordings replayed with `--game` (unprompted, counts only): 9 starts either way. Picks went from 6 (code) to 15 (scan) over about 91 minutes after the first start.

**Gotchas:**
- With a 3 s dwell on beats, the simulated user picks the next word: heart-rate onset lag plus the user's reaction is about 3 s. Keep the dwell at 5 s or more on beats.
- In the CLI, `sim --game` in **code** mode never presses Go (pre-existing), so its first long breath gets used up as the start. Scan scripts avoid this by starting with a deep breath.

**Open / blocked:**
- Not tried on a real phone or band yet.
- The lookback values are estimates.
- False picks from normal breaths are the main risk on the band.
