# Handoff: Word Waves, the ball-on-the-lines breathing game (BreathTalk)

**Status:** Phase 2 of 3 complete · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio` · `breathtalk` (nothing committed yet)
**Next up:** Phase 3: iPhone Bridge Game tab (SwiftUI Canvas waves, on-phone engine, hold-to-breathe).
**Plan:** `~/.claude/plans/modular-giggling-bird.md`

## The game
Each round offers 4 words. Each word has its own wave line of 2 breath hills: short (deep 1–2 s inhale) = narrow hill, long (slow 5–6 s) = wide hill, so the lines are short·short, short·long, long·short and long·long. Every breath moves the ball along the lines that still match, and the last line left is the word. It's spoken right away and the band buzzes. Morse stays as the default mode; the game is `--game` (engine `Config.mode = .game`).

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Core game in BreathCore + tests | ✅ done |
| 2 | Terminal: `--game` panel, flags, board/README | ✅ done |
| 3 | iPhone Bridge: Game tab (Canvas waves), on-phone engine, hold-to-breathe | 🔜 next |

## Phase 1: core game (2026-12-05)
**Done**
- `WaveGame` (round state machine, paging, timers, challenge score, `Ball`).
- `Vocabulary.choices(after:excluding:now:)` and `PhraseBoard.gameOrder`.
- Composer `wordChoices()`, `say(choice:)` and public `endSentence()`.
- Engine `Mode` (`.morse` / `.game`), `EngineOutput.game`, `engine.ball` and `isSettling`.
- `BreathEventDetector.pendingSince`.
- `BreathSimulation` ends a code on a game pick or reset.
- CLI flags `--game`, `--choices 4|8`, `--challenge`. Plain and panel logs print game events.

**Files touched**
- `BreathTalk/Sources/BreathCore/Game/WaveGame.swift` (new)
- `BreathTalk/Sources/BreathCore/Engine/BreathTalkEngine.swift`
- `BreathTalk/Sources/BreathCore/Language/{Vocabulary,Composer,PhraseBoard}.swift`
- `BreathTalk/Sources/BreathCore/Pipeline/BreathEventDetector.swift`
- `BreathTalk/Sources/BreathCore/Sources/BreathScript.swift`
- `BreathTalk/Sources/breathtalk/{BreathTalkCLI,Options,Display}.swift`
- `BreathTalk/Tests/BreathCoreTests/GameTests.swift` (new)

**Verified by**
- `swift test`: 134 pass (114 before plus 20 new).
- `breathtalk sim --game "[..] [-.]" --vocab <missing file>` speaks "Yes", "help" on 10/10 seeds at noise 1 and 2/10 at noise 2. Morse also breaks down at 2× noise.

**Decisions**
- Fixed-length patterns (2 breaths → 4 words, 3 → 8). No line is the start of another, so a word fires on its last breath with no pause, and one sigh can't pick a word.
- **An unsure breath (near the cutoff) counts as its likelier reading**, as in Morse. The plan first said to refuse it, but on synthetic heart rate that sent the ball back on about 1 breath in 4. The panel marks it "unsure" instead.
- Timers: half a word then a quiet spell sends the ball back (heart rate 16 s, `hr` source 24 s, spacebar 10 s). A quiet round pages to the next 4 words (25 / 35 / 15 s). 45 s with no word ends the sentence. Timers are held while the detector settles.
- Word ranking:
  - At the start of a sentence, phrases and board entries lead in `PhraseBoard.gameOrder` order, so the first round is Yes · No · I need water · I'm in pain.
  - Mid-sentence, bigram followers come first, then words. Phrases and board entries drop back, and the word just said is left out.
- Challenge targets are seeded: `--seed` in `sim`, otherwise the clock.

**Gotchas**
- `SymbolKind.rawValue` sorts `-` before `.` in ASCII. Pattern order is computed on bits, not strings.
- The CLI loads the saved `~/Library/Application Support/BreathTalk/vocabulary.json`, which has a learned "t", so the CLI's choices differ from the tests' seed vocabulary. For repeatable sims, pass `--vocab <missing file>`.

**Open:** emergency phrase in game mode (Morse keeps SOS), and 4 vs 8 choices by default (4 for now).

## Phase 2: terminal (2026-12-05)
**Done**
- The panel display draws a shared header with either a Morse body or a game body. The game body is a countdown ("new words in N s" / "next breath within N s" / settling), the challenge target and score, one wave row per word (`WaveRows`: narrow hill = short, wide = long, a ● on the lines still live), and what's been said.
- `--game`, `--choices` and `--challenge` work for `sim`, `keys`, `replay`, `live` and `fake-bridge` (shared `applyGame`). `sweep` refuses `--game`, since it measures Morse.
- `board` and the help text cover the game, and `BreathTalk/README.md` has a "Word Waves" section.

**Files touched:** `BreathTalk/Sources/breathtalk/{Display,WaveRows (new),BreathTalkCLI,Options,Live}.swift`, `BreathTalk/README.md`

**Verified by**
- `swift test`: 134 pass.
- Panel captured under `script` with `sim --game --challenge "[..] [-.]" --speed 15`: the rows, ball, dimmed lines, countdown and score render.
- Live link on this Mac: `live --local --game` plus `fake-bridge "[..] [-.]" --game --host 127.0.0.1` spoke "Yes", then "help", with 2 buzzes. The settle held the timers.

**Gotchas**
- `fake-bridge` needs `--game` too, so its simulated user follows game timing. Otherwise it waits out Morse's 16 s word gaps between words, and the Mac's 25 s page timer can turn the page first.
