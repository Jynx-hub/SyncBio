# Handoff: Word Waves start gate (deep breath or Go) + background band settling

**Status:** Phase 3 in progress (device build OK, waiting on the phone) · **Last updated:** 2026-12-05
**Repo / branch:** `/Users/stevenortega/SyncBio-worktrees/dev` (a worktree of SyncBio) · `dev`, level with `origin/dev`. Phases 1–2b are committed and pushed (`c2ab13b`). Phase 2c (the start guide) is **uncommitted**, and so is the unfinished ball-lead code from `breathtalk-ball-lead.md`.
**Next up:** Phase 3: Steven runs the phone checklist below on the installed build, then commit 2c and push

## Phases
| # | Phase | Status |
|---|-------|--------|
| 1 | Start gate + Go button + background settling, committed | ✅ done |
| 2 | Fix "words change on their own every ~30 s" (false deep-breath starts) | ✅ done (`c2ab13b`) |
| 2b | Ball goes up on the inhale, down on the exhale (band) | ✅ done (`c2ab13b`) |
| 2c | Start guide screen | ✅ done (uncommitted) |
| 3 | Rebuild on the phone, confirm, commit, push `dev` | 🟡 in progress |

## The problem
Steven: the game "keeps auto starting, not looking for a start command like a big exhale". He wanted a Go button too, and the band's settling ("initializing") should always keep running in the background.

## Phase 1: what shipped (2026-12-05)
Commits on `dev`:
- `3029bc7` **bridge: settle the band in the background, a new game keeps it.** `BreathPipeline.sawSamples`, plus the `BreathTalkEngine(…, pipeline:)` init and `BreathTalkEngine.makePipeline(config:)`. `GameModel.bandPipeline` takes every band sample, whichever input is on, and a New game on the band keeps the detector it already has. (This was uncommitted work from an earlier session; I committed it as is.)
- `5dc37b6` **game: wait for one deep breath or Go before breaths count.**
  - `WaveGame.started`, plus the events `.started` and `.notStarted(Symbol)`. Before the start, `receive` returns `.notStarted` unless `deep: true`. A deep breath starts the game and picks nothing. `tick` holds every timer, so there's no paging and no idle while it waits. `refreshRemaining` is nil while it waits.
  - `WaveGame.start(now:)` is the Go path.
  - **Reset to not started:** `dealReplies` (every reply menu waits for its own start), and the `.idle` rule (a new sentence after 45 s of quiet).
  - **Not reset:** a vocabulary `deal` after a pick, and a reply `.restart`.
  - **Engine:** `BreathTalkEngine.start()` for Go. `isDeep(breath)`: on band input, peak·sigma ≥ `deepBreathFactor` (2.0) × the detector's `thresholdHigh`. On timed input, held ≥ `deepBreathHold` (4 s). `.started` buzzes the band.
  - **Bridge:** `GameModel.go()`, `waitingForStart`, and new message text. `GameView.goButton` is the green Go button, shown above the input area while waiting.
  - **CLI:** after settling, `Display` shows "settled, one deep breath starts the game" (`Describe.startHint`). The CLI has **no Go key**; only the deep breath works there.
  - **Note:** this generalized an uncommitted reply-only version (`replyStarted` / `.replyStarted` / `.replyNotStarted`), which is now renamed to `started` / `.started` / `.notStarted`.
- `36f9810` **live: log reply breaths and the menus sent to the phone.** `ReplyRelay` gets `note(…)` lines.

**Verified by:** `swift test` in `BreathTalk/` (253 tests pass) and `bash Bridge/Typecheck/typecheck.sh` (clean). Not tried on a real phone or band yet.

**Tests changed:** older game tests now press Go first (`game.start(now: 0)` after the first deal; `engine.handle(.tick(0)); engine.start()` in engine-level helpers and in `LiveViewTests.run`). The simulated breather (`BreathSimulation.perform` in `BreathScript.swift`) presses Go once the detector settles. New tests: `nothingCountsUntilADeepBreathOrGo` and `anIdleSpellWaitsForTheNextStart`.

## Phase 2: words changing on their own (2026-12-05)
**Report:** on the phone, the words changed by themselves about every 30 s without Go.
**Root cause:** on band input, ordinary breaths cleared the 2× "deep breath" bar. I replayed `sessions/live-20261205-195420.ndjson` (40 min, tonight's test) through a band game engine with no Go. It **started itself 8 times**. Short breaths peaked at 2.2–3.9× `thresholdHigh` and normal long ones at 2.0–2.8×. After each false start it paged every ~22 s (`perSecondHeartRate.refreshAfter`). Pages only stopped after a pick plus 45 s idle, so one run paged for 9 minutes. The hold-button input was fine: 5 simulated minutes with no Go dealt once.
**Fix:**
- `BreathTalkEngine.isDeep(_:_:)`: on the band, a deep breath must classify as **long** and peak ≥ `deepBreathFactor` × threshold. `deepBreathFactor` is now **3.0** (was 2.0). Timed input is unchanged (hold ≥ 4 s).
- `WaveGame.tick`: 45 s (`idleAfter`) with no breath now re-locks the game even when no word was picked. It returns the new `GameEvent.stopped` and keeps the same words on screen. With a pick, it's still `.idle` (new sentence).
- `.stopped` is handled in `GameModel.describe`, `Display`, and `LiveViewModel`. The phone's messages now say "one long deep breath".
**Replay after the fix:** 3 starts in 40 min (long breaths at 3.2×, 4.0×, 4.4×: probably real deep breaths), and 2 pages instead of ~40.
**Files touched:** `Sources/BreathCore/Engine/BreathTalkEngine.swift`, `Sources/BreathCore/Game/WaveGame.swift`, `Bridge/Sources/GameModel.swift`, `Sources/breathtalk/Display.swift`, `Sources/BreathView/LiveViewModel.swift`, `Tests/BreathCoreTests/GameTests.swift` (new: `aStartWithNoBreathsStopsInsteadOfPaging`, `aShortBreathNeverStartsTheGame`).
**Verified by:** `swift test` (255 pass), `bash Bridge/Typecheck/typecheck.sh` (clean), and the replay above (a throwaway probe test, deleted afterwards). Not yet on the phone.

**Follow-up (same day):** the ring at the top still said "settling" after Go. `GameModel.refresh` now shows the settling countdown only while the game hasn't started. After Go it shows the game's own timer: "new words", held full until the band settles, then counting down. Typecheck clean.

## Phase 2b: ball up on the inhale, down on the exhale (2026-12-05)
**Report:** on the band, the ball "doesn't move smoothly, it still starts at one": it sat pinned at the start, then jumped. Steven wants up on in, down on out.
**Root cause:**
- `BreathTalkEngine.ball` clamped the height at `max(0, …)`, so the ball sat flat on the lane through every exhale (44% of the time on `live-20261205-195420`).
- `forming` ran on the live clock while the height showed the trace 1.75 s back, so the ball slid along the hill before it rose.
**Fix:**
- **Engine:** the height is signed and eased into −0.8…1.2 (`ballRange`, `ballHeight`, tanh, so it's 1:1 near rest). A hard clamp held it stuck at the top or bottom 54% of the time, because this band's trace swings ±6–10 bpm against the 4 bpm threshold. `forming` now counts on the shown clock (`now - traceDelay`).
- **Phone:** `WaveLayout.ball` uses the signed height and is clamped to the card. The halo swell is `max(0, …)`.
- **Tests:** `theBallGoesUpOnTheInhaleAndDownOnTheExhale`, `theBallSlidesAlongTheHillOnlyOnceItVisiblyRises`.
**Replay (throwaway probe, deleted):**
- Pinned on the lane: 44% → 1.8%.
- Below the lane: 43% of the time.
- Near the edges: 33%.
**Files:** `Sources/BreathCore/Engine/BreathTalkEngine.swift`, `Sources/BreathCore/Game/WaveGame.swift` (doc), `Bridge/Sources/GameView.swift`, `Tests/BreathCoreTests/GameTests.swift`.
**Verified by:** `swift test` (257 pass) and `bash Bridge/Typecheck/typecheck.sh` (clean). Not yet on the phone.
**Known, left alone:**
- **Lag:** heart rate still trails the breath 2–4 s, plus `traceDelay` 1.75 s. The real fix is the `breathtalk pace` measurement (`breathtalk-steer-game.md`).
- **Jumps:** about once a minute, the detector's trace jumps 7–10 bpm in one point when it re-primes after a too-long rise (`maxEventSeconds`). `BallMotion`'s spring turns each into a ~0.6 s glide.

## Decisions
- **"Big exhale" means a big deep breath.** Breaths are detected from the heart-rate rise on the inhale, so an exhale on its own can't be seen.
- **Go before settling is allowed.** It marks the game as started, and breaths count once settling ends.
- **Any 45 s quiet spell re-locks the game** (phase 2 extended this to starts with no word picked). This was my call, not Steven's. Drop the `started = false` in `WaveGame.tick`'s idle branch if he doesn't want it.

## Gotchas
- Checking a partial commit from a `git archive` of `BreathTalk/` alone makes 3 `ReplyRelayTests` fail ("python3 reply server didn't start"). They need `breath_language_server.py` from outside that folder. This is environmental, not a bug.
- The git stash is shared across worktrees, so never use a bare `git stash`. For partial staging I used `git hash-object -w` + `git update-index --cacheinfo`.

## Open / for Steven
- Push `dev`? (Not done; he only asked to commit.)
- Is 3× plus long right on the real band? If a real deep breath doesn't start it, lower `deepBreathFactor` to ~2.8. Ordinary long breaths reached 2.8× on tonight's recording, so going lower brings the false starts back.
- Want a Go key in `breathtalk live --game` too (e.g. Enter)?

## Phase 2c: start guide screen (2026-12-05, uncommitted)
**Ask:** Steven wants a screen that guides the start breath and shows when you did it.
**Done:**
- **Engine:** `BreathTalkEngine.startDepth` (0…1, or nil). On hold input it's held time ÷ `deepBreathHold`. On the band it's the shown trace ÷ (`deepBreathFactor` × threshold). It's nil once started, and while the band settles.
- **Model:** `GameModel` gets `startDepth`, `settling`, `startedAt`, `startedByBreath` (false when Go did it), `missedStartAt` (set by `.notStarted`), and `startHoldSeconds`.
- **Screen:** `GameView.StartGuide` overlays the word card while `waitingForStart`:
  - A paced circle: 4 s in, 6 s out, until a breath begins. Then it follows the breath, and a ring fills with `startDepth` (orange, turning green at full).
  - Prompts: "Breathe in slowly…", then "Keep breathing in…", then "Deep enough! Now breathe out". After a breath that wasn't deep enough: "Almost: make it longer and deeper".
  - A 3-step row (Breathe in deep, Breathe out, Start), plus "Or press Go".
  - On start, a green check with "You did it!" ("Started" for Go) shows for 2.5 s, then fades.
  - The canvas's big "Go" settle flash is hidden while the guide is up; the green frame still shows.
- **Test:** `theStartGuideFillsAsAHeldBreathGetsDeep`.
**Verified by:** `swift test` (258 pass), typecheck (clean), and a macOS ImageRenderer render of the guide states with a stand-in model. Not yet on the phone.
**Note:** on the band a full ring means deep enough, but the breath must also classify as long, so the start lands when the breath is reported.

## Phase 3: phone check (2026-12-05, in progress)
**Done:**
- `swift test`: 257 of 258 pass. The one failure is `theBallRidesTheTraceBetweenBeats`, and it comes from the **unfinished ball-lead code** (`ballLeadSeconds` / `traceSlope` in `BreathTalkEngine`, from `breathtalk-ball-lead.md`), not from the start guide. With `ballLead = 0` all 258 pass.
  - **Bug:** when beats pause, `traceSlope` runs out of points (it needs ≥ 3 inside the 1 s `slopeWindow`) and goes nil. The lead drops to 0, so the ball sinks below where it was instead of holding still. That's ball-lead Phase 2 work.
- Typecheck is clean. `xcodegen generate` + `xcodebuild -destination 'generic/platform=iOS'`: **BUILD SUCCEEDED** (signed). The project file didn't change.
- **Not installed:** `devicectl` lists "Steven phone" as `unavailable` (not plugged in, or not on the same network).
**Open:**
- **Installed and launched on the phone** (`com.syncbio.breathtalk.bridge`, Debug, built with `-scheme BreathTalkBridge`; the first scheme `xcodebuild -list` shows is `BreathCore`, a library, so always name the scheme). **`BreathTalkEngine.ballLead` is set to 0 in the working tree for this build** (it was 1.5). Ball-lead Phase 2 should set it back once the lead holds when beats pause.
- **Phone checklist (band):**
  1. Settle, don't press Go, breathe normally for 2+ min. The words must not change, and the guide ring should rarely fill.
  2. One long, deep breath: the ring goes green, then "You did it!", and the game starts.
  3. Quiet for 45 s after the start with no pick: the game re-locks and the guide comes back with the same words.
  4. Press Go: "Started" shows, then the ring switches from settling to the game timer.
  5. Hold input: hold 4+ s to start, and a short hold shows "Almost…".
- After it passes: commit 2c (and the ball lead, if kept), then push `dev`.
