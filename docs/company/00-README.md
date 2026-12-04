# Sensor Bio research pack (for the UT Silicon Hills x Sensor Bio hackathon)

Prepared Dec 4, 2026 (America/Chicago). Read-only research: Slack (connected workspace `shpxsensorbio-fld7697.slack.com`) + public web. I did **not** log in to the Sensor Bio platform, call any API, or post anything. Claude Code (`claude` CLI) is not installed on the box, so these docs were written directly.

## Index
| File | What it covers |
|---|---|
| `hackathon-intel.md` | Everything organizers said in Slack: schedule, prizes, data access, tips, open questions (no judging criteria were posted) |
| `company-overview.md` | Who Sensor Bio is (ex-Biostrap), mission, team, funding, Noom partnership, positioning, language they use |
| `product-v2-band.md` | V2 band (S2001) hardware specs, metrics, how they are computed, accuracy, limits |
| `platform-api-sdk.md` | Dashboard, REST API (auth, endpoints, gotchas), Mobile SDK, export limits |
| `data-and-csv-guide.md` | Export structure, CSV/raw fields and units, data-quality gotchas, analysis ideas |
| `competitors-and-market.md` | Whoop/Oura/Garmin/Apple/etc. (mostly Sensor Bio's own claims) + market/regulatory context |
| `project-opportunities.md` | 9 grounded project ideas with pitch, data, fit, scope; recommended combos |
| `_sources/` | Raw Slack text, the public OpenAPI spec (`swagger.json`), site text dumps (for grep) |

## Executive summary (10 bullets)
1. **Event:** Fri Dec 4 6 pm kickoff -> Sat build day -> **Sun Dec 6 4 pm submissions due** -> 5:30 pm setup -> 6 pm demos (**3 min pitch + 2 min Q&A**) -> ~8 pm winners, at 2511 San Gabriel St. (Slack #announcements, Dec 3 17:11)
2. **Prizes:** 1st $2,500 + paid summer internships at Sensor Bio; 2nd $1,500 and 3rd $1,000 + Garage Bio startup mentorship. (Slack, Nov 28)
3. **Judging criteria and submission method were never posted** - ask organizers immediately. Only hint: "the best projects will probably use data from more than one person."
4. **Sensor Bio = ex-Biostrap**, Austin B2B "infrastructure layer for wearables": raw PPG + SDK/API + dashboard + white-label. CEO Bruce Smith (since Feb 2026); co-founder Sameer Sontakey is Chief AI & Algorithms Officer. Their line: "truth over interpretation", "Not a black box."
5. **Biggest recent proof point:** Noom Band (announced Nov 16, 2026) is built on the Sensor Bio SDK + API - a partner-embedded wellness feature is the model judges will recognize.
6. **V2 band:** green/red/IR PPG (2 photodiodes), 3-axis accel, skin temp; no gyro/GPS/ECG; PPG default **45 s every 5 min at 50 Hz** (raw is bursty, not continuous); 5-7 day battery spec (organizers said charge every 2-3 days).
7. **REST API is open and documented** (OpenAPI at developers.sensorbio.com/swagger_3_0.json): HTTP/2 only, `Authorization: APIKey ...`, per-user `user_id`, no documented rate limits or webhooks. **V2 raw data is NOT served over REST** (dashboard job or SDK only); the `timeseries` endpoints are marked discontinued as of Sep 30, 2026 (verify).
8. **Data caveats:** raw exports max 7 days/job (~5 GB for the cohort), computed metrics 30-31 days; data appears only after phone sync; recovery needs a 5-night baseline; skin temp isn't in REST; V2 has no gyroscope though the export menu lists it.
9. **Regulatory guardrail:** V2 is a general-wellness device, not FDA cleared. Frame outputs as wellness trends (Whoop got an FDA warning letter in 2025 over blood-pressure estimates).
10. **Best-fit project direction:** multi-person, explainable, raw-signal-aware insight (e.g., "Show Your Work" cohort recovery explainer, Hackathon Vitals live dashboard, or a PPG quality lab), kept to what 3 people can ship by Sunday 4 pm. See `project-opportunities.md`.

## Confidence notes
- Company/product claims are from Sensor Bio's own site (marketing); validation is "preliminary" from an independent lab (Oct 2026).
- Funding amounts, pricing, judges, rubric, org sensor configuration: **not found**.
- Items tagged [Inferred] or [Uncertain] in the docs are my reasoning, not source facts.
