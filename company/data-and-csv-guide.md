# Data and CSV guide

Sources: schema facts supplied by the parent (from Steven's own dashboard exports - I could not see the files), Sensor Bio public docs (https://sensorbio.com/biometrics/ , /integrations/raw-data/ , /product/sensor-bio-v2/ , OpenAPI https://developers.sensorbio.com/swagger_3_0.json), and Slack (#announcements). Anything not confirmed from a real file is marked **[Inferred]**. Run `head -3` on each CSV and `README.txt` / `manifest.csv` in the ZIP before trusting any column below.

## 1. Two kinds of export (Data Download Jobs)
| | Computed metrics | Raw sensor data |
|---|---|---|
| Window per job | 1-30 days (dashboard allowed 31) | 1-7 days |
| Users | all org users (38-42 seen) | choose users (Slack steps: Remote Monitoring -> select wearer -> Download -> Raw sensor data) |
| Contents | ZIP with folders `activity/`, `biometrics/`, `sleep_and_scores/`, `workouts/`, `no_data/` + `manifest.csv` + `README.txt`; ~99 CSVs for 38 users | Per-user files for IBI, Accelerometer, Gyroscope, PPG, Skin Temperature (dashboard options) ; ~5 GB for the 7-day cohort pull |
| Format | CSV (or JSON); <= 2 GB per file | CSV (or JSON) |
| Delivery | emailed link + Data Download Jobs page | same |
| Notes | The job emails go to the address entered (pre-filled address had a typo "ortaga" in Steven's session) | Raw is opt-in per organization |

## 2. Computed-metrics CSVs
Known: `sleep_and_scores` sleep CSV columns start
`user_id, date, tz_offset_mins, start_time, end_time, sleep_onset_time, wakeup_time, total_time_in_bed_minutes, awake_minutes, light_sleep_minutes, deep_sleep_minutes, rem_sleep_minutes, arousal_count, sleep_latenc[y...]` ... (rest truncated in the facts I was given; likely sleep efficiency, scores and nightly biometrics - **[Inferred]**).
Likely field meanings (from the REST sleep schema, which mirrors these names: `awake_time_mins, light/deep/rem_sleep_mins, arousal_count, fall_asleep_mins, sleep_onset, wakeup_time, tz_offset, avg_heart_rate, score, sleep_accounting, disturbances`):
- `date`: the user's **local wake-up date** the night is attributed to (API doc: sleep belongs to the date the user woke up).
- `tz_offset_mins`: minutes from UTC at capture; add to UTC epoch to get local clock time.
- `start_time`/`end_time`: in-bed window; `sleep_onset_time`/`wakeup_time`: asleep window. Epoch units (ms vs s vs ISO) - **check the file** (API uses Unix ms UTC).
- Stage minutes sum approx to time in bed minus latency.
Other folders (**[Inferred]** from the API and dashboard columns):
- `biometrics/`: heart rate, HRV (rMSSD ms), SpO2 %, respiratory rate, skin temp, resting HR / resting HRV, at about 5-min cadence awake and 2-min asleep.
- `activity/`: steps (per-minute), distance, calories, activity minutes, activity score.
- `workouts/`: detected workout sessions (type, start/end, avg/min/max HR, calories, zones).
- `no_data/`: users in the org with no data in the window (important: don't treat them as zeros). Dashboard shows many blank rows.
- `manifest.csv`: index of files per user/type; use it to join.
Dashboard "Remote Monitoring" columns: Recovery, Sleep, Activity (scores 0-100), Steps, Calories, HRV, RHR, Resp.

## 3. Raw sensor CSVs
From https://sensorbio.com/integrations/raw-data/ :
| Stream | Columns | Units |
|---|---|---|
| PPG | `ts, green, ir, red` | `ts` **nanoseconds**; amplitudes arbitrary units (24-bit front end), **unfiltered** |
| Accelerometer | `ts, x, y, z` | `ts` **milliseconds**; m/s^2, +/-8 g default |
| IBI (beat-to-beat) | **[Inferred]** timestamp + interval ms | derived on device; 86% of ECG beats detected at rest (validation) |
| Skin temperature | **[Inferred]** timestamp + value | ~1 reading per minute; surface temp |
| Gyroscope | listed in the export dialog, **but the V2 has no gyroscope** (https://sensorbio.com/integrations/raw-data/ FAQ) - expect an empty/absent file |
Sampling: PPG 50 Hz default (25/50/100), **but default duty cycle is 45 s of PPG every 5 min**, so raw PPG arrives as ~45 s bursts, not a continuous waveform, unless the hackathon org is configured otherwise (unknown - ask Sensor Bio). Accelerometer is always on at 50 Hz (https://sensorbio.com/platform/wearable-api/).

## 4. Data quality gotchas
1. **Sync lag**: data exists only after the phone app uploads it. The last day of any export (e.g. Dec 4 partial) is incomplete/rolling. Re-pull before the demo; organizers stress daily sync (#announcements 2026-11-28 17:59).
2. **Time zones / date attribution**: timestamps are UTC; sleep is keyed to local wake date. A band synced abroad or a phone tz change shifts `tz_offset_mins`.
3. **Recovery needs 5 nights**; the first nights are missing or zero. Scores can be absent or 0 when data is unprocessed (API doc). Do not impute them as real zeros.
4. **Units/cadence differ by stream** (ns vs ms; per-minute steps vs 5-min HR).
5. **Wear gaps**: charging every 2-3 days (organizers) creates multi-hour gaps; HRV/resp only reported when still and signal is clean (HRV needs >=50 Hz and a still wearer). Missing is not zero.
6. **Naps** appear as extra sleep sessions per date; the "main sleep" is the longest. Recovery excludes naps.
7. **Skin temperature** is relative to the wearer's baseline, not core temp; allow ~15 min after donning.
8. **Validation scope**: HR/HRV/IBI/resp were validated at seated rest (healthy adults 20-60); HRV not reliable with ectopy; exercise HR error ~4 bpm. SpO2 and sleep staging have no published validation (https://sensorbio.com/science/validation/).
9. **Small, young, self-selected cohort** (38-42 user accounts in the exports; organizers mention "twenty devices" and 25 activation codes, so many accounts may have little or no data - check `no_data/` and `manifest.csv`): beware overfitting; use within-person baselines and leave-one-person-out validation.
10. **Privacy**: this is real health data on classmates. Org may be set to anonymized IDs (`anonymize_ids` in raw export). Don't publish identifiable per-person charts in a public repo or demo without consent (steven already pushed a **private** repo, Jynx-hub/SyncBio).
11. Scores are composites with undisclosed weights; use underlying metrics if you need explainability. Company claim: "partners can rebuild any number from the data" (V2 page).
12. Duplicate users across the two exports (38 users earlier, 42 later) - join on `user_id`, not file order.

## 5. Analysis ideas the data supports (see project-opportunities.md for full pitches)
- Cohort baselines: per-person z-scores for HRV, RHR, resp, skin temp vs 30-day baseline.
- Sleep regularity (bedtime SD), social jet lag, sleep debt, stage proportions vs age/gender-free peer distribution.
- Recovery drivers: regress next-day recovery/HRV on prior-day activity, bedtime, late steps; lagged correlations.
- Anomaly detection: deviation in RHR/HRV/resp/skin temp (illness-like pattern "early warning" - wellness only, not diagnosis).
- Raw-signal quality: PPG SNR per user/day, motion-artifact detection from accelerometer, wear-time estimation.
- Beat-to-beat analysis from IBI: Poincare, LF/HF, rMSSD by window; compare to the device's reported HRV.
- Adherence / wear-time analytics (what the dashboard already shows) as an operator tool.
- Group-level storytelling: cohort sleep/stress trends across the hackathon weekend itself (live-ish demo if bands keep syncing; **[Inferred]**, depends on who keeps wearing and syncing).
