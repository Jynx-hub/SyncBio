# Q&A log: Dec 4, 2026 (kickoff night)

Answers from the SyncBio Hackathon chat, so the whole team has them. Sources are Sensor Bio's public site and docs, the event Slack, and the kickoff deck (see `company/` for the full research).

## About Sensor Bio
**Who do they sell to?** Business-to-business only. Two kinds of buyers: (1) organizations running an ongoing health program for many people, such as Noom (Noom Band, announced Nov 16, 2026, the only publicly confirmed company building on the platform), enterprise wellness, health plans, athlete monitoring, senior living, workforce safety and defense; (2) research teams studying one question (where the Biostrap-era customers such as Stanford, NASA and Gatorade came from). Common thread: a specific health goal, a group of people, and a need for raw data instead of a consumer app's scores.

**Do they change how the band works per customer?** Yes, within limits. Same hardware, but each organization sets: heart-sensor sampling rate (25/50/100 Hz), duty cycle (default 45 s every 5 min, up to continuous), light colors, accelerometer logging, skin temperature, recording triggers, data retention, branding (white-label), and what the dashboard and reports show. "More than 100 device configurations." Organizers say charge every 2-3 days vs the 5-7 days spec, which suggests our bands may run a heavier setting (unconfirmed).

**Do they track across groups?** Yes. The Remote Monitoring dashboard has one row per person (last night's sleep, HRV, resting HR, breathing rate, skin temp, wear time), on track / at risk / off track adherence, daily or weekly email reports, and **Signal Studio** threshold alerts per person (for example HRV < 45 and resting HR > 64 for 3 days).

**Gaps we found (from the outside):**
- Alerts check each person against fixed numbers; nothing found that looks for patterns across people or compares someone to their own normal.
- Raw data isn't on the REST API; downloads are capped at 7 days and arrive as an emailed ZIP; skin temp isn't in the API.
- Missing data is left to the customer (data only uploads after phone sync; no explanation of why data is missing or how much to trust a reading).
- Default heart sensor duty cycle leaves gaps in raw data.
- Recovery scores need 5 nights before they work.
- The wearer depends on whatever app the customer builds.

## About the SDK
**What can it stream?** During an active recording: heart rate, HRV, SpO2, breathing rate, beat-to-beat intervals (IBI), raw heart-sensor (PPG) data, signal quality (SNR) and motion. iOS (Swift, iOS 18+, Xcode 16.3+) and Android (Kotlin, minSdk 29), version 4.0.0, in "guided rollout" with some parts still being finalized. Full reference: https://developers.sensorbio.com/sdk/

**Can it measure breath speed or airflow (m/s)?** No. A wrist band can't measure air moving. Breathing rate is breaths per minute, computed on the band from the way heartbeats speed up on each inhale and slow on each exhale.

**Can we change how often the breathing-rate number updates?** No setting for that. Continuous capture would make it appear more often, but it's still one number over several breaths. Org settings also apply to every team's bands, so we don't change them (close to the no-hardware-changes rule). We detect individual breaths ourselves from IBI or motion.

**Is a live demo buildable with the SDK today?** Yes on paper. Risks: early-release SDK, needs a native phone app plus a small server to issue the single-use SDK token, and Sensor Bio's breathing-rate number is too averaged for per-breath detection.

**How do we check the signal without an engineer?** Run a spot check in the app with a known breathing pattern (plus 30 s wrist on stomach), download the raw IBI and accelerometer files from the dashboard, and plot them. Backup: ask Sensor Bio staff in the event Slack help channel.

## Ideas and decisions
- Ignore the organizers' example ideas (heartbeat-to-music, running playlist, breathing-controlled game, sleep during finals, recovery coach or fatigue alert, study planner that adjusts when tired).
- Disease ideas considered: chemo fever and sepsis, heart failure flare-ups, opioid overdose, Parkinson's (now the backup). Skip sleep apnea and AFib (Apple and Samsung already cover them).
- **Chosen (9:12 PM): Breath language.** Our own per-breath detection; motion (wrist on chest) is the main demo signal and heartbeat timing is the backup.
- **Open dataset?** Add one, don't replace ours: the hackathon CSVs are required. BIDMC PPG and Respiration or CapnoBase (PhysioNet) give a measured breathing signal to validate detection against.
- **Do we need the spot check before building? (9:42 PM)** No, start now. The screen, phrase board, replay mode, decoder and public-dataset testing don't depend on it, and the motion signal is low-risk. Saturday morning's live-stream attempt is the real check. Run the spot check anyway if it's quick, to get real data for replay mode.

See also: `project/README.md` (the plan), `project/work-split.md` (roles), `ideas/README.md` (all ideas), and the [issues](https://github.com/Jynx-hub/SyncBio/issues).
