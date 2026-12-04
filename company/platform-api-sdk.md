# Sensor Bio platform, REST API and Mobile SDK

Sources: public OpenAPI spec behind https://developers.sensorbio.com (Scalar viewer; raw spec https://developers.sensorbio.com/swagger_3_0.json), https://sensorbio.com/integrations/api/ , /integrations/sdk/ , /integrations/raw-data/ , /platform/dashboard/ , /platform/wearable-api/ . I did **not** log in to the platform or call the API. The dashboard items marked [Steven's session] come from facts the parent supplied.

## 1. The web platform (https://platform.sensorbio.com)
Sidebar (Steven's session): Live Dashboard, Signal Studio, User Management, Customizations, Data Download Jobs, User Access, Notification Status, API Keys, SDK Keys, API and SDK docs. Public description (https://sensorbio.com/platform/dashboard/):
- **Remote Monitoring**: population table, one row per member, last night's data (wear time, sleep, HRV, resting HR, SpO2, breathing rate, skin temp, adherence status). Our hackathon table columns: Recovery, Sleep, Activity, Steps, Calories, HRV, RHR, Resp.
- **Adherence** rules you define (hours worn, sleep recorded, steps) -> on track / at risk / off track; reasons: low wear time, low battery, not synced 3+ days. Scheduled daily/weekly reports with two CSV attachments (per-day, per-member), up to 10 recipients.
- **Signal Studio**: threshold alerts combining metrics (e.g. HRV < 45 ms AND resting HR > 64 for 3 days), push/email to member and/or staff, caps and local-time delivery windows, preview of who would have matched.
- Member detail (30 nights of HRV/RHR/sleep/wear), Coaching Insights, **Algorithm Store** (Stress Level, Cardiac Coherence, Training Load, Recovery Time, Workout Detection).
- Admin: roles (Super Admin, Admin, Group Admin, Member), child organizations/groups, bulk CSV invite, white-label customization.
- **Data Download Jobs**: request computed metrics or raw sensor data for a date range, optionally anonymized; result is emailed (ZIP link) and listed on the Jobs page. Limits: **raw 1-7 days per job; computed metrics 1-30 days** (marketing page says 30; the dashboard enforced 31 in Steven's session); CSV or JSON; **up to 2 GB per file** (https://sensorbio.com/product/sensor-bio-v2/). Raw download is opt-in per organization. [Hackathon] Slack says the same 7-day raw limit and "up to 30 days" computed (#announcements 2026-11-19 21:57).
- Anonymous Data Export is an organization setting (omits name/email from API user/monitoring responses). Whether the hackathon org has it on is unknown.

## 2. REST API
- Base: `https://api.sensorbio.com` (auth server `https://auth.sensorbio.com`). Legacy hosts `api.getsensr.io` / `auth.getsensr.io` were to stop working **30 Sep 2026** (spec banner) - use sensorbio.com.
- **HTTP/2 required**; HTTP/1.x returns status **464**. Use `curl --http2`, `httpx[http2]`, Node fetch/undici, etc.
- JSON everywhere. Response timestamps = Unix **milliseconds, UTC**; `tz_offset_in_mins` gives local offset. `date` params = user's **local calendar date** (YYYY-MM-DD); sleep is attributed to the wake-up date; future dates return 400. No-data = HTTP 204 on some endpoints, 200 with empty body on others (`/v1/sleep` returns 200 + `data: []`; `/v1/sleep/details/day` returns 204).
- CORS: `api.sensorbio.com` returns `Access-Control-Allow-Origin: *`, no cookies. **Never put an org API key in browser code**; proxy through a backend.
- **Rate limits: none documented** (searched the full spec). **Webhooks: none documented** (pull/poll only). Data appears only after the phone app syncs; use `GET /v1/device-info` for last upload time and battery.

### Auth
| Method | Header | Notes |
|---|---|---|
| Organization API key | `Authorization: APIKey <key>` (keys look like `sbak_...`) | Whole-org, server-to-server; pass `user_id` query param for member data; `user_id` outside the org -> 403. Create in dashboard under **Developers** (needs org admin with developer feature; else email developers@sensorbio.com). Works on nearly all endpoints; org-admin endpoints are API-key only |
| OAuth2 authorization code | `Authorization: Bearer <token>` | One consenting user per token; `/authorize` + `/token`; only `authorization_code` and `refresh_token` grants (no client_credentials, no scopes). Access token really lasts 6 h (`expires_in` says 3600 - ignore). Refresh tokens do not expire until revoked |
| Organization SDK key | `Authorization: SDKKey sbsk_...` | Only for `POST /sdk/v1/token` (mint single-use `sdk_token`, 5 min default) used by the mobile SDK |
Demo credentials / developer samples (curl, Python, TypeScript, Go) can be requested from developers@sensorbio.com; sample scripts are linked from the docs site (`/sdk-samples/org-api-key/org_demo.py`, `.ts`, `.go`, `.sh`).

### Endpoints (from the OpenAPI spec)
User data (API key with `user_id`, or OAuth2):
| Endpoint | Returns / key params |
|---|---|
| `GET /v1/biometrics` | Paginated point readings: `timestamp, tz_offset_mins, bpm, hrv, spo2, brpm, resting_bpm, resting_hrv, state` (state legacy-EVO). Params `last-timestamp` (0 for first page), `limit`, `user_id`; follow `links.next`. oldest-first |
| `GET /v1/sleep?date=` | Per-session stats (nights + naps): `start_timestamp, end_timestamp, sleep_onset, wakeup_time, tz_offset, awake_time_mins, light/deep/rem_sleep_mins, fall_asleep_mins, arousal_count, avg_heart_rate, score, sleep_accounting, disturbances, stages[], metrics[], biometrics` |
| `GET /v1/sleep/details/day`, `/v1/sleep/details/granular` | Per-minute stages, stage percentages for the main sleep; granular = day/week/month/year |
| `GET /v1/scores?date=` | `{activity, sleep, recovery}` 0-100 |
| `GET /v1/scores/recovery/details` | `date`, `granularity` (day/week/month/year); returns `score_baseline` (rolling 30-day mean of valid days), `score_improvement_over_baseline_percentage`, `score_datapoints` |
| `GET /v1/steps` | Per-minute `steps, distance, total_step_calories`; paginated |
| `GET /v1/step/details`, `/v1/calorie/details` | Aggregates at day/week/month/year granularity |
| `GET /v1/activities` | Workout sessions (`name`, `timestamp`, nested `activities[]` with distance, calories, duration, HR info) |
| `GET /v1/device-info` | Linked devices, battery %, last upload timestamp |
| `GET /v1/user` | Profile (anonymized if Anonymous Data Export is on) |
| `GET /v1/timeseries/biometrics/cm` | High-frequency HR, HRV, SpO2, resp, IBI (`metric_filter` = heart_rate, hrv, spo2, resp_rate, ibi); **max 6 h per call**, no pagination |
| `GET /v1/timeseries/activity-normalized` | Normalized accelerometer movement; max 6 h per call |
| `GET /v1/insights`, `GET /v1/monitoring` | **Deprecated, EVO only** (will not return data for V2) |
Organization (API key only): `GET /v1/organizations/users` (paged, `q` search), `/users/ids`, `POST /invite-user` (can return invitation links), `/sign-user-up`, `/login-tokens`, `/login-qr-code`, `/user-device-lock`, device-subscription CRUD + QR PDFs/PNGs, `POST /v1/organizations/data-download/raw/send-request` and `GET /v1/organizations/job-status`.

### Gotchas that matter for a hackathon
1. **The timeseries endpoints are marked "API access ... will be discontinued on 30 September 2026"** in the spec, which is already in the past (today is Dec 4, 2026). Either the date slipped or they are gone; test early. Prefer `/v1/biometrics`, `/v1/steps`, `/v1/sleep` and the CSV exports. [Uncertain]
2. **The REST raw-data download endpoint is deprecated and EVO-only**; for V2 raw data use the dashboard "Data Download Jobs" or the SDK raw stream. The spec says raw PPG is not served over REST. Its documented limits (for reference): max 10 users and 1 week per request, link valid 5 h, csv or parquet (parquet 2-10x smaller), `anonymize_ids` flag.
3. `GET /v1/biometrics` is a snapshot stream: the spec says "individual biometric reading records" - cadence is the standard-export cadence (~5 min awake, ~2 min asleep). For beat-level data use raw/IBI.
4. Everything is **per user**; building cohort features means looping over `GET /v1/organizations/users/ids` with an API key.
5. `spo2` "may not be present for all devices"; skin temperature is **not exposed in the REST API** (only SDK `getSkinTemperature` and the exports).

## 3. Mobile SDK (v4.0.0, "guided rollout")
https://sensorbio.com/integrations/sdk/ - iOS (Swift Package Manager, iOS 18+, Xcode 16.3+, Bluetooth + bluetooth-central background mode) and Android (Kotlin, `com.sensorbio:sensorbio-sdk:4.0.0`, minSdk 29, compileSdk 36, Java 17). Some symbols are "still being finalized".
- Backend mints single-use `sdk_token` at `POST /sdk/v1/token` with the SDK key; app calls `registerUser(userId, sdkToken)`.
- Features: one-transaction BLE pairing; live streams (HR, HRV, SpO2, SNR, IBI, raw PPG); background sync; on-device HRV/sleep staging/activity. Eight data categories: vitals, activity, recovery, sleep (deepest), spot check, workouts, profile, live stream. Names seen on the biometrics page: `fetchDailyHR`, `getHRPoints`, `fetchDailyHRV`, `getHRVPoints`, `fetchDailySpO2`, `fetchDailyRR`, `getRRPoints`, `getSkinTemperature`, `getSleepDetail`, `getSleepSessions`, `fetchDailyRecovery`, `fetchDailyActivityDetail`, `fetchSpotCheckDetails`. SDK reference docs are inside the portal / developers@sensorbio.com; a public SDK reference was not found.
- The Noom Band was built on this SDK + API (https://sensorbio.com/press/noom-band-powered-by-sensor-bio/).
- Practical for a 48-h hackathon: a native mobile SDK app is probably too heavy (needs Xcode/Android setup, band pairing, hackathon org config). REST + CSV is far more tractable. [Inference]

## 4. Example calls (from the docs; untested)
```bash
curl --http2 "https://api.sensorbio.com/v1/organizations/users/ids" -H "Authorization: APIKey $SENSORBIO_API_KEY"
curl --http2 "https://api.sensorbio.com/v1/sleep?date=2026-12-03&user_id=$UID" -H "Authorization: APIKey $SENSORBIO_API_KEY"
curl --http2 "https://api.sensorbio.com/v1/biometrics?last-timestamp=0&limit=500&user_id=$UID" -H "Authorization: APIKey $SENSORBIO_API_KEY"
curl --http2 "https://api.sensorbio.com/v1/scores/recovery/details?date=2026-12-03&granularity=month&user_id=$UID" -H "Authorization: APIKey $SENSORBIO_API_KEY"
```
Python: use `httpx.Client(http2=True)`; page with `links.next` until absent.

## 5. Not found / unknown
SDK method-level reference, rate limits, webhooks, API versioning policy, the hackathon org's sensor configuration, whether the hackathon API key has the "Developers" feature enabled (Steven's sidebar shows API Keys and SDK Keys, so probably yes).
