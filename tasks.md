# Tasks: reply assist prototype

Review of [`speech_to_text_prediction`](speech_to_text_prediction) (commit `dfa7116`), 2026-12-04. It's cross-checked against the idea and plan docs, plus Steven's `BreathTalk/` code:

- [docs/ideas/README.md](docs/ideas/README.md) and [docs/project/README.md](docs/project/README.md): the idea.
- [docs/project/breathtalk-plan.md](docs/project/breathtalk-plan.md), mainly §7 Reply assist: the plan. Where the two disagree, the plan wins.
- [docs/project/work-split.md](docs/project/work-split.md), Role 4 and Gate G3: who does what.
- `BreathTalk/`: Steven's speaking model, a Swift Mac terminal program. It isn't pushed yet; it's still uncommitted in Steven's checkout.

**Scope (Steven, 2026-12-04):** the models run on the Mac, not on phones. Cost is fine. Breath input is Steven's part.

**Update 2026-12-06, 1 AM:** the Conversation feature (input → reply) works end to end on the phone; see the items marked done below. Speed is still open.

**As of 2026-12-04, 11:45 PM nothing here was done yet:**
- Ryan's branch has had no new pushes since `dfa7116`.
- PR #6 has no comments, and issues #1–#5 cover none of these tasks.
- `BreathTalk/` has no reply-assist code: no rules, no conversation log and no reply slots. Its suggestions are word completions while spelling, which is a different feature.

**Sorted by value for Sunday's demo.** "Before the demo" is what Gate G3 and a smooth live run need. Items that wouldn't pay off by Sunday are in "After the hackathon" or "Dropped".

**Keep:**
- Typed mode. It's the fallback if venue Wi-Fi fails, since transcription now needs the network.
- Speaker labels in the history.
- The "treat conversation text as data" line in the prompt.
- The Yes/No fallback when the AI call fails.

## Before the demo

- [x] **Add the rules tier.** _New from plan §7._ Rules are "instant, offline, free, always on": **Done 2026-12-06:** `/hear` returns rule cards instantly (`ai_pending`), then the AI cards replace them.
  - Yes/no questions ("do/are/is/can/will/did you…") offer Yes / No / Not sure / Later.
  - "X or Y?" offers the options ("water or juice?" → Water / Juice).
  - "How are you / feeling" offers the feelings set.
  - "What do you need" offers the top board phrases.

  Show the rule cards right away, then replace them when GPT returns.
  **Why it pays off:** it passes G3 with no network and no wait. The plan's cut order drops the GPT tier before the rules, and "suggestions" is on the never-cut list.
- [ ] **Only offer Yes/No for yes/no questions.** _Matches plan §7 and Gate G3._ Yes and No always take slots 1 and 2 ([line 73](speech_to_text_prediction#L73)). Slots 1–4 cost `.`, `-`, `..` and `--`, so "Water" lands in slot 3 and takes 2 breaths.
  **Why it pays off:** as written, G3 fails by design.
- [ ] **Cap replies at 4.** _Matches plan §7 ("up to 4 reply cards")._ The code shows up to 7 ([line 80](speech_to_text_prediction#L80)), and slots 5–7 have no 1–2 breath code. Slot codes are fixed by position, so the order is what matters.
  **Why it pays off:** a one-line change that matches the breath slots.
- [ ] **Enforce the reply format with a schema.** _Matches plan §7._
  - JSON mode ([line 68](speech_to_text_prediction#L68)) doesn't guarantee a `responses` list of strings. A different key or a list of objects crashes [line 75](speech_to_text_prediction#L75), and the `except` hides it.
  - Use the plan's schema, `{ questionType, suggestions: [{ text ≤ 6 words, first person }] }`, through `client.chat.completions.parse` with a Pydantic model.
  - While you're there, ignore case and punctuation when removing duplicates. Right now "Water" and "Water." both show.

  **Why it pays off:** without it, a live demo can quietly fall back to Yes/No only.
- [ ] **Tell the prompt whose voice and how long.** _Matches plan §7._ The prompt ([line 53](speech_to_text_prediction#L53)) never says the replies are the user's own first-person answers to the other speaker. Ask for 6 words or fewer, first person, and no medical advice.
  **Why it pays off:** it stops assistant-style replies like "I'd be happy to help!" in front of judges.
- [x] **Stop recording on Enter or silence.** _Matches plan §7 ("a second tap stops it, or it stops after 1.5 s of silence")._ Recording is always 8 seconds ([line 17](speech_to_text_prediction#L17)). **Done 2026-12-06:** the Conversation tab uses `SilenceEndpointer`.
  **Why it pays off:** a short question now means up to 8 seconds of dead air in a 3-minute pitch. If listening ever starts on its own, also pause it while BreathTalk is speaking, so it doesn't transcribe the app's own voice.
- [x] **Connect it to BreathTalk through a local server.** _Changed after the cross-check._ **Done 2026-12-06:** `breathcode/breath_language_server.py --live-ai --phone-host <tailnet IP>` serves `POST /hear` (audio or typed), `GET /conversation`, `POST /pick` and `POST /cancel` on port 8765; the phone's Conversation tab records, sends and gets reply cards back (tested on the iPhone over Tailscale).
  - BreathTalk is Swift and can't import Python. The plan already has the right shape: a Swift `RemoteSuggester` posts the conversation to a suggest server (§7 Server, `Reply/` in the layout).
  - Run this script as that server on the Mac instead of the plan's TypeScript function on Vercel. Endpoints could be `POST /listen` (record, transcribe, suggest), `POST /suggest` (from the history so far, which is the plan's Suggest button) and `POST /pick` (log the chosen reply).
  - Show a clear error at startup if the API key is missing, instead of the current raw crash ([line 12](speech_to_text_prediction#L12)).
  - Agree on the JSON with Steven first. BreathTalk isn't pushed yet.

  **Why it pays off:** G3 has the user answer by breath, which happens in BreathTalk, so the two programs have to talk.
- [ ] **Add `requirements.txt`.** List `openai`, `sounddevice` and `python-dotenv` (and `scipy`, or swap it for Python's built-in `wave` module). `openai` and `sounddevice` aren't installed in Steven's Mac Python yet.
  **Why it pays off:** the demo Mac and teammates can install it in one command.

### Needed on Steven's side for G3

- [x] BreathTalk needs reply cards: **Done 2026-12-06:** Conversation tab in Bridge, picked by breath code or tap.
  - slots `.`, `-`, `..` and `--`, open for 60 s after the cards appear and resolved at the letter gap;
  - a call to the local server;
  - the chosen reply going through the Composer, so it's spoken and learned.

  None of this exists in `BreathTalk/` yet.

- [ ] **Make replies come back faster (open).** Input → transcription → reply cards works end to end; the AI cards still take a noticeable wait. The reply model is `gpt-5.4` with `reasoning_effort="low"` (`BREATHTALK_REPLY_MODEL` overrides it). Ideas: try `gpt-5.4-mini` or `reasoning_effort="minimal"`, lower `max_completion_tokens`, stream the cards, and time each stage (transcribe vs. reply vs. embeddings) to see where the seconds go.

## If there's time before the demo

- [ ] **Add an About me profile and the phrase board to the prompt.** _New from plan §7._ Use a short profile for the demo user (name, condition, family, how they like to talk) plus the 12 board phrases from plan §2.
  **Why it pays off:** replies fit the patient in the pitch. Skip the plan's caching step for now: a prompt this short won't be cached anyway.
- [ ] **Give transcription hints.** _Not in the plan; it assumed Apple on-device speech._ `gpt-transcribe` takes `prompt` for context and `keywords` for exact terms, passed through `extra_body` ([line 38](speech_to_text_prediction#L38)). For example, `prompt="A caregiver talking to a patient who can't speak"` and `extra_body={"keywords": ["water", "juice", "nurse", <family names>]}`. Use `languages` (a list) if you set a language, never `language`.
  **Why it pays off:** fewer misheard care words and names in a noisy room.
- [ ] **Switch to `gpt-5.4-mini`.** _Matches a plan decision (Constraints, "Steven's choice, 2026-12-04")._ Change the model name ([line 47](speech_to_text_prediction#L47)) and add `reasoning_effort="low"`. No `temperature` is set, so nothing else changes.
  **Why it pays off:** it's what the plan picked; low reasoning effort keeps it fast.
- [x] **Say that audio goes to OpenAI.** _Plan §7 Privacy, updated for the Mac._ Add one line at startup or on the Listen screen. **Done 2026-12-06:** shown under the Record button.
  **Why it pays off:** judges will likely ask about privacy, since the target users are patients and the event is about health data.

## After the hackathon

These help the long-term product but won't show in a 3-minute demo.

- [ ] **Save the conversation log** as JSON (plan §7 `ConversationLog`). The history only lives in memory ([line 14](speech_to_text_prediction#L14)). The two items below need it.
- [ ] **Add past exchanges and vocabulary to the prompt:** up to 5 past exchanges (partner line → reply they chose) picked by keyword overlap, plus BreathTalk's top words. BreathTalk writes `~/Library/Application Support/BreathTalk/vocabulary.json` only after `keys` or `--save`, and it doesn't exist yet. Fall back to no vocabulary when it's missing.
- [ ] **Log fine-tune examples** with consent, in OpenAI's chat format (system = profile, user = context, assistant = the reply they picked), exported as JSONL. Plan §7 says this dataset "starts now", but nothing needs it until fine-tuning.
- [ ] **Future idea: fist clench as a second input to narrow down choices.** A hard fist clench squeezes the wrist under the band's sensor, so the raw `ppg` signal jumps (and `snr` drops) within about a second, then recovers on release. It's something the user can force on purpose, and it's faster than the other forced signals (arm raise ~2–3 s, Valsalva 5–10 s, breath hold 15 s+). Use it alongside breathing to narrow or pick among reply/word choices. Rough approach: rolling baseline of `ppg` over the last few seconds, flag a sudden big deviation as a clench, a 3–5 clench calibration per user, and a short cooldown. Risks: wrist bumps look similar, so the band must be snug and the arm resting. First step: record raw `ppg` during a few clenches and check it stands out. Not built yet (research only, 2026-12-06).

## Dropped or changed

- **On-device speech-to-text** (plan §7 step 2, Constraints): dropped. The models run on the Mac, and BreathTalk is a Mac program now (plan update, 2026-12-04 night). `gpt-transcribe` stays.
- **Per-run cost approval and "only one paid API"**: dropped. Steven said cost is fine. There are now two paid models.
- **Picking replies by breath**: Steven's part, in BreathTalk. Keep the number picker for testing.
- **Making `speak()` talk**: dropped. BreathTalk already speaks with AVSpeechSynthesizer (`BreathCore/Speech/Speaker.swift`). Use macOS `say` only for testing this script alone.
- **Renaming to `.py` so BreathTalk can import it**: replaced by the local-server task.
- **Personal vocabulary** (plan §4, listed under Role 4): already built in Swift (`BreathCore/Language`). Don't rebuild it in Python.
- **TypeScript server on Vercel** (plan §7 Server): not needed with the local server, which also means nothing to deploy. Steven's call.
- **Better duplicate filtering** as its own task: folded into the schema task. The "Yeah" case it covered goes away once Yes/No depend on the question type.
- **Friendlier startup and exit** as its own task: folded into the server task, since the menu loop gets replaced.

## Plan docs to update (Steven)

Steven's uncommitted plan edits don't cover these yet.

- [ ] breathtalk-plan.md Constraints: "only one paid API" and "speech-to-text (Apple on-device) stays free and on the phone" no longer hold.
- [ ] breathtalk-plan.md §7: step 2 (on-device transcription), Privacy ("audio never leaves the phone") and Server (Python on the Mac or TypeScript on Vercel).
- [ ] work-split.md Role 4: the owner is Ryan, not "teammate (name TBD)". Replace "on-device speech-to-text" with `gpt-transcribe`. The vocabulary is already built.

## Verify

- [ ] Gate G3 in typed mode: "Do you want water or juice?" should put "Water" in slot 1 or 2.
- [ ] With the network off, the rules tier still shows Water / Juice right away.
