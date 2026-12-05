# Stretch goals (only after the core product works)

Build these only once the core loop works end to end: band → phone Bridge → Mac → decoded letters → spoken words.

## 1. Glasses-style display (no glasses needed)

**Idea:** show the decoded text on smart glasses (for example Meta's display glasses), so the wearer sees what they're "saying" without looking at a screen. We don't own glasses, so demo it with a stand-in and pitch glasses as the next step.

**Option A: mock glasses screen on the Mac (do this first)**
- A full-screen dark page that looks like the view through a lens: small, high-contrast text in one corner, a little see-through.
- Shows the letters as they're decoded, the current word, the predicted words, and a small "listening" dot.
- Cheap to build, since the decoded text already reaches the Mac, and it shows up well on the projector.

**Option B: heads-up view over the iPhone camera**
- A new screen in the Bridge app: live camera feed with the decoded text drawn over it like a glasses display.
- Hold the phone up or put it in a cheap cardboard headset so it looks like what a wearer would see.

**Pitch rules**
- Call it a concept or simulation. Never claim it runs on real glasses.
- The breath-to-text part must be clearly real and live.
- In the slides, list "real glasses display" as the next step after the hackathon.

## 2. Breath language with AI gap-filling ("say more with fewer breaths")

**Problem:** spelling every letter in breath Morse is slow (a short word takes about a minute), and Morse is something new to learn. People who can't speak but can breathe (ALS, locked-in, ventilator, post-surgery, the same group Neuralink targets) need to say full thoughts with a handful of breaths and **no new language to learn**.

**Decisions so far (Steven, Dec 5):**
- Users: anyone who can breathe but can't talk.
- Scope: open speech, AI fills the gaps.
- The user shouldn't have to learn a language. They read the options on the phone.
- The phone shows each suggestion **with the breath pattern that picks it**.
- Fast over safe: speak the pick right away, with an undo.
- Offline isn't needed for the hackathon (cloud AI is fine; each batch of OpenAI calls still needs Steven's OK).
- Personal vocabulary: yes.

### Core idea: a breath "remote" over AI suggestions, not a breath keyboard
Instead of spelling, the user **chooses**. Each turn the phone shows a short list of likely things to say, and next to each one the breath pattern that selects it. Nothing has to be memorized, because the pattern is always on screen.

```
 ●            "Yes"
 ━            "No"
 ● ●          "I'm in pain"
 ● ━          "Can I have some water?"
 ━ ●          more…
 ━ ━          undo / back
```

### What makes it technical (the parts judges will care about)
1. **Patterns sized to likelihood (Huffman-style codes).** Every breath is slow, so breaths are the scarce resource. The AI's probability for each option decides its pattern: the most likely option gets one breath, rarer ones get two or three. The codes are rebuilt every turn from the model's ranking, so the expected breaths per message are minimal (close to the entropy of what the user is likely to say).
2. **The language model resolves unclear breaths (noisy-channel decoding).** The breath classifier already gives a confidence (the 1.9–2.7 s "uncertain" band). Instead of a hard short/long call, keep both readings and combine the breath confidence with the AI's prior over options (beam search). An unclear breath gets settled by what makes sense in context, which cuts errors without slowing the user down.
3. **Context-aware suggestions.** The AI ranks options from:
   - what someone just said to the user (our speech-to-text role, §4 of the work split) → reply suggestions,
   - the conversation so far,
   - time of day and setting (morning: "good morning", meds, breakfast),
   - the user's personal vocabulary (caregiver names, medications, favorite phrases), learned from what they pick.
4. **Hierarchy when the list doesn't fit.** "more…" opens categories (Needs, Feelings, People, Questions, Spell) so any idea is at most a few breaths deep.
5. **Spell mode as the fallback.** For names or new words, drop into letter mode, but with word completion, so "MA" offers "Maria" (from personal vocab) after two letters.
6. **Fast with undo.** The pick is spoken immediately. A reserved pattern (━ ━) undoes and re-shows the list. Undo events also teach the model what not to suggest.

### Hackathon-sized version (if the core loop is done)
- Fixed starter set of ~50 phrases in 5 categories, plus the dynamic code display (item 1). No AI needed.
- Add the AI ranker: send the last thing said to the user plus the history, and get back the top 5 options with probabilities. Map them to patterns with Huffman coding.
- Demo moment: a teammate asks "Do you want something to drink?" and the user answers "Yes, water please" in **two breaths**.

### Later (after the hackathon)
- Noisy-channel decoding with beam search over breath confidences.
- On-device model for offline use.
- Personal vocabulary that learns from picks and undos.
- Metrics: breaths per message, words per minute, error and undo rate, compared with plain breath Morse.

### Open questions
- How many options fit on screen and still read well at a glance (4? 6?).
- Whether two pattern lengths (● and ━) are reliable enough on the heart-rate signal, or a third symbol (pause) helps.
- Who owns the AI ranker: Role 4 (word prediction) seems like the natural fit.
