# BreathTalk

Breathe Morse, hear your words. Deliberate breaths are found in the heart-rate signal from the Sensor Bio band and become dots and dashes, then letters, then words. Each word is spoken out loud as soon as it finishes. A phrase shortcut (breathe **W**, then pause) says a whole phrase ("I need water"), and suggestions let you finish a word early.

There is also a **wave game** (`--game`) that picks whole words instead of spelling them: see [Word Waves](#word-waves).

It runs as a Mac terminal program. The live band comes in through a small iPhone app, [`Bridge/`](Bridge/README.md), because the Sensor Bio SDK only runs on iOS. The full design is in [`docs/project/breathtalk-plan.md`](../docs/project/breathtalk-plan.md).

## Run it

Needs Swift 6 (the Xcode Command Line Tools are enough).

```bash
cd BreathTalk
swift build
swift run breathtalk sim "HI"          # generated heartbeats through the real detector; says "hi"
swift run breathtalk sim "W"           # shortcut + pause; says "I need water"
swift run breathtalk sim "WA{ACCEPT}"  # take the top suggestion; says "water"
swift run breathtalk keys              # hold space: 1–2 s = dot, 5–6 s = dash; q quits
swift run breathtalk replay file.csv   # a raw export with beat-to-beat intervals
swift run breathtalk live              # the live band, through the Bridge app on an iPhone
swift run breathtalk demo              # play sessions/demo.ndjson exactly like live: the no-band fallback
swift run breathtalk fake-bridge "HI"  # stand in for the iPhone (in a second terminal; add --host 127.0.0.1 with live --local)
swift run breathtalk token             # check the SDK key in .env by minting one token
swift run breathtalk sweep             # decode rate vs noise, and dot/dash separation
swift run breathtalk board             # phrase shortcuts, commands, Morse table
swift test
```

Useful flags: `--fast` (4× speed), `--speed 0` (as fast as possible), `--speak` (say words out loud; off for now, so words print as SPEAK lines), `--plain` (one line per event), `--noise 0|1|2`. Run `swift run breathtalk help` for the rest.

## How to breathe it

- **Dot:** a deep 1–2 s inhale. **Dash:** a slow 5–6 s inhale. Relax the exhale after each one, then go again once it shows up ("ready").
- **Letters and words:** a letter ends after a pause of 7 s (5 s with the spacebar). The word ends and is spoken after 16 s (10 s with the spacebar).
- **Commands:** `..--` accepts the highlighted suggestion, `---.` highlights the next one, `.-.-` says the whole sentence again. `...---...` (or S·O·S) says "I need help now" twice.
- **Undo:** `----` (four long breaths) takes back the last letter of the word, or if the word is empty, the last word said. On the spacebar or the phone's hold button, one breath held 9 s or more does the same, in Morse or the wave game (there it sends a part-way word back to the start, or else drops the last pick). Words already spoken stay spoken and stay learned; undo only takes them out of the sentence. It's off in accuracy runs (`--no-undo` turns it off anywhere).
- **Phrase shortcuts** work at the start of a sentence: Y Yes · N No · P I'm in pain · W I need water · H Please help me · C Please call the nurse · M Please move me · U I'm uncomfortable · R Can you repeat that? · B I need the bathroom · F Please get my family · L I love you · TY Thank you.
- **Phrase or spelling:** breathe a shortcut and stay still, and the phrase is spoken: 19 s after the last breath on beats (about 12 s after the letter shows), 10 s with the spacebar. Breathe again inside the window the panel shows ("breathe within N s to keep spelling") and you keep spelling instead. The phrase waits longer than a plain word because heart rate shows a breath up to ~4.5 s after it starts.

## Word Waves

A breathing game that says whole words. Each round shows 4 words, and each word sits on its own wave line of 2 breaths: a **short** breath (deep 1–2 s inhale) is a narrow hill and a **long** breath (slow 5–6 s inhale) is a wide one. So the lines are short·short, short·long, long·short and long·long. Every breath moves the ball along the lines that still match it. After the second breath one line is left, and its word is spoken right away (the band buzzes).

```bash
swift run breathtalk sim --game "[..] [-.]"    # short·short, then long·short; says "Yes", then "help"
swift run breathtalk keys --game               # hold space: under 3.5 s is short, longer is long
swift run breathtalk live --game               # the live band
swift run breathtalk sim --game --challenge "[..] [-.]"   # one word per round is the target; keeps score
swift run breathtalk sim --game --choices 8 "[...] [-.-]" # 8 words a round, 3 breaths each
```

- **Which words:** a new sentence starts with Yes · No · I need water · I'm in pain. After a word, the next word of a sentence you've said before comes first, then the words you've said after it, then your most-used words. After a caregiver's question from the reply server, the options offered ("water or juice") lead, even a word you've never said, and Yes · No lead a yes/no question, until the sentence ends or 3 minutes pass. The likeliest word gets the quickest line (short·short). `breathtalk word-cost` measures this on sample sentences: breaths and picks per word with and without that context.
- **None of these?** Stay still. After 15 s from "ready" (10 s on the spacebar) the next 4 words come up. The countdown waits while a breath may be forming, but heart rate shows a breath a few seconds after you start it, so start within about 10 s.
- **Changed your mind halfway?** Stop. After 16 s (10 s on the spacebar) the ball goes back to the start.
- A breath counts at its peak, a few seconds before heart rate settles. The panel then says "counted, relax the exhale": wait for "ready" before the next breath, or it lands on the last one's tail.
- A breath near the short/long cutoff counts as its likelier reading and is marked "unsure" on screen.
- 45 s with no word ends the sentence. Your vocabulary learns from the game as it does from Morse (`keys` and `live` save it).
- It takes about 2 breaths, roughly 20 s on heart rate, to say a whole word. Morse takes about that long per letter. On synthetic heartbeats at typical noise, `sim --game "[..] [-.]"` says the right two words on 10 of 10 seeds.

### Scan (`--select scan`)

Telling short from long is the weak part on a loose band. With scanning, the words light up one at a time, and **one breath of any length picks the lit one**: only the breath has to be found. Reply cards work the same way. The lit card's code goes to the reply server, then **Say it** and **Back** light up in turn, and one breath picks.

```bash
swift run breathtalk sim --game --select scan "{PICK 1}{PICK 3}"   # waits for each to light, then one breath
swift run breathtalk keys --game --select scan                    # tap space while your word is lit
swift run breathtalk live --game --select scan --dwell 6          # each word lit for 6 s
```

- **Default:** on the Mac, `code` stays the default, so existing runs don't change. On the phone's Game tab, Scan was the default until **Cross-off** replaced it (below; the menu has Pick by › Scan and Pattern), because the demo runs there on the band, where detection works and classification doesn't.
- **Dwell:** each word stays lit for 5 s on beats, 6 s on the band's once-a-second heart rate and 2.5 s on keys and the hold button. `--dwell S` changes it (at least 1 s).
- **Lag:** heart rate shows a breath a few seconds after it starts. The highlight **holds still while a breath may be forming** ("holding while your breath shows…"), and the pick goes to the word lit **when the breath started**, with 1.5 s of lookback on beats, 3 s on per-second heart rate and 0.3 s on keys. A breath that started just after the highlight moved on picks the word before it, and one that started before the words appeared picks nothing. Once the game has started, a breath counts as soon as heart rate falls 15% from its peak within 1.5 s (elsewhere it waits for a 40% fall), so it picks sooner: median peak to pick 1.3 → 0.7 s in sim, 2.9 → 1.1 s on the band replays. And from the moment heart rate starts to rise past the low threshold, the word the breath will pick shows **reading…** (phone, `--web`, and a `reading… "word"` line with `--plain`); it confirms on the pick, or clears if no breath counts. It never picks by itself, and it can sit on the word before the lit one when that's what the lookback will pick. Breaths that fall more slowly, the deep breath that starts the game, Morse, code select, Hold/keys and reply rounds wait as before, with no reading….
- The start gate is unchanged: one deep breath or Go starts the game, and that breath picks nothing. On the Mac CLI, **Enter (Return) starts the game the same way the phone's Go button does** (`live --game`, `keys --game`, and `demo` once it is playing; it prints `started (Go)`). Use it when a weak band never shows a breath deep enough to start. With `--web`, the live page shows a **Go** button (and takes Enter) until the game starts; it posts to `/go` on this Mac, which does the same. With no breath, the words cycle twice, then the next page comes up. Two quiet pages stop the game.
- **Trade-off:** any breath picks, so a normal breath the detector takes for a deliberate one picks the lit word. On synthetic heartbeats, `{PICK 1}{PICK 3}` on seeds 1–10 picked 20/20 right at noise 1 (code mode: 20/20), 18/20 on `--signal hr` (code: 18/20), and 14/20 at noise 1.5 with 5 picks nobody asked for (code: 16/20 with 1). It takes about 22–30 s a word, against about 17–20 s for breathing lines. The sim doesn't reproduce the band's short/long confusion, so these numbers show what scanning costs, not what it gains.
- Sim scripts: `{PICK n}` picks the nth word in either mode (breathing its line in code mode), and `{BREATHE}` is one short breath now.

### Cross-off (`--select crossoff`, the phone's default)

A steady beat (a pulse on the phone). In **each beat you breathe (B) or hold (H)**. After each beat, the options whose code doesn't match are crossed off (struck through and faded), and when one is left it is spoken. Like scan, only *whether* a breath happened matters, not short or long.

```bash
swift run breathtalk sim --game --select crossoff "{PICK 2}{PICK 1}" --mute   # a breath in each B beat
swift run breathtalk keys --game --select crossoff                            # space in a beat = B
swift run breathtalk replay FILE --game --select crossoff --speed 0 --plain --mute
```

- **Options and codes:** 4 options take 2 beats (`Yes B·B`, `No B·H`, `Help H·B`, `Water H·H`); the 8-word setting (`--choices 8`) takes 3. Other counts get ceil(log2 n) beats, all the same length. Codes go fewest holds first, so the all-hold code is last. The options are the Conversation tab's reply cards first (on the phone), then a fixed list: Yes, No, Help, Water, Thank you, Pain, Bathroom, I love you. Mac reply menus still arrive as reply rounds: each beat goes to the reply server as a short (B) or long (H) breath, and after the preview, a breath in the next beat says it and a hold goes back.
- **Beat:** 6 s on beats, 7 s on the band's once-a-second heart rate and 3 s on keys and the hold button. `--beat S` changes it. A breath counts for the beat it **started** in (looked up 0.5 s back on beats, 1 s on per-second heart rate). A beat **holds** while a breath that started in it may still be forming, and its verdict waits 3 s (4.5 s per-second, 0.5 s keys) after it closes for a late-showing breath. A breath that shows after its beat's verdict is dropped (`late breath ignored`). Several breaths in one beat still count as one B. In sim, 6 s beats picked 47/48 right over 12 seeds. 5 s beats picked 26/32, because a breath in one beat merged with one in the next.
- **Big breaths only** (`--min-peak SIGMA`, default 6 on the band; `0` counts every breath): on `--signal ppg` the detector also fires on normal breathing every 3–5 s, so every beat would read B. Only a breath whose peak reaches this many σ counts as B, and a smaller one is left out (`small breath ignored (peak …σ, a breath here needs …σ)`), so normal breathing reads as H. A breath that passes it also **starts** the game (short or long), which fixes the start gate never taking a detected breath. On the recordings of 2026-12-06, normal breaths peaked at 1–5σ (5σ and up on about 1 a minute) and deliberate big ones at 6–14σ; 6σ let through about 0.5 normal breaths a minute (some of those look like deliberate tries) and 5 of 6 deliberate ones. Timed input (hold button, keys) and the other select modes are unchanged. The phone's Game tab (cross-off on the band) uses the same filter, PPG, a 4 bpm threshold cap, weak-coverage 0.3, no hold and 7 s beats; Options › Big breath at can be 5σ, 6σ or 7σ. Breathe bigger if big breaths get ignored; `--min-peak 5` lets more through.
- **Doing nothing:** sitting still reads H·H and says the last option, once. After an all-hold pick the game waits for the next start (Go or a deep breath), so stillness can't keep talking. Help is kept off that code.
- **Undo / Reset:** the phone's **Undo beat** takes back the last beat (its crossed-off options come back), **Reset** clears the round, and **More words** shows the rest of the list. On the hold button, a 9 s hold also undoes one beat. Neither works in reply rounds, because the reply server holds those breaths.
- **reading…:** while a breath forms in an open beat, that beat and the options a B would keep glow **reading…** (`reading… beat N` with `--plain`).
- **EXPERIMENTAL inhale/exhale** (`--inhale-exhale`, phone menu › Inhale / exhale, off by default): beats read inhale (I, a detected breath) or exhale (E, heart rate dipping a threshold below its baseline). A beat with neither repeats. Nothing in the code detects breathing phase. This is a guess from heart rate, labeled experimental everywhere. On the hold button, a short press is I and a press of 3.5 s or more is E.
- `--plain` adds `crossoff: … options …`, `beat N: B (1 breath) → 2 left · crossed off: …`, and `all holds: …` lines. Every other mode's output is unchanged.

## Accuracy test

`breathtalk accuracy` asks for 20 random targets, one at a time: 7 lone dots, 7 lone dashes, and 6 two-breath letters (I, A, N, M; N and M are also phrase-board shortcuts). It scores each target against what the real engine detected, and ends with one number:

```bash
swift run breathtalk accuracy --name Ryan        # live band through the Bridge app (as for `live`)
swift run breathtalk accuracy keys --name Ryan   # the same flow on the spacebar, as a dry run
swift run breathtalk accuracy summary            # reprint the team table
```

1. Breathe normally for about 30 s while the detector measures your resting noise level.
2. Each target is shown and spoken ("dash", "letter A: dot, dash"). A dot is a deep 1–2 s inhale and a dash is a slow inhale to a count of 5. Relax the exhale after each one.
3. A breath shows up a few seconds after you take it. Wait for its ✓ before you take the next breath of a letter. The target closes 2.5 s after its last breath, and the band buzzes once.
4. At the end you get a line like `Ryan: NN% (n/20) correct · symbols NN% · N s per target · N s per board pick`, plus the team number.

Each run is saved to `sessions/accuracy/<name>-<time>.json`, which git ignores. A run holds every trial and every breath's measurements, so saved runs also work as labelled dots and dashes for retuning the cutoff. `sessions/accuracy/summary.md` is rebuilt from all runs each time. Its **Team (live)** line pools every complete live run and is the number for the pitch. Call it "prompted symbols": each target is prompted on its own, so the test measures dot/dash and letter recognition, not how free spelling splits letters. If you stop a run with `q`, it's saved but marked as stopped and left out of the team number. A live run takes about 5–6 minutes. `--count 16` brings it under 5. `--seed` repeats a deck, and the seed is printed and saved.

`breathtalk accuracy baseline` runs 10 simulated people per cell through the same scoring. The grid is noise 0–3 × 0% and 2% missed beats. It saves the result next to the runs, and the summary shows it. Add `--signal hr` to test the band's once-a-second heart rate. At typical noise (1, 2% missed beats) the simulator scores **94%** on beats and **90%** on per-second heart rate. On a clean signal it scores 100%. At noise 1.5 it falls to 50–66%, because the slow heart-rate wave starts to split and merge breaths. `breathtalk accuracy sim --speed 0 --plain` shows one simulated run trial by trial.

## The live band

1. Put the SDK key in `BreathTalk/.env` as `SENSORBIO_SDK_KEY=sbsk_...` (gitignored).
2. Run `swift run breathtalk live` on the Mac. It listens on port 7468 and advertises itself over Bonjour.
3. Open the Bridge app on an iPhone on the same Wi-Fi and type in the **link code** the panel shows (once; it stays the same on this Mac). Then sign in, pair the band, and tap Start streaming. [`Bridge/README.md`](Bridge/README.md) has the setup.

The phone sends one JSON line per beat (`{"type":"bbi","t":…,"ms":812}`), and the Mac sends back a `buzz` for each letter, and a `cueStart` once its 30 s settle is over (the band lights green and pulses: start breathing). The Mac also sends the phrase board when the phone links (`{"type":"board","phrases":[{"shortcut":"W","code":".--","text":"I need water"},…],"text":"I need help now"}`) and a `screen` message whenever what it's spelling changes (`{"type":"screen","screen":{"word":"W","symbols":"","said":[],"phrase":"W","speaksIn":9,"breatheWithin":5,"ready":true}}`). An older build on either side ignores types it doesn't know. Until a connection sends the link code, the Mac ignores it, so another device on the same Wi-Fi can't get a sign-in token, inject beats, or push the phone off.

Band timestamps are mapped onto the Mac's clock. The unit is learned from how fast they advance, so beats are held for the first ~5 s (inside the 30 s settle anyway). The offset comes from the fastest delivery. Beats that share one packet stamp are spaced by their intervals. Each run is recorded to `sessions/live-….ndjson`, and `breathtalk replay` on that file replays it exactly as the model saw it.

Demo day: [`docs/project/demo-runbook.md`](../docs/project/demo-runbook.md) covers recording a clean take, the pre-demo checklist, and switching to `breathtalk demo` (a recorded session on the live panel, with speech) if the band drops.

No iPhone yet? Run `swift run breathtalk live --local` in one terminal and `swift run breathtalk fake-bridge "HI" --host 127.0.0.1` in another. The fake bridge streams generated beats in real time through the same client code the phone uses, and reads this Mac's link code by itself.

## Signal checks

A loose band drops beats, and on 2026-12-05 that broke the start. Beat coverage ran 14–84%. A 30 s settle measured on the islands that were left froze σ at 4–7 bpm, so the breath threshold sat at 10–17 bpm while real breaths swing 3–8 bpm, and none counted. Now:

- **Start gate.** The warm-up waits until beats cover at least 70% of 10 s. Until then every screen says "adjust the band: waiting for steady beats". Once open, it closes again only under 50%. It acts only for the first 30 s after the first beat, then warms up anyway ("beats still patchy… warming up anyway"). With a snug band it never closes.
- **Gaps in the warm-up.** A jump in the heart-rate grid of more than 2 s (a dropout, or a change of source) leaves the next 5 s out of the noise measure, so the jump and the filter's swing after it can't inflate σ. The measure stays median/MAD.
- **Noisy restart.** A warm-up that measures σ over 4.5 bpm runs again ("noisy start: σ 5.4 bpm is over 4.5, warming up again (1 of 2): sit still, snug the band"), at most twice. After that it keeps σ and says so.
- **Threshold cap.** The breath threshold is capped at 6 bpm (the floor is still 4). The deep breath that starts the game is still measured against the uncapped threshold, so the cap can't make the game start by itself.
- **Weak-signal hold.** After the warm-up, if beats cover less than 40% of the last 20 s, or no beat comes for 10 s, the screens show "weak signal, adjust the band" (red on the panel, a red banner on `--web`, a red line on the phone). A breath found then is dropped ("breath held back") unless its own beats were clean (confidence 0.5 or more). It clears by itself once beats cover 70% of 10 s again. The wave game's timers wait meanwhile.
- **Confidence.** Every detected breath carries a 0–1 confidence from how much of the 5 s before it (and the breath itself) the beats covered, the longest gap between them, and a little from how far it cleared the threshold. It's on the `--plain` breath line (`confidence 0.82`), on `--web` (marks under 0.5 drawn dim, with a %), and on the phone ("hard to read" under 0.5).
- **SNR 255** is the band's "no reading". It shows as "SNR unknown", and it no longer counts as a good signal.
- **Port check.** `live`, `pace` and `accuracy live` refuse to start when the link port is already taken, and name the process holding it: `port 7468 is already in use by pid N (breathtalk): another live, pace or accuracy run is still going. Stop it, or pass --port N.` They never kill anything.

Each check has a switch, for comparing runs: `--threshold-cap BPM` (0 = none), `--no-start-gate`, `--no-settle-gap`, `--no-noisy-restart`, `--no-hold`, `--weak-coverage F`, `--steady-coverage F`, `--no-undo`. Replaying the 2026-12-05 recordings, the accuracy take scores 3/20 trials (6/26 symbols) against 2/20 (4/26) before. Most of that is the cap: with every check off but the cap it's 5/20, and the hold gives back two trials whose breaths were read from patchy beats. `.claude/handoffs/breathtalk-signal-confidence.md` has the per-recording numbers.

## Profiles (`--profile NAME`)

A run normally needs 30 quiet seconds at the start: the detector measures your resting noise level (σ) once, from 10 to 30 s in, and never changes it again. If the band is loose or you fidget in that window, σ gets stuck high, and the breath threshold ends up above your real breaths. A profile saves your σ, your typical breath size and your dot/dash timing from an earlier clean warm-up, so the next run starts from them:

```bash
swift run breathtalk live --profile steven              # read and update steven's profile
swift run breathtalk profile learn steven sessions/live-….ndjson   # build one from a good recording
swift run breathtalk profile                            # list; also: profile show steven, profile reset steven
```

- **Breaths count after 10 s** instead of 30. The settle keeps measuring, then refines σ to within 0.5–1.5× the saved value.
- **Caps keep a bad profile from hurting a run.** A saved σ is used up to 3 bpm. The threshold is capped at 0.6× your breath size, kept within 4–8 bpm.
- **A profile only saves after a clean warm-up.** That means a measured σ of 3 bpm or less, and at least 50% of samples present over the stretch it was measured on. Otherwise the run prints the reason, for example `profile steven not saved: warm-up too noisy (σ 6.1 > 3.0 bpm)`. Each update is blended half and half with what was already saved.
- **Only labelled `accuracy` trials move the dot/dash cutoff.** They need at least 3 dots and 3 dashes, well apart, and the cutoff can shift at most 25%.
- **Which runs save:**
  - `live` and `accuracy live` save by default (`--no-save-profile` stops that).
  - `sim`, `replay`, `demo` and `accuracy sim` only read the profile, unless you pass `--save-profile`.
- **Where profiles live:** `~/Library/Application Support/BreathTalk/profiles/<name>.json`, outside the repo. `--profile-dir` changes it.
- **Without `--profile`, nothing changes.**
- **The phone (Bridge Game tab) is off by default.** Turn on **Band starts from last time** in the game's menu and the band starts from the phone's own profile, "phone", and saves σ after a clean warm-up; the screen then says "settling (from last time)". **Forget last time** in the same menu deletes it. While the toggle is off, the phone neither reads nor writes a profile.

## Live screen (`--web`)

Add `--web` to `sim`, `keys`, `replay` or `live` for a big page on a projector at **http://localhost:7470**. It shows the scrolling wave with the breath threshold, each breath shaded and marked • or — (hatched when unsure), the Morse symbols with a countdown, the word, sentence, suggestions and phrase countdown (or the wave game's lines and ball), a 0–100 signal score with a red bad-signal banner, and the phone and band status. Press `f` for full screen.

```bash
swift run breathtalk replay sessions/live-<time>.ndjson --web --mute         # waits for the page, then plays
swift run breathtalk sim "W" --web --speed 2
swift run breathtalk live --local --web --no-record                              # with, in another terminal:
swift run breathtalk fake-bridge "W" --host 127.0.0.1
```

- It listens on 127.0.0.1 only and turns away requests whose Host isn't this Mac, because the data is health data. If 7470 is taken it uses a free port and prints the URL (`--web-port N` picks one).
- `sim`, `keys` and `replay` wait for the page to open, so the screen shows the run from the start. `sim` and `replay` keep the final screen up until `q`. `--no-wait` skips both. `live` never waits.
- Everything is local: the page loads nothing from the internet. `GET /events` is the Server-Sent Events stream (a `snapshot` first, then `frame` up to 10 times a second plus `breath`, `decoded`, `game`, `speak`, `signal`, `note`, `finish`), and `GET /state` is the current snapshot as JSON (`curl localhost:7470/state`).
- The signal score is for display only. From SNR, 2.5 dB scores 0 and 10 dB scores 100; with no SNR it stands in for good/fair/bad. It drops to 10 after 5 s with no beats. The bad-signal banner uses the detector's own rule (`QualityGate`).

## Layout

| Path | What it is |
|---|---|
| `Sources/BreathCore/Signal` | Biquad filter, running median, robust stats, beat cleaner, resampler |
| `Sources/BreathCore/Pipeline` | Breath detector, dot/dash classifier, signal quality, the pipeline |
| `Sources/BreathCore/Morse` | Morse table, gap-based decoder, commands |
| `Sources/BreathCore/Accuracy` | The accuracy test: deck, trial windows and scoring, saved runs and team table, simulator baseline |
| `Sources/BreathCore/Game` | The wave game: rounds of word choices, breath patterns, timers, challenge score |
| `Sources/BreathCore/Language` | Vocabulary, suggestions, phrase board, composer (speaks each word) |
| `Sources/BreathCore/Sources` | Synthetic heartbeats, closed-loop simulated user, CSV parser, replay, spacebar timing |
| `Sources/BreathCore/Engine` | `BreathTalkEngine`: the whole model in one object |
| `Sources/BreathLink` | iPhone ↔ Mac link: wire format, band clock, Mac server, phone client, session recording, SDK token minting |
| `Sources/BreathView` | The `--web` live screen: view model, SSE messages, loopback HTTP server, the page |
| `Sources/breathtalk` | The terminal program (live panel, speech, keyboard, `live`, `fake-bridge`, `token`) |
| `Bridge/` | The iPhone bridge app (xcodegen; needs Xcode) |

`BreathCore` uses Foundation only, so it can move into the iOS app unchanged. The vocabulary (learned words, word pairs, repeated sentences) is saved to `~/Library/Application Support/BreathTalk/vocabulary.json` by `keys`. `sim` and `replay` only save it with `--save`.

## Where it stands

- **Synthetic data** (`sweep`, 10 seeds of "HELLO"): on a clean signal "hello" decodes every time. At typical noise it decodes exactly in 6–8 of 10 runs, and 88–96% of letters are right. At twice the typical noise, the slow 0.1 Hz heart-rate wave is as big as a dot's whole response and decoding breaks down.
- **Accuracy test** (`accuracy baseline`, 20 prompted symbols × 10 simulated people): 94% correct at typical noise on beats, 90% on per-second heart rate, 100% on a clean signal. No live team number yet.
- **Not tested on real band data yet.** The first live session (or raw recording) sets the real thresholds: `breathtalk replay` on it, then retune `SymbolClassifier.heartRate` and `MorseDecoder.Config.heartRate`.
- **Live link:** tested end to end on this Mac with `fake-bridge` (real sockets, real time: "HI" decodes and the band gets two buzzes). The Bridge app type-checks against the SDK 7.0.0 interface, but it hasn't been built in Xcode or run with a band yet.

## Fused breath signal (experimental, off by default)

`--signal fused` (or `BREATHTALK_SIGNAL=fused` when no `--signal` is given, for scripts that can't pass flags) builds the detector's input with `RespiratoryFusion` instead of passing heart rate straight through. Without it, nothing changes.

- **What it does by default:** keeps auto's heart-rate source. The PPG's beats also count as "the band is delivering" for the bad-signal rule, so a gap in `bbi` alone no longer mutes detection, or (on the `hr` path) drops heart-rate points, while the PPG keeps flowing.
- **What it can do (`BREATHTALK_FUSION_CHANNELS=all`, or a list of `ppgrate,pulse,baseline`):** it adds PPG beat rate, PPG pulse size and the PPG baseline. Each channel has its trend removed, is turned to heart rate's sign and scaled to its spread, then weighted by coverage, correlation with heart rate and SNR. The channels are off by default because on the 2026-12-05 recordings they didn't help (table below).
- `replay` and `sim` print a `fusion:` line: each channel's share, how often heart rate was missing, the wait for slower channels, and late points dropped. `pace-report` always scores a `fused` row with every channel, and checks its breathing rate against the band's `rr`.
- Under fusion, `sim`, `sweep`, `accuracy sim` and `demo --script` also stream PPG with breathing on it: pulses shrink 6% per litre and the baseline rises 0.15 pulse heights per litre. These values are assumptions, not band measurements.

```bash
python3 ../.bt-replay-metric.py .build/debug/breathtalk /tmp/off.json                         # default
BREATHTALK_SIGNAL=fused python3 ../.bt-replay-metric.py .build/debug/breathtalk /tmp/on.json   # fused
BREATHTALK_SIGNAL=fused BREATHTALK_FUSION_CHANNELS=all python3 …                               # every PPG channel too
```

Measured 2026-12-05. The accuracy recording is 20 prompted trials, and only the pace runs were used to choose the defaults:

| | default | fused | fused, every channel |
|---|---|---|---|
| sessions / breaths / letters | 23 / 126 / 90 | 23 / 124 / 88 | 23 / 205 / 111 |
| accuracy replay: correct of 20 | 2 | **3** | 0 |
| accuracy replay: symbols matched of 26 | 4 | **6** | 5 |
| median σ / threshold (bpm) | 2.5 / 6.2 | 2.5 / 6.2 | 2.1 / 5.2 |
| sim HI / YES | decode | decode | decode |
| sim accuracy, seeds 7/11/23 (of 20 each) | 19 / 20 / 19 | 19 / 20 / 19 | 18 / 20 / 18 |
| same with 10% missed beats | 18 / 17 / 16 | 18 / 17 / 16 | 16 / 16 / 19 |
| pace runs 213302 / 214858, best r | hr −0.08 / +0.31 | – | fused −0.08 / +0.31 (PPG share 2%) |

Ablations (fused, heart rate plus one PPG channel) on the accuracy replay: ppg rate 1/20, pulse 0/20, baseline 0/20. Each one added 80–190 breaths across the sessions. Every PPG channel does lower σ, but the extra breaths it lets through cost more than that gains. The gain from `fused` comes from one recording and is small (+1 trial, +2 symbols), so treat it as a hint and not a result.
