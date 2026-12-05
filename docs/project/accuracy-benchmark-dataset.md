# BreathTalk accuracy benchmark: dataset and test spec

Draft, Dec 5, 2026. Written for the SyncBio hackathon (Sensor Bio band). Demo freeze is Sunday Dec 6; Devpost is due 4 PM CT and demos are at 6 PM (see `README.md` in this folder).

Based on the code on `breathtalk` (HEAD `7ac238b`, which is `f38b721` plus the wave-game review fixes) and on the build reports of the feature branches `bt/accuracy`, `bt/phrase-board`, `bt/demo-mode`, `bt/live-screen` and `bt/calibration`. Those branches are not merged into `breathtalk` yet, so anything marked **[branch]** exists only there.

---

## 0. The short version

- We want one number per layer, so that "how accurate is BreathTalk?" has a straight answer: breath detection, letter decoding, whole messages, the phrase board, Word Waves, word prediction, and end to end.
- No public dataset has band data in it. Public datasets only supply realistic **text** (what people want to say). The breath side comes from our simulator (many runs, any noise level) and from a few real people wearing the band (few runs, real signal).
- The text comes from freely licensed AAC (communication-aid) corpora, a hand-written hospital-needs set, and the standard 500-phrase text-entry set. All of it is public text with no health data.
- **Minimum for Sunday** (section 13): the hand-written set, the AAC test split, a text-level prediction score, a simulator sweep of short messages, and `breathtalk accuracy --count 16` for each teammate who has time. About one afternoon.
- **Honest limits:** the simulated user is perfect at following cues, so simulator numbers are an upper bound. Real-band runs are small (a handful of people), so say "n = X people" next to every real number.

---

## 1. Goal and scope

**Goal.** Measure, with repeatable numbers, how accurately BreathTalk turns breathing into the words the person meant, and how many breaths and how much time that takes compared with plain Morse.

**In scope**
- Everything after the band: breath detection, dot/dash classification, Morse letter decoding, word building, the phrase board, Word Waves picks, word suggestions, speech output triggers.
- Both heart-rate sources the code handles: beat-to-beat intervals (BBI) and the band's once-a-second heart rate, plus the PPG fallback.
- Simulated users (many) and real wearers (few).

**Out of scope**
- Band hardware, firmware, or Sensor Bio's own breathing-rate number (rules: no firmware or hardware changes).
- Speech quality (the voice itself). We only check that the right text was sent to the speaker.
- Clinical claims. This measures a hackathon prototype on healthy volunteers and simulations, not patients.
- Eye-tracking or sip-and-puff comparisons.
- The hackathon's CSV data. It stays where it is; it is not part of this benchmark.

---

## 2. What the code can measure today

Read from `breathtalk` `7ac238b` and the branch build reports. Nothing was run to write this.

### 2.1 The pipeline, in order

| Stage | Code | What it gives a benchmark |
|---|---|---|
| Beats to breaths | `Pipeline/BreathEventDetector`, `Signal/*` | Breath events with `start`, `end`, `width`, `rise`, `climb`, `peak` |
| Dot or dash | `Pipeline/SymbolClassifier` | `Symbol(kind, uncertain, measure)`. Default feature `inhale`, cutoff 2.25 s on beats (uncertain 1.9–2.7 s), 2.8 s on once-a-second HR |
| Letters | `Morse/MorseDecoder` | `DecoderOutput`: `.letter(c, alternates)`, `.command`, `.sos`, `.invalid`, `.wordGap`, `.idle`. Letter gap 7 s and word gap 16 s on beats; 12 s / 24 s on once-a-second HR; 5 s / 10 s for spacebar |
| Words and speech | `Language/Composer`, `Vocabulary`, `PhraseBoard` | `Effect.speak(text)`, suggestions, phrase shortcuts |
| Wave game | `Game/WaveGame` | `GameEvent` (`round`, `step`, `picked(hit:)`, `reset`), `Score` with `accuracy` and `secondsPerWord` |
| Engine | `Engine/BreathTalkEngine` | One stream of `EngineOutput` per source event, for any of the sources below |

Sources: `ScriptedSource` / `BreathSimulation` (simulator), `RawExportParser` (CSV), recorded live sessions (`.ndjson`, replayed exactly), `KeyHoldTracker` (spacebar), and the live link from the phone.

### 2.2 Does word prediction exist? Yes, but it is a small vocabulary matcher, not a language model

- `Vocabulary.suggestions(prefix:previousWord:limit:)` (default `limit` 3) runs after at least one letter of a word is spelled. It prefix-matches the letters so far against known words and phrases and ranks them.
- Ranking score = match tier (shortcut 100, shortcut prefix 60, phrase initials 50, first word 40, any word of a phrase 20, next word 30) + `8·log2(1 + useCount)` + `6·log2(1 + count of previousWord→word)` + 10 if pinned + 5 if used in the last 24 h. Ties break on more breaths saved, then alphabetical.
- A suggestion is shown only if it saves breaths after paying for ACCEPT: `breaths(word) − breaths(prefix) − 4 > 0`. ACCEPT is the 4-breath code `..--`. NEXT (move the highlight) is also 4 breaths, `---.`. The "breaths saved" figure in the code ignores NEXT, so the benchmark should count it: picking suggestion k costs `4·(k−1) + 4` breaths.
- `Vocabulary.nextWords(after:)` suggests up to 3 next words, **only from word pairs the user has already said** (learned bigrams). On a fresh install it returns nothing.
- Learning: `learnWord` adds a new word (it appears after 2 uses, `learnedMinimumUses`), counts the word pair, and `learnSentence` turns a sentence said twice into a phrase with its initials as a shortcut.
- The starting vocabulary (`SeedVocabulary`) is the phrase board plus 40 care words and 41 core words, about 87 distinct word forms by my count.
- **Not in the code:** no n-gram or neural model, no use of what the conversation partner said, no spelling-error tolerance. Words outside the vocabulary can never be suggested. Keep these as "future work" lines, not claims.
- **Consequence for the benchmark:** score prediction in two modes. **Cold** = the seed vocabulary only (what a new user gets). **Warmed** = after replaying a training split through `Composer`/`Vocabulary` learning (what a user gets after use). Also report the out-of-vocabulary rate, because it caps what suggestions and Word Waves can ever hit. In a quick count against the seed list, only about 45% of words in the AAC test split (and about 24% in the MacKenzie phrases) are covered.

### 2.3 Word Waves

`Composer.wordChoices()` ranks the whole vocabulary for the next word (starts of sentences favour urgent phrases; after a word it favours learned followers). `WaveGame` shows 4 choices per round (2 breaths per word) or 8 (3 breaths per word), one line of short and long breaths per choice, and pages to the next set after a quiet spell. Challenge mode (`--challenge`) names a target per round and scores hits and misses. So the benchmark can measure two separate things: **coverage** (is the target word among the choices at all, and on which page) and **pick accuracy** (does the breath sequence land on it).

### 2.4 The simulator's noise model

`SyntheticPhysiology` (all seeded, deterministic, SplitMix64):
- Heart rate follows lung volume through a 1.2 s lag, about 7 bpm per litre (breathing-driven heart-rate swings). A normal breath is about 0.5 L (3–4 bpm); a deliberate breath is 2.5 L (dot) or 3.0 L (dash).
- Resting 66 bpm. A 0.1 Hz Mayer-wave wobble of `1.5 × noise` bpm. Beat jitter `0.012 s × noise`.
- `noise`: 0 clean, 1 typical, 2+ hard.
- `missedBeatRate`: chance a beat is dropped, so one interval spans two beats.
- `snrDb` 10 ± 0.5 stream. `streams` picks BBI, the band's once-a-second heart rate (`BandHREmulator`, smoothed over `hrSmoothingSeconds`, default 2), or raw PPG (`SyntheticPPG`).
- `BreathSimulation.Timing`: 35 s lead-in, dot inhale 1.5 s, dash inhale 5.5 s, exhale 3 s, reaction 0.8 s, jitter 8%, normal breathing every 4 s at 0.5 L.
- The simulated user is **closed loop**: it waits for the "ready" cue before each next breath. That tests detection, not human mistakes. It makes simulator results an upper bound.
- **No knobs yet for:** BBI gaps from band dropouts, breath fatigue (dashes getting shorter over time), a human who misses a cue, or confused-looking short and long breaths. These are new work (section 4).

### 2.5 What `bt/accuracy` already scores, and where it saves

`breathtalk accuracy [live|keys|sim|baseline|summary] --name <you> --count N --seed S --signal ...` **[branch]**
- Deck: by default 20 prompted targets, about 35% lone dots (E), 35% lone dashes (T), the rest two-breath letters from I, A, N, M. No target three times in a row. It excludes W by default.
- Per trial (`AccuracyTrial`): target, each detected breath with its `measure`, `width`, `rise`, `climb`, `peak`, `start`, `end`, `uncertain`, `expected`; `typed`, `reading`, `decoded`, `correct`, `usedFlip`, `closeReason` (complete / letterGap / timeout), `seconds`, `strays`.
- Summary (`AccuracyReport.Summary`): `percent` correct, `symbolAccuracy`, `dotAsDash`, `dashAsDot`, `missedBreaths`, `extraBreaths`, `strays`, `flips`, `medianSecondsPerTarget`, `secondsByType`, `secondsPerBreath`, `secondsPerBoardPick`, `estSecondsPerWord`, `confusions` (target → read-as → count).
- Files: one JSON per run in `BreathTalk/sessions/accuracy/<name>-<yyyyMMdd-HHmmss>.json` (`AccuracyReport` v1, ISO-8601 dates; carries `person`, `signal`, `activeSignal`, `classifier`, `decoderLetterGap`, `deckSeed`, `count`, `complete`, `noise`, `missed`, `recording`, `trials`, `summary`). `summary.md` is rebuilt from all runs; the **Team (live)** number pools complete live runs only. Simulator baselines are `sim-baseline-<signal>-<stamp>.json` (`AccuracyBaselineReport` v1: cells of noise × missed rate, each with a `Summary`).
- Simulator baseline today: noise 0–3 × 0% / 2% missed beats, 10 simulated people per cell. Typical (noise 1, 2% missed) is 94% on beats and 90% on once-a-second HR; clean is 100%; at noise 1.5 it falls to 50–66%.
- A live run is estimated at 5.5–6 minutes for 20 targets (not yet timed with a person), so about 17 s per target. `--count 16` should come in under 5 minutes.
- `sessions/` is git-ignored, so none of this is committed.

Other tools to reuse: `breathtalk sweep "<script>" --trials N [--signal hr]` (decode rate across noise and missed beats, plus dot/dash separation), `breathtalk sim "<script>" --noise X --missed P --seed N --signal S --vocab PATH --mute --plain --speed 0`, `breathtalk replay <file>.ndjson`, `breathtalk inspect <file>.ndjson` (stream coverage and gaps), `breathtalk board` (shortcuts and their Morse), `breathtalk demo <session> --check` **[branch]** (flags a bad take), `breathtalk calibrate-sim`, `profile`, `--profile`, `sweep --calibrate` **[branch]**. Script syntax for simulated users: letters spell, a space is a word gap, `{ACCEPT}`, `{NEXT}`, `{SPEAK}`, `{SOS}`, `{PAUSE 12}`, raw `[.-..]`. Always use `--vocab /tmp/none.json` (or the in-memory store) so a run never reads or writes Steven's real vocabulary file.

---

## 3. Layers to test: each with its own test set and metrics

Every layer is measured on its own first, so a bad end-to-end number can be traced to one stage.

### L1. Breath detection and dot/dash classification

- **Question:** does each deliberate breath become exactly one correct symbol, and do normal breaths stay silent?
- **Test sets**
  - *Sim-L1:* the accuracy deck (7 dots, 7 dashes, 6 two-breath letters) over many seeds × conditions (section 4). Ground truth is the simulator's scheduled breaths (`ScheduledBreath.deliberate`).
  - *Live-L1:* the same deck prompted to real people (`breathtalk accuracy`). Ground truth is the prompt.
  - *Quiet-L1:* 10 minutes of normal breathing with no deliberate breath (sim and live), to count false breaths.
- **Metrics**
  - Breath recall (deliberate breaths found / scheduled) and precision (found that were real).
  - Missed breaths, extra breaths, strays (late breaths): already in `Summary`.
  - Dot-as-dash and dash-as-dot rate, and symbol accuracy: already in `Summary`.
  - Uncertain-breath rate and flip rate (`usedFlip`): how often the decoder had to fix a breath.
  - False breaths per 10 minutes of normal breathing.
  - Detection lag (end of breath to symbol shown), median and 90th percentile.
  - Dot/dash separation (d′ of the classifier measure), from `sweep`.

### L2. Letter decoding (Morse groups)

- **Question:** do the right letters come out, and are letters kept apart?
- **Test sets**
  - *Letters-A–Z:* each of the 26 letters and digits 0–9, 10 seeds per condition (simulated; for live, the 4 letters of the accuracy deck plus W).
  - *Merge/split stress set:* pairs of neighbouring letters where a missed breath or an early letter gap changes the reading, e.g. H then I, E then T, A then N, S then O (see `[…]` raw-code scripts). A real take once merged H and I into "5".
  - *Command set:* ACCEPT, NEXT, SPEAK, SOS, to make sure none leaks as a letter.
- **Metrics**
  - Letter accuracy and **character error rate** (CER = letter edits / letters in the target, by edit distance).
  - **Confusion matrix** of target letter → decoded letter (e.g. W→R, A→M, which the phrase-board branch saw). `AccuracyReport.Summary.confusions` has the format; extend it from the 4 deck letters to 26.
  - Letter-gap errors split into **merge** (two letters read as one, or as a digit) and **split** (one letter read as two), counted separately.
  - Invalid-run rate (`.invalid`), and how often `alternates` repaired a reading.
  - Wrong-command rate.

### L3. Word and message accuracy (spelling, no suggestions)

- **Question:** when someone spells a message letter by letter, how often does the right text come out?
- **Test sets**
  - *Words-200:* 200 common words, length 2–8, taken from the AAC test split, spelled with no suggestions used.
  - *Messages-short:* the hand-written set (section 7) and short AAC lines (≤ 4 words), spelled in full.
- **Metrics**
  - **Word error rate** (WER = word edits / words in the target) on the spoken text.
  - **Exact-message rate**: the spoken sentence equals the target after lowercasing and stripping punctuation.
  - Word-gap errors (two words joined, one word split).
  - Spoken-twice or dropped-word count.

### L4. Phrase board

- **Question:** does one letter plus a pause say the right phrase, and does it stay silent when it should?
- **Test sets**
  - *Trigger set:* every board phrase × 5 attempts. On `breathtalk` that is 12 phrases (N, M, W, U, R, Y, P, B, C, F, L, TY); `bt/phrase-board` adds H = "Please help me", so 13. E, T, A, I and S are never shortcuts.
  - *No-trigger set (spelling that starts with a shortcut letter):* "wa" (W then A), "water", "no" (N then O), "yes", "pain", "call", "help", "thanks". None may speak a phrase.
  - *Quiet set:* the 10 minutes of normal breathing from L1.
  - *Confusion-trigger set:* for each board letter, the decoded-letter confusions from L2 that land on a different shortcut (W read as R would say "Can you repeat that?").
- **Metrics**
  - Correct-trigger rate (right phrase spoken / attempts).
  - **Wrong-phrase rate** (a different phrase spoken).
  - **False-trigger rate**: phrases spoken in the no-trigger and quiet sets, per attempt and per 10 minutes.
  - **Time to speak**: last breath to speech. The design wait is 19 s on beats and 28 s on once-a-second HR on `bt/phrase-board` (16 s for plain words, 10 s for spacebar); the benchmark records the actual figure, and the retune the phrase-board report asks for.
  - Breaths per message vs spelling the same phrase (e.g. W is 3 breaths; "I need water" spelled is 19).
  - Late-breath tolerance: whether a second letter started up to about 7.5 s after the first still keeps spelling.

### L5. Word Waves

- **Question:** does the game offer the word the person wants, and does the breath pattern pick it?
- **Test sets**
  - *Wave-coverage:* (previous word, target next word) pairs from the AAC test split and the hand-written set. Offline, no breaths: ask `Composer.wordChoices()` for the choices and check where the target ranks.
  - *Wave-challenge-sim:* `--game --challenge` runs in the simulator, 4 choices and 8 choices, over the conditions in section 4.
  - *Wave-live:* a few challenge rounds per real person.
- **Metrics**
  - Coverage@4 and coverage@8 on page 0, and mean page at which the target appears (words outside the vocabulary count as not covered).
  - **Pick accuracy**: hits / (hits + misses) from `WaveGame.Score.accuracy`.
  - Seconds per word (`secondsPerWord`) and breaths per word (2 or 3, plus resets and pages).
  - Reset rate (`.reset`: ball sent back to the start) and page-turn rate.
  - Effort vs spelling: breaths per word in Word Waves vs the average breaths to spell the same word.

### L6. Word prediction (suggestions)

- **Question:** how often is the intended word suggested, how early, and do the suggestions really save breaths?
- **Test sets** (text level: no band needed; calls `Vocabulary` directly)
  - *Pred-AAC:* the AAC test split plus COMM2 (and the hand-written set), each message split into words. For every word position make a case: previous word, letters typed so far (prefix of length 1…n−1), and the true word.
  - *Pred-needs:* the hand-written set only, scored separately because it is what the product is for.
  - Run each in **cold** mode (seed vocabulary) and **warmed** mode (after replaying the train split through learning; the dev split is used to tune, the test split only to score).
- **Metrics**
  - **Top-1, top-3, top-5** hit rate (top-3 is what the UI shows; `limit` can be set to 5 for the benchmark).
  - **Mean reciprocal rank** (MRR) over the first 5 suggestions.
  - **Letters before the word appears**: the shortest prefix at which the true word is in the top 3, as a share of the word's length.
  - **Breath savings vs plain Morse**: `1 − breaths_used / breaths_plain`. Breaths used = letters spelled so far + `4·(k−1)` NEXT + `4` ACCEPT, with the best accept point per word. Report "breaths saved per word" and "% of messages with any saving". Count NEXT; the code's `breathsSaved` does not.
  - **Out-of-vocabulary rate**: share of target words that can never be suggested.
  - **Shown rate**: how often at least one suggestion is shown at the best point (the "saves more than 4 breaths" filter hides many short words).
  - Next-word prediction (`nextWords` with no letters typed): top-3 hit rate, warmed mode only.
  - Sentence learning check: after a message is said twice, its initials shortcut speaks it.
- **Future section (not built):** a stronger predictor (an n-gram model trained on the AAC corpus, or a GPT-ranked list) using the partner's previous turn. Add a column for it when it exists. Any GPT/OpenAI run needs Steven's OK first (section 12).

### L7. End to end (breaths to spoken message)

- **Question:** for a whole message, how long does it take and how often is it right?
- **Test sets**
  - *E2E-sim:* hand-written messages (and a sample of short AAC lines), breathed by the simulated user through the real engine, in spelling mode, with prediction (the script uses `{NEXT}`/`{ACCEPT}`), with the phrase board where one applies, and in Word Waves.
  - *E2E-live:* 3–5 short messages per real person (needs, board phrases) once the letter-level tests are done.
- **Metrics**
  - **Exact-message rate** and WER of the spoken text vs the target.
  - **Breaths per word** and breaths per message.
  - **Time per message** (first breath to speech) and **words per minute** (characters / 5 / minutes).
  - Time per message vs the plain-Morse baseline (section 10).
  - Recovery cost: extra breaths and seconds when a letter is wrong and the person fixes it (the code has no delete command; note this honestly).
  - Success within a time budget, e.g. share of "needs" messages delivered in under 60 s.
- **Timing reality check:** each breath needs about 5–10 s of cueing and the letter gap is 7 s on beats (12 s on once-a-second HR). A 47-breath average AAC message is on the order of 10 minutes by this estimate, which is why the live part uses short messages and the board.

### The bridge between layers: a letter-error channel

Real-band runs are too short to test hundreds of messages. So take the **confusion matrix and flip rates from live L1/L2 runs** and apply them as random letter errors to the L3/L6/L7 text cases at the text level (including which readings come back as `alternates`). This estimates message accuracy under real-band error rates without a real person breathing 500 messages. Mark every number from this as "estimated from n real letters".

---

## 4. Robustness conditions to vary

A **condition** is a named set of knobs. Every results row records its condition. Test each knob alone first (one-at-a-time sweep), then a small set of combined "scenarios".

| Knob | Values | In code today? |
|---|---|---|
| Noise | 0, 0.5, 1, 1.5, 2, 3 (the accuracy baseline grid) | Yes: `noise` |
| Missed beats | 0%, 2%, 5% | Yes: `missedBeatRate` (`sweep` uses 0/2/5%) |
| Heart-rate source | BBI (`auto`), once-a-second HR (`--signal hr`), PPG (`--signal ppg`), mixed | Yes: `streams`, `--signal` |
| Band HR smoothing | 2 s (default), 4 s (the code notes dots and dashes barely separate at 4 s) | Yes: `hrSmoothingSeconds` |
| BBI gaps | one gap of 3 s, 6 s, 10 s in a letter; 2 gaps per minute | **No.** New knob to drop BBI in a window. The PPG fill for gaps over 3 s is on **[branch]** `bt/calibration` |
| PPG-only fallback | BBI off for the whole run | Partly: `--signal ppg` |
| Breathing speed | dot inhale 1.0 / 1.5 / 2.0 s; dash inhale 4 / 5.5 / 7 s; shallow depth 1.4–1.8 L (the calibration report says those can't be rescued) | Yes: `Timing` and depth |
| Normal-breath background | period 3 / 4 / 6 s, depth 0.3 / 0.5 / 0.8 L | Yes |
| Pauses and reaction time | reaction 0.8 s vs 2 s; a person who acts before "ready" or waits long after | Reaction yes; "acts before ready" is **new** (closed-loop today) |
| User calibration | none (defaults), saved profile, calibrated each trial, profile from a different person | **[branch]** `bt/calibration`: `--profile`, `sweep --calibrate`, `calibrate-sim` |
| Session length and fatigue | 20 targets, 60, 120; dash length and depth shrinking 10–30% over the session; compare first third vs last third | Length yes; **fatigue drift is new** |
| Timer settings | letter gap 6/7/8 s; phrase wait 16/19/28 s | Yes: decoder and engine config |
| Seeds | at least 10 per cell, 30 for headline numbers | Yes |

**Scenarios (for the report)**
- *Clean:* noise 0, no missed beats, BBI. (The ceiling.)
- *Typical:* noise 1, 2% missed beats, BBI. (The pitch number for the simulator.)
- *Hard:* noise 2, 5% missed beats, BBI.
- *Real-world HR:* noise 1, 2% missed, once-a-second HR, 2 s smoothing.
- *Dropout:* typical plus two BBI gaps per minute (needs the new knob).
- *Tired user:* typical plus 20% dash shortening over the session (needs the new knob).

For real people, record the same fields as facts instead of knobs: signal actually used (`activeSignal`), posture, time of day, whether calibrated, session length.

---

## 5. Dataset contents, schema and folder layout

### 5.1 Folder layout (under `BreathTalk/bench/`)

```
BreathTalk/bench/
  README.md                  how to build and run, in five lines
  sources.json               every source: name, url, license, size, sha256 of the file used, date fetched
  raw/                       DOWNLOADED third-party files. Git-ignored (the repo's ".gitignore" already ignores raw/). Never edited.
  scripts/
    fetch.sh                 downloads each source into raw/ and checks the sha256
    build_cases.py           raw/ + hand-written/ -> cases/*.jsonl (or the same in Swift: `breathtalk bench build`)
  hand-written/
    needs.jsonl              our own lines (section 7). Committed.
    stress-pairs.jsonl       merge/split letter pairs for L2
  cases/                     the test cases built from the sources
    text-messages.dev.jsonl
    text-messages.test.jsonl     FROZEN (section 9)
    text-messages.train.jsonl    used only to warm the vocabulary
    wave-pairs.*.jsonl
    phrase-board.jsonl           trigger, no-trigger and confusion-trigger cases
  conditions.json            named conditions and scenarios (section 4)
  results/                   AGGREGATE numbers only, safe to commit
    sim/<date>-<git-sha>-<scenario>.json
    text/<date>-<git-sha>-<mode>.json
    live-summary/<date>.json     anonymised totals and confusion counts (section 8)
    REPORT.md                    the table for the pitch
  FROZEN.sha256              hashes of the frozen test files
```

- `bench/cases/` and `bench/hand-written/` are public text and can be committed. Third-party text is committed only where its license allows (see the table in section 6); otherwise `cases/` holds only ids and indexes, and `build_cases.py` rebuilds the text from `raw/`.
- Per-person real-band files **never** go under `bench/`. They stay in `BreathTalk/sessions/` (git-ignored). Only the anonymised aggregate in `results/live-summary/` is committed.

### 5.2 Test case record (one JSON object per line)

```json
{
  "id": "hw-needs-0007",
  "source": "hand-written",
  "source_id": null,
  "split": "test",
  "category": "needs",
  "context": [ {"speaker": "partner", "text": "Do you want anything?"} ],
  "target": "I am cold",
  "target_words": ["i", "am", "cold"],
  "phrase_board_letter": null,
  "phrase_board_text": null,
  "route": "spell",
  "difficulty": 2,
  "expected_morse": [["..", "I"], [".- --", "AM"], ["-.-. --- .-.. -..", "COLD"]],
  "morse_breaths": 20,
  "oov_vs_seed": ["am", "cold"],
  "conditions": ["clean", "typical", "hard"]
}
```

| Field | Meaning |
|---|---|
| `id` | Stable id: `<source>-<category>-<number>`. Never reused or renumbered. |
| `source` | `hand-written`, `aac-imagine`, `comm2`, `turk-dialogues`, `dailydialog`, `mackenzie500`, `stress` |
| `source_id` | The id in the source file where it has one (COMM2 `comm2_123`, Turk dialogue id), else null |
| `split` | `train`, `dev` or `test` (section 9) |
| `category` | `needs`, `medical`, `emergency`, `social`, `yes_no`, `question`, `spelling`, `dialogue` |
| `context` | Turns before the target, oldest first, each `{speaker, text}`. Empty for a stand-alone message. Used by L5/L6 for the previous word and, later, by a partner-aware predictor. The current code uses only the previous *word of the same message*. |
| `target` | The exact text we want spoken. Lowercased, apostrophes kept, other punctuation stripped. |
| `target_words` | `target` split into words, lowercase |
| `phrase_board_letter` | The shortcut (`W`, `TY`, ...) if the target is exactly a board phrase, else null |
| `phrase_board_text` | The phrase the board speaks for it, so a wrong phrase is detectable |
| `route` | How the product should deliver it: `board`, `spell` (plain Morse), `predict` (Morse with suggestions), `wave` |
| `difficulty` | 1 = ≤ 10 breaths to spell (board phrases and short words), 2 = 11–25, 3 = 26–45, 4 = over 45 |
| `expected_morse` | Per word: the letter codes. Generated by `MorseTable.encode`, never typed by hand. |
| `morse_breaths` | Total plain-Morse breaths (`MorseTable.breaths`). The plain-Morse baseline cost. |
| `oov_vs_seed` | Words not in `SeedVocabulary`. Tells us what cold-mode prediction cannot hit. |
| `conditions` | Names from `conditions.json` this case is run under by default. The condition itself lives in the **run** record. |

**Wave-pair record** (`wave-pairs.*.jsonl`): `{id, source, split, previous_word, target_word, choices: 4|8, in_seed: bool}`.

**Phrase-board record** (`phrase-board.jsonl`): `{id, kind: trigger|no_trigger|confusion, script, expect: "I need water"|null, note}` where `script` is the simulator script (`"W{PAUSE 25}"`, `"WA"`), and `expect` is the phrase that must (trigger) or must not (no_trigger: null, `"expect_not": [...]`) be spoken.

### 5.3 Run record (what a benchmark run writes; one line per case × condition × seed)

```json
{
  "case_id": "hw-needs-0007",
  "layer": "L7",
  "condition": {"name": "typical", "noise": 1.0, "missed": 0.02, "signal": "auto", "smoothing_s": 2, "profile": "none"},
  "seed": 3,
  "git_sha": "7ac238b",
  "mode": "spell",
  "vocab": "cold",
  "spoken": ["i", "am", "cold"],
  "exact": true,
  "wer": 0.0,
  "cer": 0.0,
  "breaths": 21,
  "plain_morse_breaths": 20,
  "seconds": 214.5,
  "false_triggers": 0,
  "errors": []
}
```

Run files are aggregated into `results/`; per-seed lines can stay local, but the aggregate must list every condition, seed count and the `git_sha`. A run is only valid if the git state is clean or the dirty files are named in the file.

### 5.4 Real-band records

The accuracy branch's `AccuracyReport` JSON is the per-person record (section 2.5) and **stays in `sessions/accuracy/`** because it holds per-breath measurements derived from the band's heart-rate signal and the person's name. What may be committed is the anonymised aggregate:

```json
{
  "version": 1,
  "date": "2026-12-06",
  "git_sha": "…",
  "participants": 5,
  "participant_ids": ["P01", "P02", "P03", "P04", "P05"],
  "signal": "auto",
  "calibrated": false,
  "trials": 80,
  "correct": 70,
  "symbol_accuracy": 0.91,
  "dot_as_dash": 3, "dash_as_dot": 4, "missed": 5, "extra": 2,
  "confusions": {"A": {"A": 12, "M": 3}},
  "seconds_per_target_median": 17.0,
  "board": {"attempts": 25, "correct": 21, "wrong_phrase": 1, "false_triggers": 0, "seconds_to_speak_median": 20.5}
}
```

No timestamps finer than the date, no names, no breath-level numbers, no file paths. Participant ids `P01…` are assigned at the session and the name-to-id key is not stored in the repo.

---

## 6. Public text sources (verified Dec 5, 2026)

I opened each page and, where the files are small, downloaded them to check size, line counts, and the license text. "Commercial?" means what the license text says, not legal advice.

| Source | Exact URL | Size and contents (checked) | License (as stated) | Commercial / hackathon use |
|---|---|---|---|---|
| **Crowdsourced AAC-like communications** (Vertanen & Kristensson, EMNLP 2011), "imagined AAC" | https://aactext.org/imagine/ , file https://aactext.org/imagine/aac_comm.zip | Zip 1,176,451 bytes. Train `sent_train_aac.txt` 5,019 lines, dev 557, test 566 (the page says ~5K, 551 and 563). Short messages: 4.8 words and 22 characters on average in test. | CC BY 4.0 for everything **except** `lm_test_switch.txt` and `lm_test_comm.txt` (permission-restricted; do not redistribute) | Yes with attribution: commercial use is allowed by CC BY 4.0. Fine for a hackathon. **Core text set.** The page is also the "imagined AAC" set you asked about. |
| **COMM2** test set (Vertanen, ASSETS 2013) | https://aactext.org/comm2/ , https://aactext.org/comm2/comm2.zip | Zip 249,926 bytes. `comm2.txt` 1,506 lines (ids `comm2_1…`), 1,471 after cleaning; about 7.8 words each. Statements and questions for 10 imagined situations. | CC BY 4.0 | Yes with attribution |
| **Turk dialogues** (Vertanen, ASSETS 2017) | https://aactext.org/turk/ , https://aactext.org/turk/turk.zip | Zip 271,941 bytes. 1,420 two-sided dialogues of 6 turns (1,155 in the filtered file). Each turn by a different worker. | **Conflict:** the web page says CC BY 4.0, but the `readme.txt` inside the zip says CC BY-ND 3.0 (no derivatives). Treat it as the stricter ND. | Do not commit it or a converted copy. Keep it in `raw/` and read it locally for context-then-reply pairs; publish only scores. Ask the author if it matters. |
| **DailyDialog** (Li et al., IJCNLP 2017) | Paper: https://aclanthology.org/I17-1099/ . Files: http://yanran.li/files/ijcnlp_dailydialog.zip . Mirror metadata: https://huggingface.co/datasets/li2017dailydialog/daily_dialog | Hugging Face card: 11,118 train + 1,000 validation + 1,000 test dialogues (13,118 total), 4.5 MB download. Human-labelled with dialogue act and emotion. | CC BY-NC-SA 4.0 (Hugging Face card); the card also says "for research purposes only" | Non-commercial only, and share-alike. A hackathon benchmark is OK if we do not redistribute it. **Access caveat: `yanran.li` returned HTTP 500 when I tried the site and the zip, so downloading may fail; the Hugging Face loader points at that same file.** Messages are generic chat, not AAC, so use as a "harder, wordier" test only. |
| **MacKenzie & Soukoreff 500-phrase set** (CHI 2003) | https://www.yorku.ca/mack/phrases2.txt (use `https`; `http` returned 500) , notes https://www.yorku.ca/mack/RN-PhraseSet.html , paper https://www.yorku.ca/mack/chi03b.html | 500 phrases, 15,310 bytes, one per line, lowercase, no punctuation; 2,713 words, 1,163 unique, 28.6 characters average. | No formal license. The author's note says researchers "wishing to use this phrase set are welcome to do so." | Fine for research and a hackathon benchmark; for anything commercial, ask the authors. Keep in `raw/`, do not re-publish. The standard text-entry set, so reviewers will recognise it. Not conversational. |
| **Switchboard-1 Release 2** (LDC97S62) | https://catalog.ldc.upenn.edu/LDC97S62 | About 2,400 two-sided phone calls, 543 speakers, about 260 hours of audio | "LDC User Agreement for Non-Members"; the fee is shown only after login | **Paid / LDC membership. Not usable for us.** (A 59-sentence Switchboard test file is inside the Vertanen zip, but it is permission-restricted, not CC BY, so also skip it.) |
| **Empathetic Dialogues** (Facebook) — optional | https://huggingface.co/datasets/facebook/empathetic_dialogues | Hugging Face card: about 76,700 train / 12,000 validation / 10,900 test rows (as rows, not dialogues) | CC BY-NC 4.0 (card) | Non-commercial only. Optional second dialogue source; only the license and row counts were checked. |

**Not verified (do not rely on them yet)**
- Vertanen's trained AAC language models on OSF (https://osf.io/ajm7t/): the page needs JavaScript and did not load in my fetch, so the contents and license are unchecked. (The `aactext.org/imagine` page lists n-gram models from 14 MB to 635 MB under the same CC BY terms, but I did not download any.)
- Baton (donated real AAC text, Vertanen's lab, listed at https://www.keithv.com/software/): described on the page only; no dataset or license checked.
- "Salesforce/dialogstudio" and other bundles of many dialogue sets: the Hugging Face card says Apache-2.0 but each underlying set has its own license; not checked.
- Anything else from memory. In particular, no source here carries band, heart-rate or breathing data.

**Attribution to put in the Devpost and the README:** Vertanen & Kristensson (2011), "The Imagination of Crowds", EMNLP; Vertanen (2013), COMM2; MacKenzie & Soukoreff (2003), CHI.

**Quick stats from my own count** (simple tokenising, against `SeedVocabulary`): share of words in the seed list is 44.7% (AAC test), 35.8% (COMM2), 23.8% (MacKenzie), 34.6% (Turk turns). Plain-Morse breaths per message: 45 (AAC test), 78 (COMM2), 62 (MacKenzie), 124 (Turk turn). These lengths are too long for real-band runs, which is why section 7 exists.

---

## 7. Our own hand-written needs and hospital set

This is the set that matches the product's target users (people who can breathe on their own but can't talk: after laryngectomy, vocal-cord paralysis, or in a hospital bed). It also lets us test the phrase board.

**Do not claim it is independent.** The seed vocabulary and the board were designed from the same idea as these lines, so this set measures "designed-for" coverage. Always report the independent AAC corpus numbers next to it. Write the lines **before** looking at the seed list, then freeze them (section 9).

**Target size: about 170 lines, plus 20 two-turn exchanges.** Counts by category (a line can be a board phrase and still counts once):

| Category | Count | What goes in it | Of which board phrases |
|---|---|---|---|
| `needs` | 30 | water, food, bathroom, blanket, light, bed position, temperature, phone, glasses | W, B |
| `medical` | 30 | pain and where, dizzy, can't breathe well, nausea, medicine, nurse, doctor | P, C, H (on `bt/phrase-board`) |
| `emergency` | 6 | SOS, "I need help now", "call 911", "I fell" | `{SOS}` (not a letter shortcut) |
| `social` | 25 | family, thanks, love, greetings, reassurance | F, L, TY |
| `yes_no` | 20 | yes, no, maybe, "not now", "that one", "stop" | Y, N |
| `question` | 20 | questions to caregivers: "is the doctor coming", "what time is it" | R |
| `spelling` | 20 | names, numbers, rare words, "my name is …" (out-of-vocabulary on purpose) | none |
| `dialogue` | 20 | partner turn then reply: `context` filled in | varies |
| Each of the 13 board phrases, twice | 26 | the phrase said on its own, once alone, once after context | all |

(The 26 board lines are the trigger set for L4 and are included in the counts above.) Spread difficulty: about 25% level 1, 40% level 2, 25% level 3, 10% level 4. Keep most lines under 6 words. Do not put any real person's name, address or medical details in a line.

**Example lines** (breaths counted with `MorseTable.breaths`; letters only):

| id | category | context | target | board letter | route | spelled breaths |
|---|---|---|---|---|---|---|
| hw-needs-0001 | needs | none | I need water | W | board | 19 (W alone is 3) |
| hw-medical-0001 | medical | none | I'm in pain | P | board | 18 (P is 4) |
| hw-medical-0002 | medical | none | Please help me | H | board | 31 (H is 4) |
| hw-yesno-0001 | yes_no | "Are you in pain?" | Yes | Y | board | 4 |
| hw-social-0001 | social | none | Thank you | TY | board | 22 (TY is 5) |
| hw-needs-0002 | needs | none | I am cold | none | predict | 20 |
| hw-needs-0003 | needs | "Anything else?" | turn the light off | none | predict | 40 |
| hw-yesno-0002 | yes_no | "Want some food?" | no thanks | none | spell | 20 |
| hw-medical-0003 | medical | "Where does it hurt?" | my left arm hurts | none | predict | 37 |
| hw-medical-0004 | medical | none | I feel dizzy | none | predict | 29 |
| hw-question-0001 | question | none | is the doctor coming | none | predict | 44 |
| hw-social-0002 | social | none | can you call my wife | none | spell | 48 |
| hw-spelling-0001 | spelling | "What's your name?" | my name is Ana | none | spell | 24 |
| hw-dialogue-0001 | dialogue | partner: "Do you need the nurse?" | yes please call the nurse | none (Y then C is two separate board phrases) | board+board | — |
| hw-wave-0001 | needs | previous word "I need" | water | none | wave | — |

Two more rules for the set: (1) include "near-board" lines, such as "no", "wait", "water please", so a wrongly firing shortcut is caught; (2) mark the lines a real person should say in the live test (about 10 short ones, mostly board phrases and 2–3 words).

---

## 8. Real-band test protocol (people wearing the band)

**Goal:** a real accuracy number for the pitch, with a small, honest sample.

**Before anyone breathes**
- **Consent.** Ask each person, in plain words and in writing (a one-line message is enough): what is recorded (the band's heart-beat intervals, heart rate and PPG, plus breath timings and which letters they were asked for), that it stays on Steven's Mac, that only totals with no name go in the repo or the pitch, and that they can stop at any time and ask for their recording to be deleted. Do not record anyone who has not said yes. People under 18 or anyone unsure: skip.
- **Participant ids.** Give each person `P01`, `P02`, … . The name-to-id list is written on paper or kept in a file **outside** the repo. `breathtalk accuracy --name` should be given the id, not the name, so the saved file never has the name in it.
- **Hackathon rules.** Sensor Bio's rules say raw health data does not go in git. I did not verify the organizers' terms for data from non-team volunteers: **ask the organizers first** (unverified).
- **No medical claims.** Say it is a prototype test with volunteers.

**Per person, about 15–20 minutes**
1. Same setup for everyone: seated, same wrist, same posture. Write down any difference.
2. Link the band as usual (Tailscale + Bridge). `breathtalk live` records `sessions/live-*.ndjson`.
3. Rest and settle (about 30 s, which the detector needs).
4. If `bt/calibration` is merged: run the calibration round, then `breathtalk accuracy --name P0X --count 16 --seed <fixed> --signal auto`. For a within-person comparison, do one run uncalibrated and one calibrated, in alternating order.
5. Phrase-board trial: W ×5, then "WA" ×3 (must spell "wa", not say "I need water"); plus one normal-breathing minute to count false triggers.
6. Optional: 3 short messages from the hand-written set (board phrases, 2–3 words), and 5 Word Waves challenge rounds.
7. Run `breathtalk inspect` on the session to log stream coverage (BBI/PPG gaps), and note `activeSignal`.

**Files and where they go**
- Session recordings (`sessions/live-*.ndjson`), accuracy runs (`sessions/accuracy/*.json`), and any copied `.env`, raw-data ZIP or `docs/company/_sources` content: **never committed.** `sessions/` is git-ignored, and so are `raw/`, `*.zip`, `.env*`. Check with `git check-ignore -v <path>` before every commit, and look at `git status` for anything new under `BreathTalk/`.
- Do not paste session files, breath-level numbers or screenshots with real traces into chat, Devpost, or slides. The live-screen branch's `/tmp/bt-web-check/` screenshots contain real session data and should be deleted.
- What can go public: totals, percentages, a confusion table with counts, and a time-per-target median, with n people and n trials.

**Sample size.** 5 people × 16 targets = 80 trials; at about 90% correct the 95% margin is about ±7 points. State it as "70/80", not just "88%". Per-person results can differ a lot, so also report the lowest and highest person (as ids).

---

## 9. Splits and freezing the test set

- **Why:** once we tune thresholds, timers or the vocabulary against a set, it can't also be the test.
- **Split rule (deterministic):** `split = hash(id) mod 10`: 0–5 `train` (used only to warm the vocabulary), 6–7 `dev` (tune here), 8–9 `test` (never tuned on). Use SHA-1 of the `id`, so adding lines later does not move old ones. Public corpora that already have a split (the AAC corpus has train/dev/test) keep their own split.
- **Group by dialogue or by worker:** all turns of one Turk or DailyDialog dialogue go in one split; the AAC corpus split is by worker, so keep it as published.
- **Hand-written set:** write it, then assign splits by hash. The test lines are not looked at again. The 26 board-phrase lines are all `test` for L4, but their phrases are fixed by the product, so say so.
- **Freeze:** when the test files are built, write `FROZEN.sha256`, commit it, tag `bench-test-v1`, and treat any change as a new version `v2` with the old numbers kept. Record `git_sha` of the code in every results file.
- **Simulator seeds:** dev seeds 1–10, test seeds 101–130. The simulator is deterministic, so this is checkable.
- **Real people:** the accuracy deck seed is fixed per condition (`--seed`); do not retune the classifier cutoff on the live runs being reported. If a retune from real data is wanted (the code's own comments say the first real recording retunes the cutoff), do it on one person's dev run and test on the others.
- **Leakage check:** `bench` should print the share of test words not in the train split and not in the seed vocabulary, so we know how much of the score is memory.

---

## 10. Baselines

Run every baseline with the same cases, conditions and seeds.

| ID | Name | What it is | Why |
|---|---|---|---|
| B0 | Plain Morse | Spell every letter, no suggestions, no board. Cost = `morse_breaths`. | The floor. Everything else must beat it on breaths. |
| B1 | Board only | Use a phrase if the message equals a board phrase; spell otherwise. | Shows what the board alone buys. |
| B2 | Frequency model | Rank suggestions by word frequency from the train split only; same 3 suggestions, same ACCEPT/NEXT cost. | A simple predictor any reviewer would try. |
| B3 | **BreathTalk cold** | The product with the seed vocabulary. | What a new user gets. |
| B4 | **BreathTalk warmed** | The product after learning from the train split. | What a user gets after some use. |
| B5 | Bigram model (optional) | Train-split bigrams to rank the next word. | Shows what the word-pair term could do. |
| B6 | GPT-ranked (future) | A GPT-ranked list. | **Needs Steven's approval before any run** (section 12). |

For breath-level layers the "baseline" is the **simulator at noise 0** (the ceiling) and **chance** (a dot/dash coin flip is 50% per breath). For the wave game, the baseline is spelling the same word.

---

## 11. Report format and what goes in the pitch

### 11.1 `bench/results/REPORT.md` (generated, one page)

1. **Header:** date, git sha, number of people, number of simulated users, seeds per cell.
2. **Layer table** (one row per layer):

| Layer | Metric | Simulated (typical) | Simulated (hard) | Real band (n people) |
|---|---|---|---|---|
| L1 breath | symbol accuracy; missed; extra; false breaths per 10 min | | | |
| L2 letter | letter accuracy; CER; merge and split errors | | | |
| L3 message (spelling) | WER; exact-message rate | | | |
| L4 phrase board | correct trigger; wrong phrase; false triggers; seconds to speak | | | |
| L5 Word Waves | coverage@4; pick accuracy; seconds per word | | | |
| L6 prediction | top-1/3/5; MRR; breaths saved vs B0; OOV rate | cold / warmed | | not applicable |
| L7 end to end | exact-message rate; breaths per word; seconds per message; WPM | | | |

3. **Top confusions** (e.g. W→R), the three worst conditions, and the weakest layer.
4. **Robustness chart data:** accuracy vs noise for beats and for once-a-second HR (the existing baseline table extended).
5. **Baselines table:** B0–B4 on breaths per message and exact-message rate.
6. **Caveats** (always printed): the simulated user is closed-loop, real sample size, which numbers are estimated from the letter-error channel, vocabulary designed with the test, the live board wait has not been retuned.

### 11.2 What to say in the pitch (3 numbers, each with its source)

- **Real band, letters:** "N of M prompted breath-letters read correctly across P people" (the Team (live) number from `breathtalk accuracy`).
- **Board:** "One breath-letter and a pause says 'I need water' in about X seconds, versus Y breaths to spell it" (needs real W trials; today's 19 s wait is a design figure, not a measurement).
- **Prediction or savings:** "Suggestions cut breaths per message by Z% against plain Morse" (text-level, warmed; say it is on public AAC messages).
- **Say, don't hide:** "Simulator results are an upper bound; real runs are small." That kind of line is what judges trust.
- **Do not say:** a single "accuracy %" without the layer and n; anything about patients; "predicts what you want to say" (it is a vocabulary matcher, not a language model); numbers from the old weak demo take.

---

## 12. Rules

- **No health data in git.** No band data, session files, accuracy run files with a name, screenshots with real traces, `.env`, raw-data ZIPs, or `docs/company/_sources`. The repo is PRIVATE and must stay so; do not rely on that alone.
- **Public text is fine to commit** where the license allows (table in section 6). Do not commit the Turk, DailyDialog, Empathetic Dialogues, or MacKenzie files.
- **No OpenAI or GPT runs without Steven's explicit OK.** That includes using a GPT to write the hand-written set or to rank words (B6).
- **No Sensor Bio calls or sign-in for the benchmark.** Do not run `breathtalk token` or the phone sign-in without asking. Never print the SDK key or the Sensor Bio password.
- **No firmware or hardware changes** and no changes to the organization's sensor settings.
- **Benchmark code must not touch Steven's real vocabulary** (`~/Library/Application Support/BreathTalk/vocabulary.json`): use the in-memory store or `--vocab` with a temp file.
- Keep the frozen test set frozen (section 9).

---

## 13. Next steps: minimum for Sunday, then the full version

### 13.1 Minimum for Sunday (about one afternoon, no new hardware)

1. **Hand-write about 60 lines** (not 170) from section 7: all 13 board phrases twice, 10 needs, 10 medical, 6 yes/no, 4 spelling, 4 dialogue pairs. Fill in `expected_morse` and `morse_breaths` with a script, not by hand. Split by hash and freeze.
2. **Fetch the AAC corpus** (`aac_comm.zip`, CC BY 4.0) and use its test split (566 lines) plus the hand-written test lines. Drop messages over 8 words from the live tests; keep them for text-level prediction.
3. **Text-level prediction score (L6):** a small Swift test or script that, for each word, calls `Vocabulary.suggestions` and reports top-1/3, MRR, letters-before-hit and breaths saved including NEXT, in cold mode, and again warmed from the AAC train split. This needs only `BreathCore`, runs in seconds, and gives the pitch's savings number.
4. **Simulator sweep of short messages (L3/L7):** about 30 hand-written messages × {clean, typical, hard} × {beats, once-a-second HR} × 5 seeds, using `breathtalk sim ... --speed 0 --mute --plain --vocab /tmp/none.json` and counting exact matches. Plus `breathtalk accuracy baseline` and `... --signal hr` for L1.
5. **Phrase board (L4):** run `W{PAUSE 25}`, `WA`, and a quiet minute at noise 0, 1 and 2, 10 seeds each. Count right phrase, wrong phrase, false trigger.
6. **Real band (L1, L4):** each teammate who has time does `breathtalk accuracy --name P0X --count 16`, then 5 × W and 3 × "WA". Fill `results/live-summary` by hand from `summary.md`, with ids, not names.
7. **One page of results** in the layout of section 11 with the rows you have, and "not measured" for the rest.

Skip for Sunday: DailyDialog, Turk dialogues, fatigue and gap knobs, the letter-error channel, full 26-letter confusion matrix on real people.

### 13.2 Full version (after Sunday)

- A `breathtalk bench` command on a new branch `bt/bench` made from `breathtalk`: `bench build` (fetch + build cases + freeze), `bench predict`, `bench sim`, `bench board`, `bench wave`, `bench report`. Expect merge conflicts in `BreathTalkCLI.swift` and `Options.swift` with the other branches; put the logic in a new `Sources/BreathCore/Bench/` folder and keep the CLI part thin.
- Simulator knobs for BBI dropouts, fatigue drift and cue-skipping users (section 4).
- 26-letter live deck (the current deck is I, A, N, M plus dots and dashes) for a real confusion matrix, and W in the deck.
- The letter-error channel (section 3) from live confusion counts.
- Word Waves challenge runs on real people; more people; a comparison with and without calibration.
- Turk dialogues and DailyDialog as extra, locally-built, uncommitted test sets (after resolving the licenses).
- A partner-aware or n-gram predictor, scored against B2–B4.
- Check the organizers' terms on data from volunteers before collecting beyond the team.

### 13.3 Open questions for Steven

1. Is the benchmark allowed to include non-team volunteers' band data? (Ask the organizers.)
2. Is it OK to download the Turk and DailyDialog files to the Mac for local use (not committed)?
3. Which shortcut set do we test: the 12-phrase board on `breathtalk` or the 13-phrase board on `bt/phrase-board`?
4. Who writes the hand-written lines, and who sees the seed list afterwards?
