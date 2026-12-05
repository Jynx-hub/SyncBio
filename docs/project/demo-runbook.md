# Demo runbook: BreathTalk with or without the band

The demo is a 3-minute pitch with the live band. The band, the iPhone and Bluetooth, and venue Wi-Fi can each fail
in the room. `breathtalk demo` is the fallback: it plays a recorded session on the same panel `live` uses, in real
time, with speech on. Follow this page from a clean Mac and you can run the demo with no band at all.

The order to fall back in, from best to last resort:

1. **Live band:** `breathtalk live`.
2. **Recorded session:** `breathtalk demo`, a real take from earlier today.
3. **Simulated band:** `breathtalk demo --script "W"`, generated heartbeats. Say so out loud.
4. **Backup video:** the screen recording on the desktop.

## 1. Setup from scratch (no band needed)

1. Install the Xcode Command Line Tools (`xcode-select --install`). They include Swift 6.
2. Get the code and build it:
   ```bash
   git clone https://github.com/Jynx-hub/SyncBio.git
   cd SyncBio
   git checkout breathtalk
   cd BreathTalk
   swift build
   ```
3. Get the demo recording, `demo.ndjson`, from Steven **privately** (AirDrop or the team's private drive). Put it in
   `BreathTalk/sessions/demo.ndjson`. It's someone's heart data, so never commit it, post it or email it. `sessions/` is
   gitignored, so `git status` won't show it.
4. Check the take, then run it:
   ```bash
   swift run breathtalk demo --check   # muted, takes a second: what it says and when
   swift run breathtalk demo           # the real thing: space starts it, q quits
   ```
5. No recording at all? `swift run breathtalk demo --script "W"` simulates a band breathing **W**, which says
   "I need water". The panel shows the device as "simulated band".

Everything here runs on the Mac. `demo` makes no network calls and never uses the SDK key; it only checks whether
`.env` holds one, so its first log lines match `live`'s.

## 2. What the presenter sees and does

- `breathtalk demo` opens on the same screen as `breathtalk live` before the phone connects: "waiting for the iPhone
  bridge · link code …". The title line ends in a dim **demo · space starts** tag, so you can tell this tab from the
  live one. Use `--no-tag` to hide it.
- **Space** (or Enter) starts the recording. Half a second later the log shows "bridge on … linked", the `phone` line
  fills in (battery, beats, heart rate), and the session plays in real time: settling, the trace, breaths, letters,
  and speech.
- When the recording ends, the last screen stays up until you press **q**.
- `--from S` starts S seconds into the recording. Everything before that still runs, instantly and silently, so the
  detector has already settled and there's no dead air. `--check` suggests a value ("try --from 28").
- Recorded the take with the wave game? Play it with `--game` too. A take plays back in the mode you give it.

The panel needs a terminal at least 110 columns wide. Use a large font (Cmd-+) and make the window full screen.

## 3. Record a clean session (the demo take)

Do this on the demo Mac, with the band, the morning of the demo.

1. Band snug on the wrist and charged, wearer sitting still, quiet room.
2. Run `swift run breathtalk live` and connect the Bridge app (link code, sign in, pair, Start streaming). Wait until
   the `phone` line says "streaming" and beats are climbing.
3. Breathe normally for **40 s** while the `signal` line settles and turns green.
4. Breathe the demo script. For example: **W**, then pause until it says "I need water". Then **YES** (or **HI**),
   then a long pause.
5. Press `q`. The run is saved as `sessions/live-<date>-<time>.ndjson`.
6. Check the take:
   ```bash
   swift run breathtalk inspect sessions/live-<…>.ndjson       # no beat gaps over 2 s while streaming
   swift run breathtalk demo sessions/live-<…>.ndjson --check  # says what you breathed, and settles early
   ```
   A take fails `--check` if it never settles or says nothing. A take that settles only after several minutes works,
   but needs a large `--from`.
7. Do 3 takes and keep the best as `sessions/demo.ndjson` (`cp sessions/live-<…>.ndjson sessions/demo.ndjson`). Keep
   the second best too, and share both privately with the team.

## 4. Pre-demo checklist (30 minutes before)

- [ ] Band battery at least 50% (the `phone` line shows it while live).
- [ ] iPhone charged, Bluetooth on, Focus set to Do Not Disturb.
- [ ] Mac on power, Do Not Disturb on, volume up, sound output set to the room's speaker or HDMI. Test it:
      `swift run breathtalk demo --script "W"` should say "I need water" out loud from the room's speakers.
- [ ] iPhone and Mac on the same Wi-Fi. If the venue Wi-Fi blocks devices from reaching each other (the Bridge never
      finds the Mac), put both on the iPhone's hotspot. If Tailscale runs on both, type the Mac's 100.x address
      into the Bridge app instead.
- [ ] Link code entered in the Bridge app (the panel shows it; it stays the same on this Mac).
- [ ] Calibration: if your build has the calibration step, run it now. If not, keep breathing normally until the
      `signal` line turns green (about 30 s).
- [ ] `swift run breathtalk demo --check` passes on **this** Mac.
- [ ] A second terminal tab already holds `swift run breathtalk demo --from <N>`, built and ready (press Enter only
      when needed).
- [ ] The backup video is on the desktop (section 6).

## 5. If the band drops during the demo

**Switch, don't debug.** Switch when any one of these happens:

- no new beats for 10 s (the `phone` line's beat count stops climbing),
- the `phone` line says **NOT WORN**,
- the log says **phone disconnected**, or the panel goes back to "waiting for the iPhone bridge".

How to switch:

1. Say one line: *"The band just dropped, so I'll switch to a recording we made this morning. Same software, same
   detector."*
2. Press `q` in the live tab, switch to the ready demo tab, press Enter, then space.

Always tell the judges it's a recording. Presenting a replay as live would cost us their trust, and the tag on screen
says "demo" anyway. If the recording fails too, run `demo --script "W"` and say it's simulated heartbeats. After that,
play the video.

## 6. Record a backup video on the Mac

1. Run `swift run breathtalk demo` full screen in Terminal with a large font. Speech on, `--from` set so the first
   breath comes quickly.
2. **Quick option:** Cmd-Shift-5 → Record Selected Portion → Options → Microphone: *MacBook Microphone*, so the speech
   from the speakers is captured. Click Record, press space in the terminal, and stop it from the menu bar when the
   word has been spoken.
3. **Clean-audio option:** OBS (free), with a "macOS Screen Capture" source and app audio from Terminal.
4. Trim it in QuickTime (Cmd-T) and save it as `~/Desktop/breathtalk-backup.mov`. It stays on the desktop and never
   goes in the repo.

## Troubleshooting

| What you see | What to do |
|---|---|
| `no sessions/demo.ndjson` | Copy a take there, give the file (`demo sessions/live-….ndjson`), or use `--script "W"`. |
| `demo plays a recorded live session (.ndjson)` | CSV exports have no phone or status data; play those with `breathtalk replay`. |
| `--check` says NEVER SETTLED or SAYS NOTHING | That take won't demo; use another one. |
| No sound | Check the Mac's output device and volume; `--mute` must not be set. |
| Screen garbled or cut off | Make the window wider (110+ columns) or the font smaller. |
| Space does nothing | Click into the terminal window first; keys go to the focused window. |
