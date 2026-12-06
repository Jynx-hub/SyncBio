# UI combination plan (redo): BreathTalk Bridge re-skinned to the Figma "End state — iPhone" boards

**Repo / branch:** `~/SyncBio-worktrees/ui-combination` · `bt/ui-combination`

## Design source (which boards)
- **Used (finished, TOP of the Figma page):** Figma file `rEKttvPTX17eWslC57GBng` ("BreathTalk — End-State Screens"), page `0:1`, section **"End state — iPhone"** (node `6:70`, y = 0) and the Components section (`3:2`, y = 1300). Boards used for this build: **01 Connect** (`6:74`) → Bridge, **02 Calibrate** (`6:157`) → Calibrate, **05 Word Waves** (`8:401`) + **04 Board** (`8:202`) card styling → Game, **07 Reply** (`11:538`) → Conversation, **04 Board** → phrase board. Exported read-only via the Figma MCP to `docs/ui-combination/end-state/` (PNG renders, reference code, `END-STATE-SPEC.md`).
- **Not built (no backend):** 03 Talk (`6:240`), 06 Word Waves · Challenge (`8:522`), 08 SOS (`11:677` / `59:724`), 09 Me (`11:751`).
- **No longer used (unfinished, BOTTOM of the page, y ≥ 3330):** the grayscale wireframes "01 Cross-off", "02 Calibration", "03 Conversation", "04 Story slide" (nodes `61:*`–`64:*`). Those were generated from `docs/ui-combination/design-ref/` and imported into Figma at 02:42 CT on Dec 6; phases 1–5 of the first build (f25e3d8…2eedc18) wrongly used them. `design-ref/` is kept only as UX notes.

## Context
Phases 1–5 were built from the unfinished grayscale wireframes in `docs/ui-combination/design-ref/`. The target is now the finished end-state designs in `docs/ui-combination/end-state/`. This plan changes only how things look. Behaviour, models, detection and networking stay as they are.

## Decisions for every phase
- **Fonts:** Manrope → `.system(design: .rounded)` (bold or semibold). Inter → `.system`. Sizes, weights and tracking follow the spec.
- **Colour scheme:** force light with `.preferredColorScheme(.light)` on the root `TabView`. Figma defines one light mode only, so this is the lower-risk choice.
- **Tab tint:** `breath/dot` #864C86, the active-tab colour in screens 04, 05 and 07. `accent/primary` #A6C9EF is too pale to use for text.
- **Shadows:** the spec draws cards flat with 1 pt strokes. The only shadow is a soft one (#24344A at 6%, radius 12, y 4) on floating overlays.
- **Colour is never the only signal.** Glyphs, text, strikethrough and outlines stay, and every accessibility label stays word for word.

## HARD RULES (repeated in every phase)
1. UI only. Edit only `Theme.swift`, `BridgeView`, `GameView`, `CrossOffView`, `CalibrationView`, `CalibrationTabView`, `ConversationView` and `PhraseBoardView`. `BridgeApp` may change only for tint and colour scheme.
2. Never touch: BridgeModel, GameModel, CalibrationModel, ConversationModel (including its `CardCrossOff` use), ConversationClient, ConversationAudio, PhoneCalibration, PhoneProfile, the BreathCore/BreathLink/BreathView packages, detection, networking, ports 7468/7470/8765, `/pick`, or any OpenAI/model API. Views call only model methods they already call.
3. `BridgeApp.swift` keeps the 4 exact `tabItem { Label("…", systemImage: "…") }` lines, the tags `bridge`/`game`/`calibrate`/`conversation`, `@AppStorage("tab")`, and the native `TabView`.
4. `Theme.swift` keeps its file name. Do not touch `project.yml` or `Info.plist`, and never add `NSAllowsLocalNetworking`.
5. No new health values on screen: no heart rate, bpm, /min, PPG or dB. The existing collapsed Diagnostics group stays as it is.
6. Strings the models produce stay as they are (`game.message`, `countdown.label`, `headline`, `hint`, `timerCaption`, `failureReason`, warnings, `macState`, `bandDescription`). Where the code and the design copy disagree, the code wins.
7. The type-check runs against macOS 15, so no UIKit or iOS-only modifiers outside `#if os(iOS)`. iOS 18 is the target, so `UnevenRoundedRectangle` is fine.
8. No commits, no push, no worktrees.

**Acceptance checks for every phase:**
- `cd BreathTalk && bash Bridge/Typecheck/typecheck.sh` passes.
- `cd BreathTalk && swift test` is green. It doesn't compile Bridge, but it proves no package code changed.
- `git diff --stat` lists only the files allowed for that phase.
- `grep -n 'tabItem { Label("' BreathTalk/Bridge/Sources/BridgeApp.swift` still shows all 4 lines.
- `git diff -U0 | grep -iE 'bpm|dB"|/min|PPG|heart|Audio stays'` finds nothing new.

---

## Phase 1: Theme.swift tokens and components
**Files:** `Theme.swift`, plus 2 modifiers in `BridgeApp.swift`.

### Colour tokens
Add a file-private `Color(themeHex:alpha:)` initializer.

| Token | Hex | Old name kept as alias |
|---|---|---|
| `bg` | #F8FBFF | |
| `card` | #FFFFFF | `paper` (now a `Color`; every current use still compiles) |
| `cardStrong` | #EDF5FF | |
| `strokeSubtle` | #DCE7F3 | `hairline`, `line`, `borderCrossed`, `disabled` |
| `strokeStrong` | #B5C9DF | |
| `textPrimary` | #24344A | `ink` |
| `textSecondary` | #465970 | `inkMuted` |
| `textTertiary` | #546880 | `textCrossed` |
| `onAccent` | #25304A | |
| `wordmark` | #446B96 | |
| `accent` | #A6C9EF | |
| `accentSoft` | #E2F1FF | `fillReading`, `fillReadingCell` |
| `good` | #286451 | |
| `goodSoft` | #DCEEE7 | |
| `danger` | #A12D4A | |
| `dangerSoft` | #FAD1DB | |
| `dot` | #864C86 | |
| `dotSoft` | #ECE4F8 | `fillJudged` |
| `dash` | #A44570 | |
| `dashSoft` | #F7D9E7 | |
| `wave` | [#7556A0, #A44570, #8E4177, #695C89] | |
| `track` | #986F94 at 35% | |
| `highlight` | #F5DEE9 | |
| `ballFill` | #FFFAFC | |

`fillCrossed` → `card`. `warning` → amber #B7791F, always shown next to a triangle glyph.

### Type (`Theme.Font`)

| Name | Font | Tracking |
|---|---|---|
| `displayLarge` | 34 bold rounded | −1.02 |
| `displayComposer` | 30 semibold rounded | −0.6 |
| `numericRing` | 28 semibold rounded, monospaced digits | −0.56 |
| `title` | 24 bold rounded | −0.48 |
| `headline` | 17 semibold | −0.068 |
| `body` | 17 | −0.068 |
| `subheadStrong` | 15 semibold | −0.03 |
| `callout` | 15 | −0.03 |
| `footnote` | 13 | 0 |
| `caption` | 12 medium | 0 |
| `overline` | 11 semibold, uppercase | +0.66 |

Old names become aliases so call sites keep compiling: `screenTitle`→displayLarge, `headline`→title, `status`→body, `statusLine`→callout, `transcript`/`replyText`/`optionWord`/`button`/`primaryButton`→headline, `optionWordCompact`→subheadStrong, `ringNumber`→numericRing, `ringLabel`→caption, `sectionLabel`/`tag`→overline, `pacedWord`→displayLarge.

### Sizes and radii

| Kind | Values |
|---|---|
| Spacing | screen margin 20; card padding 16; row gap 8; stack gap 12 |
| Radii | card 22; Word Waves panel 28; reply and phrase cards 18; word chip 14; suggestion 16; highlight card 20; bubble 20 with a 6 tail; segment 2 |
| Heights | pill 56 (capsule); compact pill 44; reply card 60; phrase card 80 |
| Widths | code slot 66 |
| Dots and circles | badge dot 8; icon circle 48; check circle 24 |
| Strokes | hairline 1; selected 1.5; heavy 2 |

### Components
Existing component names and signatures are kept; new ones are marked.

- **`MorseGlyph(kind:size:style:)`** (new)
  - Dot sizes 8, 12 and 16 pt. Dash sizes 20×8, 30×12 and 44×16, as capsules.
  - Fill is `dot` or `dash`. `.outline` is a 2 pt inside border. `.faded` is 30% opacity.
- **`MorseCode(_ code: String, size:)`** (new): draws a "." and "-" string as a row of glyphs. Gap 4 (size S) or 6 (size M).
- **`RingTimer(value:label:fraction:size:)`** (new)
  - Sizes L, M and S are 148, 96 and 48 pt, with ring widths 9, 7 and 4.5.
  - The track is `track`. The arc is `accent`, starting at 12 o'clock, with butt caps.
  - Text by size:
    - L: value in displayLarge, label in footnote.
    - M: value in numericRing, label in caption.
    - S: value only, in subheadStrong.
- **`ThemeRing(countdown:size: = .m)`**: becomes a wrapper around `RingTimer`. It shows `Int(seconds.rounded(.up))`, `countdown.label` and `countdown.fraction`.
- **`SignalBadge(text:level:)`** (new)
  - White capsule with a 1 pt `strokeSubtle` border. Padding: leading 10, trailing 12, vertical 6.
  - 8 pt dot: good is green, warn is amber, bad is `danger`, idle is `textTertiary`.
  - Warn and bad also show a triangle glyph.
- **`StatusLine.Band`**: logic unchanged. Add `badgeText`, one of "Not connected", "Not streaming", "Settling", "Reading breaths", "Check the band", "Hard to read" or "Off wrist". Add `level` for the badge.
- **Card modifiers**
  - `.themeCard(heavy:)`: white, radius 22, 1 pt `strokeSubtle`, padding 16. `heavy` gives a 1.5 pt `accent` border.
  - New `.themePanel()`: the same, at radius 28.
  - New `.highlightCard()`: pink `highlight` fill.
  - New `.themeScreen()`: the `bg` colour behind the whole screen.
- **`PrimaryButtonStyle`**: capsule, height 56, `accent` fill, headline text in `onAccent`. Pressed is 85% opacity; disabled is 45%.
- **`OutlineButtonStyle`**: secondary pill with `cardStrong` fill and a 1 pt `strokeSubtle` border. Destructive buttons use `danger` text. Disabled stays dashed, as today.
- **`BeatChip`**: same API, but draws Morse glyphs. B and I are dots; H and E are dashes; N falls back to a letter.
  - `filled`: adds a 1.5 pt `accent` ring.
  - `struck`: faded, with a diagonal line.
- **`BeatCell`**
  - Open beat: `accentSoft` fill, 2 pt `accent` border, `accent` progress bar.
  - Reading: dashed `dot` border.
  - Judged: `dotSoft` fill.
  - Future: white.
- **`PacedCircle`**
  - Ring track in `track`, arc in `accent`.
  - The disc is `dotSoft` with a `dot` outline.
  - The word is in displayLarge.
- **`StepTick`**
  - Done: `goodSoft` with a check glyph.
  - Active: `accentSoft`.
  - Pending: outline only.
  - Accessibility labels are unchanged.
- **`StepSegments(total:current:)`** (new): a row of 4 pt bars with gap 6. Done bars are `dot`, the current bar is `dot` at 50%, upcoming bars are `track`.
- **`StepPips(kinds:current:)`** (new): filled glyphs before the current step, an outline for the current one, faded after it.
- **`SectionLabel(_:color:)`**: uses the overline style.
- **`TextTag`**: `accentSoft` capsule.
- **`ReplyCapsule`**: `cardStrong` capsule.
- **`ChatBubble(text:meta:who:)`** (new)
  - Corners 20/20/20/6. The tail is bottom-right for "me" and bottom-left for the partner.
  - Fill is `dotSoft` for "me" and white for the partner. Padding 14 horizontal, 10 vertical.
  - Message in body. Meta in caption: `dot` for "me", `textTertiary` for the partner.
- **`ReplyCardLayout(code:text:trailing:)`** (new): row with gap 14 and padding 16, minimum height 60, 66 pt code slot, text in headline.
- **`CheckRow(title:subtitle:state:)`** (new): a 24 pt circle, which is `goodSoft` with a check, an outline when pending, or `dangerSoft` with a triangle. Title in subheadStrong, subtitle in footnote `textTertiary`.
- **`PhraseCard(text:code:letter:selected:)`** (new): radius 18, height 80. Selected cards get `accentSoft` with a 1.5 pt `accent` border.

**BridgeApp:** replace `.tint(Theme.ink)` with `.tint(Theme.dot)` and add `.preferredColorScheme(.light)`. Nothing else changes.

**Acceptance:** the shared checks. Every tab already shows the light palette through the aliases.

---

## Phase 2: Game tab ← 05 Word Waves (and 04 card styling)
**Files:** `GameView.swift`, `CrossOffView.swift`. Repeat the HARD RULES. The maths in `BallMotion` and `WaveLayout` doesn't change.

### Screen, top to bottom
1. **Header**
   - Title: "Cross-off" or "Word Waves" in `title`.
   - Subtitle in footnote: `Reply to “…”` during a reply round (replaces `ReplyCapsule`), otherwise `after “\(said.last)”`, otherwise "New round".
   - Trailing `SignalBadge`:
     - Band input: `StatusLine.band(...)` with the current arguments, shown as `badgeText`.
     - Hold input: "Hold button".
     - Text only, no signal values.
2. **Controls**: the same `Picker` and `Menu` with every item. The menu button becomes a 44 pt white circle with a subtle border.
3. **Full `StatusLine`**: shown only when the badge level isn't good, so warnings stay readable.
4. **Ring**: centred `ThemeRing`. Size M, or S when there are more than 4 choices.
5. **Beat line** (cross-off only)
   - For each judged beat: "Beat k", then a `MorseGlyph(.m)` of `symbol.kind`, then `beatName ✓` in `dot` (or `dash` for H).
   - Then "· now beat n".
   - Before any beat is judged: "Beat 1 of N".
6. **`game.message`**: text unchanged, in callout `textSecondary`.
7. **Board** with the confirm and start overlays.
8. **YOU SAID card**
9. **`scoreRow`** (restyled)
10. **Input area**

### Waves canvas
- Drop the dark gradient and the forced dark mode. Use a white `.themePanel()` with a soft radial glow.
- Lines use the `Theme.wave` colours. The existing fade maths dims ruled-out waves.
- Lit band is `highlight`, with a dwell bar in `dot`.
- Labels sit on drawn chips:
  - Live: `accentSoft` fill with a `strokeStrong` stroke.
  - Ruled out: white with a `strokeSubtle` stroke, text in `textTertiary`.
  - The prefixes and "· reading…" stay.
- Ball: `ballFill` with a 2 pt `dot` stroke. Halo in `dot` at 18%.
- The cue frame and "Go" use `good`. A reply round gets an `accent` outline.

### CrossOffView
- Container is `.themePanel()`, with an `accent` border during a reply round.
- The experimental banner becomes a `dashSoft` capsule. Text unchanged.
- Option rows:
  - Live: `accentSoft` fill with a `strokeStrong` border.
  - Reading or preview: 1.5 pt `accent` border.
  - Crossed off: white, text in `textTertiary`, opacity `1 − 0.55·out`, strikethrough kept.
  - Codes use `BeatChip` (now glyphs), with the current filled/struck logic.
  - Accessibility labels unchanged.
- Undo beat / Reset / More words: compact secondary pills (44 pt). Disabled logic unchanged.

### Start overlay (StartGuide)
- Panel: white at 96%, radius 28, soft shadow.
- Eyebrow `SectionLabel` in `dot`; headline in `title`.
- Restyled `PacedCircle` and `StepTick`.
- Go is a primary pill; Calibrate/Recalibrate is a secondary pill.
- All strings and announcements stay as they are.
- Success check is in `good`.

### ConfirmScan
- White panel.
- Lit row: `accentSoft` fill, `accent` border, `accent` dwell bar.

### YOU SAID card
- `.highlightCard()`.
- Overline "YOU SAID", plus a speaker glyph while `spokeAt` is set.
- `said.joined(" · ")` in displayComposer, 2 lines, scaling down to 0.6.
- Empty state: "Your words show up here", italic.
- The `spokeAt` logic is unchanged.

### Input area
- **Hold pad:** same gesture code. A 76 pt capsule, `accent` at rest and `dot` while pressed. Text unchanged.
- **Band input:** "Start streaming the band" is a primary pill.

**Data the screen reads (all existing):**
- From `game`: `isCrossOff`, `said`, `replyTo`, `isReplyRound`, `input`, `countdown`, `beatInputs`, `beat`, `beatCount`, `message`, `relaxing`, `remaining`, `eliminatedAt`, `readingOptions`, `previewed`, `target`, `lit`, `litFraction`, `confirmScan`, `waitingForStart`, `cuedAt`, `startDepth`, `signalWarning`, `settling`, `lastConfidence`.
- From `bridge`: `connected`, `streaming`, `worn`.

**Acceptance:**
- The shared checks.
- In the simulator:
  - Hold mode: Go → options fade → the YOU SAID card fills in.
  - Waves mode: the ball moves and ruled-out lanes fade.
  - Scan mode: the confirm panel appears.
  - The menu is complete.
- VoiceOver reads the same labels as before.

---

## Phase 3: Calibrate tab and CalibrationView ← 02 Calibrate
**Files:** `CalibrationView.swift`, `CalibrationTabView.swift`. Repeat the HARD RULES. The CalibrationModel API is only read: `phase`, `countdown`, `overallProgress`, `timerSeconds`, `timerCaption`, `headline`, `hint`, `warning`, `result`, `acceptedSuggestion`, `failureReason`, `bigPeaks`, `timing.bigCount`, `run`, `retry`, `useAnyway`.

### CalibrationView
Add `var savedLevel: Double? = nil`. Its only caller passes `game.calibratedMinPeak`. The content scrolls, using the spec's spacing.

1. **Header:** "Calibration" in `title`; "Step n of 5" in footnote. Steps come from the existing `Step` enum (total = 2 + `bigCount`).
2. **`StepSegments`**: the accessibility value stays the progress percent.
3. **Ring** `RingTimer(.l)`
   - Value: `timerSeconds`.
   - Label: "seconds", or "elapsed" while settling.
   - Fraction: `countdown.fraction` when `total > 0`, otherwise `overallProgress`.
   - This merges the old 72 pt timer and the header ring.
4. **Prompt**
   - `timerCaption.uppercased()` as the purple overline eyebrow.
   - `model.headline` in `title`, up to 3 lines. The headlines are sentences, so 34 pt would overflow.
   - `model.hint` in callout.
   - A warning label with the triangle glyph, if any.
5. **Pale card:** `.themeCard()` holding the existing paced `PacedCircle`. The trace graph isn't available.
6. **`StepPips`**: kinds dot, dot, dash, dash, dash (Settle, Normal, Big 1–3), matching the design's "....----". Replaces the `StepTick` row, with a combined accessibility label.
7. **"Learned so far" card** (`highlightCard`, radius 20): "Saved level" (x.xσ, or "Default 6σ"), "Big breaths" (counted from `bigPeaks` out of `bigCount`), and "Step" n/5. No rate, bpm or dB.
8. **Result state:**
   - A glyph: `good` check or amber triangle.
   - `headline`, `hint` and `failureReason`.
9. **Not streaming:** the existing text, in `title`.
10. **Buttons:** the `buttons` logic is unchanged. Prominent buttons are primary pills; the rest are 52 pt secondary pills. They are pinned with `.safeAreaInset(edge: .bottom)`.
11. `.task(id: streaming)` and the announcement `onChange` are unchanged.

### CalibrationTabView, idle
- "Calibration" in `title`, with empty segments.
- A white card: a `lungs` icon in a `dotSoft` circle, `levelTitle` (unchanged), and the existing description.
- A `SignalBadge`. When not streaming, it also keeps the current `StatusLine` and caption, plus a secondary "Start streaming the band" pill.
- Primary pill: Start or Recalibrate, disabled while not streaming.
- Secondary destructive pill: Forget calibration.

**Acceptance:**
- The shared checks.
- On a device:
  - Start → the segments and pips advance and the ring counts down.
  - All three result button sets still work.
  - Forget works.
  - Leaving the tab ends the run (that wiring in `BridgeApp` is untouched).

---

## Phase 4: Conversation, Bridge and PhraseBoard ← 07, 01, 04
**Files:** `ConversationView.swift`, `BridgeView.swift`, `PhraseBoardView.swift`. Repeat the HARD RULES.

### ConversationView ← 07 Reply
Drop the `NavigationStack` and title (the view has no navigation links). Keep the `ScrollViewReader`, the scroll-to-field logic and `onDisappear`.

1. **Header:** "Reply" in displayLarge. The subtitle is `macLinkValue`.
2. **Bubbles**
   - The transcript is a partner bubble, meta "Them · transcribed on the Mac".
   - Once a card is picked: a "me" bubble with the picked text and meta "You · \(picked.via)", plus a speaker glyph.
3. **Reply header**
   - `SectionLabel`: "Reply in N" or "Reply in N–M breaths", from the visible cards' code lengths (or the breath/hold beat counts). With no codes it reads "Tap a reply".
   - The "AI…" spinner appears while AI cards are pending.
   - While cross-pickable: "beat k of n" plus `RingTimer(.s)` with value `crossRemaining` and fraction `1 − beatFraction`.
4. **Reply cards:** `ReplyCardLayout` inside the existing tap `Button`.
   - Code slot, from the existing three-way `codeArea`: `MorseCode(card.code)`, `BeatChip` glyphs, or "tap".
   - Text: the card text, with strikethrough and "reading…" as now.
   - Trailing: the AI tag, "N breaths", and a speaker glyph when picked.
   - "Tap to pick (no band)" stays as a second line.
   - Look by state:
     - Default: white, radius 18.
     - Preview or forming: `accentSoft` with an `accent` border.
     - Picked: `accentSoft` with a `dot` border.
     - Crossed off: 50% opacity.
   - Accessibility labels unchanged.
5. **`crossStrip`** (restyled) and **"Breathed"** (`MorseCode` in a capsule).
6. **Instruction text:** unchanged, shown as a source line with a `sparkles` icon.
7. **Go and Reset:** primary and secondary pills.
8. **Said row:** a YOU SAID highlight card with a "Clear" secondary pill.
9. **Actions**
   - Primary pill on `toggleRecording()`: "Listen", "Stop · 3.2 s" or "Sending…".
   - Secondary pill: "Type", which toggles `showTyping` (stands in for Suggest).
   - The level bar is tinted `accent`; `model.message` is in footnote.
10. **Privacy line:** `lock` with the existing true text, "Audio is sent to OpenAI on the Mac for transcription."
11. **Type and Setup disclosure groups:** inside white cards, with contents unchanged.
12. **Empty state:** "Tap Listen while they talk; replies show up here."

### BridgeView ← 01 Connect
The `Form` stays, with a hidden scroll background and the theme screen colour. Add `@AppStorage("tab") var tab = "bridge"` and `@State showSetup`.

1. **Hero section** (clear row background)
   - **Brand row:** `waveform.path` plus "BreathTalk" in `wordmark`.
   - **Title:** "Speak with / your breath."
   - **Body:** the design's description sentence.
   - **Band card**
     - Top row: `applewatch` icon in a `dotSoft` circle; `deviceName ?? "Sensor Bio band"`; `bandDescription`; "Connected" or "Not connected" in place of the battery %.
     - Then 4 `CheckRow`s:
       1. "Mac linked" / `macState`: done when `macConnected`.
       2. "Band paired": done when `connected`; subtitle is "Sign in through the Mac first" when not signed in.
       3. "Snug on your wrist": done, warning or pending from `worn`.
       4. "Streaming": done when `streaming && !game.settling`; subtitle is the existing settling/reading text.
   - **Tip row:** `hand.raised` with "Rest your arm and stay still while you talk. Movement blurs the signal."
   - **Primary pill**, driven by a pure `nextStep` helper:
     - Link the Mac → opens setup.
     - Sign in → `requestToken()`.
     - Pair a band → opens setup and calls `startPairing()`.
     - Start streaming → `startStreaming()`.
     - Start calibration → `game.beginCalibration()`, then `tab = "calibrate"`.
   - **Disclaimer:** "Assistive communication aid. Not a medical device."
2. **Talk and Phrase board** sections, as today when a board exists.
3. **"Bridge setup" disclosure row**
   - When `showSetup || !signedIn || !connected`, the existing Mac, Account, Band, Stream (Diagnostics unchanged), Buzz and Log sections render below, unchanged.
   - Only the tint (`dot`) and the white row backgrounds change.
4. **`WarningLabel`:** amber triangle.

### PhraseBoardView ← 04 Board
- **`TalkSection`**
  - The word in `title`, with `MorseCode(screen.symbols)`.
  - The upcoming phrase (when it isn't on the board) becomes a "speaking soon" banner: `accentSoft` fill, `accent` border, radius 20, with `RingTimer(.s)` showing `speaksIn` and the existing text.
- **`PhraseBoardSection`**
  - A 2-column `LazyVGrid` (gaps 9 and 8) of `PhraseCard(text, code, shortcut, selected: active)`.
  - The active card shows its caption and a `RingTimer(.s)`, replacing `CountdownRing`.
  - The SOS row becomes a `dangerSoft` capsule with a `danger` border, holding "SOS" and `MorseCode("...---...")` in `danger`, and keeping the existing text.
  - Header and footer text unchanged.

**Acceptance:**
- The shared checks.
- The hero rows and button follow linking, pairing and streaming, and "Start calibration" lands on the Calibrate tab mid-run.
- The setup sections and Diagnostics can still be reached.
- The phrase grid shows when the Mac sends a board.
- Conversation: Listen → bubbles and cards → tap → the said card. Type and Setup work.
- The privacy text is unchanged.

---

## Skipped / needs a backend
- **03 Talk:** Morse composer and suggestion chips.
- **06 Word Waves challenge** screen. The existing challenge toggle and score row are only restyled.
- **08 SOS** full screen.
- **09 Me** screen.
- **The 5-item floating tab bar.** The native `TabView` stays.
- **Battery % in the hero card.** It's still in the Band setup section.
- **Band buzz tip and per-breath buzz.**
- **On-phone transcription.** "Audio stays on this phone" is not used.
- **The live breathing-trace graph.** A paced circle stands in.
- **The "Suggest" action.** "Type" takes its place.
- **Signal source and quality ("Heartbeats 9.4 dB") and the calibration stats ("14/min", "+18 bpm", "2.4 s").**
- **The "Hold" button inside the YOU SAID card.**
- **Inter and Manrope fonts.** They would need Info.plist.
- **Status bar and home indicator mockups.** The system draws these.