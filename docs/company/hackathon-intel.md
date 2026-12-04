# Hackathon intel: SHP x Sensor Bio Biometric / Wearable Data Hackathon

Everything below comes from the connected Slack workspace (`shpxsensorbio-fld7697.slack.com`, read-only) unless a public URL is given. Slack times are shown as posted (US Central, "CST" in the Slack export). **Judging criteria were NOT found anywhere** (see Open questions).

## 1. What it is
- Official name in Slack: "SHP x Sensor Bio Biometric Data Hackathon" (#announcements, 2026-11-19 18:48). Public listing calls it "SHP x Sensor Bio: Wearable Data Hackathon" (https://luma.com/zz4ra24k, https://ushackathons.com/events/shp-x-sensor-bio-wearable-data-hackathon).
- Organizers: **Silicon Hills Project (SHP)** (Slack account "Silicon Hills Project", contact@siliconhillsproject.com) and **Sensor Bio**. Organizer humans visible in Slack: Matthew Zhang (introduced himself as "one of the organizers", #announcements 2026-11-19 19:25), Anika Li (SHP) (picked up wearables, #general 2026-11-20 14:00). Sensor Bio staff in the workspace: Joseph Bennett (joseph@sensorbio.com), Kish (kish@sensorbio.com); Sameer Sontakey (Sensor Bio co-founder) is also a workspace member (appears in the DM list; role in the event not stated).
- Pitch line from SHP: "Sixty builders, twenty devices and one weekend to build what's next in health tech" (#announcements 2026-11-19 19:12).
- Format: public listing says 60 UT Austin and UATX builders, solo or teams of 3, free, in person, Sensor Bio engineers on site (ushackathons / Luma links above). **No tracks** (per Steven).
- Location: Silicon Hills Project house, **2511 San Gabriel St, Austin** ("a little hidden, orange front door is open" - Matthew Zhang, #general 2026-11-19 19:17). Public listings call it "Summit House".

## 2. Schedule (verbatim from #announcements, 2026-12-03 17:11, Silicon Hills Project)
| When | What |
|---|---|
| Fri Dec 4, 5:30 pm | Check-in opens |
| Fri Dec 4, 6:00 pm | Kickoff (pizza) |
| Sat Dec 5 | Build day; work at the house anytime |
| Sun Dec 6, **4:00 pm** | **Final project submissions due** |
| Sun Dec 6, 5:30 pm | Arrive and set up your demo |
| Sun Dec 6, 6:00 pm | Demos and judging begin: **3 min pitch + 2 min Q&A per team** |
| Sun Dec 6, ~8:00 pm | Winners announced (pizza) |
The house is "open 24/7 all weekend" (same message).
Earlier overview (Matthew Zhang, #announcements 2026-11-19 21:57): data collection until Dec 4 (wearer wears band daily for about two weeks); build weekend Dec 4-6, about 48 hours; demo day Sun Dec 6.

## 3. Prizes (official, #announcements 2026-11-28 17:59)
- 1st: **$2,500 + summer paid internships with Sensor Bio**
- 2nd: **$1,500 + startup mentorship from Garage Bio**
- 3rd: **$1,000 + startup mentorship from Garage Bio**
(The public listing still says "prize TBA"; Slack is newer and authoritative.)

## 4. Data and access (what organizers said)
- Every participant gets access to the Sensor Bio hackathon dashboard (not just band wearers) and "you'll see data from every band in the hackathon" (#announcements 2026-12-03 16:41). Invite email from Sensor Bio; if account email differs from registration email, DM SHP.
- "You're not limited to your own band. Every participant has access to data from all the bands in the hackathon, so use it! More people and more days means better patterns, more reliable models, and a stronger demo. **The best projects will probably use data from more than one person.**" (#announcements 2026-12-03 12:17). This is the strongest hint about what organizers like.
- Dashboard URL: https://platform.sensorbio.com/ ("Log in to the dashboard", #announcements 2026-12-03 20:14).
- Raw data download steps (2026-11-28 17:59): Remote Monitoring -> select wearer -> Download -> date range -> "Raw sensor data" -> Export -> fetch ZIP from **Data Download Jobs**.
- Limits: raw exports cover **7 days at a time**; computed metrics "up to 30 days" (Matthew Zhang, 2026-11-19 21:57). (The dashboard UI actually enforced 31 days for computed metrics per Steven's session.)
- Dedicated hackathon **organization** on the portal; "The SDK, APK, API keys and full documentation are all available within that portal" (#announcements 2026-11-19 19:12). Super-admin access can be granted by SHP to users on the portal.
- Data caveats from organizers: keep the Sensor Bio app open with background sync and sync at least once a day, or data "won't reach the dashboard"; data stays on the band until the app uploads it; charge every 2-3 days (2026-11-19 21:57; 2026-11-28 17:59). Note the product page claims 5-7 days battery at the default duty cycle (https://sensorbio.com/product/sensor-bio-v2/); organizers say 2-3 days, which suggests the hackathon devices run a heavier config (inferred, not confirmed).
- Devices/accounts: "25 unactivated codes for the devices/users" (one use each) for the app signup (2026-11-19 19:12) vs "twenty devices" in the tagline (inconsistent; may be 20 bands + spares - uncertain).
- Participant steps (2026-11-19 19:12): app -> Create Account -> activation code -> pair band; web platform login with the same email.
- Consent form was required by Nov 22 (2026-11-19 21:57). Team check-in: post who wears the band, teammates react with check mark.

## 5. Team context
- Steven's team is **#team-12** (private): steven ortega, Ryan Lane, Kamran Merritt (Matthew Zhang's check of missing members, 2026-11-19 19:14). Steven posted "I am wearing the band" 2026-11-22 15:44.
- Per the parent conversation, the platform org is "UT Silicon Hills Hackathon Dashboard" and the Remote Monitoring table showed ~15+ users (export later covered 38-42 users).

## 6. Channels read
`#announcements`, `#general`, `#help`, `#team-12`, plus the DMs with Silicon Hills Project, Matthew Zhang, Joseph Bennett, Kish and Anika Li (all empty or only join notices). Slack searches for "judging", "SDK", "submission", "criteria" returned only the posts above. I deliberately did **not** read participant-to-participant DMs. `#social` was not read (off-topic by purpose). `#help` contains only join events (no Q&A yet).

## 7. Open questions to ask organizers (nobody has posted answers)
1. **Judging criteria / rubric and who the judges are** (Sensor Bio staff? Garage Bio?). Not posted. Only "3 min pitch + 2 min Q&A".
2. **Where and in what format to submit** by Sun 4 pm (repo link? form? slides? video?). Not posted.
3. Are non-participant bands/data allowed, and is the 38-42-user dataset fair game for modeling (organizers say yes: "use data from all bands").
4. What **sensor configuration** is the hackathon org on (PPG rate/duty cycle)? Default is 45 s of PPG every 5 min, which makes raw PPG sparse.
5. Will the raw-data export of other participants be available for the full period, and is there a privacy/consent restriction on sharing individual-level results in public demos?
6. Can the hackathon API key / SDK key be used from a hosted demo, and are there rate limits (none documented)?
7. Is a mobile app (SDK) demo expected or is a web dashboard on CSV/REST enough? (Steven says hardware cannot be modified.)
8. Team size cap (public listing: up to 3) and whether the winners' internship is tied to a specific team.
