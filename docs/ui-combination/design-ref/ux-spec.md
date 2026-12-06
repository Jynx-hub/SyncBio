# BreathTalk — UX spec for Figma

Wireframe spec for four frames. Grayscale wireframes, not visual design. Copy in **bold** or `code` is the exact string the app shows today unless it is marked **[RECOMMENDED]**, which means it is a proposed change that is not in the current build. Any number shown on a wireframe (seconds left, a percentage) is an **example**, never a live reading.

Files in this folder:

| Frame | HTML | PNG |
|---|---|---|
| Cross-off, mid-round (+ reading, confirm, 8-option variants) | `01-crossoff.html` | `01-crossoff.png` |
| Calibration / start | `02-calibration.html` | `02-calibration.png` |
| Conversation reply card | `03-conversation.html` | `03-conversation.png` |
| Opening story slide (16:9) | `04-story-slide.html` | `04-story-slide.png` |

---

## Product summary

BreathTalk lets someone who cannot speak say what they need by breathing. A wearable band senses breathing and streams it to an iPhone app (the "Bridge" app); a Mac nearby runs `breathtalk live` and a reply server. The band is very good at telling *that a breath happened* and weak at telling breath *types* apart, so the default way to pick a word is **Cross-off**: the round is split into beats of 5 seconds, and on each beat the person either breathes (**B**) or holds (**H**). Every option has a short B/H code. Options whose code does not match the beat are crossed out and fade, but stay visible. When one option is left, the phone previews it; one more breath confirms it and the phone speaks it aloud. A caregiver standing by the bed can follow every step on screen. A Conversation tab lets the caregiver record a question; the Mac transcribes it and suggests short replies, which become the options of the next Cross-off round.

### Flow

```
[Opening slide]  →  [Calibration / start]  →  [Cross-off mid-round]  →  [Confirm + speak]
   (pitch only)       Game tab, overlay         Game tab                   Game tab, "Said"
                                                     ↑                            │
                                                     │  replies forwarded         │
                                     [Conversation: record → transcript → AI replies]
                                       Conversation tab  ──►  new round "Reply to “…”"
```

1. **Opening slide**: who it's for, why breath, one-line value.
2. **Calibration / start**: the band settles while a paced circle guides normal breathing; one long, deep breath (or **Go**) starts the game.
3. **Cross-off mid-round**: beats are read one by one; options cross off.
4. **Confirm**: the last option left is previewed; a breath says it, a hold goes back.
5. **Conversation**: the caregiver records a question. The AI suggests 2 to 5 word replies, and those replies become the options of a new Cross-off round labelled **Reply to “…”**.

---

## Shared anatomy

### Phone frame

- iPhone, 390 × 844 pt. Status bar shows **9:41** only: no carrier, no health values.
- Large type throughout. The design target is a phone on a bed table or stand, read by the patient from about 0.5 m away and by a caregiver standing 1 to 2 m away.

### Tab bar (bottom, always visible)

| Tab | Icon (suggested SF Symbol) | Purpose |
|---|---|---|
| **Bridge** | antenna / waveform | Pair, connect and stream the band; Mac link; blocking band warnings |
| **Game** | grid / checklist | Cross-off (default), Scan, Pattern pickers |
| **Conversation** | speech bubbles | Record the caregiver, transcript, AI replies |

- The active tab is shown by a filled icon, bold label and a top bar indicator. Never by color alone.
- Each tab item is at least 44 × 44 pt (full-width thirds, 49 pt tall plus the home-indicator inset).

### Connection status line

A single line under the screen header, with a small leading glyph. It replaces anything the current app shows as heart rate. **Never show HR, breaths/min, PPG or signal-to-noise numbers on demo screens.**

| State | Copy | Glyph | Blocking? |
|---|---|---|---|
| Band not paired / not connected | **Pair and connect the band on the Bridge tab first.** | hollow circle | Yes: game cannot start by breath |
| Paired, not streaming | **Start streaming the band below** (headline) + button **Start streaming the band** | hollow circle | Yes |
| Streaming, settling | `Band connected · settling…` | half-filled circle | Breaths not counted yet (Go still works) |
| Streaming, ready | `Band connected · reading breaths` | filled circle | No |
| Weak signal | **Weak signal: adjust the band** | warning triangle | Picks wait until the signal is back |
| Low-confidence breath | **Last breath was hard to read (example: 40% sure): snug the band** | warning triangle | No (advisory) |
| Band off the wrist | **Not on the wrist** (shown on Bridge) | warning triangle | Yes |

`Band connected · settling…` and `Band connected · reading breaths` are **[RECOMMENDED]** wording for this line; the current build shows a technical status here. The warning strings are real copy.

### Type scale (wireframe guidance)

| Use | Size / weight |
|---|---|
| Screen title (Cross-off, Conversation) | 34 pt bold (large title) |
| Option word, 4 options | 22 pt semibold (code) |
| Option word, 8 options (compact) | 16 pt semibold (code). **[RECOMMENDED]** 18 pt minimum if it fits |
| Status message | 17 pt regular, max 2 lines |
| Calibration headline | 24 to 28 pt bold |
| Transcript | title3 (20 pt) |
| Captions, chips | ≥ 13 pt; never below 11 pt |

---

## Screen 1 — Cross-off, mid-round (`01-crossoff`)

### Goal
Let the person pick one of 4 (or 8) words using only "breathe" or "hold" on each beat, while the caregiver can see what is being read, what has been ruled out and what happens next.

### Users
- **Primary:** the person who cannot speak. They need one instruction at a time: the open beat cell and the ring say *now*.
- **Secondary:** the caregiver beside the bed. They read the status line, see which words are crossed off, and can press Undo / Reset / Go.

### The moment shown in the hero frame
4 options, 2 beats. **Beat 1 was judged B (breath)**. Yes (B·B) and No (B·H) are still live; Help (H·B) and Water (H·H) are crossed off. **Beat 2 is open**, about 2 s in, with **3 s left** (example). No breath is forming yet, so no row is glowing. Status line: **`Beat 1: breath · crossed off Help, Water`**.

Three side frames on the same board show the states around this moment:
- **A. Reading**: a breath begins in beat 2. The Yes row glows and shows **reading…**; the beat-2 cell shows **…** / **reading…**.
- **B. Confirm**: beat 2 judged B, so only Yes is left. Status: **`"Yes": breathe on the next beat to say it, hold to go back`**.
- **C. 8 options / 3 beats**: compact rows.

### Layout (top to bottom)
1. **Status bar**: `9:41`.
2. **Header row**: title **Cross-off** (left); **countdown ring** 66 pt (right) showing the seconds left in the beat (example `3`) and the label **beat 2/2**.
3. **Controls row**: segmented control **Hold to breathe | Band** (Band selected) and a settings (•••) menu button, 44 × 44.
4. **Connection line**: `Band connected · reading breaths`.
5. **Status message**: one or two lines, 17 pt.
6. **Word card** (rounded rect, the main focus):
   - **Beat strip**: one cell per beat, equal width, ≥ 56 pt tall.
   - **Option rows**: word left, B/H chips right. 4 rows at regular spacing, or 8 at compact spacing.
   - **Card footer**: three buttons **Undo beat**, **Reset**, **More words**.
7. **Said area**: label "Said"; empty state **Your words show up here**; spoken words joined with ` · `.
8. **Tab bar**: Game active.

### Components

**Option row**
- Word: 22 pt semibold (16 pt compact), single line, scales down to 60% before truncating.
- Code chips: one chip per beat, letters **B** or **H**, ≥ 28 × 28 pt, outlined. The chip for an already-judged beat is filled when it matched.
- States:
  | State | Visual (wireframe) | Rule |
  |---|---|---|
  | Live | black text, white fill, 1 pt border | default |
  | Reading | **heavy 3 pt border + light grey fill** and caption **reading…** next to the word | a breath is forming *and* this live option needs B on the open beat |
  | Crossed off | **strikethrough** + text at ~35% (mid-grey fill), fades over **0.4 s** | code didn't match a judged beat. Stays in place and does not collapse or reorder |
  | Last one left (confirm) | heavy border, larger weight | see Confirm |
- Do not rely on color alone: crossed-off uses strikethrough **and** fade; reading uses border weight **and** the word "reading…".

**Beat strip cell**
| State | Big label | Small label |
|---|---|---|
| Future beat | `2` (beat number) | (blank) |
| Open beat | **now** | **beat N** |
| Open, breath that began in this beat may still be forming (grace) | **now** | **holding** |
| Classifying a breath | **…** | **reading…** |
| Judged | **B** or **H** (I/E in experimental) | `breath` / `hold` |
- The open cell has a **pulse**: a circle that swells over the beat, so "breathe now" is the start of each swell. It also has a **progress bar** along its bottom edge that fills across the 5 s beat.
- The pulse is one slow swell per 5 s beat. Never flash faster than that.

**Countdown ring (header, 66 pt)**
- Arc depletes over the beat (5 s, plus a short grace if a breath is still forming).
- Center: whole seconds left (example `3`). Under it: **beat N/M** (e.g. **beat 2/2**). During grace the label reads **holding**.
- Before the game starts the same ring shows the settle countdown with the label **settling** or **from last time** (see Screen 2).

**Footer buttons** (each ≥ 44 pt tall; bordered, text labels)
| Button | Enabled when | Disabled when |
|---|---|---|
| **Undo beat** | ≥ 1 beat judged | no judged beats; reply round; waiting to start |
| **Reset** | game started, normal round | reply round; waiting to start |
| **More words** | no beats entered yet, normal round | reply round; any beat entered (as in the hero frame) |
- Disabled = 40% text plus dashed border, and still labelled (VoiceOver: "dimmed").

**Go button** (only while waiting to start, or after an all-hold pick): full width, ≥ 52 pt tall, label **Go**.

**Settings menu (•••)**: **Challenge**, **8 words a round (3 breaths)**, **Pick by** (Cross-off / Scan / Pattern), **Inhale / exhale (experimental)**, **Band starts from last time**, **New game**.

**Experimental banner** (only when *Inhale / exhale (experimental)* is on): a full-width strip above the card reading **EXPERIMENTAL: inhale / exhale is guessed from heart rate**. Beats then show **I** / **E** instead of B / H. Not the default and not on demo hero frames.

**Reply round chrome**: when options come from Conversation, a capsule above the card reads **Reply to “Do you want some water?”** (or **Replies**), and the card gets a heavier 3 pt border. Undo, Reset and More words are disabled in a reply round.

### Codes (4 options → 2 beats; fewest holds first)
| Option | Code | Note |
|---|---|---|
| Yes | **B·B** | |
| No | **B·H** | |
| Help | **H·B** | deliberately *not* all-hold, so sitting still never calls for help |
| Water | **H·H** | all-hold: always the last option |

Fallback list order: Yes, No, Help, Water, Thank you, Pain, Bathroom, I love you. Suggested Conversation replies come first, then the fallback list, de-duplicated.

### 8-option / 3-beat variant (side frame C)
Turned on with **8 words a round (3 breaths)**. Options: Yes, No, Help, Water, **Thank you, Pain, Bathroom, I love you**. Compact spacing (row height ~40 pt), word 16 pt, three chips per row, beat strip with **3** cells, ring label **beat N/3**. Codes are assigned fewest holds first, so the all-hold code (H·H·H) goes to the last option, I love you.
| Option | Code | Option | Code |
|---|---|---|---|
| Yes | B·B·B | Thank you | B·H·H |
| No | B·B·H | Pain | H·B·H |
| Help | B·H·B | Bathroom | H·H·B |
| Water | H·B·B | I love you | H·H·H |
(This matches the code's assignment: sort by number of holds, then breath-first within ties. Rules designers must keep: fewest holds first, all-hold last, Help never all-hold.)

### States and transitions
| From | Event | To | Status copy |
|---|---|---|---|
| Waiting to start | Go or deep start-breath | Beat 1 open | **Started: each beat, breathe (B) or hold (H)** |
| Beat N open | breath starts | Reading (row glow, cell **…**) | — |
| Reading | breath judged | Beat N judged **B**; non-matching rows cross off; beat N+1 opens | e.g. **Beat 1: breath · crossed off Help, Water** |
| Beat N open | 5 s pass with no breath (+ grace) | Beat N judged **H**; non-matching rows cross off | e.g. `Beat 1: hold · crossed off Yes, No` |
| Any beat | one option left | **Confirm** | **"Yes": breathe on the next beat to say it, hold to go back** |
| Confirm | breath | Spoken; word appended to **Said**; new round | speaker cue + word |
| Confirm | hold | Back to beat 1 | **Back to the first beat** |
| Confirm (all-hold option, e.g. Water) | breath / spoken | **All-hold lock**: game waits | **"Water" · all holds: press Go or one deep breath for the next** |
| All-hold lock | Go or one deep breath | new round | — |
| Any | Undo beat | previous beat reopens, its crossed rows come back | — |
| Any | Reset | beat 1, all rows live | **Back to the first beat** |

### Confirm / speak
- When one option is left, it is **previewed, not spoken**. The row gets the heavy border and the other rows stay struck through.
- A breath on the next beat confirms. The phone speaks the word, a speaker glyph pulses once next to **Said**, and the word is appended (`Yes · Water`).
- A hold on the next beat goes back to beat 1.
- If the spoken option was the all-hold one, the game **waits** (Go button reappears) so that sitting still cannot keep firing words.

### Interactions
- **Breath**: counts toward the open beat. On the button path (**Hold to breathe**), press and hold = breathing in.
- **Hold**: do nothing for the beat.
- **Go**: start without a deep breath, or release the all-hold lock.
- **Undo beat / Reset / More words**: caregiver taps.

### Accessibility
- One instruction at a time: the open cell (**now**) and the ring are the only moving things.
- Word 22 pt semibold on white, at least 7:1 contrast; the crossed-off text at ~35% gray is deliberately low-contrast but is always paired with a strikethrough.
- The beat pulse swells once per 5 s, nothing flashes faster than 3 Hz, and the motion respects Reduce Motion: replace the swell with the progress bar only.
- VoiceOver: option rows read "Yes, code breath breath, still possible" / "Help, crossed off"; beat cells read "Beat 1, breath" / "Beat 2, now, 3 seconds left".
- From 2 m away the caregiver should be able to tell which words are crossed off (strikethrough plus fade) and which beat is open (thick outline plus pulse).

### Open questions / recommended changes
- **[RECOMMENDED]** In the compact 8-option layout, raise the word from 16 pt to 18 pt if rows still fit; 16 pt is small from a bed.
- **[RECOMMENDED]** The open cell's small label **holding** means "a breath may still be forming, waiting before judging", which can be read as "hold your breath". Consider **wait…** for clarity.
- **[RECOMMENDED]** Add a speaker glyph next to **Said** when a word is spoken, for the caregiver.
- **Open:** should crossed-off rows move to the bottom? No: the code keeps positions fixed, and the spec keeps them fixed so the caregiver's eyes don't have to re-scan.

---

## Screen 2 — Calibration / start (`02-calibration`)

### Goal
Let the band settle on a normal breathing pattern, teach the "one long, deep breath" start gesture, and start the game without the caregiver touching the phone. **Go** remains as a fallback.

### Users
- **Primary:** person breathing; follows the paced circle and one headline.
- **Secondary:** caregiver; checks the band is connected and can press **Go**.

### Moment shown in the hero frame
Band streaming, settling, no saved profile. Headline **The band is settling: breathe normally**; paced circle mid-inhale with **In**; hint **About 12 s more, then one long, deep breath starts the game. Or press Go.** (12 s is an example). The ring in the header shows `12` with the label **settling**. Behind the overlay, the word card (Yes / No / Help / Water) is visible but dimmed.

### Layout (top to bottom)
1. Status bar `9:41`.
2. Header: **Cross-off** title + 66 pt ring (settle countdown, label **settling** / **from last time**).
3. Controls row: **Hold to breathe | Band** + settings menu.
4. Connection line: `Band connected · settling…`.
5. **Start overlay** covering the word card (card visible underneath, dimmed to ~25%):
   - Headline (24 to 28 pt bold, max 2 lines).
   - **Paced breathing circle** (~160 pt): eases in for **4 s** (grows) and out for **6 s** (shrinks); center word **In** / **Out**.
   - Hint line (17 pt).
   - **Step ticks**: three steps in a row: **Breathe in deep** → **Breathe out** → **Start**. Done steps get a check mark *and* bold text.
   - **Go** (full width, ≥ 52 pt).
6. Tab bar: Game active.

### Settle timing (from code)
- Default settle: **30 s** of normal breathing (`settleSeconds = 30`).
- With **Band starts from last time** on (saved profile): **10 s** (`settleSkipSeconds = 10`). Headline adds "(from last time)".
- **[RECOMMENDED]** For the demo, shorten the default toward **15 to 20 s**. The current build does *not* do this; 30 s is the real default.
- Deep start-breath on the button path (**Hold to breathe**) must be held at least **4 s** (`deepBreathHold = 4`).

### States and exact copy
| State | Headline | Supporting copy | Circle | Ticks |
|---|---|---|---|---|
| Band not paired | **Pair and connect the band on the Bridge tab first.** | button **Start streaming the band** (disabled) | hidden | none |
| Paired, not streaming | **Start streaming the band below** | button **Start streaming the band** (enabled) | hidden | none |
| Settling, no profile | **The band is settling: breathe normally** | **About N s more, then one long, deep breath starts the game. Or press Go.** | paced In/Out | none done |
| Settling, from profile | **The band is settling (from last time): breathe normally** | same hint | paced | none done |
| Ready, idle pace | **One long, deep breath, much bigger than a normal one, starts the game. Or press Go.** | circle caption **Breathe in slowly…** / **…and all the way out** | paced | none done |
| Forming (start-breath in progress) | **Keep breathing in, slow and deep…** (button path: **Keep holding and breathing in…**) | — | grows, heavy outline | step 1 active |
| Deep enough | **Deep enough! Now breathe all the way out** (button path: **Deep enough! Let go and breathe out**) | — | shrinks | step 1 ✓, step 2 active |
| Missed (not deep enough) | **Almost: make it longer and deeper** (stays on screen briefly, ~2 s) | — | back to pace | reset |
| Success flash (~2.5 s) | **You did it!** (started by breath) or **Started** (by Go) | **Now breathe or hold on each beat**; if still settling behind Go: **Breaths count once the band settles** | hidden | all ✓ |
| Started | overlay fades out; word card at full strength; status **Started: each beat, breathe (B) or hold (H)** | | | |

Warnings may show above the headline in any streaming state: **Weak signal: adjust the band**, **Last breath was hard to read (example: 40% sure): snug the band**.

### Interactions
- **Long, deep breath**: starts the game once the band is ready.
- **Go**: starts immediately; the band may keep settling behind it, and breaths only count once it settles.
- **Start streaming the band**: caregiver tap (disabled until the band is connected on Bridge).
- **Hold to breathe**: on the button path, press and hold ≥ 4 s for the start breath.

### Accessibility
- Exactly one headline at a time. The circle word (**In** / **Out**) is at least 28 pt.
- The paced circle moves at a 10 s cycle (4 in, 6 out), which is calm with no flashing. With Reduce Motion on, swap the scale animation for a slow fill and keep the **In** / **Out** word.
- The step ticks use check glyph + bold, not color.
- VoiceOver announces headline changes politely (e.g. "Deep enough! Now breathe all the way out").
- The caregiver can see from across the room: dimmed word card = not started; big **Go** = fallback available.

### Open questions / recommended changes
- **[RECOMMENDED]** Demo settle 15 to 20 s (see above).
- **[RECOMMENDED]** Show the settle countdown both in the ring and in the hint, as the code does today, but round to whole seconds and stop updating below 1 s to avoid flicker.
- **Open:** should the success flash also be spoken ("Started")? Not in code today.

---

## Screen 3 — Conversation reply card (`03-conversation`)

### Goal
The caregiver says a question out loud and the app turns it into 2 to 5 word replies. Those replies become the next Cross-off round, so the person answers with breaths. Tapping a card is the no-band fallback.

### Users
- **Primary (on this screen):** caregiver records and reviews.
- **Secondary:** the person, who sees the question and the candidate replies before the round starts.

### Moment shown in the hero frame
Recording finished. The transcript reads **“Do you want some water?”** (example). Four AI replies: **Yes, please** · **No, thank you** · **Just a little** · **Ask me later**, each tagged **AI**. A next-step panel says these replies are ready in Cross-off, with a primary **Use in Cross-off** button **[RECOMMENDED addition]**.

### Layout (top to bottom)
1. Status bar `9:41`.
2. Title **Conversation**.
3. **Record section** (card):
   - Big record button (full width, ≥ 64 pt): icon + label.
   - Footer, always visible: **Audio is sent to OpenAI on the Mac for transcription.**
4. **Transcript**: title3 (20 pt), in curly quotes.
5. **Replies** section header; **AI…** + spinner while pending.
6. **Reply cards** (2 to 4, stacked full width, ≥ 56 pt each): reply text 20 pt semibold, **AI** tag at the right.
7. **Next step panel**: "These replies are the options in Cross-off" + **Use in Cross-off** button (→ Game tab, round **Reply to “Do you want some water?”**). Under it, the fallback hint **Tap a card to say it.**
8. **Or type what they said** (collapsed row; expands to a text field with placeholder **Do you want water or juice?** and button **Ask**).
9. **Setup** (collapsed, secondary): **Mac link** `linked: breath picks on` / `not linked: taps only`; **Band** `no samples` / `settling…` / `reading breaths`; toggle **Keep a copy of picks on this phone**; footer **The Mac runs the reply server with --phone-host (its Tailscale address) and breathtalk live.** No IP addresses on screen.
10. Tab bar: Conversation active.

### Record control states
| State | Icon | Label | Enabled |
|---|---|---|---|
| Idle | mic | **Tap to record them** | yes |
| Recording | stop square | **Listening — tap to stop** + elapsed (example `3.2 s`) | yes |
| Sending | spinner | **Sending…** | no |
| Done | mic | **Tap to record them** (ready for the next question) | yes |

### Replies states
| State | Shows |
|---|---|
| Empty | header **Replies**, no cards. Hint: **Tap to record them** above |
| Pending | **Replies** + **AI…** with spinner; transcript already visible |
| Ready | 2 to 4 cards, each tagged **AI** if from the model |
| Picked | speaker glyph + **Said: “Yes, please”**; **Clear** button resets |
| Error / Mac not linked | Mac link row shows `not linked: taps only`; cards still tappable |

### How replies become a Cross-off round
1. The reply server returns short replies (2 to 5 words).
2. They are offered **first** as Cross-off options, then the fallback list fills the rest, de-duplicated.
3. The Game tab shows the capsule **Reply to “Do you want some water?”** and a heavier card border. Undo / Reset / More words are disabled.
4. Codes follow card order with fewest holds first: card 1 = B·B, card 2 = B·H, card 3 = H·B, card 4 = H·H (all-hold). **Design rule:** the last card is the one chosen by sitting still. It should be a harmless reply (e.g. **Ask me later**), never an urgent one.

### Picking modes (document both)
- **Today (Conversation still uses Morse):** cards show short / long codes (• —) and the label **Tap to pick (no band)**. With breath picks on: **Breathe the card's code (• short, — long), then one short breath to say it. A long breath goes back.**
- **Demo path (preferred):** replies are forwarded to Cross-off (Game tab, **Reply to “…”**). Breathe or hold per beat. The wireframe shows this path and hides Morse codes on the cards.
- **Fallback:** **Tap a card to say it.** (breath picks off or band not reading).

### Interactions
- Tap record → recording → tap stop → sending → transcript → replies.
- Tap **Use in Cross-off** **[RECOMMENDED]** → switch to Game tab with the reply round.
- Tap a card → speak it now (fallback) → **Said: “…”**.
- **Clear** → clear the said line.
- **Ask** → submit typed question (same pipeline, no audio).

### Accessibility
- Transcript at 20 pt, reply text at 20 pt semibold, so the person can read them from the bed.
- The privacy notice is always visible under the record button, never hidden in Setup.
- **AI** tag is text, not just an icon. VoiceOver: "Yes, please. Suggested by AI. Double-tap to say it."
- Record button announces state changes ("Listening", "Sending").
- Recording indicator: stop icon + "Listening" text + elapsed time, not a red dot alone.

### Open questions / recommended changes
- **[RECOMMENDED]** Add **Use in Cross-off** (or forward automatically and show "Replies are ready on the Game tab").
- **[RECOMMENDED]** Hide Morse codes on cards when replies are being forwarded to Cross-off, to avoid two competing instructions.
- **[RECOMMENDED]** Ask the model to put the "neutral / later" reply last so it gets the all-hold code.
- **Open:** cap replies at 4 (2 beats). Allowing 5 to 8 replies forces the 3-beat round.

---

## Screen 4 — Opening story slide (`04-story-slide`)

16:9 pitch slide, 1920 × 1080. Not a phone UI.

### Goal
In one look: what BreathTalk is, who it's for, and why breath.

### Content
- **BreathTalk** (product name)
- One-line value: **Say what you need with a breath.**
- **Who:** people who can't speak (on a ventilator, after a stroke, or otherwise unable to use their voice), and the caregiver beside them.
- **Why breath:** a wearable band already senses breathing. We only need to know *that a breath happened*: no spoken word, no precise inhale vs exhale.
- **How (one line):** Breathe or hold on each beat; words cross off until one is left, and the phone says it.
- Simple 3-step diagram: band → phone (cross-off) → spoken word.

### Layout
- Left 60%: name, value line, who / why blocks.
- Right 40%: the 3-step diagram with a small grayscale phone showing 2 live and 2 crossed-off words.
- Bottom caption bar (~90 px): designer annotations. Remove them for the real slide.

### Must not
No efficacy, FDA or accuracy claims. No session data or vital signs. No Krowe or Humming mentions. No IP addresses.

---

## Error and recovery

| Problem | What the user sees | Recovery |
|---|---|---|
| Wrong beat read | Wrong words crossed off | Caregiver taps **Undo beat** (reopens the last beat and restores its rows), or **Reset** → **Back to the first beat** |
| Wrong word previewed | Confirm state for the wrong word | Hold on the next beat → **Back to the first beat** |
| Weak signal | **Weak signal: adjust the band**; picks wait | Adjust band; reading resumes automatically |
| Low-confidence breath | **Last breath was hard to read (example: 40% sure): snug the band** | Snug the band; no action needed |
| Band off the wrist | **Not on the wrist** on Bridge; game can't read breaths | Refit the band; stream resumes |
| Band not paired / not streaming | Start overlay: **Pair and connect the band on the Bridge tab first.** / **Start streaming the band** | Bridge tab → pair; tap **Start streaming the band** |
| Mac not linked | Conversation Setup: `not linked: taps only` | Taps still work; caregiver relinks the Mac |
| All-hold lock | **"Water" · all holds: press Go or one deep breath for the next** | Go or one deep breath |
| Sitting still | Beats judge **H** → reaches the all-hold option (Water), never Help; after speaking it the game locks | It cannot loop: the lock requires an action |

## Never on demo screens
- Live heart rate, breaths/min, PPG traces, SNR, beat coverage percentages, raw waveforms.
- Real patient or session data, names, or anything from a `sessions` folder.
- Server or Tailscale IP addresses.
- Medical efficacy, accuracy or regulatory claims.
- If a number is needed for illustration it carries an "example" label in the wireframe annotation.
