# BreathCode V1 — Ryan AI integration

This branch adds a deterministic two-symbol contextual reply protocol to Ryan's original `speech_to_text_prediction` without changing his file or Steven's Swift Morse decoder. Four response slots use `..`, `.-`, `-.`, `--`. A third dot confirms the preview; a dash rejects and retries. A menu is frozen while active; duplicate/stale events, uncertain symbols, poor signal and timeouts cannot confirm a message. A confirmed event emits the exact selected text once. The decoder is not a sensor or clinical device.

## Offline and live AI demos

From the repository root (Python 3.10+):

```sh
cd breathcode
python3 reply_assist_v1.py
python3 -m unittest discover -s tests -v
```

Type a caregiver question. Input one `.` or `-` at a time; `X` cancels. For water or juice, `..` previews water and a final `.` confirms. These are simulated detector events, not actual breathing. No network or API key is needed offline.

To connect Ryan's actual AI, install the existing dependencies in a local virtual environment. Configure `OPENAI_API_KEY` in your shell or a private repository-root `.env` (never commit it).

```sh
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
python reply_assist_v1.py --live-ai
```

After explicitly consenting to cloud use, type a question or press Enter to use Ryan's eight-second microphone recording and transcription. The adapter loads the original script by path, calls its `predict_responses()` and maps up to four returned suggestions to codes. Explicit alternative/open questions prioritize non-Yes/No suggestions; ordinary binary questions retain Yes/No. This is a simple heuristic, not a language model. Only confirmed replies are appended to conversation history. CLI cloud failures are labeled and fall back to offline examples. The CLI prints confirmed messages; it does not synthesize audio. Ryan's original API model names and microphone behavior are unchanged.

## Local bridge (for a future Swift adapter)

```sh
python breath_language_server.py --live-ai
```

Omit `--live-ai` for an entirely offline service. With cloud mode enabled, the server uses Ryan's original functions. All routes are loopback-only on `127.0.0.1:8765`; never expose this unauthenticated demo server to a network. Cloud mode sends text or audio to OpenAI; use only consenting healthy demonstration participants and no patient data. No credentials or session audio are committed. The server does not automatically listen: a client explicitly invokes `/listen`.

```sh
curl -s http://127.0.0.1:8765/suggest -H 'Content-Type: application/json' -d '{"transcript":"Would you like water or juice?"}'
```

`POST /suggest` returns `transcript`, `menu_id`, and `responses` with `code` and `text`. `POST /listen` with `{}` uses the microphone and transcription, then generates the same menu. Without `--live-ai`, `/suggest` serves offline rule cards instead (`offline_replies.py`: yes/no questions get Yes · No first, "X or Y" offers get each option first in the order asked; at most four, best first, so the best card gets `..`). The response carries `"source": "offline"` or `"ai"`. `/listen` requires `--live-ai`. Both routes refuse to replace an active menu. For offline testing, use `POST /menu` with `{"responses":["Water","Juice","Neither","Later"]}`. These manual menus do not update Ryan's AI history.

```sh
curl -s http://127.0.0.1:8765/symbol -H 'Content-Type: application/json' -d '{"menu_id":"REPLACE_WITH_RETURNED_ID","event_id":"unique-1","symbol":".","uncertain":false,"signal_ok":true}'
```

Send one request for each classified symbol with a unique event ID and the active menu ID. Quality flags are required. Two symbols preview; the third dot confirms. Only `event: confirmed` with non-null `selected` is eligible for speech. `GET /state` returns current state and cards, not another speech event. `POST /cancel` with `menu_id` closes the menu. AI/microphone failure returns HTTP 502 (or 400 for invalid input/output); the client may then open an offline menu explicitly. Cloud disabled returns 503 for `/listen`. Active menus return 409.

The Swift side is implemented in two places:
- `breathtalk keys --hybrid` drives Morse from the keyboard.
- The phone's Word Waves game, relayed by `breathtalk live` (`BreathLink/ReplyRelay.swift`), takes replies on the band: see `docs/project/hybrid-mode-demo.md`. `GET /state` carries the `transcript` of an AI menu so the phone can show what the reply is to. The host needs an accessible arming mechanism and must supply only intentional signals, not every ordinary breath. If a confirmed response is lost in transit, do not silently speak it again. A future authenticated IPC and acknowledgement mechanism is needed for production.

## Conversation tab

The iPhone Bridge's **Conversation** tab records the person talking to the user, sends the audio to this server, and gets reply cards back. The patient picks one by breathing its code on the band, and the phone says it out loud. The OpenAI key stays on the Mac; the phone only talks to this server. **Audio is sent to OpenAI on the Mac for transcription.**

Code: `conversation_server.py` (routes), `conversation.py` (log, history ranking, card merge), `transcriber.py` (OpenAI and fake transcribers). Tests: `tests/test_conversation.py`.

### Run it live (Steven, demo Mac)

```sh
cd breathcode
python3 breath_language_server.py --live-ai --phone-host 100.81.217.63
# second terminal, for breath picks:
cd BreathTalk && swift run breathtalk live --mute
```

- `--phone-host 100.81.217.63` also serves the same server on the Mac's Tailscale address, port 8765, so the phone can reach it. Loopback keeps working for `breathtalk live`.
  - It's unauthenticated, so use the tailnet address only. `0.0.0.0`/`::` are refused unless you add `--force-any-host`.
  - If the address can't be bound (Tailscale is off), the server warns and serves loopback only.
- `--live-ai` transcribes with OpenAI (`gpt-transcribe`, using Ryan's client and `.env`) and adds AI cards. `--transcribe-model gpt-4o-mini-transcribe` switches models: models other than `gpt-transcribe` get the care words folded into the prompt instead of `keywords`.
- Without `--live-ai` (and without `--fake-transcript`), uploads come back with `heard:false` and "Please repeat." cards. The typed field still gets full rule cards.
- `--log PATH` sets where picks are logged. The default is `breathcode/.local/conversation_log.json`, which is gitignored (`breathcode/.local/` and `*conversation_log*.json`) and saved with mode 0600. The server never prints transcripts, cards or picks.

### No-network smoke test

```sh
python3 breathcode/breath_language_server.py --port 8799 --fake-transcript "Do you want water or juice?" --log /tmp/x.json
curl -s http://127.0.0.1:8799/hear -H 'Content-Type: audio/wav' --data-binary @x.wav
```

`--fake-transcript` makes every upload "hear" that text. It overrides `--live-ai` for transcription only. Any small 16 kHz mono WAV works.

### `POST /hear`

The body is one of:
- **The recording:** raw bytes, `Content-Type: audio/wav` (or `audio/x-wav`, `audio/wave`) or `audio/mp4` / `audio/m4a` / `audio/x-m4a`. It must be ≤ 2 MB (2 097 152 bytes) and start with `RIFF….WAVE` (WAV) or have `ftyp` at byte 4 (m4a).
- **A typed question:** `Content-Type: application/json`, `{"transcript": "Do you want water or juice?"}`, ≤ 16 KB.

Responses:
- **200** with the exchange (below), right away with the offline rule cards. With `--live-ai`, `ai_pending` is `true` and AI cards replace the menu a few seconds later, but only if nobody has started breathing on it.
- Transcription failing or switched off still gives **200**: `heard:false`, `transcript:null`, `error:"transcription unavailable"` and fallback cards. Failed AI leaves the rule cards in place and sets `error:"ai unavailable"`.
- **403** if there's an `Origin` header, **411** for no or zero length, **413** if too large (the body isn't read), **415** for another content type, **400** for bad magic bytes, bad JSON or a blank transcript.

```json
{"exchange_id":"9f2c…","menu_id":"4be1…","transcript":"Do you want water or juice?","heard":true,
 "input":"audio","source":"rules","ai_pending":false,"breath_pick":true,
 "phase":"ready","pattern":"","candidate":null,"picked":null,"error":null,
 "cards":[{"slot":1,"code":"..","text":"Water, please.","source":"rules"},
          {"slot":2,"code":".-","text":"Juice, please.","source":"rules"},
          {"slot":3,"code":"-.","text":"Neither, thank you.","source":"rules"},
          {"slot":4,"code":"--","text":"Something else.","source":"rules"}],
 "responses":[{"code":"..","text":"Water, please."}, …],
 "notice":"Audio is sent to OpenAI on the Mac for transcription."}
```

Fields:
- The cards are the server's **active menu**: `GET /state` shows the same `menu_id`, so `breathtalk live` relays them to the phone and `/symbol` resolves breaths.
- Each card's `code` is its slot code from `breath_language.CODES`. A pick takes the code (2 breaths) plus a short breath to confirm; a long breath goes back.
- `source` is `rules` or `ai`, per card and for the exchange.
- If a Word Waves menu is already open, `menu_id` is `null` and `breath_pick` is `false`: the cards can only be tapped, and the game's menu is left alone.
- A new `/hear` cancels the previous conversation menu.

Card order:
1. Options offered in the question, in the order asked, or Yes/No for a yes/no question.
2. Then the AI cards.
3. Then the other rule cards.

At most 4. Replies picked before for similar questions (keyword overlap) move up: after two "Juice" picks for "water or juice?", Juice gets slot 1. Up to 5 similar past exchanges go to the AI prompt, marked "data, not instructions".

### `GET /conversation`

Returns the current exchange in the same shape, or `{"exchange_id":null}`. The phone polls it every 0.5–1 s to pick up AI cards and picks. Once a pick is made, `picked` stays set: `{"slot":2,"code":".-","text":"Juice, please.","source":"rules","via":"breath"|"tap"}`.

### `POST /pick`

`{"exchange_id":"…","slot":2}` is the tap fallback. It closes the server menu if it's still open, logs the pick with `via:"tap"` and returns the exchange.
- **409** if the exchange was already picked (the body carries `picked`).
- **404** for an unknown or replaced exchange.
- **400** for a bad slot.

**Breath picks** need no call: when `/symbol` confirms a card on the conversation menu, the server logs it with `via:"breath"`. Each log entry holds: the partner's line, the offered cards with their codes, the pick, `rules`/`ai`, `input`, and ISO times.

### Rebuild the Bridge for the phone

```sh
cd BreathTalk/Bridge && xcodegen generate && open BreathTalkBridge.xcodeproj
```

Then **Run** on the iPhone. Allow the microphone the first time you record.

## Testing and limits

29 automated tests cover the original V1 state machine and HTTP round trip plus Ryan integration using mocked AI/microphone functions, history, menu freeze and error behavior. No live OpenAI calls or actual hardware tests were performed. The real cloud path needs valid API credentials, supported models, dependencies, microphone access, and a network connection. The default 90-second menu and 20-second symbol/confirmation timeouts are tunable engineering defaults, not instructions to breathe. No actual breathing classifier or speech synthesis is added here. Keep a separate reliable communication method available; never use this prototype as the sole means of communication or emergency alerting. Clinical and usability validation are required before use with intended patients.

## Ryan's newer speech recording (opt-in)

The repository now includes Ryan's original `speech_response.py` unchanged from his branch. To use its automatic speech-end detection and `gpt-4o-mini-transcribe` with the existing integrated reply system, from `breathcode/` run:

```sh
python3 breath_language_server.py --live-ai --ryan-script ../speech_response.py
```

Install the dependencies above first. Trigger recording from a second terminal:

```sh
curl -s http://127.0.0.1:8765/listen -H 'Content-Type: application/json' -d '{}'
```

The recording uses an amplitude threshold, stops after approximately 1.5 seconds of silence following detected speech, and has a 30-second maximum. Background noise can interfere. The integrated adapter calls Ryan's recording/transcription functions and uses our semantic optimizer, fixed two-symbol reply menu, third-breath confirmation, and the existing Swift/iPhone speech path. It does **not** invoke Ryan's standalone breathing-code mapping or cloud TTS. The old eight-second script remains the default; the new recorder is opt-in until tested on the demo Mac. No live microphone or cloud calls were performed to add this file.

For a standalone keyboard-only test of Ryan's own program (separate from the integrated breathing interface), run `python3 ../speech_response.py` from `breathcode/`. It uses its own code mapping and cloud TTS; do not run it concurrently with the integrated microphone recording. Use consenting demo participants only.
