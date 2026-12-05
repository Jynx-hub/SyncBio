# BreathTalk pitch (3 minutes)

Demo slot: Sun Dec 6, 6 PM, 3 min pitch + 2 min Q&A. Judges are from Sensor Bio and the VC fund. They score **Inventive** (is it new?), **Innovative** (does it solve a real user problem?) and **Health Outcome** (could it improve or save lives?).

About 310 spoken words (counting one of the two accuracy lines), roughly 2:05 at a calm pace. That leaves about 55 s for the live demo, so keep it to the two beats (about 30 s + 20 s). Lines in quotes are spoken. **Bold** lines are stage cues. `TODO` marks something we don't know yet. Every number has a source in the table at the end.

Q&A answers are in [qa-prep.md](qa-prep.md).

---

## 0:00–0:20 · The patient who can't speak

> "Picture someone in a hospital bed. Awake, thinking clearly, thirsty. But they can't say a word. Maybe it's a tube in their throat, maybe it's ALS. So they wait for someone to guess."

`TODO: if a teammate has a real story (a relative, a patient they've met), it replaces this scene. Don't invent one.`

## 0:20–0:35 · Who it's for

> "BreathTalk is for anyone who can still breathe on purpose but can't talk: people with ALS, people who are locked in, on a ventilator, or recovering from throat surgery."

(Who it fails for, and why, is a Q&A answer: see qa-prep.md §1. Don't add caveats here.)

## 0:35–0:55 · Our edge: just the band

> "Breath input exists. Sip-and-puff needs a tube in your mouth. Eye tracking needs a camera on your face. We use only the band on your wrist: no tube, no camera, no microphone.
> A deep breath in speeds your heart up by 15 to 25 beats a minute, against 3 to 6 for a normal breath. Doctors use that as a test. We read it beat by beat and find each breath ourselves, because the band's breathing rate is a one-minute average."

## 0:55–2:00 · Live demo

**Show the setup:** band on the wrist, the Bridge app on the iPhone, the Mac panel on the projector, and the breathing trace moving.

> "A short breath is a dot, a long slow breath is a dash."

**Beat 1, a phrase shortcut (about 30 s).** Breathe **W**: dot, dash, dash (`.--`). Stay still. The Mac says **"I need water."** The band buzzes after each letter, so the user never has to look at a screen.

> "Spelled out, 'I need water' is about 19 breaths. The shortcut is 3."

**Beat 2, Word Waves (about 20 s).** Switch to the phone's **Game** tab. Four words sit on four wave lines: Yes · No · I need water · I'm in pain. Each line is 2 breaths (short·short, short·long, long·short, long·long). Breathe one line and its word is spoken right away.

> "Spelling takes about 20 seconds a letter. Here a whole word takes two breaths, and there's no code to learn: the pattern is on screen."

**Fallbacks, in order:**
1. Band signal bad: on the phone's Game tab, use **Hold to breathe** (press while breathing in; under 3.5 s is short). It needs no band, so a judge can try it.
2. No live link: `swift run breathtalk replay sessions/<clean session>.ndjson`, or `swift run breathtalk sim "W"` and `swift run breathtalk sim --game "[..] [-.]"`. Say plainly: "this is a recording of the band" or "this is generated heartbeat data".
3. Nothing runs: the backup video (`TODO: record it; work-split Role 3`).

`TODO(live): neither beat has been run on a real band yet. BreathTalk/README.md says no real band data has been decoded, and Bridge/README.md says the Game tab hasn't been run on a band. Rehearse on the band and pick the beats that work.`
`TODO(demo-mode, live-screen, phrase-board worktrees): swap in whatever those branches ship, but only if it's merged by the 10 AM freeze.`

## 2:00–2:15 · How well it works

> "`TODO(accuracy worktree, issue #1)`: on the real band, across N people, X% of breaths were read correctly, at about Y seconds a word."

If the real number isn't ready, say only the synthetic one and call it that:

> "On generated heartbeat data at typical noise, 88 to 96 percent of letters come out right. Real-band testing is next."

`TODO(Steven): OK to say the synthetic number on stage if the real one isn't in? (open question 3)`

## 2:15–2:35 · Health outcome

> "Saying 'I'm in pain' or 'call the nurse' without someone guessing is the difference between being cared for and being stuck. BreathTalk has 12 phrases like those, each 2 to 5 breaths, and S-O-S says 'I need help now' twice. It all runs on the user's own phone and laptop."

`TODO(calibration worktree): add "it learns your breathing in about 2 minutes" only if calibration ships.`

## 2:35–3:00 · What's next: a breath language

> "Today the four words come from what you've said before. Next, an AI ranks replies to what was just said to you, and the likeliest gets one breath. 'Do you want something to drink?' 'Yes, water please', in two breaths.
> Just the band, no tube, no camera. That's BreathTalk."

(Smart-glasses display: mention only if asked, and call it a concept. Never say it runs on glasses. Source: stretch-goals.md §1 pitch rules.)

---

## Stage checklist (5:30 PM setup)

From the "After the code" list in `.claude/handoffs/breathtalk-live-signal.md` and `BreathTalk/README.md`:
- Band charged past 50%.
- iPhone unlocked, Bridge app in front, phone within about 1 m of the band.
- Mac on the same Wi-Fi, `swift run breathtalk live` running, link code typed on the phone.
- Let the band settle: breathe normally through the ~30 s settle before the first deliberate breath.
- Presenter sits still with the band arm resting. Arm movement ruins the reading.
- Mac volume up, projector showing the panel.
- Backup video and a clean recorded session ready on the Mac.
- `TODO: who presents and who breathes? (open question 4)`

## Sources for every number and claim

| Claim | Source |
|---|---|
| Judging criteria, 3 min + 2 min, judges from Sensor Bio and the VC fund | `docs/project/README.md`, `docs/meetings/2026-12-04-silicon-hills-kickoff.md` |
| Users: ALS, locked-in, ventilator, post-surgery | `docs/project/stretch-goals.md` §2 (on `origin/main`, not yet on this branch) |
| Sip-and-puff needs a tube, eye tracking a camera; our edge is just the band | `docs/project/README.md` "Prior art and our edge"; `breathtalk-plan.md` P4 |
| Deep inhale +15–25 bpm vs 3–6 bpm, the clinical deep-breathing test | `docs/project/README.md` signal priority; `breathtalk-plan.md` §1 |
| Sensor Bio's breathing rate is a per-minute average | `docs/project/README.md` |
| Dot 1–2 s, dash 5–6 s | `BreathTalk/README.md` "How to breathe it" |
| W = `.--`, 3 breaths, about 30 s; 19 breaths spelled out | `breathtalk-plan.md` §2 and §3 |
| Band buzzes per letter | `BreathTalk/README.md` "The live band" |
| Word Waves: 4 words, 2 breaths a word, first round Yes · No · I need water · I'm in pain, about 20 s a word vs about that per letter in Morse | `BreathTalk/README.md` "Word Waves" |
| Hold to breathe works with no band; under 3.5 s is short | `BreathTalk/Bridge/README.md` "The Game tab" |
| 88–96% of letters right at typical noise (synthetic) | `BreathTalk/README.md` "Where it stands" |
| Word Waves 10 of 10 seeds at typical noise (synthetic) | `BreathTalk/README.md` "Word Waves" |
| 12 phrase shortcuts of 2–5 breaths, SOS says "I need help now" twice and buzzes | `BreathTalk/README.md`; `breathtalk-plan.md` §2 |
| AI-ranked options, likeliest gets one breath, "Yes, water please" in two breaths | `docs/project/stretch-goals.md` §2 |
| Not on a real band yet | `BreathTalk/README.md` "Where it stands"; `BreathTalk/Bridge/README.md` status |
