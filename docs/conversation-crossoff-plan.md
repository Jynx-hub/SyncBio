# Conversation cross-off plan


## Context
The Conversation tab can already pick by breath / hold (`CardCrossOff` plus `armCross`, `applyCross`, `go` and `resetRound` in the model), but it doesn't look like the Game:
- The codes are small chips inside list rows.
- The beat strip sits inside the Replies section.
- "Go" and "Reset" are small buttons in a footer section.
- `disarmCross()` wipes the codes and round state as soon as a card is picked, so the screen never shows a final pick.

The goal is the Game's panel, with a big **Start** button, Reset and a clear final pick. Tap-to-pick stays as a fallback, and every pick still goes through `choose`, which sends `/pick` to the reply server on port 8765. Nothing new detects breaths: this reuses `CardCrossOff`, the calibrated `minPeak()` and the already-settled band pipeline. GameModel, CrossOffView, GameView, CrossOffGame, BreathTalkEngine and CardCrossOff.swift are not touched.

## Files
| File | Change |
|---|---|
| `Sources/BreathCore/Conversation/CardCrossOffBoard.swift` | **New.** Holds what the panel shows (when each card was crossed off, the pick, the beats so far). It survives `disarmCross()` and can be unit tested. |
| `Bridge/Sources/ConversationCrossOffView.swift` | **New.** The Game-style panel. |
| `Bridge/Sources/ConversationModel.swift` | Small additions. `armCross` is left unchanged. |
| `Bridge/Sources/ConversationView.swift` | Shows the panel in place of the card rows while cross-off is active; removes the old strip call and the Go/Reset section; applies the Start wording. |
| `Tests/BreathCoreTests/ConversationCrossOffFlowTests.swift` | **New.** Timed B/H flow tests plus board tests. |

Not touched: `project.yml` (only `NSAllowsArbitraryLoads`), `BridgeApp.swift` (all four tabs stay), and every BreathCore file that fists changes.

## 1. `CardCrossOffBoard` (new file in BreathCore)
A small struct that fills itself from `CardCrossOff.State`:
- **Stored values:** the code assignments, `crossedAt` (card slot → time it was crossed off), the beats read so far, the beat count, the picked slot, and how it was picked (`"breathhold"` or `"tap"`).
- **`observe(assignments, state, at:)`:** new cards start a fresh board. Cards that drop out of play get a timestamp; cards that come back (after Reset, or "no card has that code") lose it. This is the same rule GameModel uses.
- **`pick(slot:via:at:)`:** the first pick wins and later ones return false. It stamps every other coded card so they fade, and accepts a 5th card or later with no code (tap fallback).
- **`fade(slot, at:)`:** 0 while the card is still in play, rising to 1 over 0.4 s after it's crossed off.

It never switches over `BeatSymbol`, so fists adding a clench symbol can't break it.

## 2. Model changes (`ConversationModel.swift`)
- **New state:** `private(set) var board`, placed after the `keepPhoneLog` block (around line 71), away from where fists adds `clenchedAt` at lines 64–67.
- **New computed properties,** next to `crossLabel` (line 127):
  - `crossStarted`: whether the round has started.
  - `crossPanelVisible`: true while `crossPickable`, or while a pick is showing (stage is cards or picked).
  - Both go through `crossPickable` rather than checking the pick mode directly. fists widens `crossPickable` to cover clench, so the panel works in clench mode with no further edit.
- **State the panel reads:**
  - From the round, as today: started, current beat, how far through the beat, holding, cards still in play, reading, settling, start depth and signal warning, plus `crossRemaining` (time left in the beat).
  - From the board: the crossed-off set, the picked card and how it was picked.
- **`refreshCross()`:** also calls `board.observe(...)`.
- **`choose()`:** add `guard board.pick(...) else { return }`, so a tap while a breath pick is still being sent can't send a second `/pick`. The rest is unchanged: `disarmCross()`, then `client.pick`, with the offline fallback.
- **`closeCards()`:** resets the board.
- **Rename `go()` to `start()`:** it still calls `round.go()`. The only caller is the Go button, which is being removed.
- **Start wording:** the "press Go" text in messages comes from lines fists edits, so I leave those strings alone. A view-side helper, `ConversationCrossOffView.startWording`, turns "press Go" into "press Start" where messages are shown.

## 3. The new panel (`ConversationCrossOffView.swift`)
It copies CrossOffView and reuses `GameView.palette`, `GameView.litTint` and `GameModel.beatName` without changing them.
- **Look:** the same dark gradient card with rounded corners, in dark mode.
- **Header:** "Each beat: breathe (B) or hold (H)". If any card's code contains C, it adds "or clench (C)".
- **Rows:** one per card, inside an animated timeline view.
  - Crossed-off rows strike through and fade with the same opacity formulas as CrossOffView.
  - "reading…" shows on cards a forming breath would keep.
  - The picked row turns green with a speaker icon; cards with no code show a "tap" tag.
  - The whole row is a tap-to-pick button, disabled once something is picked. AI cards keep their AI tag.
- **Code chips:** split the code text on "·" and draw any letter, so nothing is hardcoded to B and H circles. B is filled, H is an outline, and C is a rounded square (ready for fists, matching its choice). Judged beats dim and the open beat gets a ring.
- **Beat strip:** same as the Game. The open beat has an orange pulse and a progress bar, and shows "holding" or "reading…" when they apply.
- **Status line:** shows the signal warning, or "Band settling: press Start…", or "Waiting for the start…", or "Beat X of Y · N s left".
- **Controls:**
  - Before the start: a big green **Start** button in the Game's Go style, with a thin "big breath to start" bar under it.
  - After the start: **Reset**.
  - Final pick: a green banner saying "Picked “…” (B·H), saying it…" while `/pick` is being sent, then "Said “…”". Rows stay visible.

## 4. `ConversationView.swift` edits
- **Line 18:** wrap the message in `startWording`.
- **Lines 29–32:** show the panel when `crossPanelVisible`, otherwise the card rows as today; remove the old `crossStrip` call.
- **Lines 44–45:** reword the footer to say Start.
- **Lines 50–61:** delete the Go/Reset section.
- **Left alone on purpose:**
  - `cardRow` and `codeChips` stay unchanged. Dots & dashes and plain taps still use them, and leaving them lets fists' edits apply cleanly.
  - `crossStrip` and `crossStatus` stay unused, with a comment saying "delete after the bt/fists merge". Deleting them now would make fists' clench edits there conflict.

## 5. Fists alignment and expected conflicts (updated after bt/fists phase C, 31829e6)
fists adds `PickMode.breathHoldClench` and `PickMode.isCrossOff`, and widens `crossPickable` to `pickMode.isCrossOff`. It passes `clench:` and `clenchExcursion: PhoneClench.effectiveThreshold` to `CardCrossOff` inside `armCross`, adds `clenchedAt`, `testClench()` and a "Clench (C) now" test button, and renders C as a rounded square in `codeChips`.
This branch does not define or rename any of those. The panel keys off `crossPickable`, so clench mode works in it unchanged; it draws any letter of the code (C as a rounded square, the same as fists); the header says "or clench (C)" when a code contains C; beat names come from `GameModel.beatName` (fists extends it).
- The footer is NOT reworded (fists rewrites those lines). It is only hidden while the panel is up, by wrapping it with a change on the `} footer: {` line and its closing brace, so the two edits do not touch.
- "press Go" in model messages is turned into "press Start" by `ConversationCrossOffView.startWording` at the one place the message is shown.
- `armCross`, `crossPickable`, `cardsMessage`, `applyCross` are untouched here.
After merging fists:
1. Move fists' clench flash (`clenchedAt`) into the panel (the old `crossStrip` copy of it is unused).
2. Delete the unused `crossStrip` / `crossStatus` in `ConversationView.swift`.

## 6. Tests (`ConversationCrossOffFlowTests.swift`)
They reuse the timed-breath helpers from `CardCrossOffTests` (`cards`, `big`, `normal`, `run`) with 7 s beats starting at 0. A breath counts for the beat it began in.
- **2 cards:** B picks card 1, H picks card 2, one beat.
- **3 cards:** B·B, B·H and H·B pick cards 1–3; H·H picks nothing and goes back to the first beat.
- **4 cards:** each of the four codes picks the right card.
- **5 or more cards:** only 4 get codes; every code still picks cards 1–4, and H·H picks card 4.
- **Start / Reset:**
  - Nothing counts before Start, and the round is running after it.
  - After an H beat, Reset clears the beats and puts all four cards back in play.
  - The beats after Reset are timed from the reset time, and B·B then picks card 1.
  - Start and Reset do nothing once a card is picked.
- **Board:**
  - Crossed-off times and the 0.4 s fade (half faded at 0.2 s, fully faded at 0.4 s).
  - Reset clears the crossed-off times, and new cards start a fresh board.
  - Tap fallback: a tap pick is accepted and fades the others; a later breath pick is rejected.
  - Tapping a 5th card works.
  - A breath pick flows through the board.

`ConversationModel` is only in the Xcode app target, not a Swift package target, so it can't be unit tested. The tap guard is tested through the board, and `choose` → `/pick` is checked by hand.

## 7. Verification
```bash
cd BreathTalk
swift test --filter 'ConversationCrossOffFlowTests|CardCrossOffTests|CardCodesTests'
swift test                          # full suite: Game tests must stay green
Bridge/Typecheck/typecheck.sh       # type-checks Bridge/Sources against the SDK stand-in (no Xcode needed)
cd Bridge && xcodegen generate && xcodebuild -scheme BreathTalkBridge \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
grep -n NSAllows project.yml        # only NSAllowsArbitraryLoads
```

- **Untouched-files check:** `git diff --stat dev` should show no changes to the Game files and only the new board file in BreathCore.
- **Merge rehearsal:** on a throwaway branch, `git merge --no-commit bt/fists`, check that the conflicts match section 5, then `git merge --abort`. Also `git apply --check -3` fists' uncommitted Conversation edits on a scratch copy, without touching the fists worktree.

**Manual check in the simulator, no band:**
1. Type a question; the panel shows chips.
2. Tap Start; the beat pulses and counts down.
3. Press "Breathe (B) now" in beat 1, then wait out beat 2. Rows strike through and fade, then "Picked…, saying it…" and "Said" appear.
4. The server log shows the `/pick`.
5. Reset mid-round brings every row back.
6. With 5 or more cards, a tap on a 5th card says it.
7. When AI cards replace the rule cards, the board restarts.
8. The Game tab behaves exactly as before.

No OpenAI calls in tests, no `git push`, no health values printed.
