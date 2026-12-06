# BreathTalk demo — 50 simulated-band end-to-end runs

**Date:** 2026-12-06 · **Branch:** `demo` · **Result:** **batch 2 (after the σ fix, d96e5db): 48/50 passed (96%)**, which meets the ≥90% target. Batch 1 (before the fix) was 43/50 (86%); it is kept below as history, with its root cause.

## What one run does
Each run is one patient session on a headless iPhone 17 simulator, driven by XCUITest
(`Bridge/UITests/BridgeFlowUITests.swift`), with a simulated band and wearer (`Bridge/Sources/FakeBand.swift`,
DEBUG only, `-fakeBand YES`):

1. **Bridge:** the band checklist goes green (paired, worn, reading breaths). The next step becomes "Start calibration", or "Start talking" once a level has been saved (from run 3 on: simulator data persists between runs).
2. **Calibrate:** the wearer takes one big breath at each cue, and the level is saved. If it fails, the failure screen must
   offer a way forward.
3. **Game:** the wearer takes the start breath, then breathes on the target word's B beats and holds on its H beats. The
   word must be spoken into "You said".
4. **Conversation:** the caregiver's question is typed and sent to the reply server, and the reply cards appear (AI cards
   replace the rule cards). The wearer then breathes the target card's code, and that card must be the one picked.

The band is not replayed data. BreathCore's synthetic physiology (heart rate following lung volume, with PPG, HR and SNR
streams) goes into the app exactly where the SDK's streams go, so settling, calibration, the start gate and cross-off
detection all run for real on it. No health data was recorded or committed.

**Variation across runs:**
- **seed:** the run number.
- **noise:** 0.5, 1.0, 1.0, 1.5 in rotation.
- **Game target:** Yes, No, Help, Water in rotation (the board's first page; Water is the all-hold code).
- **Reply card:** 0–3.
- **Question:** 10 caregiver questions.

**Reply servers:** `breathcode/breath_language_server.py --live-ai`, one per simulator on 127.0.0.1:8775/8776 (runs 1–2 shared one, and run 1 saw run 2's cards: it passed, but with crosstalk), with
`BREATHTALK_REPLY_MODEL=gpt-5.4-mini`.

**Runner:** `Bridge/scripts/e2e.sh 50 2`, two simulators in parallel.

## Batch 2: after the σ fix (d96e5db)
Same 50 configurations as batch 1 (seed = run number), same live reply servers (`gpt-5.4-mini`; the logs hold 203 AI
cards and 97 rule cards), one server per simulator from run 1 (no crosstalk). Average run 191 s. Commit `d96e5db`
saves calibration's σ with the level, and the Conversation round uses minPeak × σ_cal / σ_round (see "Deeper cause"
under batch 1).

**Every batch 1 app failure now passes:** 25, 29, 45 (the round never started) and 33, 42 (a breath read as a hold).
No run locked out.

| Run | Seed / noise | Reply card (code) | What happened |
|---:|---|---|---|
| 9 | 9 / 1.0 | 2, "I want to rest." (H·B, an AI card) | Picked "Neither right now." (H·H): the breath on beat 2 was missed, so its beat read as a hold. |
| 26 | 26 / 1.0 | 2, "Either is fine." (H·B, an AI card) | Picked "Not right now." (H·H): the same miss. |

**Cause: the remaining threshold margin, not a new bug** (checked free):
- Card codes by slot are B·B, B·H, H·B and H·H (from the wearer trace: `1=BB 2=BH 3=HB 4=HH`). Screen
  card 2 is slot 3, H·B. Both runs lost the one deliberate breath on beat 2, like batch 1's runs 33 and 42.
- **Replayed free** (rules-only server, same seeds, wearer traced every state change): both pass. The wearer took its
  beat-2 breath about 20% into the beat (1.4 s), and the beat read B. A live run differs in timing (the AI cards replace the rule
  cards and re-arm the round), so the same seed can land either side of the margin.
- **Offline twin** (`SimulatedWearerCrossOffTests`' wearer, noise 1.0, 3.2 L deliberate breaths): at the default 6σ,
  H·B loses its breath in 5/200 trials and B·H in 11/200. At 5.0σ, 6 misses in 600; at 4.5σ and below, none in 600.
  Holds read as breaths once in 600 at every threshold from 3.0 to 5.0σ. So a lower big-breath level for in-use
  breaths would remove these misses at almost no cost. That is a tuning call for Steven, not changed here.
- Over both batches, reply card 2 at noise 1.0 is the weakest cell: 7/12 (3/6 in batch 1, 4/6 in batch 2). The next
  weakest is reply card 3 at noise 1.0 (10/12), and the other 10 cells pass 74 of 76 between them.

### Batch 2 results
| Run | Noise | Game target | Reply card | Question | Result | Secs |
|---:|---:|---|---:|---|---|---:|
| 1 | 1.0 | No | 0 | How are you feeling today? | ✅ pass | 193 |
| 2 | 1.0 | Help | 0 | Do you want the lights off? | ✅ pass | 196 |
| 3 | 1.5 | Water | 0 | Are you in any pain? | ✅ pass | 186 |
| 4 | 0.5 | Yes | 1 | Should I call your daughter? | ✅ pass | 186 |
| 5 | 1.0 | No | 1 | Do you want to sit up? | ✅ pass | 189 |
| 6 | 1.0 | Help | 1 | Tea or coffee? | ✅ pass | 189 |
| 7 | 1.5 | Water | 1 | What do you need right now? | ✅ pass | 192 |
| 8 | 0.5 | Yes | 2 | Is the room too cold? | ✅ pass | 187 |
| 9 | 1.0 | No | 2 | Do you want to watch TV or rest? | ❌ fail | 186 |
| 10 | 1.0 | Help | 2 | Would you like water or juice? | ✅ pass | 186 |
| 11 | 1.5 | Water | 2 | How are you feeling today? | ✅ pass | 212 |
| 12 | 0.5 | Yes | 3 | Do you want the lights off? | ✅ pass | 185 |
| 13 | 1.0 | No | 3 | Are you in any pain? | ✅ pass | 189 |
| 14 | 1.0 | Help | 3 | Should I call your daughter? | ✅ pass | 189 |
| 15 | 1.5 | Water | 3 | Do you want to sit up? | ✅ pass | 190 |
| 16 | 0.5 | Yes | 0 | Tea or coffee? | ✅ pass | 190 |
| 17 | 1.0 | No | 0 | What do you need right now? | ✅ pass | 192 |
| 18 | 1.0 | Help | 0 | Is the room too cold? | ✅ pass | 192 |
| 19 | 1.5 | Water | 0 | Do you want to watch TV or rest? | ✅ pass | 189 |
| 20 | 0.5 | Yes | 1 | Would you like water or juice? | ✅ pass | 189 |
| 21 | 1.0 | No | 1 | How are you feeling today? | ✅ pass | 192 |
| 22 | 1.0 | Help | 1 | Do you want the lights off? | ✅ pass | 192 |
| 23 | 1.5 | Water | 1 | Are you in any pain? | ✅ pass | 192 |
| 24 | 0.5 | Yes | 2 | Should I call your daughter? | ✅ pass | 192 |
| 25 | 1.0 | No | 2 | Do you want to sit up? | ✅ pass | 194 |
| 26 | 1.0 | Help | 2 | Tea or coffee? | ❌ fail | 190 |
| 27 | 1.5 | Water | 2 | What do you need right now? | ✅ pass | 189 |
| 28 | 0.5 | Yes | 3 | Is the room too cold? | ✅ pass | 189 |
| 29 | 1.0 | No | 3 | Do you want to watch TV or rest? | ✅ pass | 189 |
| 30 | 1.0 | Help | 3 | Would you like water or juice? | ✅ pass | 189 |
| 31 | 1.5 | Water | 3 | How are you feeling today? | ✅ pass | 193 |
| 32 | 0.5 | Yes | 0 | Do you want the lights off? | ✅ pass | 193 |
| 33 | 1.0 | No | 0 | Are you in any pain? | ✅ pass | 194 |
| 34 | 1.0 | Help | 0 | Should I call your daughter? | ✅ pass | 195 |
| 35 | 1.5 | Water | 0 | Do you want to sit up? | ✅ pass | 192 |
| 36 | 0.5 | Yes | 1 | Tea or coffee? | ✅ pass | 192 |
| 37 | 1.0 | No | 1 | What do you need right now? | ✅ pass | 188 |
| 38 | 1.0 | Help | 1 | Is the room too cold? | ✅ pass | 188 |
| 39 | 1.5 | Water | 1 | Do you want to watch TV or rest? | ✅ pass | 190 |
| 40 | 0.5 | Yes | 2 | Would you like water or juice? | ✅ pass | 190 |
| 41 | 1.0 | No | 2 | How are you feeling today? | ✅ pass | 187 |
| 42 | 1.0 | Help | 2 | Do you want the lights off? | ✅ pass | 187 |
| 43 | 1.5 | Water | 2 | Are you in any pain? | ✅ pass | 197 |
| 44 | 0.5 | Yes | 3 | Should I call your daughter? | ✅ pass | 186 |
| 45 | 1.0 | No | 3 | Do you want to sit up? | ✅ pass | 189 |
| 46 | 1.0 | Help | 3 | Tea or coffee? | ✅ pass | 189 |
| 47 | 1.5 | Water | 3 | What do you need right now? | ✅ pass | 194 |
| 48 | 0.5 | Yes | 0 | Is the room too cold? | ✅ pass | 194 |
| 49 | 1.0 | No | 0 | Do you want to watch TV or rest? | ✅ pass | 192 |
| 50 | 1.0 | Help | 0 | Would you like water or juice? | ✅ pass | 192 |

**48/50 passed.**

## After batch 2: background tab and real-band fixes (free tests only)

No paid runs: everything below was checked with `swift test`, the simulated wearer in virtual time, and free
rules-only E2E runs (no OpenAI key, `E2E_SKIP_SERVER=1`).

**Background Game (d598ae5).** Only the tab on screen acts on the band. Off screen, Game and Conversation only keep
their pipelines settled; leaving the Game pauses its round. Tests: `OffScreenBandTests`, plus the UITest now checks the
Game said none of the reply cards during the conversation. Free E2E: 4/4.

**Real device: Calibrate found 1 of 3 big breaths (b545957).** The real band answers a breath late: heart rate
peaks 3–5 s after the breath, and the band adds ~1 s. A big breath's peak landed after its 8 s window, in the rest,
where it was dropped; the last big breath had no rest at all. Now a peak in the rest counts for the window before it,
and the last window gets a rest too. Offline on the real band's timing (12.5 Hz PPG, 5 s heart lag, 1 s latency),
every seed finds at least 2 big breaths and 9/10 find all 3. On the old code that test fails.

**Real device: Game and Conversation picks missed breaths (7e90a76).** Same simulated wearer, real band's timing, calibrated
first, then picking each of 4 cards on 12 seeds (48 picks):

| Cause | Fix |
|---|---|
| Calibration failed (above), leaving the 6σ default, above most real deliberate breaths | b545957 |
| The calibrated level leaned toward big breaths (weight 0.6), and a rested calibration can land above in-use breaths (one seed: 9.2σ against in-use peaks of 4.5–8.9σ) | weight 0.3, and a ceiling at the default unless normal breaths are near it |
| Uncalibrated, 6σ missed deliberate breaths peaking just under it | default 5σ (about as few holds read as B) |

| Picks right (of 48) | Before (6σ default, old calibration) | After |
|---|---|---|
| Simulated band, calibrated | 44 | 48 |
| Real timing, 3 s heart lag, calibrated | 18 | 35 |
| Real timing, 5 s heart lag, calibrated | 6 | 34 |
| Simulated band, uncalibrated | 44 | 48 |

**Open: a slow start breath.** On the real band's timing a start breath shows 8.5–12 s after it begins (6.6 s on the
simulated band). A wearer who breathes again in that gap has the second breath read as beat 1's B: most of the misses
left. Tried and not adopted: a 6 s "get ready" lead-in before beat 1, which dropped such a breath. Offline it lifted the
real-timing picks to 48 and 41 of 48, but it also overrode the app's wait for heart rate to settle after the start
breath, and in the free E2E runs seed 3 failed 2 of 2 and seed 4 1 of 2 (both passed without it). For the demo: one big
breath, then wait for "Started".

Ruled out: a longer look-back (0.5 to 3.5 s) changed nothing once calibration worked. Tests: `RealBandPickTests` (≥ 33/48 at 3 s lag),
`PhoneCalibrationRealBandTests`, the updated cross-off timing tests.

## Batch 1 results (before the σ fix)
| Run | Noise | Game target | Reply card | Question | Result | Secs |
|---:|---:|---|---:|---|---|---:|
| 1 | 1.0 | No | 0 | How are you feeling today? | ✅ pass | 192 |
| 2 | 1.0 | Help | 0 | Do you want the lights off? | ✅ pass | 192 |
| 3 | 1.5 | Water | 0 | Are you in any pain? | ✅ pass | 189 |
| 4 | 0.5 | Yes | 1 | Should I call your daughter? | ✅ pass | 186 |
| 5 | 1.0 | No | 1 | Do you want to sit up? | ✅ pass | 185 |
| 6 | 1.0 | Help | 1 | Tea or coffee? | ✅ pass | 185 |
| 7 | 1.5 | Water | 1 | What do you need right now? | ✅ pass | 190 |
| 8 | 0.5 | Yes | 2 | Is the room too cold? | ✅ pass | 190 |
| 9 | 1.0 | No | 2 | Do you want to watch TV or rest? | ✅ pass | 185 |
| 10 | 1.0 | Help | 2 | Would you like water or juice? | ❌ FAIL | 208 |
| 11 | 1.5 | Water | 2 | How are you feeling today? | ❌ FAIL | 183 |
| 12 | 0.5 | Yes | 3 | Do you want the lights off? | ✅ pass | 183 |
| 13 | 1.0 | No | 3 | Are you in any pain? | ✅ pass | 184 |
| 14 | 1.0 | Help | 3 | Should I call your daughter? | ✅ pass | 184 |
| 15 | 1.5 | Water | 3 | Do you want to sit up? | ✅ pass | 185 |
| 16 | 0.5 | Yes | 0 | Tea or coffee? | ✅ pass | 185 |
| 17 | 1.0 | No | 0 | What do you need right now? | ✅ pass | 188 |
| 18 | 1.0 | Help | 0 | Is the room too cold? | ✅ pass | 188 |
| 19 | 1.5 | Water | 0 | Do you want to watch TV or rest? | ✅ pass | 184 |
| 20 | 0.5 | Yes | 1 | Would you like water or juice? | ✅ pass | 184 |
| 21 | 1.0 | No | 1 | How are you feeling today? | ✅ pass | 190 |
| 22 | 1.0 | Help | 1 | Do you want the lights off? | ✅ pass | 190 |
| 23 | 1.5 | Water | 1 | Are you in any pain? | ✅ pass | 188 |
| 24 | 0.5 | Yes | 2 | Should I call your daughter? | ✅ pass | 188 |
| 25 | 1.0 | No | 2 | Do you want to sit up? | ❌ FAIL | 310 |
| 26 | 1.0 | Help | 2 | Tea or coffee? | ✅ pass | 186 |
| 27 | 1.5 | Water | 2 | What do you need right now? | ✅ pass | 183 |
| 28 | 0.5 | Yes | 3 | Is the room too cold? | ✅ pass | 183 |
| 29 | 1.0 | No | 3 | Do you want to watch TV or rest? | ❌ FAIL | 309 |
| 30 | 1.0 | Help | 3 | Would you like water or juice? | ✅ pass | 184 |
| 31 | 1.5 | Water | 3 | How are you feeling today? | ✅ pass | 192 |
| 32 | 0.5 | Yes | 0 | Do you want the lights off? | ✅ pass | 192 |
| 33 | 1.0 | No | 0 | Are you in any pain? | ❌ FAIL | 193 |
| 34 | 1.0 | Help | 0 | Should I call your daughter? | ✅ pass | 187 |
| 35 | 1.5 | Water | 0 | Do you want to sit up? | ✅ pass | 197 |
| 36 | 0.5 | Yes | 1 | Tea or coffee? | ✅ pass | 188 |
| 37 | 1.0 | No | 1 | What do you need right now? | ✅ pass | 189 |
| 38 | 1.0 | Help | 1 | Is the room too cold? | ✅ pass | 189 |
| 39 | 1.5 | Water | 1 | Do you want to watch TV or rest? | ✅ pass | 187 |
| 40 | 0.5 | Yes | 2 | Would you like water or juice? | ✅ pass | 187 |
| 41 | 1.0 | No | 2 | How are you feeling today? | ✅ pass | 187 |
| 42 | 1.0 | Help | 2 | Do you want the lights off? | ❌ FAIL | 187 |
| 43 | 1.5 | Water | 2 | Are you in any pain? | ✅ pass | 189 |
| 44 | 0.5 | Yes | 3 | Should I call your daughter? | ✅ pass | 184 |
| 45 | 1.0 | No | 3 | Do you want to sit up? | ❌ FAIL | 308 |
| 46 | 1.0 | Help | 3 | Tea or coffee? | ✅ pass | 183 |
| 47 | 1.5 | Water | 3 | What do you need right now? | ✅ pass | 190 |
| 48 | 0.5 | Yes | 0 | Is the room too cold? | ✅ pass | 190 |
| 49 | 1.0 | No | 0 | Do you want to watch TV or rest? | ✅ pass | 190 |
| 50 | 1.0 | Help | 0 | Would you like water or juice? | ✅ pass | 190 |

**43/50 passed.**

## Batch 1 failures and causes
Seven runs failed. Two were harness bugs that are now fixed. The other five share one cause in the app: the
calibrated big-breath threshold can sit above the breaths a person takes in use.

| Run | Seed / noise | What happened | Cause |
|---:|---|---|---|
| 10, 11 | 10 / 1.0, 11 / 1.5 | The wearer stopped mid-round | **Harness:** the AI cards replace the rule cards under the same exchange ID and restart the round, but the wearer had keyed its beat decisions by exchange, so it had already "used" them. Fixed from run 15: decisions are keyed by the card set. |
| 25, 29, 45 | 25, 29, 45 / 1.0 | The reply round never started. After 150 s the screen still read "Waiting for the start: one big breath", and nothing was picked. | **App, calibration margin** (see below). |
| 33 | 33 / 1.0 | Picked "Yes." (B·H), wanted "I’m not sure." (B·B) | The second-beat breath peaked under the threshold and was ignored, so its beat read as a hold. |
| 42 | 42 / 1.0 | Picked "Yes, please." (H·H), wanted "Keep them on, please." (H·B) | Same: the beat-2 breath was ignored as "small". |

Run 25 first looked like a harness reset loop. A fix for that (`attempt()` in FakeBand: when the beat goes back, it's a
new attempt) went in from run 27. Runs 29 and 45 failed the same way afterwards, though, so that wasn't the whole story.

**Root cause (runs 25/29/33/42/45).** Seed 29 was re-run against a rules-only reply server (no AI calls), with the
wearer's view traced every 2 s. Calibration had saved a minimum peak of **9.1σ**. In the reply round, the wearer's
start breaths, about 20 tries over 150 s, peaked at **5.5–8.0σ**, and every one was dropped as "Small breath ignored
(… needs 9.1σ)". Calibration takes its three big breaths from a calm, rested baseline, and sets the threshold at
0.4 × normal + 0.6 × the median big breath. In use, deliberate breaths come every 7–12 s with heart rate still
raised, so they peak lower. On an unlucky calibration the threshold ends up above anything the person breathes in use,
and nothing in the app recovers from that. A real patient would be locked out of breath picking the same way, until
they recalibrate or tap. The two misreads are the same gap at a smaller margin.

**Tried, not adopted: calibrating from the smallest big breath** (`proposals/calibration-smallest-big-breath.patch`,
which uses `min(bigPeaks)` in place of the median in `BigBreathCalibration.compute`). It was re-run free on the five
failing seeds with rule cards, and 3/5 now pass (29, 45, 33). Seed 25 still read H·B as H·H. Seed 42 still never
started: calibration saved **10.0σ** (the top of `BigBreathCalibration.range`), and in-use start breaths peaked at
**5.6–9.5σ**. Even the smallest calibration breath was far above every in-use breath. The gap is bigger than "rested vs
raised heart rate".

**Deeper cause (checked offline).** Inside one pipeline, σ (the detector's noise estimate, the unit every threshold is
in) is fixed once it settles and doesn't drift. For seed 29, σ=0.97 and the same 3.2 L breaths peak at 10–15σ. But
the app runs **separate pipelines**: Calibrate has its own engine, and the Conversation round has its own
`bandPipeline`. Each settles its σ at a different moment, and the calibrated minimum is shared between them **in σ
units**. When the Conversation pipeline's σ comes out higher, the same breaths measure 5.5–8σ there, under a 9.1σ
minimum saved from a lower-σ pipeline. Repeated breaths 9 s apart also fade 20–30% (heart rate stays raised).
**Suggested fix (Steven's call):** save calibration's σ with the level, and in each round convert the threshold
to that round's σ (minPeak × σ_cal / σ_round), or have rounds adopt calibration's σ. Then one person's big breath is
the same size on every tab.

**Offline check** (`SimulatedWearerCrossOffTests`' wearer, 600 trials each at noise 1.0, fixed thresholds, no
calibration):

| Deliberate breath | Min peak | Misses |
|---|---|---|
| 3.2 L (the E2E wearer) | 6.0σ | 27 (4.5%) |
| 3.6 L | 6.0σ | 11 (1.8%) |
| 4.0 L | 6.0σ | 4 (0.7%) |
| 3.2 L | 5.0σ | 7 (1.2%) |
| 3.2 L | 4.5σ | 1 (0.2%) |

So misses come from the threshold sitting near the deliberate-breath peak, not from the flow. Every step of the flow
(Bridge, calibration, game, server round-trip, cards, cross-off, pick, speech) ran in all 50 runs.

**Also seen in the trace (not a failure):** while the Conversation round waits, the Game tab keeps reading the same
band and says reply texts in the background ("Rest, please.", "To watch tv, please."). One band feeds both tabs, and
whichever tab is not on screen shouldn't act. **Fixed in d598ae5** (see "After batch 2" above).

## Bugs found and fixed while building the harness
- **Fake band read as disconnected.** The SDK's `@Published` state lands a beat later and overwrote it. The fix: with the
  fake band on, the SDK isn't subscribed.
- **Wrong reply card.** The wearer looked codes up by screen index, but codes are keyed by slot (sorted and deduped). It
  now maps by slot.
- **Repeated beat code.** Verdicts land a beat late (the reader waits on a breath that's still forming). The wearer now
  goes by the code position (`state.beat`), not by the count of judged inputs.
- **Breaths credited to the wrong beat.** At the very start of a beat, the engine's 0.5 s look-back puts a breath in the
  beat before. The wearer now breathes 20–50% of the way into the beat, as a person does.
  `SimulatedWearerCrossOffTests` pins this: 24/24 cards offline.
- **Simulated time fell behind.** A timer on a busy main thread fires late, so the band clock drifted behind the app's
  clock. The simulation is now stepped to wall-clock time.
- **Game wearer interfering.** It kept breathing during the Conversation round (one band, two tabs). The wearer now does
  one task at a time.
- **Misleading caption (app).** In breath/hold mode the Conversation caption said "Mac not linked · taps only", but those
  picks run on the phone. It now says "Pick by breath or tap".
- **Build error (app).** The SetupSheet had a non-escaping `@ViewBuilder` closure. typecheck.sh misses it, because it
  doesn't build for iOS, so only the simulator build caught it.

## Findings for Steven
- **Calibration lockout: FIXED** (d96e5db). A level saved from one pipeline could sit above every in-use breath on
  another, so breath picking never started. Batch 2 had no lockouts.
- **Sitting still says "Water".** Quiet breathing reads as H·H, and on the Game's 4-word board H·H is "Water". This is by
  design (`CrossOffOptions.fallback` keeps Help off the all-hold code), but a resting wearer says "Water" every ~14 s
  until they stop the round.
- **Background Game: FIXED** (d598ae5). Only the tab on screen reads the band.
- **Real band: Calibrate 1/3 and missed picks: FIXED in code** (b545957, 7e90a76), checked offline on the
  real band's timing. Worth one real-device try before the demo.
- **Back-to-back B beats are the hardest code.** A second deliberate breath right after the first comes while heart rate
  is still raised. At high noise its peak can fall just under the calibrated threshold (e.g. 6.6σ against 6.9σ), so B·B
  reads as B·H.
