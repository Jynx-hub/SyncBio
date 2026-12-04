# Sensor Bio V2 band (model S2001)

Primary sources: product spec https://sensorbio.com/product/sensor-bio-v2/ , biometrics https://sensorbio.com/biometrics/ , sensor config https://sensorbio.com/integrations/sensor-configuration/ , validation https://sensorbio.com/science/validation/ , raw data https://sensorbio.com/integrations/raw-data/ . All are Sensor Bio's own statements. Items marked **[Hackathon]** come from organizers in Slack.

## Hardware at a glance
| Item | Spec |
|---|---|
| Form factor | Screenless wrist band, sealed one-size sensor + strap, ~1 oz (28 g), plastic housing. "No display, by design." |
| Optical | One multi-LED package: green ~530 nm, red ~655/660 nm, infrared ~940 nm; **two photodiodes**; 24-bit PPG front end (raw-data page) |
| Motion | 3-axis accelerometer, +/-8 g default, +/-16 g max. **No gyroscope, no GPS, no EDA** (comparison pages: "Sensor Bio V2 has no EDA and no gyroscope") |
| Temperature | Skin-temperature sensor on the underside, "accurate to +/-0.1 C"; one reading per minute by default |
| Sampling | PPG 50 Hz default, configurable 25 / 50 / 100 Hz per organization; accelerometer always on at 50 Hz |
| **Default duty cycle** | **45 s of PPG every 5 minutes at 50 Hz** (so raw PPG is not continuous at defaults) |
| Battery | 5-7 days at default duty cycle; 20% in ~15 min, full in 120-240 min; proprietary USB-C cable. **[Hackathon]** organizers told teams to charge every 2-3 days, so hackathon bands likely run a heavier config (inferred) |
| Storage | ~14 days on-device buffer (default); oldest overwritten; raw/high-frequency settings reduce it. Data only reaches the cloud after the phone app syncs |
| Connectivity | BLE 5.0 (phone needs BT 4.0+). No pairing/PIN; double-click button in app. iOS 18+/Android 10+ for the SDK |
| Durability | IP68 (1.5 m for 30 min). Operating temp -40 to +85 C. On-wrist detection (shuts off ~0.5 s after removal) |
| Controls | One side button, vibration motor (haptic), status LED |
| Regulatory | General wellness device; not FDA cleared/approved; FCC ID 2BTF2-S2001; IC 34896-S2001; CE/UKCA; RoHS/WEEE |

## What it measures (and where it is computed)
From https://sensorbio.com/biometrics/ :
| Metric | Unit | How | Computed |
|---|---|---|---|
| Heart rate | bpm | Beat-to-beat intervals from PPG (green); "standard export" ~every 5 min awake, every 2 min in sleep/workouts | On device |
| Resting HR | bpm | Lowest sustained HR during sleep | Cloud |
| HRV | ms, **rMSSD** (SDNN in spot checks) | From IBI, needs >=50 Hz PPG and a still wearer; overnight resting HRV from the lowest-activity sleep period | On device; resting in cloud |
| SpO2 | % | Red + infrared channels (both must be enabled); "wellness trend, not a medical oximeter" | Sensor Bio platform |
| Respiratory rate | breaths/min | Respiratory sinus arrhythmia in IBI; reports 6-40 br/min | On device |
| Skin temperature | C or F | Dedicated sensor; min/max/avg and deviation from the wearer's baseline; **not core temperature** | On device |
| Sleep | minutes per stage | Per-minute awake/light/deep/REM from HR, HRV, resp rate, motion; falls back to light/deep/wake if PPG sampling is too low for REM. Outputs start/onset/wake/end, efficiency, latency, time in bed, arousal count | Mobile app (sleep score in cloud) |
| Steps, distance, active calories/seconds | - | Accelerometer; step total every minute | On device |
| Spot check | HR, rMSSD, SDNN, mean RR, resp rate, stress index, LF/HF, Poincare SD1/SD2, SNR | >=3 min guided still reading in the app | Mobile app |
| Scores (0-100) | - | Activity, sleep, recovery composites | Cloud |

### How scores are computed (as documented; formulas are NOT published)
- **Activity score**: "a logarithmic combination of heart rate reserve, the cardiovascular effort, and musculoskeletal movement across the day" (V2 page).
- **Sleep score**: "sleep quality and duration from all overnight biometrics, auto-detected"; API doc says it reflects duration, deep sleep, efficiency, disturbances.
- **Recovery score**: "overnight readiness composite"; **appears only after a 5-night baseline**; naps do not count yet; API doc says based on resting HR, HRV, SpO2. `score_baseline` = rolling 30-day average over valid days. After calibration scores reflect "the wearer's own physiological changes."
- Claim: "Every score comes from the exported signal, so partners can rebuild any number from the data." Exact weights are **not documented** - inference: you can approximate but not reproduce them.
- Also in the SDK: circadian score, three-night sleep debt, recommended bedtime/wake time/duration, workout HR zones, VO2 max / max HR profile attributes.
- Optional "Algorithm Store" metrics in the dashboard: Stress Level, Cardiac Coherence, Training Load, Recovery Time, Workout Detection (https://sensorbio.com/platform/dashboard/).

## Accuracy (preliminary, algorithm library v8.11.0, Oct 2026, independent university exercise-physiology lab; healthy adults 20-60)
https://sensorbio.com/science/validation/
- Heart rate: 1.58 bpm average error vs 12-lead ECG at rest (94.9% of seconds within 5 bpm); 4.08 bpm in a hard exercise session; ~99% coverage.
- HRV (rMSSD, 45 s windows ~every 10 s): 6.73 ms average error at seated rest (r = 0.98 for session averages); not reliable with frequent ectopic beats; **validated at seated rest only**.
- Beat-to-beat: 5.17 ms average error; detects 86% of ECG beats, 4.5% false beats (misses far more common than additions).
- Breathing rate: 1.15 br/min average error vs metabolic cart; 90.3% coverage.
- Skin temperature: 0.58 C average error vs a skin patch (84% within 1 C); allow ~15 min after putting on. (Note: the hardware page says the sensor is +/-0.1 C; the validation shows larger real-world error vs a reference patch.)
- Steps: 93.1% of video-counted steps (F1 84.4%); day totals within +/-10% of other wearables on 21 of 33 days.
- No validation published for SpO2, sleep staging or the scores [not found].

## Capabilities to exploit
- Raw PPG (green/red/IR) + raw accelerometer via SDK live stream and the platform raw download. Raw PPG ts is in **nanoseconds**, amplitudes in arbitrary units; accelerometer ts in milliseconds, values in m/s^2.
- Sensor "states" (Passive / Triggered / Active) each with own sampling rate, wavelengths and duty cycle (configured by Sensor Bio per organization).
- Live stream in an active SDK session: HR, HRV, resp rate, IBI, raw PPG, SNR, motion.

## What it cannot do / limits
- No screen, no GPS, no gyroscope, no ECG, no EDA, no blood pressure or glucose; no diagnosis (not FDA cleared). Skin temp is surface temp, trend vs baseline only.
- HRV/resp need a **still** wearer and >=50 Hz sampling; motion corrupts optical signals; skin tone/fit effects acknowledged by the company ("fair accuracy across skin tones requires diverse validation cohorts").
- Raw channels are opt-in per organization, off by default; at default duty cycle PPG is 45 s per 5 min.
- Data only appears after phone sync; unsynced data stays on the band (~14-day buffer).
- Hardware cannot be changed by hackathon participants (Steven's note); configuration is set by Sensor Bio.
- Recovery score unavailable for the first 5 nights. Spot checks need 3 still minutes.

## Related devices
Legacy: Biostrap Evo, Kairos (Kairos validated vs ECG in 2025 Sensors paper). V3 is mentioned by the CEO but has no public specs. Noom Band is a white-label of V2-class sensing.
