# Handoff — BreathTalk fewer breaths per word

**Status:** Phase 1 of 1 complete · **Last updated:** 2026-12-05
**Repo / branch:** `~/SyncBio-worktrees/fewer-breaths` · `bt/fewer-breaths` (from dev `759ee35`, not pushed)
**Next up:** merge into dev after signal-confidence, breath-select, fusion and profile; then try it on the band (below).

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Context ranking, offline reply cards, word-cost eval | ✅ done |

## Phase 1 — context ranking, offline cards, eval (2026-12-05)
**Done:**
- **Python (`breathcode/`):** `offline_replies.py` holds the offline rules: "X or Y" / "X, Y or Z" → each option first, in the order asked; yes/no → Yes · No · I am not sure · Please repeat; how-are-you; what-do-you-need; fallback. Always ≤ 4 distinct cards, best first (codes go in list order, so the best gets `..`). `/suggest` without `--live-ai` now opens an offline menu (`"source": "offline"`) instead of 503, and `/state` carries its transcript. `/listen` stays 503 offline. An AI failure is still 502 with no menu. The legacy adapter path runs `rank_offered` so offered options take `..` and `.-`.
- **Swift core:** `ConversationContext.swift` (`HeardQuestion`, `RankingContext`) and `Vocabulary+Context.swift` (`ContextScorer`). `suggestions`, `nextWords` and `choices` take `context: RankingContext = .none`; `.none` scores exactly as before (a test sweeps prefixes and previous words).
  - The next word of a sentence said before: `+35 + 8·log2(1+n)` mid-sentence, and only `2 + 3·log2(1+n)` at the start (a nudge, so the board phrases stay on the first page). Whole entries are matched, so "I need water" isn't lifted by every sentence that starts with "I".
  - Fresh question (< 180 s): offered option `+45` (unknown options join as temporary entries and are never saved), question content word `+20`, Yes/No `+40` at the start of a yes/no question.
  - Morse only, mid-sentence: phrases `−80`, because their shortcut tier (up to +100) means nothing once a sentence has started.
  - A learned word said once (normally hidden as a possible typo) shows when the context points at it.
- **Composer:** `hear(_:)`, `heard`, and `ranksWithContext` (default true; false is the eval's "before"). The question is forgotten at `endSentence()` (idle or SPEAK) or after 180 s.
- **Engine:** one line in `dealReplies`: `composer.hear(state.transcript)` once a reply round is dealt.
- **Eval:** `WordCost.swift` plus `breathtalk word-cost [--passes N]`.

**Measured** (`breathtalk word-cost`, 12 sentences × 2 passes, 66 words):
```
before: morse 7.5 breaths/word (spelled 9.6) · game first choice 26% · first page 47% · 2.3 pages waited · 16 not offered
after:  morse 6.3 breaths/word (spelled 9.6) · game first choice 39% · first page 62% · 2.3 pages waited · 6 not offered
```

**Files touched:** `breathcode/{offline_replies.py, reply_assist_v1.py, breath_language_server.py, ryan_adapter.py, README.md}`, `breathcode/tests/{test_offline_replies.py, test_server.py, test_ryan_integration.py}`, `BreathTalk/Sources/BreathCore/Language/{ConversationContext.swift, Vocabulary+Context.swift, WordCost.swift, Vocabulary.swift, Composer.swift}`, `BreathTalk/Sources/BreathCore/Engine/BreathTalkEngine.swift` (1 line), `BreathTalk/Sources/breathtalk/{WordCostCommand.swift, BreathTalkCLI.swift}`, `BreathTalk/Tests/BreathCoreTests/FewerBreathsTests.swift`, `BreathTalk/README.md`, `BreathTalk/Bridge/README.md`.

**Verified by:**
- `swift test --scratch-path /tmp/bt-fewer-breaths-build`: 278 tests pass (258 + 20 new).
- `cd breathcode && python3 -m unittest discover -s tests`: 54 tests pass, every AI client mocked.
- `Bridge/Typecheck/typecheck.sh` passes.
- `.bt-replay-metric.py` output is identical to `/tmp/bt-baseline.json`: 23 sessions, 126 breaths, 90 letters, accuracy replay 2/20 (4/26 symbols), sim HI/YES decode, simulated accuracy 19/20/19, and every per-session `spoken:` line matches.

**Decisions:**
- Detection, `MorseDecoder` and `Vocabulary.continues` (letter disambiguation) are untouched, so breaths and letters can't move.
- Python decides the card order and Swift never reorders cards.
- There's no CLI flag to turn context off; `ranksWithContext` exists only for the eval.
- Skipped the optional plain `context:` line, to stay out of `Display.swift`.

**Gotchas:**
- In the live product the heard question only reaches the ranking through game-mode `dealReplies`. Morse mode gets the sentence-history and mid-sentence effects, not the question.
- Changing the bonus weights moves the pinned numbers in `WordCostTests`. Rerun `word-cost` and update both the test and this doc.

**Open:** nothing blocking. Weights were tuned on 12 hand-written sentences. Steven's real vocabulary.json will behave differently, so watch that board phrases stay on page 1.
