# Work split: Breath language

Team (#team-12): Steven Ortega, Ryan Lane, Kamran Merritt. Fill in an owner for each role.

Deadline: submissions due **Sun Dec 6, 4 PM** on Devpost. Demo setup 5:30 PM, demos 6 PM (3 min pitch + 2 min Q&A).

---

## Role 1: Phone app and SDK streaming
**Owner:** _TBD_

Goal: get live data off the band and into our decoder.
- Pick the platform based on the demo phone (iPhone: Swift, iOS 18+, Xcode 16.3+; Android: Kotlin, minSdk 29).
- Get the SDK key from the dashboard (SDK Keys page). It starts with `sbsk_` and never goes in the app.
- Tiny backend that swaps the SDK key for a single-use `sdk_token` (`POST /sdk/v1/token`); app calls `registerUser(userId, sdkToken)`.
- Pair the band, start a live recording, and subscribe to beat-to-beat intervals (IBI) and motion (accelerometer).
- Send samples to the decoder (on the phone, or streamed to a laptop; decide early).
- Connection indicator and auto-reconnect.
- Issues: [#2 Bluetooth drops](https://github.com/Jynx-hub/SyncBio/issues/2), [#3 SDK early release](https://github.com/Jynx-hub/SyncBio/issues/3), [#4 iPhone app install](https://github.com/Jynx-hub/SyncBio/issues/4).

**Go/no-go:** live stream from one band working by about **noon Saturday**. If not, switch the demo to replay mode.

## Role 2: Breath detection and decoding
**Owner:** _TBD_

Goal: turn raw signals into inhales, exhales, symbols and words.
- **Motion signal (main):** wrist on chest or stomach; low-pass filter the 50 Hz accelerometer and detect each rise and fall.
- **Heartbeat-timing signal (backup):** filter the IBI series to the breathing band (about 0.05 to 0.5 Hz); peaks and troughs mark exhale and inhale.
- Combine both when available; output a signal-quality score (used for the "bad signal" warning).
- One-minute personal calibration of each person's normal breathing.
- Encoder: long vs short breath thresholds, Morse-style symbols, phrase-board picks, and word prediction.
- Validate against a public dataset with a measured breathing signal (BIDMC PPG and Respiration or CapnoBase, PhysioNet).
- Use the hackathon CSVs to show the breathing signal is clear across most of the ~38 wearers.
- Issue: [#1 accuracy test](https://github.com/Jynx-hub/SyncBio/issues/1) (20 test symbols per teammate; percent correct and time per word).

## Role 3: Screen, replay mode and pitch
**Owner:** _TBD_

Goal: what the judges see and hear.
- Live screen: breathing wave, detected breaths, current symbol, decoded text, signal-quality and "bad signal" warning, connection status.
- Phrase board: yes, no, pain, water, help, call nurse (finalize the list).
- Replay mode: feed a recorded session through the same pipeline as if live. Issue: [#5 record a clean session](https://github.com/Jynx-hub/SyncBio/issues/5).
- Pitch (3 min): open with the patient who can't speak; target users; our edge over sip-and-puff and eye tracking (just a band, no tube, no camera); live demo; accuracy number; health outcome.
- Q&A prep: ventilator and late-stage ALS question, movement, speed and fatigue, "how is this different from their breathing-game example", not a medical device.
- Devpost write-up and a backup demo video.

---

## Shared decisions to make tonight
- [ ] Demo phone and platform (iPhone or Android)
- [ ] Decoding on the phone or on a laptop
- [ ] Long vs short breath thresholds and the final phrase list
- [ ] Owners for each role

## Hand-offs
- Role 1 -> Role 2: a stream (or recorded file) of timestamped IBI and accelerometer samples in an agreed format.
- Role 2 -> Role 3: a live feed of breath events, symbols, decoded text and signal quality.
- Agree on these formats first so all three can build in parallel using recorded data.
