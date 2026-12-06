# BreathTalk Bridge (iPhone)

The Sensor Bio SDK only runs on iOS, so this small iPhone app holds the band and streams its heartbeat timing to `breathtalk live` on a Mac over Wi-Fi. The Mac does everything else: detection, decoding, the screen and speech. The Mac also keeps the SDK key and mints the single-use sign-in token the phone needs, so the key never goes on the phone.

```
band ──Bluetooth──▶ iPhone (this app) ──Wi-Fi, one JSON line per beat──▶ Mac (breathtalk live)
     ◀── buzz ──────                   ◀── sign-in token, buzz ──────────
```

## One-time setup

1. **Xcode 16.3 or later** from the App Store, then:
   ```bash
   sudo xcode-select -s /Applications/Xcode.app
   brew install xcodegen
   ```
2. **Signing:** copy `Config/Signing.local.xcconfig.example` to `Config/Signing.local.xcconfig` and put your team id in it. A free Personal Team works for your own phone.
3. **Generate and open the project:**
   ```bash
   cd BreathTalk/Bridge
   xcodegen generate
   open BreathTalkBridge.xcodeproj
   ```
   The first package resolve downloads the SDK from its GitHub release (about 100 MB per slice).
4. **Run it on the iPhone** (iOS 18 or later, Developer Mode on). The simulator has no Bluetooth, so it can't reach a band.
5. **SDK key on the Mac:** create a key on the portal's SDK Keys page and put it in `BreathTalk/.env`:
   ```
   SENSORBIO_SDK_KEY=sbsk_...
   ```
   `swift run breathtalk token` checks it by minting one token (free; the token isn't shown or used).
6. **A band you're allowed to pair.** Pairing it to this app's SDK user may unlink it from the hackathon study account, so use a spare or one staff approve.

## Every session

1. On the Mac: `cd BreathTalk && swift run breathtalk live`.
2. On the phone, open the app and allow Bluetooth and Local Network. It finds the Mac over Bonjour.
3. The first time only:
   1. Type the **link code** from the Mac's panel. Until it matches, the Mac ignores the phone.
   2. Tap **Sign in**. The Mac mints the token.
   3. Tap **Pair a band**, and press the band's button when it blinks.
4. Tap **Start streaming**. Beats should climb about once a second, on the phone and on the Mac's `phone` line.
5. Breathe. Each letter buzzes the band, and each word is spoken on the Mac. Once linked, the Bridge tab shows **Talk** (the word, the letter's dots and dashes, what's been said) and the **Phrase board**. Breathe a shortcut with nothing said yet and its row lights up with the Mac's countdown: stay still to say it, or breathe within the seconds shown to keep spelling.

Every `live` run is recorded to `BreathTalk/sessions/live-….ndjson`. `breathtalk replay` on that file replays it exactly as the model saw it, which is how we retune on real data.

## The Game tab (Word Waves, on the phone)

The **Game** tab plays the wave game right on the phone, with no Mac needed. Each word in a round sits on its own wave line: a short breath (deep 1–2 s inhale) is a narrow hill, and a long breath (slow 5–6 s) is a wide one. The white ball drifts toward the lines your breaths still match, and once one line is left its word is spoken and the band buzzes. The ring at the top counts down to new words (stay still for them), to the ball going back after half a word, or through the band's 30 s settle.

- **Band (the default):** tap **Start streaming the band** (pair it on the Bridge tab first), breathe normally until the ring finishes settling. When it does, the band lights green and pulses and the card flashes **Go**: breathe the lines from there, or press Go while it settles (breaths count once settling ends). Beats still go to the Mac if one is linked.
- **Hold to breathe:** still in the Input menu. Press while you breathe in and let go. Under 3.5 s is short, longer is long. It works without a band and in the simulator.
- **Cross-off (the default pick mode):** the options are listed with a code of beats (B = breathe, H = hold), and a strip pulses through each beat. Breathe or hold in each beat; options whose code doesn't match are struck through, and the last one left is spoken. **Undo beat**, **Reset** and **More words** sit under the list. The options are the Conversation tab's reply cards first, then Yes / No / Help / Water / Thank you / Pain / Bathroom / I love you. Sitting still says the last option once, then waits for Go or a big breath. On the band it uses the same detection as the Mac CLI that worked on 2026-12-06: PPG, a 4 bpm threshold cap, weak-coverage 0.3, no hold, 7 s beats, and only breaths peaking at 6σ or more count (Options › **Big breath at** can be 5σ, 6σ or 7σ). A big breath starts the game, short or long; smaller ones are ignored so normal breathing reads as a hold. See "Cross-off" in `../README.md`. Pick by › Scan or Pattern switches back to the other modes, and **Inhale / exhale (experimental)** guesses breathing direction from heart rate.
- **Options** (slider icon): **Challenge** marks one word per round as the target and keeps score, without changing the saved vocabulary. **8 words a round** uses 3 breaths a word.
- **AI replies:** with the phone linked to `breathtalk live` and Ryan's reply server running on the Mac (`cd breathcode && python3 breath_language_server.py`, add `--live-ai` for the AI; without it `/suggest` serves offline rule cards), a caregiver's question (`/suggest`, `/listen`, or a manual `/menu`) becomes the next round once no word is part-way. The card gets a green frame and "Reply to …", and each reply sits on its own two-breath line. Two breaths make the ball's reply glow. A **short** third breath says it; a **long** one cancels and you can pick again. The reply server decides each step, and the Mac relays it. If the Mac goes away the round ends with nothing said. Challenge mode never shows replies. See `docs/project/hybrid-mode-demo.md`.

## The Conversation tab (reply cards for a caregiver's question)

Someone talks to the user, and the user answers by breath. Audio is sent to OpenAI on the Mac for transcription.

1. On the Mac, run the reply server for the phone: `cd breathcode && python3 breath_language_server.py --live-ai --phone-host 100.81.217.63`. Also run `breathtalk live`, linked to the phone as usual, for breath picks.
2. In the tab's **Setup**, the reply server should read `100.81.217.63:8765` (the default). The phone needs Tailscale on.
3. Tap **record** and let them ask, e.g. "Do you want water or juice?". Recording stops after 1.5 s of quiet, or tap again to stop. You can also type the question instead.
4. Up to four cards appear, each with its breaths drawn: `• •`, `• —`, `— •`, `— —`. Offline rule cards come first; AI cards may replace them a moment later, and the tab says so.
5. Breathe a card's code on the band, then **one short breath** to say it (a long one goes back). The card turns yellow on the preview and green when said, and the phone speaks it. Breaths only count while cards are up, and there's no scanning in this tab.
6. No band? Tap **Tap to pick (no band)** under a card, or turn on the short/long test buttons in Setup.

If the Mac can't be reached, the phone shows its own rule cards for a typed question. Taps still say the reply, but the Mac doesn't log it then. Don't have a Word Waves round open on the Game tab at the same time: it holds the server's menu, and the conversation cards become tap-only.

The app remembers which tab was open.

## If something's off

- **"The Mac turned the phone away."** The link code doesn't match. Type the one on the Mac's panel and tap Reconnect.
- **The Mac isn't found.** Check the phone and Mac are on the same Wi-Fi. Venue Wi-Fi often stops devices from seeing each other. If so, turn on the iPhone's hotspot, join it from the Mac, and type the address `live` prints into the app's Mac field.
- **Beats stay at 0 while streaming.** Stop, pick another recording (**Meditation**, **Coherence** if your org has it, **Detailed biometrics**) and start again. Meanwhile the Mac falls back to the band's heart rate, then to beats it finds in the raw PPG; its log says `source → hr` or `source → ppg`.
- **The stream keeps stopping.** Keep the app in front (a warning shows if it went to the background mid-stream), the phone within about a metre of the band, and the band charged. Then run `breathtalk inspect sessions/live-….ndjson`: it lists each stream's gaps next to the band, app and link events around them.
- **The buzz is too weak or too strong.** Use **Test buzz** and change the strength. The SDK doesn't document the range; the app assumes 0–100.
- **Sign-in fails with a 401.** The SDK key on the Mac is wrong, revoked or expired. Run `breathtalk token` to see the exact error.

## Files

| Path | What it is |
|---|---|
| `project.yml` | xcodegen spec: SDK pinned at exactly 7.0.0, plus this repo's `BreathLink` and `BreathCore` packages |
| `Sources/BridgeModel.swift` | Mac link, SDK sign-in, pairing, recording, stream forwarding (`bbi`, `ppg`, `snr`, `hr`, `rr`), band/app events, buzz |
| `Sources/BridgeView.swift` | The Bridge tab |
| `Sources/ConversationModel.swift`, `ConversationView.swift` | The Conversation tab: record, cards, breath and tap picks, phone TTS, Documents log |
| `Sources/ConversationAudio.swift`, `ConversationClient.swift` | Mic recording with `SilenceEndpointer` (BreathCore), phone voice, HTTP to the reply server |
| `Sources/PhraseBoardView.swift` | The Bridge tab's Talk and Phrase board sections, from the Mac's `board` and `screen` messages |
| `Sources/GameModel.swift` | The Game tab's engine on the phone: band streams or the hold button in, words spoken, band buzzed, AI reply rounds relayed by the Mac |
| `Sources/GameView.swift` | The Game tab: wave lines on a Canvas, the ball, the countdown ring, the hold button |
| `Sources/CrossOffView.swift` | The Game tab in cross-off mode: options with beat codes, crossed off as beats are judged, the beat strip, Undo beat / Reset |
| `Config/` | Signing (your team goes in the gitignored `Signing.local.xcconfig`) |
| `Typecheck/` | A stand-in for the SDK's published interface, so `typecheck.sh` can check the sources on a Mac without Xcode |

**Status:** the app builds against the real SDK 7.0.0 (unsigned, `xcodebuild -scheme BreathTalkBridge -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`, last on 2026-12-05 with the Game tab), and for the simulator. The Game tab's hold button runs in the simulator; the coherence and detailed modes and the Game tab on a band haven't been run on a band yet.
