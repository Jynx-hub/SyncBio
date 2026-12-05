# Handoff: BreathTalk live screen (`--web`)

**Status:** All phases complete · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/live-screen` · `bt/live-screen` (not pushed)
**Next up:** Steven's open questions below; merge into `breathtalk` with the other branches.
**Plan:** `~/.claude/plans/repo-jynx-hub-syncbio-private-you-refactored-pizza.md` (adjusted for commit f38b721, the Word Waves game)

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | `LiveSource.linkStatus` (structured phone/band status) | ✅ done |
| 2 | `BreathView` target: view model, SSE messages, loopback server | ✅ done |
| 3 | Projector page | ✅ done |
| 4 | CLI `--web`, `--web-port`, `--no-wait` | ✅ done |
| 5 | Screenshot-driven layout fixes, docs | ✅ done |

## What shipped (2026-12-05)
- `breathtalk sim|keys|replay|live --web` serves http://localhost:7470 (127.0.0.1 only). The page is pushed over SSE and self-contained (no CDN).
- **Page contents:**
  - Chips for phone, band, data, HR and signal score.
  - Banners for bad signal, waiting for the iPhone, and settling.
  - A 30 s wave with thresholds, each breath shaded and marked • or — (hatched when unsure), and a "breathing in…" overlay.
  - Morse symbols and the gap countdown, the word, the phrase countdown, the sentence and the suggestions.
  - Wave-game mode instead: one SVG line per word, with the ball, the target and the score.
  - A speech toast, a 5-line ticker, and a "Run finished" box.
- **Detection:** unchanged. `Runner.swift`, `Display.swift` and all of BreathCore are untouched.

**Files:** `Package.swift` (new `BreathView` target) · `Sources/BreathView/{LiveViewMessage,LiveViewModel,WebServer,LivePage}.swift` (new) · `Sources/BreathLink/{LinkStatus.swift (new),LiveSource.swift}` · `Sources/breathtalk/{WebDisplay.swift (new),BreathTalkCLI.swift,Options.swift}` · `Tests/BreathCoreTests/{LiveViewTests.swift (new),LinkTests.swift}` · `README.md`

**Verified by**
- `swift test`: 144 pass (134 before, plus 10 new functions; one is a 10-case table).
- **Headless Chrome screenshots** (throwaway profile, killed afterwards):
  - `sim "W" --web --speed 3`: settling, then • — —, the letter W, the "W → I need water in 2 s" countdown, then the speech toast.
  - `sim --game "[..] [-.]" --web`: the 4 word lines with the ball; "Yes", then "help".
  - `replay sessions/live-20261205-151436.ndjson --web --speed 8`: real breaths, T then N5, and the bad-signal banner once the recording's beats stop.
  - `live --local --web --no-record` plus `fake-bridge "W" --host 127.0.0.1`: Phone fake-bridge connected, Band simulated · streaming, W, then "I need water". Killing fake-bridge brought up Phone waiting, "no beats for 9 s" and both banners.
- **curl:** `/state` returns JSON. A request with `Host: evil.example` gets 403.

## Decisions
- **Testable code lives in a new `BreathView` library**, so tests reach it. It depends on BreathLink for `LinkStatus`.
- **Event text comes from `Describe`** in the CLI target. `WebDisplay` passes it into the model, so the page and the terminal print identical lines.
- **Every message also refreshes the server's snapshot,** so a page opened mid-run (or reconnecting) gets the full state, the last 40 s of wave, 90 s of breaths and 50 log lines.
- **Host header check (DNS rebinding):** only `localhost`, `127.0.0.1` and `[::1]` are served. That stops a web page that rebinds its own name to 127.0.0.1 from reading health data.
- **`--no-wait` skips both waits:** the one before playing and the "keep the final screen up until q" after sim and replay. It keeps scripted runs from hanging. `--speed 0` is refused with `--web`.
- **Quality score** (display only): SNR 2.5 dB → 0 and 10 dB → 100. Without SNR, good is 80, fair 50 and bad 15. After 5 s with no beats it's capped at 10. The bad banner uses `QualityGate.level == .bad`.

## Gotchas
- `sessions/live-20261205-143952.ndjson` (the plan's example) is an empty file, as are `143031` and `144215`. Use `151436` or `150318`.
- `keys --web` was not exercised by hand, because it needs a real TTY. The code path is the same as sim, except it doesn't hold after the run.
- The page is a Swift raw string (`#"""…"""#`). Don't put `"""#` in it. Check the JS with `node --check` after extracting `<script>`.

## Open questions for Steven
1. **Network:** loopback only, or a `--web-lan` option so a second laptop or phone can show the page?
2. **Browser:** should `--web` open the browser itself (`--open`)?
3. **Waiting:** is it OK that replay, sim and keys wait for the first page by default?
4. **Score:** keep the 0–100 score, or show only good/fair/bad?
5. **Phrase board:** should its grid appear on this screen, or is that the phrase-board branch's job?

## Likely conflicts with the parallel branches
`Package.swift` (targets), `BreathTalkCLI.swift` (`play()` and usage), `Options.swift` (`booleanFlags`), `LiveSource.swift` (additive), `README.md`. If calibration or phrase-board add engine state, wire it into `LiveViewModel.state` and the page.
