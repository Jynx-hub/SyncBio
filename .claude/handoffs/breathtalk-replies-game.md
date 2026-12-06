# Handoff — dev merge + AI replies in the phone's Word Waves

**Status:** all phases complete · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/dev` (Steven's `dev` worktree) · `dev`
**Next up:** Steven tries it on the phone with the band (steps below). Raise the server timeouts if band rounds keep expiring.
**Plan:** `~/.claude/plans/for-this-can-we-tranquil-dragonfly.md`

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Merge `breathtalk` into `dev` (2 conflicts) | ✅ `eef5d4c` |
| 2 | Reply rounds in `WaveGame`/engine; link messages | ✅ `618609b` |
| 3 | `ReplyRelay` in `breathtalk live`; `/state` transcript | ✅ `0a3cefa` |
| 4 | Phone Game tab: reply rounds, glow, confirm/cancel | ✅ `6743791` |
| 5 | Docs, handoff, push `dev` | ✅ |

## What shipped (2026-12-05)
**Merge.** `origin/dev` already had `breathtalk` up to `4497f38` (PR #11). Four commits were merged on top: pace, ball spring, start cue, bridge recording fix. The conflicts were `Runner` and the `BreathTalkCLI` call: both now take `cueStart:` and `hybrid:`.

**Steven's choices.**
- Word Waves is the breathing exercise.
- The third-dot confirm stays.
- `live` auto-polls for menus.
- The iPhone Game tab is the only screen.
- The Mac relays; the Python server stays loopback-only.
- The reply hook is built on the current pattern game.

**Flow.**
1. The caregiver makes a menu with `/suggest`, `/listen` or `/menu` on `breathcode/breath_language_server.py`.
2. `live`'s `ReplyRelay` polls `/state` once a second and sends `.reply(ReplyState)` to the phone.
3. The phone deals it as the next round once no word is part-way.
4. Each breath goes phone → `.replySymbol` → relay → `/symbol`, and the answer comes back as `.reply`.
5. Two breaths make the reply glow (`.preview`). A short breath confirms, and the phone speaks it through `engine.resolveReply(.confirmed)`. A long breath restarts the round.

**Files.**
- `BreathCore/Game/WaveGame.swift`: `dealReplies`, `resolveReply`, `ReplyOutcome`, events `.preview`/`.replyBreath`.
- `BreathCore/Engine/BreathTalkEngine.swift`: pass-throughs.
- `BreathCore/Language/BreathCodeClient.swift`: `ReplyState` is now Codable, with an init, `transcript` and `isOpen`.
- `BreathLink/BridgeMessage.swift`: `.reply`, `.replySymbol`.
- `BreathLink/LiveSource.swift`: `onReplySymbol`, `sendReply`, `isPhoneLinked`.
- `BreathLink/ReplyRelay.swift` (new).
- `breathtalk/Live.swift`: `replyRelay(for:)`.
- `--no-replies`.
- `Bridge/Sources/{GameModel,GameView,BridgeModel}.swift`.
- `breathcode/breath_language_server.py`: `/state` transcript.

**Verified.**
- `swift test`: 248 passed.
- Python: 37 passed.
- `Bridge/Typecheck/typecheck.sh`: passed.
- Unsigned iOS `xcodebuild`: BUILD SUCCEEDED.
- End-to-end: `breathtalk live --local` with a scripted phone and the offline server: menu → `..` candidate → `.` confirmed.

**Decisions.**
- **The server is the authority.** It owns the preview, the confirm and all resets. During a reply round the phone's step and page timers are off.
- **No retries.** A failed feed ends the round and cancels the menu.
- **One message type.** A single `.reply(ReplyState)` replaces the plan's three Mac→phone messages.
- **Relay location.** It lives in `BreathLink`, not the executable, so it's testable.
- **Joining part-way.** A phone that links mid-pattern doesn't get that menu.

**Gotchas.**
- `BreathCodeClient` throws `.busy` on overlap, so the relay serializes calls. A poll read before a breath's answer is dropped (the `answers` counter).
- Server timeouts are 20 s per symbol and per confirm. That may be tight with heart-rate lag on the band.
- A confirmed reply goes through `Composer.say(choice:)` as a phrase. It's appended to the sentence; replies aren't added to the vocabulary as new phrases.

**On-device check (Steven).**
1. Run `python3 breath_language_server.py` in `breathcode/`.
2. Run `swift run breathtalk live`, link the phone, and open the Game tab.
3. Run the `curl /menu` command from `docs/project/hybrid-mode-demo.md`.
4. Hold short-short: "Water, please." glows. Then short: it's said.

`--live-ai` uses OpenAI and costs money, so it needs Steven's go-ahead each time.
