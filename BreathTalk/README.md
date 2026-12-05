# BreathTalk

Breathe Morse, hear your words. Deliberate breaths are found in the heart-rate signal from the Sensor Bio band and become dots and dashes, then letters, then words. Each word is spoken out loud as soon as it finishes. A phrase shortcut (breathe **W**, then pause) says a whole phrase ("I need water"), and suggestions let you finish a word early.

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
swift run breathtalk fake-bridge "HI"  # stand in for the iPhone (in a second terminal; add --host 127.0.0.1 with live --local)
swift run breathtalk token             # check the SDK key in .env by minting one token
swift run breathtalk sweep             # decode rate vs noise, and dot/dash separation
swift run breathtalk board             # phrase shortcuts, commands, Morse table
swift test
```

Useful flags: `--fast` (4× speed), `--speed 0` (as fast as possible), `--mute`, `--plain` (one line per event), `--noise 0|1|2`. Run `swift run breathtalk help` for the rest.

## How to breathe it

- **Dot:** a deep 1–2 s inhale. **Dash:** a slow 5–6 s inhale. Relax the exhale after each one, then go again once it shows up ("ready").
- **Letters and words:** a letter ends after a pause of 7 s (5 s with the spacebar). The word ends and is spoken after 16 s (10 s with the spacebar).
- **Commands:** `..--` accepts the highlighted suggestion, `---.` highlights the next one, `.-.-` says the whole sentence again. `...---...` (or S·O·S) says "I need help now" twice.
- **Phrase shortcuts** work at the start of a sentence: N No · M Please move me · W I need water · U I'm uncomfortable · R Can you repeat that? · Y Yes · P I'm in pain · B I need the bathroom · C Please call the nurse · F Please get my family · L I love you · TY Thank you.

## The live band

1. Put the SDK key in `BreathTalk/.env` as `SENSORBIO_SDK_KEY=sbsk_...` (gitignored).
2. Run `swift run breathtalk live` on the Mac. It listens on port 7468 and advertises itself over Bonjour.
3. Open the Bridge app on an iPhone on the same Wi-Fi and type in the **link code** the panel shows (once; it stays the same on this Mac). Then sign in, pair the band, and tap Start streaming. [`Bridge/README.md`](Bridge/README.md) has the setup.

The phone sends one JSON line per beat (`{"type":"bbi","t":…,"ms":812}`), and the Mac sends back a `buzz` for each letter. Until a connection sends the link code, the Mac ignores it, so another device on the same Wi-Fi can't get a sign-in token, inject beats, or push the phone off.

Band timestamps are mapped onto the Mac's clock. The unit is learned from how fast they advance, so beats are held for the first ~5 s (inside the 30 s settle anyway). The offset comes from the fastest delivery. Beats that share one packet stamp are spaced by their intervals. Each run is recorded to `sessions/live-….ndjson`, and `breathtalk replay` on that file replays it exactly as the model saw it.

No iPhone yet? Run `swift run breathtalk live --local` in one terminal and `swift run breathtalk fake-bridge "HI" --host 127.0.0.1` in another. The fake bridge streams generated beats in real time through the same client code the phone uses, and reads this Mac's link code by itself.

## Layout

| Path | What it is |
|---|---|
| `Sources/BreathCore/Signal` | Biquad filter, running median, robust stats, beat cleaner, resampler |
| `Sources/BreathCore/Pipeline` | Breath detector, dot/dash classifier, signal quality, the pipeline |
| `Sources/BreathCore/Morse` | Morse table, gap-based decoder, commands |
| `Sources/BreathCore/Language` | Vocabulary, suggestions, phrase board, composer (speaks each word) |
| `Sources/BreathCore/Sources` | Synthetic heartbeats, closed-loop simulated user, CSV parser, replay, spacebar timing |
| `Sources/BreathCore/Engine` | `BreathTalkEngine`: the whole model in one object |
| `Sources/BreathLink` | iPhone ↔ Mac link: wire format, band clock, Mac server, phone client, session recording, SDK token minting |
| `Sources/breathtalk` | The terminal program (live panel, speech, keyboard, `live`, `fake-bridge`, `token`) |
| `Bridge/` | The iPhone bridge app (xcodegen; needs Xcode) |

`BreathCore` uses Foundation only, so it can move into the iOS app unchanged. The vocabulary (learned words, word pairs, repeated sentences) is saved to `~/Library/Application Support/BreathTalk/vocabulary.json` by `keys`. `sim` and `replay` only save it with `--save`.

## Where it stands

- **Synthetic data** (`sweep`, 10 seeds of "HELLO"): on a clean signal "hello" decodes every time. At typical noise it decodes exactly in 6–8 of 10 runs, and 88–96% of letters are right. At twice the typical noise, the slow 0.1 Hz heart-rate wave is as big as a dot's whole response and decoding breaks down.
- **Not tested on real band data yet.** The first live session (or raw recording) sets the real thresholds: `breathtalk replay` on it, then retune `SymbolClassifier.heartRate` and `MorseDecoder.Config.heartRate`.
- **Live link:** tested end to end on this Mac with `fake-bridge` (real sockets, real time: "HI" decodes and the band gets two buzzes). The Bridge app type-checks against the SDK 7.0.0 interface, but it hasn't been built in Xcode or run with a band yet.
