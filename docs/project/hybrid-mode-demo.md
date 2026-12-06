# Hybrid communication: keyboard demonstration

Steven's detector, Morse table, phrase shortcuts, vocabulary and Ryan's Python program are preserved. Steven's updated Word Waves and live web screen remain separate from the contextual terminal demo. The small engine gate prevents contextual or draining symbols from reaching Morse. The default CLI commands behave as before.

## Offline test on a Mac

In three terminals from the repository root, start the service, prepare a menu, and start the simulator:

```sh
cd breathcode
python3 breath_language_server.py
```

```sh
curl -s http://127.0.0.1:8765/menu -H 'Content-Type: application/json' -d '{"responses":["Water, please.","Juice, please.","Neither.","Something else."]}'
```

```sh
cd BreathTalk
swift run breathtalk keys --hybrid --toggle --no-save --speak
```

Start the Swift program before creating the menu if compilation takes a while. Menus expire after 90 seconds. With the program running, press c to arm a fresh menu at an idle Morse boundary. Tap space twice per simulated inhale, timing a short hold interval for a dot (1–2 s) or a long interval for a dash (5–6 s). These timings are keyboard simulations, not instructions to breathe. Wait for each classified symbol to appear. Two dots preview Water; a third dot confirms and the existing macOS speaker says the selected phrase. A dash rejects the preview. After confirmation, press m to resume Morse. In Morse mode, simulate W (dot dash dash), then wait 10 seconds after the last symbol to hear the original water shortcut. q exits. Use --mute for text-only testing.

## Ryan's AI instead of an offline menu

From breathcode, install requirements in a virtual environment and set OPENAI_API_KEY privately as described in its README. Run python breath_language_server.py --live-ai. With consenting demo participants, POST /suggest with a JSON transcript (or POST /listen with {} to use the microphone). Then press c on the Swift terminal to arm the resulting menu. No cloud calls are required for the offline test. Never use patient data.

## Verification and limitations

- Python: 29 local tests passed; Swift isolated router/client/session: 11 passed including real loopback HTTP against offline Python.
- New HybridEngineTests exercise default Morse, partial-command rejection and exclusion of contextual signals. Run swift test on Mac; full macOS application and new engine tests have not been executed here.
- The c/m controls and signal_ok=true are restricted to the explicit keyboard simulator. On the live band, replies come through the phone's Word Waves game instead (below).
- No automatic speech from polling or uncertain symbols; after server failure the demo drains until explicit m. A cancellation during an in-flight HTTP confirmation may already have updated server history; the Swift host suppresses speech if the cancellation is queued.
- Physical input, hands-free mode switching, synchronized live dialogue, clinical reliability and latency remain unvalidated. This is not an emergency or patient-use device. Keep a reliable alternative communication method available.

## Sync with Steven's December 5 updates

The integrated source preserves the latest Word Waves engine and live screen. `--hybrid` is mutually exclusive with `--game` and `--web` on the Mac terminal; the phone's Word Waves game takes replies instead (below). Steven's silent default remains: use `--speak` explicitly. The merge is statically reconciled, but the full macOS build and combined regression suite still require execution. Contextual input remains keyboard simulation only; no wearable stream was tested in this merge.

## Replies in the phone's Word Waves game (2026-12-05)

The reply menu is now part of the breathing game on the iPhone's Game tab, with the band or the hold button.

```sh
cd breathcode && python3 breath_language_server.py      # offline; --live-ai for Ryan's AI (OpenAI, consenting demo participants only)
cd BreathTalk && swift run breathtalk live               # link the phone, open its Game tab
curl -s http://127.0.0.1:8765/menu -H 'Content-Type: application/json' -d '{"responses":["Water, please.","Juice, please.","Neither.","Later."]}'
```

1. **Polling.** `breathtalk live` polls `/state` about once a second while a phone is linked. A fresh menu goes to the phone over the existing link. `--no-replies` turns this off.
2. **The round.** The phone shows the menu as the next Word Waves round once no word is part-way. Each reply's line is the server's own code (`..`, `.-`, `-.`, `--`).
3. **Breaths.** Every breath in the round goes phone → Mac → `/symbol`, with a unique event id and `signal_ok` true only while the band is streaming (or on the hold button). The server's answer comes straight back.
4. **Preview and confirm.** Two breaths make the server's candidate glow, and nothing is said yet. A short third breath confirms; the phone speaks only a reply that both the server and the ball previewed (`ContextSession`). A long breath cancels back to the same replies.
5. **Resets.** The server owns them: an unsure breath, poor signal, an unassigned code or 20 s without a breath clear the pattern, and the ball goes back to the start. The phone's own step and page timers are off during a reply round.
6. **Failures.** No server means vocabulary words as before (one note on the Mac). A breath with no answer ends the round and cancels the menu, and is never retried. Losing the Mac ends the round with nothing said. Challenge mode ignores replies.

**Verified:**
- `swift test`: 248 tests, including reply rounds, the wire messages, and the relay against the real offline Python server.
- Python: 37 tests.
- Bridge typecheck, plus an unsigned `xcodebuild` for iOS.
- An end-to-end run of `breathtalk live --local` with a scripted phone: menu → `..` preview → `.` confirm.

**Not yet:** the real phone on a band. The server's 20 s timeouts may be tight for heart-rate breath detection (up to about 4.5 s lag per breath). If band runs keep expiring, raise `symbol_timeout`/`confirmation_timeout` in `breath_language.py` rather than adding client-side resets.
