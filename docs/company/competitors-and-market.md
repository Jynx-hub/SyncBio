# Competitors and market context

**Bias warning:** most competitor facts below come from Sensor Bio's own comparison pages (https://sensorbio.com/comparison/ , "last updated November 12, 2026"), which are marketing and phrase competitors' gaps as "not listed on their public docs" rather than "not available" (Whoop/Apple/etc. may offer raw data to licensed partners). Treat as Sensor Bio's pitch, not neutral fact. Outside facts are cited separately.

## Where Sensor Bio positions itself
Not a consumer brand. The pitch: **a device platform (own hardware + raw signal + SDK/API + dashboard + white-label)** rather than an **aggregator API** that pulls summaries from consumer devices people already own (https://sensorbio.com/platform/wearable-api/). Comparison table (Sensor Bio's claims):
| Product | Raw PPG / multi-wavelength | SDK / API | White-label | Sensor Bio's note |
|---|---|---|---|---|
| **Sensor Bio V2** | Raw green/red/IR + accel (SDK stream, org download) | iOS/Android SDK, REST | Native | lowest relative cost on its own table (claim) |
| WHOOP 5.0 / MG | Public API gives scored Recovery/Strain/Sleep; raw PPG/IBI not listed | OAuth summary scopes | Not listed | "membership product for athletes" (https://sensorbio.com/comparison/sensor-bio-v2-vs-whoop/) |
| Oura Ring 4 | Cloud API v2: daily scores, 5-min HR; raw not listed | Cloud API | Not listed | ring form factor |
| Garmin Venu 3 | Health SDK lists IBI/live HR for enterprise partners; raw PPG not listed | Connect, Connect IQ, Health SDK | Not listed | |
| Apple Watch (S12) | HealthKit derived samples; raw PPG not a HealthKit type; SensorKit PPG gated to Apple-approved research studies and cannot develop commercial products | HealthKit/SensorKit | No | |
| Google Fitbit | Google Health API derived metrics; "legacy Fitbit Web API turned off Nov 2, 2026" (per Sensor Bio) | Google Health API | No | |
| Polar 360 | Raw PPG + accel (50 Hz) via a separate B2B SDK license | Polar BLE SDK | OEM licensing | |
| Empatica EmbracePlus | FDA-cleared research wearable; raw PPG/ACC/EDA/ECG export; Avro | Research Portal, REST, BLE SDK | not listed | V2 has no EDA, no gyro |
| Corsano CardioWatch 287-2B | BLE SDK with Corsano Connection Package | | not listed | |
| Hume Band 2.0, Ultrahuman Ring AIR | raw not listed | none public / not listed | no | |
Individual pages: https://sensorbio.com/comparison/sensor-bio-v2-vs-{whoop,oura,garmin,apple-watch,fitbit,empatica,corsano,hume,polar-360,polar-verity-sense,ultrahuman}/

Sensor Bio's stated wins: configurable raw data, full-access SDK/API, remote-monitoring suite, white-label from day one. Where competitors win (their own admissions): WHOOP for athletes who want coaching in one app; Empatica has FDA clearance and EDA.

## Clinical RPM providers (adjacent market)
Not researched in depth; I found only that Sensor Bio hired RPM veteran Ken Nelson (iRhythm, BioTelemetry, Bardy) as an advisor in July 2026 (https://sensorbio.com/press/), signalling intent to move toward remote patient monitoring - but V2 is **not FDA cleared**, so any RPM-style use is wellness/research only. Clinical RPM vendors (e.g., iRhythm patches, BioTelemetry) are FDA-cleared diagnostic services; name-checks only, no data pulled [not researched].

## Market and regulatory context (outside sources)
- Wearable medical devices market estimated **$55.7B (2026)**, growing 15.4% CAGR to $114B by 2031 (Mordor Intelligence, https://www.mordorintelligence.com/industry-reports/global-wearable-medical-device-market-industry). One analyst estimate; treat as rough.
- **WHOOP** raised $575M at a **$10.1B** valuation (WSJ, https://www.wsj.com/articles/whoop-raises-575-million-at-10-1-billion-valuation-despite-fda-rift-7337178f; search result only, date not verified - search summary said March 2026). FDA sent WHOOP a warning letter on **July 14, 2025** saying Blood Pressure Insights is an uncleared medical device (https://www.fda.gov/inspections-compliance-enforcement-and-criminal-investigations/warning-letters/whoop-inc-709755-07142025).
- **Oura** IPO roadshow Sept 2026 targeting a **$15.62B** fully diluted valuation, 3.6M rings sold in 12 months to June 30, nine-month revenue about $1.21B (+74% y/y), ~5.7M paid members expected by end of FY2026 (Reuters via https://www.investing.com/news/stock-market-news/smart-ring-maker-oura-shareholders-look-to-raise-up-to-22-billion-in-us-ipo-4908799 ; MedTech Dive https://www.medtechdive.com/news/oura-seeks-to-raise-up-to-22b-in-ipo/830954/).
- **FDA general wellness guidance** was revised Jan 6, 2026: low-risk, non-invasive wearables qualify if used only for wellness (not diagnosis/screening/monitoring/treatment) and do not prompt clinical action (summary via Covington https://www.cov.com/news-and-insights/insights/2026/01/fda-issues-revised-guidance-on-general-wellness-products ; original policy https://www.fda.gov/media/90652/download). Takeaway for a hackathon demo: **phrase outputs as wellness trends, never diagnoses** - exactly Sensor Bio's own language.
- Trend: wearables moving toward metabolic/GLP-1 programs (Noom Band, Nov 2026), AI health models, employer/health-plan bundling, and raw-signal access for research/AI (Sensor Bio's "AI development" framing).

## Implications for the project
- Judges from Sensor Bio will care about **raw signal / data-behind-the-score** and **partner-style value** (could this ship inside a Noom-like program?).
- Avoid claims competitors were slapped for (blood pressure, disease detection).
- A cohort-level insight tool beats a single-user clone of Whoop/Oura, which Sensor Bio can't beat on consumer polish; differentiate on **transparency, raw data, multi-person analysis**.
