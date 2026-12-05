# BreathTalk Q&A prep (2 minutes after the pitch)

How to use it: answer in 2–3 sentences, then stop. Be honest about limits, because judges trust a team that knows where its product breaks. Each answer names its source doc in brackets. `TODO` marks what we don't know yet.

The pitch is [pitch.md](pitch.md).

---

## The questions we were asked to prepare

### 1. "Does this work for someone on a ventilator, or with late-stage ALS?"
> "It needs breaths the person makes on purpose. If a machine does all the breathing, or the breathing muscles have gotten too weak to take a deep breath on demand, it won't work as is. For people who still have some deliberate breath, Word Waves needs just two breaths a word, and we've designed a scan mode where one controlled breath picks from a list."

- Why breaths must be deliberate: we find breaths from the heart speeding up on a deep inhale (+15–25 bpm vs 3–6 bpm normally). A breath the user doesn't control carries no message. [`docs/project/README.md`; `breathtalk-plan.md` §1]
- The fallback for weak users is **scan mode**: the board highlights each phrase in turn, and any deliberate breath picks it. It's designed, **not built**. [`breathtalk-plan.md` §2, §6]
- `TODO`: whether people on a ventilator who still breathe partly on their own show a heart-rate swing we can read. We have no data on this.
- **Internal note, don't say on stage:** the earlier docs (`docs/project/README.md`, `docs/ideas/README.md`) say "not ventilated patients, not late-stage ALS". The Dec 5 `stretch-goals.md` names both. The answer above is honest under either reading.

### 2. "What about movement?"
> "Arm movement ruins the optical heart reading, so the user has to keep the band arm still. That suits our users, who are mostly in bed. The app checks signal quality and flags a bad signal."

- The quality gate uses the band's signal-to-noise reading: 7.5 dB is good and under 5 dB is bad, thresholds taken from the cohort's 30 spot checks. [`BreathTalk/Sources/BreathCore/Pipeline/QualityGate.swift`; `breathtalk-plan.md` P3]
- The iOS SDK has no live accelerometer stream, so we can't subtract motion in real time. [`docs/project/README.md` signal priority]
- `TODO(live-screen worktree)`: confirm what the on-screen "bad signal" warning looks like on the day.

### 3. "Isn't it slow?"
> "Spelling is slow: about 20 seconds a letter, because the heart answers a breath a few seconds late. That's why we spell as little as possible. Twelve common phrases take 2 to 5 breaths, suggestions finish words early, and Word Waves says a whole word in two breaths, about 20 seconds."

- 3–5 s from the end of an inhale to the symbol showing up, and about 20–25 s per letter. [`breathtalk-plan.md` §1]
- "I need water" is 3 breaths with the shortcut, about 19 spelled out. [`breathtalk-plan.md` §2]
- Word Waves: about 2 breaths, roughly 20 s on heart rate, per word. [`BreathTalk/README.md` "Word Waves"]
- Next step: patterns sized by likelihood, so the likeliest reply costs one breath. [`stretch-goals.md` §2]

### 4. "Won't all that deep breathing tire people out or make them dizzy?"
> "It can, so every breath is just an inhale followed by a relaxed exhale. No holding, no forcing air out. We start people on phrases and word picks, not spelling, and the design shows a rest banner if deliberate breaths stay above 8 a minute for 2 minutes."

- Breath holds and forced exhales were ruled out as unreliable and unsafe. [`breathtalk-plan.md` §1]
- Rest banner rule: above 8 deliberate breaths a minute for 2 minutes. It's designed, **not built** yet. `TODO`: say "the design shows" unless it ships. [`breathtalk-plan.md` §3]
- Scan mode is the low-effort fallback (designed, not built). [`breathtalk-plan.md` §2]

### 5. "The organizers' examples included a breathing-controlled game. How is this different?"
> "That example is a game you play by breathing. Ours is a way for someone who can't talk to speak out loud. Word Waves looks like a game, but it's a word picker: the wave lines are its keyboard, and every pick is said out loud. The score mode is only practice for learning the patterns."

- Word Waves speaks the chosen word and learns the user's vocabulary, like Morse does. [`BreathTalk/README.md` "Word Waves"]
- Challenge mode marks a target word and keeps score, without changing the saved vocabulary, so it's a trainer. [`BreathTalk/Bridge/README.md` "The Game tab"]
- The design also uses guided rounds to get labeled breaths for calibration and the accuracy test. [`breathtalk-plan.md` §5]
- **On stage, call it "Word Waves" or "the word picker", not "the game".** The kickoff notes warned the overlap is a risk. [`docs/project/README.md` overlap warning, pitch note]

### 6. "Is this a medical device?"
> "No. It's a hackathon prototype of a communication aid. It doesn't diagnose or monitor anything, and the band it runs on isn't FDA cleared. Taking it to patients would mean clinical testing and regulatory work."

- The Sensor Bio V2 is not FDA cleared. FDA's general-wellness guidance (revised Jan 6, 2026) covers low-risk wearables used only for wellness, not diagnosis or monitoring. [`docs/company/competitors-and-market.md`]
- `TODO`: we haven't researched which regulatory pathway an assistive communication aid would need. Don't guess on stage. Say "that's a question we'd work through with a clinical partner".

---

## Other questions likely to come up

### "Does it work for everyone?"
> "No. The effect we read, the heart speeding up as you breathe in, is weak or missing with a pacemaker, after a heart transplant, or with nerve damage that affects the heart rate. Those users would need a different input."
[`breathtalk-plan.md` Risks #4]

### "Why not use the band's breathing rate?"
> "It's breaths per minute averaged over several breaths, computed on the band, and there's no setting to get single breaths. We need every breath as it happens, so we find them ourselves from the beat-to-beat intervals."
[`docs/project/README.md`; `docs/project/qa-log.md` "About the SDK"]

### "How did you use the hackathon data?"
> "The CSVs set our defaults. Across 21 wearers, normal waking breathing is 12 to 18 breaths a minute, so a normal inhale is 1.2 to 2 seconds. That's why a long breath is 5 to 6 seconds: more than two and a half times anyone's normal inhale. The signal-quality thresholds come from the group's 30 spot checks."
- [`breathtalk-plan.md` §2 grounding; QualityGate thresholds in `breathtalk-plan.md` P3]
- `TODO(accuracy worktree)`: the per-person accuracy table across teammates is the stronger multi-person evidence. Use it if it's done.

### "What if the band only gives heart rate and not beats?"
> "We handle that. The app takes beat-to-beat intervals when they come, falls back to the band's per-second heart rate, and as a last resort finds heartbeats in the raw optical signal on the Mac. It switches automatically."
[`.claude/handoffs/breathtalk-live-signal.md` status, decisions]

### "Where does the data go? Privacy?"
> "Breathing data goes from the band to the phone to the user's own Mac, over local Wi-Fi with a pairing code, so another device on the network can't inject beats or take over the link. Our code doesn't send it anywhere else."
- What the link code blocks: tokens, injected beats, pushing the phone off. [`BreathTalk/README.md` "The live band"]
- Stopping a recording in the Bridge cancels it, so nothing uploads to Sensor Bio. [`.claude/handoffs/breathtalk-live-signal.md` Open] `TODO`: confirm with Sensor Bio staff if a judge presses on it.
- The planned AI reply step would send conversation text out only with a consent toggle. It isn't built. [`breathtalk-plan.md` §7]

### "What's real today and what's simulated?"
> "The detector, decoder, phrase shortcuts, suggestions, SOS and Word Waves are built and tested with 213 automated tests. The iPhone link is built and tested end to end with a simulated phone. `TODO`: update after the real-band rehearsal."
- [`BreathTalk/README.md` "Where it stands"; `swift test`: 213 tests on 2026-12-05, after merging the accuracy, phrase-board, live-screen and demo-mode branches]
- Not built: calibration, scan mode, the rest banner, reply assist, the AI ranking. [`breathtalk-plan.md`]

### "Has anyone done this before?"
> "Breathing Morse through a sip-and-puff tube is an established assistive method, and there was a 2014 system called TALK. What's new here is doing it from a wrist band with no tube, microphone or camera."
[`breathtalk-plan.md` P4]

### "What's the accuracy?"
> "`TODO(accuracy worktree)`." Until it's measured, say only the synthetic number and label it: on generated heartbeat data at typical noise, 88–96% of letters are right. [`BreathTalk/README.md` "Where it stands"]

### "What's next?"
> "AI-ranked replies, where the likeliest answer costs one breath; testing on more people with the real band; and speaking in the user's own banked voice, which matters for people with ALS."
[`stretch-goals.md` §2; `breathtalk-plan.md` P3 stretch]

---

## Don't say
- "Medical device", "diagnose", "monitor" or "clinically validated".
- "Works for every ALS patient" or "works on a ventilator" with no conditions.
- "Runs on smart glasses". The glasses display is a concept only. [`stretch-goals.md` §1]
- Any accuracy number we haven't measured, or a synthetic number without saying it's synthetic.
- That the AI reply suggestions, calibration, scan mode or the rest banner are live, unless they ship by freeze.
- "Game" as the product's name. Say Word Waves or the word picker.
- Anything about a specific wearer's health data. Health data stays private.
