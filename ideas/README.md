# SyncBio project ideas (Dec 4, 2026)

Rules for every idea:
- Must use the hackathon CSV data. No firmware or hardware changes.
- Ignore the organizers' example ideas: heartbeat-to-music, running playlist that follows heart rate, breathing-controlled game, how sleep changes during finals, recovery coach or fatigue alert, study planner that adjusts when you're tired.
- Health data stays private. Raw data never goes in git.

Judging (kickoff deck): **Inventive** (is it new?), **Innovative** (does it solve a real user problem?), **Health Outcome** (could it improve or save lives?). 3 min pitch + 2 min Q&A, majority vote.
Slack hint: "The best projects will probably use data from more than one person."

---

## 1. Parkinson's early warning (backup)
Flag early signs of Parkinson's from the band, before diagnosis. Wording is always "worth mentioning to a doctor", never a diagnosis.

Signals:
- **Resting tremor**: a steady 4-6 Hz rhythm in the 50 Hz accelerometer while the wearer is still.
- **Movement during REM sleep** (acting out dreams), one of the strongest early signs. Uses sleep stages + motion.
- **Lower HRV**, as supporting evidence (autonomic involvement).

Why it scores:
- Inventive: existing tools (StrivePD on Apple Watch, the PKG watch) track people already diagnosed; no wearable does early warning.
- Innovative: diagnosis comes late; senior living (a Sensor Bio target market) already puts bands on residents.
- Health outcome: earlier treatment and exercise.
- Uses raw data (fits Sensor Bio's "truth over interpretation") and the SDK motion stream for a live fake-tremor demo.
- Background: a 2023 Nature Medicine study on UK Biobank wrist accelerometer data flagged people up to ~7 years before diagnosis.

Fixes needed:
- **Multi-person**: use all ~38 wearers as the healthy baseline. Report the false-alarm rate on 38 healthy people over two weeks as our honest validation number.
- **REM may not exist in our data**: the band falls back to light/deep/wake when PPG sampling is too low. If so, drop the REM signal.

Check first:
1. Does the raw export include accelerometer at 50 Hz?
2. Do the sleep files contain REM?

Risks: nobody in the data has Parkinson's (we demo the detector, not proof); raw pull is ~5 GB per 7 days (script it); topic is serious, so the live demo carries the fun.

## 2. Breath language (for people who can't speak) - CHOSEN
Added by Steven, Dec 4. Track the wearer's breathing; specific inhale/exhale patterns map to words or letters, which are shown on screen so a person who can't speak can communicate.

**Decision (Dec 4, 9:12 PM CT): going forward with this idea.** We detect each inhale and exhale with our own code instead of relying on Sensor Bio's breathing-rate number, and we don't change the organization's sensor settings.

How it works:
- **Signal A, heartbeat timing:** read the live beat-to-beat interval (IBI) stream from the SDK. Heartbeats speed up on each inhale and slow on each exhale (respiratory sinus arrhythmia). Filter the IBI series to the breathing band (roughly 0.05 to 0.5 Hz), then mark each peak and trough as an exhale or inhale. Slow, deliberate breaths make this much stronger.
- **Signal B, motion:** with the wrist resting on the chest or stomach, the 50 Hz accelerometer rises and falls with each breath. Low-pass filter, then detect peaks. Lower delay and cleaner than signal A.
- **Fuse both** when available, and show a live signal-quality indicator.
- **Encoding:** long vs short breaths as Morse-style symbols, plus a short phrase board (yes, no, pain, water, help, call nurse) and word prediction so common messages take only a few breaths.
- **Personal calibration:** a 1-minute setup learns each person's normal breathing so deliberate breaths stand out. The CSV data from all wearers sets the normal range of breathing-driven heart-rhythm swings, which covers the CSV requirement and the multi-person hint.
- **Why our own detection is the inventive part:** Sensor Bio's breathing rate is a per-minute average computed on the band and can't be configured to report individual breaths.

Notes to check before committing:
- **Overlap risk**: the organizers' examples include a "breathing-controlled game". This is communication, not a game, but the pitch has to make that difference obvious.
- **Signal**: the band reports breathing *rate* (derived from the optical sensor and motion), not individual breaths. Detecting each inhale/exhale live would need the SDK's raw PPG/motion stream, and the default PPG duty cycle (45 s every 5 min) is too sparse. Confirm with a Sensor Bio engineer whether breath-by-breath timing is possible from the wrist.
- **SDK check (Dec 4, from sensorbio.com/integrations/sdk and /science/biometrics)**: no airflow or breath-speed (m/s) output exists. Breathing rate is breaths per minute, computed on the band from the way beat-to-beat heart intervals speed up on each inhale and slow on each exhale (respiratory sinus arrhythmia), and needs clean intervals at 50 Hz+. The live SDK stream during an active recording includes HR, HRV, respiratory rate, beat-to-beat intervals, raw PPG and motion. Workable path: read inhale/exhale phases ourselves from the live beat-to-beat stream, using slow deliberate breaths (long vs short, Morse-style), with word prediction to make it usable. Expect a few seconds per symbol. PPG can be set to continuous capture per organization; ask whether an active SDK session already streams continuously.
- **Is a demo buildable with the SDK today?** Yes on paper: the live stream documents beat-to-beat intervals, motion, raw PPG and respiratory rate. Risks: SDK 4.0.0 is in "guided rollout" with some symbols still being finalized; needs a native app (iPhone on iOS 18+ via Xcode, or Android) plus a tiny backend that swaps the SDK key (`sbsk_...`, never in the app) for a single-use `sdk_token` at `POST /sdk/v1/token`; the built-in respiratory-rate number is per minute and too averaged, so we detect each inhale/exhale ourselves.
- **Fallback signal: wrist on chest or stomach.** The accelerometer is always on at 50 Hz. Resting the wrist on the chest or stomach makes the band rise and fall with each breath, giving a direct, low-delay breathing signal. Natural for someone lying in a hospital bed.
- **Self-test without an engineer (tonight):**
  1. Start a spot check in the Sensor Bio app (3+ min, hold still). Breathe ~1 min slow and deep, ~1 min normal, then long-short-long. Spend 30 s of it with the wrist on the stomach. Note the start time.
  2. Dashboard: Remote Monitoring -> wearer -> Download -> raw sensor data for today, with beat-to-beat interval (IBI) and accelerometer files.
  3. Plot the IBI series and the accelerometer. A clear rise and fall with each slow breath means the signal is usable.
  4. Check the dashboard's Customizations page for the org's sensor settings (is PPG capture continuous?).
  5. Backup: ask Sensor Bio staff in the event Slack help channel.
- **Go/no-go plan:** Sat morning, first job is a bare-bones app streaming live from one band. If it works by ~noon Sat, commit. If not, demo by replaying recorded data as if live.
- **CSV requirement**: needs a clear use of the CSV data (for example, learning each person's normal breathing so deliberate patterns stand out).
- Health outcome: communication for people with ALS, stroke, or after intubation.

## 3. Other ideas from tonight
- **Who got sick first**: find the night each person's resting HR, skin temp and breathing rate broke from their own normal, then order those breaks into a likely spread chain. Needs a real illness in the 7-15 days of data.
- **Useful from night one**: build a new wearer's baseline from the most similar people in the group, replacing it as their own data comes in. Fixes the 5-night recovery-score cold start.
- **Missing data as a warning sign**: changes in wear and sync habits, plus drifting body readings, as an early flag (senior living).
- **60-second illness check (SDK)**: live reading compared to the person's own CSV baseline.
- **Live team illness map (SDK)**: several bands streaming to one screen, colored by distance from each person's baseline.
- **Chemo fever / sepsis early warning**: rising HR, breathing rate, temp change and falling HRV in immune-suppressed patients at home.
- **Heart failure flare-ups**: nighttime breathing rate and resting HR creep up days before hospitalization.
- **Opioid overdose**: slowed breathing and falling SpO2; needs SDK live readings (default sampling too sparse).
- Skip: sleep apnea and AFib (Apple and Samsung already cover them).
