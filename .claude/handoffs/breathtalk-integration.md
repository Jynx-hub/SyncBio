# Handoff: BreathTalk integration (five feature branches → `bt/integration`)

**Status:** Phase 1 of 1 complete · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/integration` · `bt/integration` (not pushed)
**Next up:** Steven reviews, then fast-forwards `breathtalk` to `bt/integration` (it's based on breathtalk's tip, 7ac238b). Merge `bt/calibration` here once it's finished.
**Plan:** `~/.claude/plans/jiggly-twirling-map.md`

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Merge pitch, accuracy, phrase-board, live-screen and demo-mode, fix what the combination broke | ✅ done |

## Phase 1: merges and glue (2026-12-05)
**Base:** 7ac238b, breathtalk's tip, one commit past f38b721 (which the branches forked from). It brought the silent-by-default terminal (`--speak`).

| Commit | What |
|---|---|
| `f59498d` | merge bt/pitch (clean) |
| `4b17eb6` | merge bt/accuracy (clean) |
| `0c95420` | merge bt/phrase-board. Conflict in `BreathTalkCLI.swift` `play()`: kept the `publish:` parameter and 7ac238b's mute line |
| `ffa5c4e` | merge bt/live-screen. Conflicts: `Options.swift` (flag union), `play()` (web TeeDisplay plus `publish:`) |
| `6b0a6fd` | G1: the page's phrase countdown uses `engine.phraseCountdown` (19 s phrase gap), plus "breathe within N s" |
| `73b6083` | merge bt/demo-mode. Conflicts: `Options.swift`, `play()` (`publish:` + `tag:`), `Runner.swift` (quiet catch-up skips the frame and the publish), `LiveSource.acceptLink` (board-first send + `LinkNotice`) |
| `f0f9cd1` | G2: `demo --web` shows as live (no page wait or hold); `LiveSession.linkStatus` is shared; frames carry `link` |
| `af94f65` | G3: demo speaks by default (`speakByDefault`); sim, keys, replay and live stay silent unless `--speak` |
| `57ba3ad` | G4: `breathtalk <cmd> --help` / `-h` prints the usage |
| `5440ad0` | G5: devpost.md and qa-prep.md say 213 tests |

**Verified by:**
- `swift test` after every step: 136 → 136 → 173 → 192 → 202 → 203 → 212 → 213, all passing.
- `Bridge/Typecheck/typecheck.sh` passed after every step.
- The sims:
  - `sim "W{PAUSE 12}" --mute --plain --speed 0 --vocab /tmp/none.json` → letter W at 71.9 s, then "I need water" at 83.9 s.
  - `sim "WA"` → "wa".
- `accuracy --help`, `demo --help` and `replay --help` print the usage with ACCURACY, DEMO and LIVE SCREEN (`--web`).
- `accuracy sim` → 20/20.
- `demo --script "W" --check` passes.
- Web checks, loopback and curl only:
  - `sim … --web` reports phrase remaining 11.9 s and breatheWithin 7.4 s at the letter.
  - `demo … --web` shows the phone connected, the band streaming and beats counting.
  - A foreign Host header gets 403.
- An unsigned `xcodebuild` for iOS succeeded (`xcodegen generate` first).

**Decisions:**
- **Merge commits** hold only the conflict resolution. Each cross-branch fix is its own commit after the merge that exposed it.
- **Demo on the page:** shows as LIVE, with no "demo" tag. That matches demo's "plays exactly like live" goal.
- **Speech:** the silent default stays for everything that goes through `play()` except demo. Accuracy has its own speaker and still speaks prompts unless `--mute`.

**Gotchas:**
- A bare `breathtalk` ref is ambiguous with the `BreathTalk/` directory on this case-insensitive disk. Use `refs/heads/breathtalk` or a SHA.
- `accuracy` doesn't read `--speak`, so `accuracy --speak` fails as an unknown option. The same goes for `demo --check --mute`. Both predate the merge.
- Calibration will touch `MorseDecoder`/`BreathTalkEngine`, `LiveSource`/`LiveSession` and `BreathTalkCLI`. If it adds engine state, wire it into `LiveViewModel.state` and the page.

**Open / blocked:**
- Nothing has been run on a real band.
- The phrase-board grid isn't on the projector page (live-screen's open question 5).
- The pitch docs' TODOs still name each branch.
