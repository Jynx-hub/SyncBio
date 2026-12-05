# Handoff: get a usable live signal from the band (BreathTalk detection)

Owner: Steven (iOS + detection). Branch: `breathtalk`. Do not push; Steven pushes.

## Why
Session `BreathTalk/sessions/live-20261205-000749.ndjson` (band S030CG7, ~3 min, battery 17%):
- only 4 `bbi` messages, all in ~10 s
- 880 `ppg` samples at 80 ms (12.5 Hz) with 13 gaps over 1 s (worst 18.4 s), ~40% coverage
- `snr` read 255 on 84 of 94 readings (looks like a "no reading" sentinel)

SDK 7.0.0 (`SDK_INTERFACE.md` in the Xcode DerivedData checkout of `mobile_sensorbio_sdk_ios_binary`) facts:
- No API sets the band's sampling or duty cycle. That is an org admin setting in the Sensor Bio dashboard.
- Any recording (`recordActivity` / `recordMeditation`) already starts the band's manual PPG stream, so the gaps are most likely Bluetooth drops or the phone backgrounding, not the duty cycle.
- Live publishers we don't forward yet: `hr` (bpm, `(Int, Int)`), `hrv`, `rr`, `spo2`, `ecg`, `coherence`.
- Other recordings: `recordDetailedBiometrics(duration:minDuration:)`, `startCoherence(activityName:settings:duration:minDuration:)` (activity recording that runs on live beat-to-beat intervals; check `isCoherenceAvailable`).

## Rules
- No firmware or hardware changes. Health data stays private: never commit `sessions/`, `.env`, raw ZIPs.
- Never print the SDK key. Don't call `breathtalk token` or sign in to Sensor Bio; Steven does real Sensor Bio calls.
- Keep the 86 existing tests passing (`swift test` in `BreathTalk/`). Add tests for every new parser/detector.
- Bridge must still build unsigned: see `BreathTalk/Bridge/README.md` (xcodegen + xcodebuild, no signing).
- Small commits, one per task, message prefixed `bridge:` / `link:` / `core:` / `cli:`.

## Tasks (in order)

### 1. Forward live heart rate (`hr`) from the Bridge
- `BreathTalk/Sources/BreathLink/BridgeMessage.swift`: add `case hr(t: Int64, bpm: Int)`, NDJSON `{"type":"hr","t":..,"bpm":..}`, encode + decode + round-trip test. Keep unknown types tolerated so old Macs/phones don't break.
- `BreathTalk/Bridge/Sources/BridgeModel.swift` `subscribe()`: `sensorBio.hr.sink { forwarder.hr(t: Int64($0.0), bpm: $0.1) }`; add an `hrSamples` stat and show it in `BridgeView.swift` next to beats/PPG.
- Also forward `rr` as `{"type":"rr"}` for logging only (too slow for dots/dashes, useful as a sanity check).
- `LiveSession.swift` / `LiveSource.swift`: record `hr` to the session file and count it in the live status line.
- Done when: `breathtalk fake-bridge` can emit `hr` and `breathtalk live` shows an HR count rising ~1/s.

### 2. HR-based detector path
- In `BreathCore`, add an input mode that turns per-second HR into the same rise/climb features the `bbi` path uses (`BeatResampler` / `BBICleaner` style: clean outliers, resample to 4 Hz, band-pass). Reuse the existing classifier (`inhale` = min(climb, 1.5×rise), cutoff 2.25 s, uncertain 1.9–2.7 s) and the 7 s letter / 16 s word gaps; re-tune thresholds with `breathtalk sweep` on synthetic HR from `SyntheticPhysiology`.
- Source priority in live mode: `bbi` when beats arrive at ≥0.5/s, else `hr`, else PPG beats (task 3). Log which source is active.
- CLI flag `--signal auto|bbi|hr|ppg` (default auto) for `live` and `replay`.
- Done when: `breathtalk replay` on a synthetic HR script decodes "HI" and SOS, with tests.

### 3. Beats from raw PPG on the Mac (fallback)
- New `BreathCore/Signal/PPGBeatDetector.swift`: 12.5 Hz input, band-pass 0.7–3.5 Hz (`Biquad`), peak detection with refractory ~300 ms, parabolic interpolation for sub-sample timing, emit synthetic `bbi` intervals. Treat any gap > 1 s as a break: reset state, never bridge an interval across it.
- Feed it in live mode when `bbi` is sparse. Add `breathtalk replay --signal ppg` support.
- Done when: unit test on synthetic PPG at 60/90 bpm gets intervals within ±40 ms; replay of `live-20261205-000749.ndjson` runs without crashing and reports coverage.

### 4. Find and reduce the dropouts
- New CLI `breathtalk inspect <session.ndjson>`: per-stream counts, rate, gaps > 1 s (start, length), coverage %, SNR sentinel count, battery, connection events. Print a one-screen summary. Test with a small fixture written in the test (not a real session).
- Bridge: log band connect/disconnect and app foreground/background as `note` messages with timestamps so `inspect` can line gaps up with them. Keep `isIdleTimerDisabled` on while streaming (already there); add a visible warning in `BridgeView` if the app goes to background mid-stream.
- Add a third recording mode in the Bridge picker: `coherence` → `startCoherence(activityName: "BreathTalk", duration: 3600, minDuration: 0)` when `sensorBio.isCoherenceAvailable`, hidden otherwise. Also `detailed` → `recordDetailedBiometrics(duration: 3600, minDuration: 0)`. Forward `coherence` readings as a `note` for now.
- Done when: Bridge builds unsigned, the picker shows the new modes, and `inspect` explains last night's gaps.

## After the code (Steven, on device)
1. Charge the band past 50%. Phone unlocked, Bridge in front, phone within ~1 m of the band.
2. Run each mode (activity, meditation, coherence if shown, detailed) for 2 min, sitting still, then 10 deep inhales.
3. `breathtalk inspect` each session; keep the mode with the most `bbi` coverage, otherwise use `hr`.
4. Dots/dashes test, then "HI".

## Report back
Per task: files changed, tests added, test count, anything skipped and why. Then which signal source looks best from the fixtures.
