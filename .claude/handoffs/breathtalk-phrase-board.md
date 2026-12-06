# Handoff: Gate G2, phrase board end to end (BreathTalk)

**Status:** Phase 5 of 5 complete (code done; on-device check pending) · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/phrase-board` · `bt/phrase-board` (not pushed)
**Next up:** Steven's on-device check with the band (below), then merge into `breathtalk`.
**Plan:** `.claude/runs/plan.md` (full: `~/.claude/plans/repo-jynx-hub-syncbio-private-you-zesty-candle.md`)

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Phrase gap that allows for detection lag | ✅ done (`7141aac`) |
| 2 | Final board (H "Please help me"), codes, vocabulary merge | ✅ done (`d42bc0a`) |
| 3 | Mac → phone `board` / `screen` messages | ✅ done (`2726e37`) |
| 4 | Bridge Talk + Phrase board sections | ✅ done (`1eb1ec5`) |
| 5 | Docs and handoff | ✅ done (`ccdfe2c`) |
| – | Code-review fixes | ✅ done (see git log) |

## What shipped (2026-12-05)
- **Decoder:** `MorseDecoder.Config` gains `phraseGap` and `breathLag`: beats 19 s / 4.5 s, once-a-second HR 28 s / 8.5 s, and spacebar 10 s / 0. `tick(…, holdForPhrase:)` uses the phrase gap only when the word so far is a shortcut. A letter is now reported on its own tick, so the engine knows the word is a shortcut before the gap is checked.
- **Engine:** passes `holdForPhrase: composer.phraseCandidate != nil` and exposes `phraseCountdown` (`speaksIn`, `startBreathWithin = speaksIn − breathLag`).
- **Board:** 13 phrases, core six first: Y, N, P, W, **H Please help me**, C, then M U R B F L TY. `Phrase.code` and `.breaths` are added, and `gameOrder` includes H. `VocabularyData.addingMissingBoardPhrases()` runs when a saved vocabulary loads, and never overrides an entry whose text or shortcut is already taken.
- **Link:**
  - `BridgeMessage.board(phrases:emergency:)` is sent when the phone links.
  - `.screen(ScreenState)` is sent by `LiveSource.show` only when the screen changes.
  - The new types live in `BreathLink/ScreenState.swift`.
  - `Runner` gets a `publish` hook, and `live` wires it.
  - `fake-bridge` prints the board and screen changes.
- **Bridge:** `PhraseBoardView.swift` adds `TalkSection` and `PhraseBoardSection` with a countdown ring, shown in the Bridge tab once the board arrives. `BridgeModel` stores `board`, `screen` and `countdownFrom`, and clears them on disconnect.

## Verified by
- `swift test`: 153 pass (134 before).
- Sim on beats:
  - `W{PAUSE 12}` speaks at letter + 12.0 s.
  - `W{PAUSE p}A` never speaks the phrase for p ≤ 6 on seeds 1–10. At p = 7–8 it can, which matches the promised window of 7.5 s after the letter.
  - Seed 7 reads W as R, an accuracy issue that isn't in scope here.
- Sim with `--signal hr`: `W{PAUSE 20}` speaks, `WA` spells, and p ≤ 8 is safe.
- Live on this Mac: `live --local` + `fake-bridge "W{PAUSE 12}"` spoke "I need water". The fake phone got the board, then "phrase W highlighted · speaks in 12 s, breathe within 8 s", then "spoke". `"WA"` spoke "wa". Replaying both recordings gave the same result.
- `Bridge/Typecheck/typecheck.sh` passes, and so does `xcodegen generate` + `xcodebuild -scheme BreathTalkBridge -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`.

## On-device check (Steven)
1. Run `swift run breathtalk live` and link the phone. The Bridge tab shows Talk and the Phrase board.
2. Breathe W (`.--`) and stay still. The W row lights up with the ring, and the Mac says "I need water" about 12 s after the letter.
3. Breathe W, then A right after the letter shows. The phrase must not fire, and the Mac says "wa".
4. Run `breathtalk replay sessions/live-….ndjson`. It should give the same words.

## Decisions (defaults taken, as Steven hasn't answered the plan's questions yet)
- H → "Please help me". It is distinct from SOS's "I need help now".
- The phrase on beats comes ~12 s after the letter instead of ~9 s, so a late breath can't lose.
- No extra buzz when a phrase is spoken. Letters still buzz.
- The board goes inside the Bridge tab's Form. f38b721 added a TabView, so a separate Talk tab would also be easy later.

## Code-review fixes (2026-12-05)
- The board sent to the phone comes from the live vocabulary (`BoardPhrase.board(for:)`), so edited phrases show as edited and a shortcut that no longer speaks a phrase isn't listed. Loading also gives a learned (said-twice) board phrase its board shortcut. A phrase the user wrote keeps its own shortcut.
- When a phone links, the Mac sends the board and leaves the screen to the next `show` (within a tick), so an old screen can't overtake a newer one.
- `phraseCountdown` is nil while a breath is forming (the phrase waits for it). `breatheWithin` rounds down because it's a deadline.
- `ScreenState.phraseText` lets the phone's Talk section show the countdown for a learned phrase that isn't on the board.

## Gotchas
- While still, a normal breath can briefly make the detector "pending", which hides the countdown for ~3 s (seen in the live fake-bridge run). That's correct, since the phrase waits, but it's visible. If it bothers people on the device, keep the row highlighted with a "waiting for your breath" caption instead.
- The panel and the phone show the window to *start* a breath (`breatheWithin`), not the time until speech. Keep that, because detection lag is physiological.
- `ScreenState` seconds round up, so 0 never shows before the phrase.
- Sims for repeatable results need `--vocab <missing file>`, because the CLI otherwise loads the saved vocabulary.
- The thresholds are synthetic. Retune `phraseGap` and `breathLag` on the first real W recording.

## Files other worktrees likely share
`BreathTalkEngine.swift`, `MorseDecoder.swift` (calibration, accuracy); `BridgeMessage.swift`, `LiveSource.swift`, `LiveSession.swift`, `Runner.swift`, `Display.swift`, `BreathTalkCLI.swift`, `Live.swift`, `BridgeModel.swift`, `BridgeView.swift` (live-screen, demo-mode); `PhraseBoard.swift`, `docs/project/breathtalk-plan.md`, `BreathTalk/README.md` (pitch, demo-mode). All changes there only add things.
