# Handoff — BreathTalk Conversation tab

**Status:** Phase 1 of 2 complete · **Last updated:** 2026-12-06
**Repo / branch:** /Users/stevenortega/SyncBio-worktrees/conversation · `bt/conversation` (from `dev`, not pushed)
**Next up:** Phase 2 — Steven's on-device check before the demo: rebuild the Bridge to the phone, run the server with `--live-ai --phone-host 100.81.217.63`, try one question by voice and one by typing, and pick by breath and by tap.

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Build: server endpoints, log/ranking, transcriber, SilenceEndpointer, Bridge tab | ✅ done |
| 2 | On-device check (mic prompt, ATS over Tailscale, real transcription, breath pick) | 🔜 next (needs Steven + phone) |

## Phase 1 — Build (2026-12-05/06)
**Done:**
- **Reply server.** `POST /hear` takes a WAV/m4a upload of at most 2 MB, or `{"transcript"}`. `GET /conversation` returns the current exchange, and `POST /pick` is the tap fallback.
  - The rule cards open at once as the server's active menu. With `--live-ai`, AI cards replace them, but only if nobody has breathed on the menu yet.
  - Breath picks are logged by the server when `/symbol` confirms a card.
- **Log.** Picks go to `breathcode/.local/conversation_log.json`, which is gitignored and saved with mode 0600. Past picks reorder future cards, and up to 5 similar exchanges go to the AI as data.
- **New flags:** `--phone-host`, `--force-any-host`, `--fake-transcript`, `--transcribe-model`, `--log`.
- **Endpointing.** `SilenceEndpointer` lives in BreathCore. The Bridge's Conversation tab records with it, uploads, shows the cards with their codes, picks by breath through the existing relay or by tap, speaks the pick on the phone and keeps a copy in Documents.
- **Offline cards on the phone.** The phone has its own rule cards for when the Mac is unreachable.

**Files touched:**
- New:
  - `breathcode/conversation.py`, `conversation_server.py`, `transcriber.py`, `tests/test_conversation.py`.
  - `BreathTalk/Sources/BreathCore/Conversation/{SilenceEndpointer,ConversationWire,ConversationOffline}.swift`, plus the tests `SilenceEndpointerTests` and `ConversationWireTests`.
  - `BreathTalk/Bridge/Sources/Conversation{Model,View,Audio,Client}.swift`.
- Small edits:
  - `breathcode/breath_language_server.py` (lock wrappers, three routes, one `/symbol` hook, flags).
  - `ryan_adapter.py` (`context=`).
  - `BridgeApp.swift` (the tab) and `BridgeModel.swift` (`conversation`, band sinks, `.reply` routing, `linkLost`).
  - `project.yml` (mic usage string, ATS local networking), `.gitignore`, and the READMEs.

**Verified by:**
- `python3 -m unittest discover -s tests`: 86 OK (54 old + 32 new).
- `swift test`: 298 swift-testing + 30 XCTest (15 new) pass.
- `typecheck.sh`: OK.
- `xcodegen generate` + `xcodebuild … generic/platform=iOS CODE_SIGNING_ALLOWED=NO`: BUILD SUCCEEDED.
- Replay metric: identical to `/tmp/bt-baseline.json` on all 23 common sessions. Sim HI/YES decode, and sim accuracy and accuracy replay are unchanged (2 sessions newer than the baseline are only in the new run).

**Decisions:**
- **Codes stay `..` `.-` `-.` `--` plus a confirming `.`** (the existing `CODES` and `ResponseSelector`), so a pick takes 3 breaths. 1–2 breath codes would need a `ResponseSelector` change and every menu client changed; that's Steven's call, not done here.
- **Breath picks reuse the Word Waves path unchanged:** the phone detects the breaths, sends `replySymbol`, live's `ReplyRelay` calls `/symbol`, and the answer comes back as `.reply`. No changes to live, `ReplyRelay`, the engine or the detector.
- **`BridgeModel` gives a `.reply` to the Conversation tab only while it owns the menu** (or while `/hear` is in flight, or AI cards are pending). Otherwise it goes to the game, as before.
- **The phone runs its own `BreathTalkEngine`** (Morse mode, in-memory vocabulary, Morse routing switched off once settled) and uses only `.symbol` outputs. Breaths count only while the cards are up. No scanning.
- **The AI never swaps a menu that has started**, so a breath never lands on changed cards.
- **The phone's offline cards** (`ConversationOffline.swift`, which mirrors `offline_replies.py`) keep the screen from ever showing an error with no cards when the Mac is unreachable.

**Gotchas:**
- **ATS.** `NSAllowsLocalNetworking` is set. If iOS still blocks `http://100.81.217.63:8765`, the tab says "Can't reach the reply server". The fix is one line in `project.yml` (`NSAllowsArbitraryLoads: true` under `NSAppTransportSecurity`), then `xcodegen generate`.
- **The server must run with `--phone-host`**, or the phone can't reach it, because loopback only is the default. If the bind fails at startup (Tailscale off), the server warns and stays loopback-only.
- **A Word Waves reply round open on the Game tab holds the server's menu.** Conversation cards are then tap-only (`breath_pick:false`).
- **Model support is unverified.** `gpt-transcribe` with `extra_body={"keywords": …}` follows tasks.md and was not tested live. If OpenAI rejects it, uploads come back `heard:false` with "Please repeat." cards. Try `--transcribe-model gpt-4o-mini-transcribe`, which folds the keywords into the prompt.
- The test helper's server cleanup must capture the server locally. `self.server` in a cleanup closure deadlocked `shutdown()` across subTests.

**Open / blocked:**
- Not verifiable here: the real device run, the microphone prompt, ATS over Tailscale, real OpenAI transcription and AI swaps, and TTS on the speaker. All of this is Phase 2.
