# BreathTalk: Devpost write-up (draft)

Due Sun Dec 6, 4 PM on Devpost. Paste each section into the matching Devpost field. `TODO` marks what we don't know yet. Fill them in or cut them before submitting.

**This page goes public.** Keep out: session file names, band serial numbers, battery readings, the SDK key, and anyone's individual health values. Sources for each claim are the same as in [pitch.md](pitch.md) and [qa-prep.md](qa-prep.md).

---

**Name:** BreathTalk

**Tagline:** Breathe Morse, hear your words. Talk with nothing but a wrist band.

## Inspiration

Some people are awake and thinking clearly but can't speak: people with ALS, people who are locked in, on a ventilator, or recovering from throat surgery. Their usual options each ask something of them. Sip-and-puff switches need a tube in the mouth. Eye-tracking boards need a camera pointed at the face. Meanwhile almost everyone can still do one thing on purpose: breathe.

A deep, deliberate inhale makes the heart speed up by about 15–25 beats a minute, against 3–6 for a normal breath. Doctors use this as the deep-breathing test. The Sensor Bio band already measures every heartbeat, so we asked whether it could hear a breath and turn it into words.

`TODO: a teammate's personal reason, if there is one. Don't invent one.`

## What it does

BreathTalk turns deliberate breaths into speech, using only the Sensor Bio band:

- **Breath Morse.** A deep 1–2 s inhale is a dot, and a slow 5–6 s inhale is a dash. Letters become words, and each word is spoken aloud as soon as it ends. The band buzzes after every letter, so the user never has to look at a screen.
- **Phrase shortcuts.** Twelve everyday phrases take 2–5 breaths each, for example W (`.--`) says "I need water", against about 19 breaths to spell it. The others include "I'm in pain", "Please call the nurse" and "Please get my family". Breathing S·O·S says "I need help now" twice and buzzes the band.
- **Suggestions.** Words and phrases narrow with every letter. A 4-breath command accepts the top one, and the vocabulary learns the user's own words and word pairs.
- **Word Waves.** A word picker with nothing to memorize. Four words sit on four wave lines, each 2 breaths long (short·short, short·long, long·short, long·long). As the user breathes, a ball rolls along the lines that still match. When one is left, its word is spoken. A word takes about 2 breaths, roughly 20 s, about as long as one letter in Morse. The likeliest word gets the quickest line. It runs on the Mac and on the iPhone, where a hold-to-breathe button lets anyone try it with no band.

## How we built it

- **Signal.** The band's own breathing rate is a per-minute average, so we find every breath ourselves. The live beat-to-beat intervals are cleaned, turned into heart rate, detrended, low-pass filtered and run through a hysteresis detector. A classifier calls each breath a dot or a dash from its "inhale" length and marks breaths near the cutoff as unsure. A gap-timed decoder turns symbols into letters, words and commands.
- **Three input sources, picked automatically.** Beat-to-beat intervals when they arrive fast enough, otherwise the band's per-second heart rate (with its own timing), otherwise heartbeats we find in the raw optical (PPG) signal on the Mac.
- **The hackathon data.** Across 21 wearers in the hackathon export, normal waking breathing runs 12–18 breaths a minute, so a normal inhale lasts 1.2–2 s. That set our timing: a dash is at least 2.5× anyone's normal inhale. The signal-quality thresholds (7.5 dB good, under 5 dB bad) come from the group's 30 spot checks.
- **Software.** A Swift package:
  - `BreathCore` uses only Foundation: filters, the beat cleaner, detector, classifier, Morse decoder, vocabulary, composer and the Word Waves game engine.
  - `BreathLink` is the iPhone-to-Mac link: one JSON line per beat over Wi-Fi, Bonjour discovery, a 6-digit link code, and mapping the band's clock onto the Mac's.
  - The `breathtalk` terminal program has a live panel and speech, and runs `sim`, `keys` (spacebar), `replay`, `live`, `inspect` (finds stream dropouts) and `sweep` (decode rate against noise).
  - The **Bridge** iPhone app (SwiftUI, Sensor Bio SDK 7.0.0) exists because the SDK only runs on iOS. It pairs the band, forwards its streams and buzzes it, and has the Word Waves tab.
- **Testing.** 134 automated tests (Swift Testing), including a closed-loop simulated user breathing into synthetic heartbeats with realistic lag and noise, and a real-socket test of the phone-to-Mac link.

## Challenges we ran into

- **The SDK only runs on iOS** and has no live accelerometer, so the Mac can't talk to the band directly. We built the iPhone bridge, and the heart-rate swing became our only live signal.
- **Our first live session was thin:** only a few beat messages and large gaps in the optical stream. That's why we added the heart-rate and raw-PPG fallbacks and a tool that lines dropouts up with phone and Bluetooth events.
- **The heart answers a breath seconds late.** Deliberate breaths show up a beat or more behind, and a slow dash can arrive up to ~4.5 s late, so letter and word gaps had to stretch. That makes spelling slow (about 20 s a letter), which pushed us toward phrase shortcuts and Word Waves.
- **Averaging blurs short and long breaths.** In synthetic tests, heart rate averaged over 2 s separates dots and dashes well (d′ 3.3), and over 4 s it barely does (d′ 1.1).
- **Motion.** Arm movement ruins the optical reading, so the user keeps the band arm still and the app checks signal quality.
- `TODO: add what the real-band rehearsal teaches us.`

## Accomplishments that we're proud of

- The whole chain works end to end: phone → Mac → detector → decoder → spoken words, with real sockets and real timing.
- On generated heartbeat data at typical noise, 88–96% of letters decode correctly, and Word Waves says the right words in 10 of 10 runs.
- Word Waves says a whole word in two breaths with nothing to learn.
- `TODO(accuracy worktree): real-band accuracy across N people, X% of breaths correct, Y s per word.`
- `TODO: first live decode on the band, if it happens before submission.`

## What we learned

- Your heart rate is a usable, if slow, channel for breathing: deliberate breaths stand out from normal ones.
- With slow input, the interface matters more than the decoder. Every breath saved counts, which is why phrase shortcuts and picking words beat spelling.
- Synthetic data with realistic lag and noise let us build and test the whole pipeline before we had a usable band session.

## What's next for BreathTalk

- **A breath language with AI ranking.** Today Word Waves ranks words by what the user has said before. Next, a language model ranks replies to what was just said to the user, and patterns are sized by likelihood, so the likeliest reply costs one breath. "Do you want something to drink?" → "Yes, water please" in two breaths. An unclear breath gets settled by what makes sense in context.
- **Real-band testing across more people,** with a per-person accuracy table and a short calibration for each user.
- **Scan mode** for users who can only manage one kind of breath.
- **Speaking in the user's own banked voice,** which matters for people with ALS.
- **A heads-up text display** in the style of smart glasses, as a concept.

## Built with

Swift · SwiftUI · Swift Testing · Sensor Bio V2 band and iOS SDK 7.0.0 · Sensor Bio hackathon CSV data · Network framework (Bonjour, TCP) · AVSpeechSynthesizer · xcodegen

## Links

- Repo: `TODO: is the repo going public, or do we share a video only?`
- Demo video: `TODO: record the backup demo video (work-split Role 3).`
