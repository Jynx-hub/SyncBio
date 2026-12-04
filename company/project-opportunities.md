# Project opportunities (grounded in what Sensor Bio publishes and what organizers said)

**What the organizers hinted at:** "The best projects will probably use data from more than one person" and "more people and more days means better patterns, more reliable models, and a stronger demo" (#announcements 2026-12-03 12:17). Judging rubric is unknown (see hackathon-intel.md). Time budget: submissions due **Sun Dec 6, 4 pm**; demo = 3 min + 2 min Q&A. Hardware can't be modified; the project must do something with the CSV data; full API/SDK access. Keep outputs "wellness trends", never diagnoses (Sensor Bio is not FDA cleared).

Scope scale: S = ~6 h of one dev, M = ~12-16 h, L = ~24+ h (risky for a 48-h event with 3 people).

## Top picks
### 1. "Show Your Work": explainable recovery for the whole cohort  (M) - recommended
- **Pitch:** Every score on a wearable is a black box; this app opens the box - for every participant it rebuilds a Recovery estimate from HRV, resting HR, resp rate, sleep and skin temp vs the person's own baseline, shows which factor moved the number, and compares it with Sensor Bio's own recovery score.
- **Data:** computed CSVs `biometrics/`, `sleep_and_scores/` (HRV, RHR, resp, sleep stages, scores) for all 38-42 users; optionally REST `/v1/scores/recovery/details` for the official score + baseline.
- **Why it fits:** Sensor Bio's literal doctrine is "truth over interpretation" and "every score ships next to the raw signal it was built from". Multi-person (cohort percentile view). Honest-ML angle: leave-one-person-out validation.
- **Build:** pandas/duckdb on the CSVs -> per-user baselines + regression/GBM -> small web UI (Streamlit/Next.js) with a per-person "why" waterfall and cohort view. Risk: recovery appears only after 5 nights and may be sparse early in the data.

### 2. "Hackathon Vitals": a cohort sleep/stress/recovery dashboard for the event itself  (M)
- **Pitch:** A live, opt-in, anonymized wall display showing how 40 builders' sleep, HRV and resting HR change from the pre-event baseline across the 48-hour build - plus a team "burnout meter."
- **Data:** baseline Nov-Dec computed CSVs + REST polling (`/v1/biometrics`, `/v1/sleep`, `/v1/steps`) during Dec 4-6 for fresh data; org API key from the dashboard.
- **Why it fits:** shows the platform's value for populations (their Remote Monitoring pitch), uses data from many people, and the audience (judges) is wearing the story. Demo is immediate and visual.
- **Build:** Python/Node backend polling REST with HTTP/2, store in SQLite, front-end charts. Risks: sync lag (data only after phone sync), privacy (use anonymized IDs, opt-in), REST `timeseries` endpoints are flagged discontinued so rely on `/v1/biometrics`.

### 3. "Signal Doctor": PPG quality and trust meter from raw data  (M-L)
- **Pitch:** Tells you which of your HRV and heart-rate readings to trust by scoring each PPG window's signal quality and motion artifact, and re-derives HR/IBI/HRV from raw green/red/IR to compare with the device's outputs.
- **Data:** raw exports (`ts,green,ir,red` at 50 Hz in ~45-s bursts by default; accelerometer `ts,x,y,z`), IBI file, and computed HRV/HR CSV; across multiple users (7-day limit per job).
- **Why it fits:** raw multi-wavelength PPG is *the* differentiator (homepage, "Raw PPG access"); company publishes about PPG signal quality and skin-tone validation, so judges are primed for it. Cohort angle: signal quality by wear tightness/activity/time of day.
- **Build:** scipy bandpass + peak detection + SNR, accelerometer-based motion mask, comparison plots. Risks: needs 5 GB raw pull; bursts are short; cannot claim clinical accuracy; unfamiliar signal processing.

## More ideas
### 4. Sleep regularity and "social jet lag" map for students  (S-M)
- **Pitch:** Shows how regular each person's sleep timing is, estimates social jet lag (weekday vs weekend midpoint) and ties it to next-day HRV/recovery; cohort leaderboard of "most consistent sleeper."
- **Data:** `sleep_and_scores/` (start/end/onset/wakeup, stage minutes, tz offset), HRV/RHR. **Why:** sleep is Sensor Bio's "deepest SDK surface" (sleep debt, circadian score are SDK features); easy to explain in 3 min. Weak: only ~1 month of data, one weekend of social-jet-lag samples per person.

### 5. Baseline-deviation "early signal" detector (wellness only)  (M)
- **Pitch:** Flags days when resting HR, HRV, respiratory rate and skin temp drift together from a person's own baseline, like a smarter Signal Studio rule, with a plain-language nudge.
- **Data:** biometrics + sleep CSVs. **Why:** Signal Studio and "adherence/at risk" are core dashboard products; multi-signal rules are their stated feature. Risk: ~1 month of healthy students may contain few true events; ground truth absent - evaluate with injected anomalies/self-reports and be explicit about it. Never call it illness detection (regulatory language).

### 6. "Coach in a Box": LLM weekly coaching summaries from the CSVs  (S-M)
- **Pitch:** A Noom-style behavior nudge engine - plain-language weekly insight per person ("HRV trended up, bedtime moved 40 min later on Fri/Sat") with one actionable suggestion, grounded in the actual numbers and cohort comparisons.
- **Data:** computed CSVs (sleep, HRV, steps, activity); optional REST. **Why:** mirrors the product's Coaching Insights and the Noom Band use case (sleep + activity + cardio feeding a behavior-change engine; Noom reported members sleeping 90 min/week more). Easy to demo; risk is generic LLM text - ground every sentence in a computed fact and show the source number.

### 7. Next-day recovery predictor with honest evaluation  (M)
- **Pitch:** Predict tomorrow's recovery from today's activity, bedtime and last night's sleep, with leave-one-person-out cross-validation and calibration plots; shows when the model should abstain.
- **Data:** activity, sleep, recovery from CSVs for ~40 users x ~30 days (~1,200 rows at best; many missing). **Why:** "reliable models" is exactly the organizers' language; honest uncertainty is memorable. Risk: tiny data; recovery is a composite of the inputs (leakage if you include same-night HRV/RHR) - use only lagged features.

### 8. Operator "Adherence Copilot"  (S)
- **Pitch:** Auto-triage which participants' data is incomplete (not synced 3+ days, low wear, low battery) and draft nudge messages - using `/v1/device-info` last upload + battery.
- **Why:** it is literally what their dashboard sells for studies ("who needs a nudge before data goes missing"). Lower novelty but quick; could be a utility inside a bigger project.

### 9. Mobile SDK mini-app: live HRV / breathing coach  (L)
- **Pitch:** Native app streams live IBI/HR/HRV through the SDK and guides paced breathing with real-time HRV biofeedback (HRV biofeedback is in their blog).
- **Why:** shows the live stream and SDK. **Risk:** SDK v4.0.0 is "guided rollout" with symbols still being finalized, needs iOS 18/Xcode 16.3 or Android 29+, org SDK key, token backend; and the project must also use the CSV data. Probably too heavy unless a teammate has native experience.

## Suggested combos for a 3-person, 48-hour team
- **Safest strong demo:** #1 (core engine) + #6 (coaching text) + a polished cohort view. Rely on CSV + a bit of REST.
- **Most "on-brand with raw data":** #3 plus the #1 UI to explain what the signal looks like.
- **Most visual live demo:** #2 with an anonymized wall display; keep #1's explainability panel as the differentiator.

## Quick checklist before building
1. Ask Sensor Bio engineers: hackathon org sensor config, judging rubric, whether the API/timeseries endpoints work today.
2. Re-pull the computed CSVs Saturday evening (sync lag) and the raw files early (jobs took ~30+ min per 7-day pull).
3. Keep health data private; use anonymized IDs; no diagnosis language.
4. Prepare a 3-minute story: problem -> raw signal -> insight on a cohort -> "this could ship inside a partner's app".
