# UI combination plan: apply the Figma wireframes to the BreathTalk Bridge app

**Repo / branch:** `~/SyncBio-worktrees/ui-combination` · `bt/ui-combination`
**Design source:** `docs/ui-combination/design-ref/` (`ux-spec.md`, `01-crossoff.*`, `02-calibration.*`, `03-conversation.*`). The Figma MCP is not authenticated, so these exported boards are the source of truth.
**Per-phase gate:** `cd BreathTalk && bash Bridge/Typecheck/typecheck.sh`

## Context

The Bridge iPhone app (SwiftUI, `BreathTalk/Bridge/Sources`) grew screen by screen. Game and Calibrate force a dark navy look with per-option rainbow colors. Conversation and Bridge are stock `Form`s. The Game tab also shows heart rate (`a live heart-rate readout`), which the spec bans on demo screens. The Figma boards define one calm, high-contrast, large-type look: grayscale ink on paper, outlined cards, B/H chips, a connection status line and a 66 pt countdown ring. A patient can read it from 0.5 m and a caregiver from 1 to 2 m.

The goal is to apply that look to every tab **without changing any behavior**. Every binding, action, disabled-rule and model-produced string stays wired exactly as it is today. The work is split into five phases. Each phase fits in one fresh session and type-checks on its own.

---

## Hard constraints (restate at the top of every phase session)

- **View and presentation layer only.** You may edit only the view files listed per phase, plus the new `Theme.swift`.
- **Do not change:** the BreathCore, BreathLink and BreathView packages; detection; model logic in `BridgeModel`, `GameModel`, `CalibrationModel`, `ConversationModel`, `ConversationClient`, `ConversationAudio`, `PhoneCalibration` or `PhoneProfile`; networking; ports **7468 / 7470 / 8765**; the **`/pick`** endpoint; model or OpenAI APIs.
- **Do not touch `project.yml` or Info settings.** It keeps only `NSAllowsArbitraryLoads`. **Never add `NSAllowsLocalNetworking`.** A new file in `Sources/` needs no `project.yml` change, because xcodegen globs the folder.
- **Leave the `CardCrossOff` usage in `ConversationModel` untouched.**
- **No health values as new copy.** No heart rate, breaths/min, PPG or SNR on demo screens, and no example copy that includes them. Existing diagnostics on Bridge get tucked into a collapsed group (Phase 5); they are not deleted.
- **Tabs:** keep all **4** tabs with their exact `Label("Bridge", systemImage: "antenna.radiowaves.left.and.right")`, `Label("Game", systemImage: "wind")`, `Label("Calibrate", systemImage: "lungs")` and `Label("Conversation", systemImage: "bubble.left.and.bubble.right")`, the tags `"bridge" / "game" / "calibrate" / "conversation"`, and `@AppStorage("tab")`. The spec shows 3 tabs. We keep Calibrate anyway.
- **Copy:** strings the app shows today stay as they are. This matters most for strings produced by the model (`game.message`, `countdown.label`, `model.headline`, `model.hint`, `model.timerCaption`, warnings). Where the spec copy differs from the code, for example `"one long, deep breath"` vs the code's `"one big breath"` for Cross-off, **the code wins**, because the spec describes an older build.
- **`[RECOMMENDED]` items** that need new model state are listed under "Skipped / needs backend" below. They are implemented only when they can be derived purely from state the models already publish.
- **Typecheck runs against macOS 15** (`swiftc -target arm64-apple-macos15`). Theme code must avoid UIKit (`UIColor`, `Color(uiColor:)`, `UITabBarAppearance`) or wrap it in `#if os(iOS)`. Keep the existing `#if os(iOS)` guards around `.keyboardType` and `.textInputAutocapitalization`.
- **No worktree creation, no commits, no push** inside a phase session; the orchestrator verifies and commits each phase on bt/ui-combination.

---

## Design tokens → `BreathTalk/Bridge/Sources/Theme.swift` (new, Phase 1)

One file, `enum Theme` namespace + small reusable views/modifiers. Values come from the board CSS.

### Color: light/dark via semantic styles (no UIKit)
The wireframe is grayscale: `#111` ink on `#fff` paper. Every token is built from `Color.primary` and `.background`, so the design flips automatically in system dark mode. That removes the need for the forced `.environment(\.colorScheme, .dark)`.

| Token | Board value | SwiftUI |
|---|---|---|
| `ink` | `#111` text, borders, filled chips, primary button | `Color.primary` |
| `paper` | `#fff` card / screen | `.background` (`BackgroundStyle`), used as a fill and as the inverse foreground on ink |
| `inkMuted` | `#333`–`#555` captions | `Color.secondary` |
| `line` | `#888` future-cell border | `Color.primary.opacity(0.45)` |
| `hairline` | `#bbb`/`#ccc` separators, tab bar top | `Color.primary.opacity(0.22)` |
| `fillJudged` | `#e9e9e9` judged cell | `Color.primary.opacity(0.09)` |
| `fillReading` | `#f0f0f0`/`#ddd` reading row / cell | `Color.primary.opacity(0.07)` / `0.13` |
| `fillCrossed` | `#e4e4e4` crossed row | `Color.primary.opacity(0.11)` |
| `textCrossed` | `#9b9b9b` (~35%) | `Color.primary.opacity(0.38)` |
| `borderCrossed` / `disabled` | `#aaa` | `Color.primary.opacity(0.35)` |
| `warning` | — (wireframe uses a ⚠ glyph) | `Color.orange`, **always paired with `exclamationmark.triangle.fill`**, never color alone |

### Type scale
| Token | Spec | SwiftUI |
|---|---|---|
| `screenTitle` | 34 bold | `.system(size: 34, weight: .bold)` (Conversation/Bridge use the native large title, which is also 34) |
| `optionWord` / `optionWordCompact` | 22 / 16 semibold | `.system(size: 22, weight: .semibold)` / `16` (one constant; see `[RECOMMENDED]` 18) |
| `status` | 17 regular, max 2 lines | `.system(size: 17)` |
| `headline` (calibration / start) | 24–28 bold | `.system(size: 26, weight: .bold)` |
| `transcript` | title3 20 | `.system(size: 20, weight: .semibold)` |
| `replyText` | 20 semibold | same as transcript |
| `pacedWord` | ≥ 28 | `.system(size: 34, weight: .bold)` |
| `ringNumber` / `ringLabel` | 22 heavy / 10 bold | `22 .heavy monospacedDigit` / **11** bold (spec floor "never below 11 pt") |
| `cellBig` / `cellSmall` | 19 black / 11 bold | `.system(size: 19, weight: .black)` / `11 .bold` |
| `chip` / `chipCompact` | 15 / 12 heavy | |
| `button` | 15 semibold (footer), 22 heavy (Go) | |
| `sectionLabel` | 13 heavy uppercase, tracking 0.6 | `"SAID"`, `"REPLIES"` |
| `caption` | ≥ 13 | `.system(size: 13)` |

### Spacing, sizes, radii, strokes
- **Spacing:** `screenH = 20`, `cardInset = 16`, `cardPad = 14`, `rowGap = 8` / `rowGapCompact = 5`, `stripGap = 8`, `stack = 12`.
- **Sizes:** `ring = 66` (stroke 6), `menuButton = 44`, `cellHeight = 64` / `cellHeightCompact = 52`, `rowHeight = 56` / `rowHeightCompact = 40`, `chip = 30` / `chipCompact = 24`, `footerButton = 44`, `primaryButton = 56` (≥ 52), `recordButton = 60`, `replyCard = 56`, `pacedCircle = 170`, `progressBar = 6`.
- **Radii:** `card = 20`, `overlay = 24`, `row = 14` / `rowCompact = 10`, `cell = 12`, `chip = 8`, `button = 12`, `primary = 14`, `segment = 9`, `tag = 6`.
- **Strokes:** `hairline = 1.5`, `heavy = 3`, `overlayBorder = 2`.

### Reusable components (all internal; names chosen to avoid the file-private `CountdownRing` / `Morse` in `PhraseBoardView.swift` and `StartGuide` / `ConfirmScan` in `GameView.swift`)
- **`ThemeRing(countdown: GameModel.Countdown?)`**: the 66 pt ring. Track `fillJudged`, ink arc trimmed by `fraction`, whole seconds `Int(seconds.rounded(.up))` (or `–`), and `countdown.label` underneath. `accessibilityElement(children: .combine)`. Used by the Game header and `CalibrationView`.
- **`StatusLine`**: a leading glyph plus one line of 15 pt text. It has `init(glyph:text:)` and an enum `StatusLine.Band`, with a **pure** factory computed from existing published state:
  `static func band(connected: Bool, streaming: Bool, settling: Bool, warning: String?, confidence: Double?, worn: Bool?) -> Band`.
  It produces these states:
  - not connected: `circle` + **"Pair and connect the band on the Bridge tab first."**
  - connected, not streaming: `circle` + **"Start streaming the band below"**
  - settling: `circle.lefthalf.filled` + `Band connected · settling…`
  - reading: `circle.fill` + `Band connected · reading breaths`
  - warning: `exclamationmark.triangle.fill` (orange) + the warning text
  - low confidence (`confidence < 0.5`): triangle + `"Last breath was hard to read (N% sure): snug the band"` (existing copy)
  - `worn == false`: triangle + **"Not on the wrist"**

  Priority order: worn → warning → not connected → not streaming → settling → low-confidence → reading.
- **`.themeCard(heavy: Bool = false)`**: modifier. Padding 14, `paper` fill, 20 radius, ink stroke 1.5, or 3 when `heavy` (reply round).
- **`OutlineButtonStyle(height: 44)`**: 1.5 ink border, radius 12, 15 semibold. It reads `@Environment(\.isEnabled)`; disabled = **dashed** `disabled` border plus 40% text. The label stays visible, and VoiceOver still says "dimmed". Pressed = `fillReading`.
- **`PrimaryButtonStyle(height: 56)`**: `ink` fill, `paper` text, radius 14, 22 heavy. Disabled = 35% opacity.
- **`BeatChip(letter: String, filled: Bool, struck: Bool, compact: Bool)`**: rounded square, radius 8, 1.5 border. `filled` = ink background with paper text. `struck` = strikethrough plus crossed colors.
- **`BeatCell(big:small:state:fraction:compact:)`** with `enum State { future, open, reading, judged }`:
  - open: 3 pt ink border, a pulse circle in `fillJudged` scaled `0.35 + 0.6·fraction`, and a 6 pt bottom progress bar (ink on a `fillJudged` track)
  - reading: 3 pt **dashed** border plus `fillReading`
  - judged: `fillJudged`
  - future: 1.5 `line` border

  It reads `accessibilityReduceMotion` and drops the pulse when that's on, keeping only the bar. Phase 2 uses it for Cross-off and Phase 4 for Conversation's strip.
- **`SectionLabel(_ text)`**: 13 heavy uppercase, tracking 0.6, `inkMuted`.
- **`TextTag(_ text)`**: outlined 11 heavy tag (the `"AI"` tag).
- **`ReplyCapsule(_ text)`**: 2 pt ink capsule, 14 bold (`Reply to “…”` / `Replies`).
- **`PacedBreath`** (added in Phase 3): `static func phase(at: Date) -> (inhaling: Bool, eased: Double)` for the 4 s in / 6 s out cycle. **`PacedCircle(scale:word:arc:heavy:)`** has a dashed outer ring, an inner `fillJudged` disc with an ink border, and a center word. With Reduce Motion it uses a bottom-up fill instead of scaling. Both replace the duplicated math in `StartGuide` and `CalibrationView`.

---

## Frame → view map

| Figma frame | SwiftUI target |
|---|---|
| Shared anatomy: tab bar | `BridgeApp.swift` (native `TabView`, all 4 tabs) |
| Shared anatomy: connection status line | `Theme.StatusLine`, placed in `GameView` (P2), `CalibrationTabView` (P3) and `BridgeView` (P5) |
| 01 Cross-off (hero + A Reading, B Confirm, C 8 options) | `GameView` (header, controls, status, said, footer, Go, hold pad) + `CrossOffView` (strip, rows, chips, footer buttons) |
| 02 Calibration / start | `StartGuide` in `GameView.swift` (the start overlay; this is literally frame 02), plus `CalibrationView` (big-breath sheet / tab run) and `CalibrationTabView` (idle Calibrate tab), which use the same visual language |
| 03 Conversation | `ConversationView` |
| — (no frame) | `BridgeView`, `PhraseBoardView` (`TalkSection`, `PhraseBoardSection`): shared theme only |
| 04 story slide | **Not an app screen. Out of scope.** |

---

## Phase 1: `Theme.swift` + app shell

**Files:** `Sources/Theme.swift` (new), `Sources/BridgeApp.swift`.

**Changes**
1. Create `Theme.swift` with every token and component above except `PacedBreath`/`PacedCircle`, which come in Phase 3, and `BeatCell`/`BeatChip`, which may be finalized in Phase 2. Nothing uses them yet, so behavior can't change.
2. `BridgeApp`: add `.tint(Theme.ink)` on the `TabView`. The native bar then shows the active tab as an ink-filled SF Symbol with its label, so the state never relies on color alone. **Do not** replace the system tab bar with a custom one. The spec's 4 pt top indicator is listed as skipped below.
3. Leave the `TabView(selection: $tab)` children, Labels, systemImages, tags, `@AppStorage("tab")`, the `init()` with `SB_SDK.environment = .production`, and the `onChange(of: scenePhase, initial: true)` switch **byte-identical**.

**Must stay wired:** `model.phaseChanged(...)`, all four `.tag(...)` values, and the constructor arguments `GameView(game: model.game, bridge: model)`, `CalibrationTabView(game:bridge:)` and `ConversationView(model: model.conversation, macConnected: model.macConnected)`.

**Verify**
- [ ] `cd BreathTalk && bash Bridge/Typecheck/typecheck.sh` passes.
- [ ] `grep -n 'Label("' Bridge/Sources/BridgeApp.swift` shows exactly the 4 original Labels and icons; `grep -n '.tag("'` shows the 4 tags.
- [ ] `git diff --stat` touches only `Theme.swift` and `BridgeApp.swift`.
- [ ] `Theme.swift` has no `UIColor` or `import UIKit` outside `#if os(iOS)`.

---

## Phase 2: Cross-off / Game (frame 01)

**Files:** `Sources/GameView.swift` (the `GameView` struct and `ConfirmScan`; `StartGuide` waits for Phase 3), `Sources/CrossOffView.swift`, `Sources/Theme.swift` (finalize `BeatCell` / `BeatChip`).

**Visual changes, top to bottom (frame 01 layout)**
1. **Screen:** paper background. Remove `.background(Color(red: 0.06…))` and the screen-wide `.environment(\.colorScheme, .dark)`. Padding is `screenH` 20 horizontal.
2. **Header:** title `game.isCrossOff ? "Cross-off" : "Word Waves"` at 34 bold, left. `ThemeRing(countdown: game.countdown)` on the right. The ring keeps the model labels (`beat N/M`, `holding`, `settling`, `from last time`, `next`, `new words`).
3. **Controls row:** the segmented `Picker("Input", selection: $game.input)` (fills the width), plus the `Menu` label changed from `slider.horizontal.3` to `ellipsis` inside a 44 × 44 ink-outlined circle. **Every menu item stays identical:** the Challenge toggle; 8 words; the Pick by picker with its 3 tags; Inhale/exhale; Big breath at with calibrated/5σ/6σ/7σ; `Calibrate big breath…`; `Forget calibration`; Band starts from last time; `Forget last time`; `New game`. Same conditions, same actions.
4. **Connection line:** `StatusLine(.band(connected: bridge.connected, streaming: bridge.streaming, settling: game.settling, warning: game.signalWarning, confidence: game.lastConfidence, worn: bridge.worn))`, shown only when `game.input == .band`. This **replaces**:
   - the red `signalWarning` Label in the header
   - the `"Band streaming · … bpm · N samples"` text (**heart rate removed from the screen**)
   - the orange low-confidence caption

   All three come from the same state.
5. **Status message:** `game.relaxing ? "\(game.message) · relax the exhale, then breathe" : game.message` at 17 pt, `lineLimit(2)`, ink.
6. **Reply capsule:** `ReplyCapsule(game.replyTo.map { "Reply to “\($0)”" } ?? "Replies")` above the card when `game.isReplyRound` (moved out of the header).
7. **Board card**, with the same `board` switch and the same `.overlay { ConfirmScan }` and `.overlay { StartGuide(...) }`.
   - **`CrossOffView`:** `.themeCard(heavy: game.isReplyRound)`. The experimental banner becomes a full-width strip above the strip, and keeps the text `EXPERIMENTAL: inhale / exhale is guessed from heart rate`. **Reorder to frame order: beat strip, then option rows, then footer.**
   - **Beat strip:** `BeatCell` per beat (`0..<max(1, game.beatCount)`), using the existing derivations unchanged: `judged`, `open = k == game.beat && !game.waitingForStart`, `reading = k == game.readingBeat`, `fraction = game.beatFraction`. Labels are unchanged: `judged.rawValue` / `…` / `now` / `k+1`, and `GameModel.beatName` / `reading…` / `holding` / `beat k+1`.
   - **Option rows:** monochrome; `GameView.palette` is no longer used here. Height is 56, or 40 compact (`choices.count > 4`). The word is `optionWord` / `optionWordCompact` with `lineLimit(1)` and `minimumScaleFactor(0.6)`. States are derived only from existing state:
     - live: 1.5 border on paper
     - reading (`game.readingOptions.contains(i)`): 3 pt border, `fillReading`, and a `reading…` caption
     - crossed: keep the existing `out` fade from `game.eliminatedAt[i]` over 0.4 s inside the `TimelineView`, which drives strikethrough, `fillCrossed` and `textCrossed` (mix by `out`)
     - preview / confirm (`i == game.previewed`): 3 pt border and heavy weight
     - challenge target: keep the `◎ ` prefix
     - rows never reorder
   - **Chips:** a `BeatChip` per `choice.pattern` element using `BeatSymbol.symbol(for:inhaleExhale:)`. `filled = k < game.beatInputs.count && game.beatInputs[k] == symbol` (judged and matched). `struck = k < game.beatInputs.count && game.beatInputs[k] != symbol` (the beat that crossed the row off).
   - **Accessibility** (new modifiers only): rows read `"Yes, code breath breath, still possible"` or `"Help, crossed off"`. Cells read `"Beat 1, breath"`, or `"Beat 2, now, N seconds left"` using `game.countdown?.seconds`.
   - **Footer:** three `OutlineButtonStyle` text buttons, `Undo beat` / `Reset` / `More words`. Actions and `.disabled(...)` expressions are copied verbatim (`game.undoBeat()` / `game.resetRound()` / `game.nextWords()`).
   - **Waves mode** (Scan/Pattern, no frame) keeps its dark canvas. Scope `.environment(\.colorScheme, .dark)` and the gradient to the `waves` view only, so the white ball and palette lines stay visible on the now-light screen. `GameView.palette`, `replyTint` and `litTint` stay because waves uses them.
   - **`ConfirmScan`:** paper panel at 0.95, `overlay` radius. The lit row gets a 3 pt border with the `▶ ` prefix kept, plus the bottom fill bar in ink. Keep `.allowsHitTesting(false)`.
8. **Said:** `SectionLabel("Said")`. The text is 20 semibold `game.said.joined(separator: " · ")`. The empty state is italic `inkMuted` "Your words show up here". A hairline goes above it. `[RECOMMENDED]` speaker glyph: view-local `@State var spokeAt: Date?` set in `.onChange(of: game.said.count)` when the count increases, showing a `speaker.wave.2.fill` next to the label for about 1.5 s. This is derived purely from published state.
9. **Score row** (challenge): same text, caption style.
10. **Go button:** `PrimaryButtonStyle`, same `if game.waitingForStart` and `game.go()`. It moves into the overlay in Phase 3; Phase 2 only restyles it in place. **Calibrate button:** `OutlineButtonStyle(height: 52)`, same condition, same `Recalibrate (%.1fσ)` / `Calibrate big breath` strings, same `game.beginCalibration()`.
11. **Hold pad (`inputArea .hold`):** `RoundedRectangle(cornerRadius: 18)` with an ink border, `fillReading` when idle and an `ink` fill with paper text while `pressing`. **The `DragGesture` / `@GestureState pressing` / `.onChange(of: pressing)` block is copied unchanged.** The helper text stays, as caption. **Band branch:** when not streaming, keep `Button("Start streaming the band") { bridge.startStreaming() }` (now `PrimaryButtonStyle`) with `.disabled(!BandStreamStatus.canStart(...))` and the pair-prompt caption. When streaming, show nothing here; the status line covers it.

**Must stay wired:** `.task { await game.run() }`, `.onDisappear { game.cancelPress() }`, the calibration `.sheet` binding (`game.calibration`, `game.endCalibration()`, `.interactiveDismissDisabled()`), `game.pressBegan/pressEnded/cancelPress`, every Menu binding, `bridge.startStreaming()`, and the `ballMotion` / `WaveLayout` / `BallMotion` code, which is untouched.

**Verify**
- [ ] Typecheck passes.
- [ ] `git diff` on `GameView.swift` keeps the `DragGesture` block, `.task`, `.sheet` and every Menu item (diff the Menu body; it should only change its `label:`).
- [ ] `grep -n "bpm\|heartRate" Bridge/Sources/GameView.swift Bridge/Sources/CrossOffView.swift` returns nothing.
- [ ] Footer `.disabled` expressions match the originals character for character.
- [ ] No model file in the diff: `git diff --stat -- 'BreathTalk/Bridge/Sources/*Model*.swift'` is empty.
- [ ] Optional device or simulator check: 4-option and 8-option rounds both fit on a 390 × 844 screen; crossed rows strike and fade; the open cell pulses and fills.

---

## Phase 3: Calibration / start (frame 02)

**Files:** `Sources/GameView.swift` (the **`StartGuide`** struct, plus moving Go/Calibrate into it), `Sources/CalibrationView.swift`, `Sources/CalibrationTabView.swift`, `Sources/Theme.swift` (add `PacedBreath` + `PacedCircle`).

**`StartGuide` (the start overlay, frame 02)**
- Panel: `paper.opacity(0.88)` with a 2 pt ink border and radius 24, covering the card. The card is still visible behind it, dimmed.
- Above the headline: `SectionLabel(game.isReplyRound ? "Replies are ready" : "Get ready to start")`. The copy is kept and demoted, so there is exactly one headline.
- **Headline:** the existing `headline(...)` function, unchanged, at 26 bold, max 2 lines (3 allowed for warnings). Post `AccessibilityNotification.Announcement` on change, matching `CalibrationView`.
- **Paced circle:** `PacedCircle`. Its scale comes from the existing logic (`forming ? 0.5 + 0.5·depth : paced.scale`). The arc is `depth` drawn in ink, with a heavy outline while forming. The center word comes from the existing `centerWord(...)`. Add Reduce Motion support (bottom-up fill), which is new and view-only.
- **Hint:** the existing `hint`, unchanged, at 17 pt. `[RECOMMENDED]` (view-only): show `max(1, …)` seconds so it never displays 0 or flickers under 1 s.
- **Step ticks:** three capsule ticks, `Breathe in deep → Breathe out → Start`, with `→` between them. Done = `checkmark.circle.fill` plus **bold** in ink; active = filled number; pending = outline. No color is used for state.
- **Go:** move the `goButton` (`PrimaryButtonStyle`, `game.go()`) **into** the guide, under the ticks. Delete the standalone `if game.waitingForStart { goButton }` from `GameView.body`. This is safe because the guide renders iff `game.waitingForStart`, the same condition. Move the `calibrateButton` in under Go too, with its original condition `game.isCrossOff && game.input == .band`. The guide view must **not** get `allowsHitTesting(false)`; only `success` keeps it.
- **Success flash:** a 72 pt `checkmark.circle.fill` in ink, then `You did it!` / `Started` and the existing sub-copy, with all ticks checked. Same 2.5 s timing and the same fade math.

**`CalibrationView`** (the big-breath sheet, also hosted by the Calibrate tab)
- Paper background; drop the forced dark scheme. Header `"Big-breath level"` at 34 bold, with `ThemeRing(countdown:)` only when `streaming && countdown.total > 0` (same condition).
- Measuring section:
  - progress bar: `ProgressView(value: model.overallProgress)` with `.tint(Theme.ink)`, keeping the accessibility label and value
  - warning: orange, with a triangle
  - headline: 26 bold, `isHeader`
  - **session-clock timer:** `model.timerSeconds` at 72 rounded with `model.timerCaption`, same accessibility
  - `PacedCircle`, which replaces the inline `pacedCircle(at:)`. Same 4/6 timing, same Reduce Motion fill
  - hint: 17 pt
  - 5 step ticks `Settle / Normal / Big 1 / Big 2 / Big 3` in the same capsule style, with the `currentStep` mapping unchanged
- Outcome: an ink check, or an orange `exclamationmark.triangle.fill` on failure, then the headline, hint and `failureReason`.
- Buttons: `Done` / `Retry` use `PrimaryButtonStyle`; `Recalibrate` / `Cancel` use `OutlineButtonStyle(height: 52)`. Same branches, same `close` / `model.retry()`.
- Keep `.task(id: streaming) { if streaming { await model.run() } }` and the `.onChange(of: model.headline)` announcement.

**`CalibrationTabView`** (idle)
- Title `"Calibrate"` 34 bold; `lungs` 56 in ink; `levelTitle` at 28 bold (σ values aren't health values, so they stay); description 17 `inkMuted`.
- Band status: when streaming, `StatusLine(glyph: "circle.fill", text: "Band connected · streaming")` (existing copy). When not streaming, `StatusLine(.band(...))` plus an outline `Start streaming the band` button with the same `.disabled(!BandStreamStatus.canStart(...))`, and the same pair or "do it on the Bridge tab" caption.
- `Start` / `Recalibrate`: `PrimaryButtonStyle`, `.disabled(!bridge.streaming)`, `game.beginCalibration`. `Forget calibration`: `OutlineButtonStyle`, `role: .destructive` in red, `game.forgetCalibration`, same `calibratedMinPeak != nil` condition.
- Keep the `if let calibration = game.calibration { CalibrationView(...) } else { idle }` switch.

**Verify**
- [ ] Typecheck passes.
- [ ] `GameView.body` no longer has a standalone `goButton`, and `StartGuide` calls `game.go()` and `game.beginCalibration()` under the same conditions.
- [ ] `CalibrationView` still references `timerSeconds`, `timerCaption`, `overallProgress`, `retry()`, `close`, `.task(id: streaming)` (`grep`).
- [ ] `CalibrationTabView` still has `Start` / `Recalibrate`, `Forget calibration`, `Start streaming the band` with `BandStreamStatus` guards.
- [ ] No duplicated paced-cycle math remains (`grep -n "truncatingRemainder" Bridge/Sources/*View*.swift` hits only `Theme.swift`).
- [ ] Optional on device: the sheet from the Game menu and the Calibrate tab both run; Done saves; Recalibrate restarts; Forget clears.

---

## Phase 4: Conversation (frame 03)

**Files:** `Sources/ConversationView.swift` (and `Theme.swift` only if a component needs a parameter).

**Structure:** `NavigationStack { ScrollView { VStack(spacing: 12) { … } } }` replaces the `Form`. Keep `.navigationTitle("Conversation")` (large title, 34) and `.scrollDismissesKeyboard(.interactively)`. Keep `.onDisappear { model.discardRecording() }`.

**Sections, top to bottom**
1. **Record card** (`.themeCard()`): a full-width, 60 pt button with a 2 pt border and radius 14, calling `model.toggleRecording()`.
   - Icon: `mic.circle` when idle, `stop.circle.fill` while recording, a `ProgressView()` spinner while sending. All ink.
   - Labels unchanged: `Listening — tap to stop` / `Sending…` / `Tap to record them`.
   - While recording, keep the level `ProgressView(value: levelFraction)` (ink) and `"%.1f s"` elapsed. The recording cue is the stop icon plus text plus elapsed time, not a red dot alone.
   - `.disabled(model.stage == .sending)`.
   - Under the button: `model.message` when present, then the **always visible** privacy line with a `lock` glyph at 13 pt: `Audio is sent to OpenAI on the Mac for transcription.`
   - Add `.accessibilityValue` announcing the stage (view-only).
2. **Exchange** (`if let ex = model.exchange`):
   - **Transcript:** `“\(transcript)”` at 20 semibold.
   - **Header:** `SectionLabel("Replies")`, plus `AI…` and a small `ProgressView` when `ex.aiPending == true`.
   - **Reply cards:** `ForEach(ex.cards ?? [])`. Each card is a **Button** that calls `model.tap(card)`, disabled once `picked != nil`. It's ≥ 56 pt with radius 14 and a 1.5 border. Text is 20 semibold, with `TextTag("AI")` when `card.source == "ai"`, and a speaker glyph when picked. All flags use the existing derivations (`isPicked`, `isPreview`, `forming`, `crossedOff`):
     - picked: 3 pt border
     - preview or forming: 3 pt border, `fillReading` and `reading…`
     - crossed off: strikethrough, `fillCrossed` and `textCrossed`

     The code area keeps the same three-way switch: `BeatChip`s from `model.crossLabel(card)` split on `·`, with filled = judged and matched via `cross.inputs[k].rawValue == letter`; or `"tap"`; or the Morse `ConversationExchange.codeGlyphs(card.code)` in dots-and-dashes mode. The caption `Tap to pick (no band)` stays inside the card as small text, so the tap path and its wording are preserved. VoiceOver: `"<text>. Suggested by AI. Double-tap to say it."`
   - **Cross strip** (`if model.crossPickable`): `BeatCell`s from Phase 2. `judged`, `open` and `holding` come from `model.cross` exactly as today. `crossStatus` text, unchanged, sits under it at 13 pt.
   - **Breathed** (codes mode): keep the `LabeledContent("Breathed", …)` monospaced, styled as a row.
   - **Hint panel:** the same three-way footer copy (crossPickable / breathPickable / `Tap a card to say it.`) in a `fillJudged` panel. **No "Use in Cross-off" button** (skipped, needs backend).
   - **Go / Reset** (`if model.crossPickable`): `Go` uses `PrimaryButtonStyle`, `model.go()`, `.disabled(model.cross?.started == true)`. `Reset` uses `OutlineButtonStyle`, `model.resetRound()`, `.disabled(model.cross?.started != true)`.
   - **Picked line + Clear** (`stage == .picked || .cards`): when `ex.picked` is set, show `speaker.wave.2.fill` and `Said: “<card text>”`, looking the text up by `picked.slot` in `ex.cards`. This is derived and not new state. Then `Button("Clear", role: .destructive) { model.clear() }` in `OutlineButtonStyle`.
3. **`DisclosureGroup("Or type what they said")`** (collapsed by default, view `@State`): the `TextField("Do you want water or juice?", text: $model.typed)` with `.focused($typing)`, `.submitLabel(.send)` and `.onSubmit { model.sendTyped() }`. Then `Button("Ask")` with the identical disabled expression.
4. **`DisclosureGroup`, Setup** (collapsed). Its label is `Setup · <mac link value> · <band value>`.
   - Contents:
     - `Mac link` row
     - `Picker("Pick a reply with", selection: $model.pickMode)`
     - `Band` row
     - `TextField("Reply server", text: $model.serverAddress)`, with its `#if os(iOS)` modifiers and monospaced font
     - `Toggle("Keep a copy of picks on this phone")`
     - the testing toggle (`showBreathButtons`) and the `Breathe (B) now` / `• short` / `— long` buttons, all with their disabled rules
   - Both footer strings go at the bottom, at 13 pt.
   - The server address is the only on-screen IP. It stays behind a collapsed group (see Risks).

**Must stay wired:** `toggleRecording`, `discardRecording`, `tap`, `go`, `resetRound`, `clear`, `sendTyped`, `testBigBreath`, `testBreath(".")`, `testBreath("-")`, the bindings `$model.typed`, `$model.pickMode`, `$model.serverAddress`, `$model.keepPhoneLog`, and reads of `crossPickable`, `breathPickable`, `cross`, `crossRemaining`, `crossLabel`, `previewSlot`, `pattern`, `stage`, `level`, `seconds`, `message`, `bandSamples`, `bandSettled`, and `macConnected`.

**Verify**
- [ ] Typecheck passes.
- [ ] Grep that each action above still appears in `ConversationView.swift` (one `grep -c` per name).
- [ ] The privacy string is outside every `DisclosureGroup`.
- [ ] `git diff --stat` shows no change to `ConversationModel.swift` or `ConversationClient.swift`.
- [ ] Optional on device: record, stop, sending, transcript and cards; tap a card to say it; breath/hold strip with Go and Reset; dots & dashes mode shows Morse; typed Ask works; Setup values toggle.

---

## Phase 5: Bridge screen polish (no frame; shared theme)

**Files:** `Sources/BridgeView.swift`, `Sources/PhraseBoardView.swift`.

**Changes**
- Keep the `Form` and the `.navigationTitle("BreathTalk Bridge")`. This is a setup screen with many native controls. Add `.tint(Theme.ink)`.
- New first row: `StatusLine(.band(connected: model.connected, streaming: model.streaming, settling: model.game.settling, warning: nil, confidence: nil, worn: model.worn))`. This turns the spec's **"Not on the wrist"** blocking state into the line. The existing `Label("Not on the wrist", …)` in the Band section stays.
- **Stream section:** move `Beats`, `Last beat (… bpm)`, `Signal (dB)`, `Heart rate` and `PPG samples` into a **collapsed** `DisclosureGroup("Diagnostics")`. The rows are moved, not deleted, so nothing lost. They're visible to engineers and kept off demo screenshots. The Recording picker, Start/Stop streaming and the background warning stay visible.
- Warnings (`backgroundedWhileStreaming`, pairing failures, `screen.signal` in `TalkSection`) become `Theme.warning` plus a triangle glyph, replacing the red/orange mix.
- `PhraseBoardView`: the active row highlight becomes `Theme.fillReading` with a semibold word. The `SOS` row stays red, because emergency is a deliberate semantic color. Keep `TalkSection` and `PhraseBoardSection` logic, `caption(_:)`, the private `CountdownRing` and `Morse` untouched apart from styling.
- **Must stay wired:**
  - Mac and sign-in: `connectToMac()` (Reconnect plus both `onSubmit`s), `$model.linkCode`, `$model.macAddress`, `requestToken()`
  - Pairing: `select(device)`, `closePairing()`, `startPairing()`
  - Stream and buzz: `$model.mode` (disabled while streaming), `start/stopStreaming()`, `$model.buzzIntensity`, `buzz()`
  - Log section; every `@unknown default` branch, which the typecheck builds the SDK stand-in with library evolution specifically to catch
- **Final sweep:** `grep -n "Color(red" Bridge/Sources/*View*.swift` should only hit the waves canvas and palette in `GameView.swift`. `grep -n "colorScheme, .dark"` should only hit the waves card.

**Verify**
- [ ] Typecheck passes.
- [ ] Every original `model.*` call in `BridgeView.swift` is still present (compare `grep -o "model\.[a-zA-Z]*("` before and after).
- [ ] Heart rate, SNR and PPG appear only inside the Diagnostics group.
- [ ] Whole-branch guard: `git diff --stat main...HEAD -- BreathTalk/Bridge/project.yml BreathTalk/Packages 'BreathTalk/Bridge/Sources/*Model*.swift' BreathTalk/Bridge/Sources/ConversationClient.swift BreathTalk/Bridge/Sources/Info.plist` is empty. Adjust the paths to the real package dirs.
- [ ] `grep -rn "NSAllowsLocalNetworking" BreathTalk/Bridge` finds only the existing comment.

---

## `[RECOMMENDED]` items

**Implemented (derivable from existing published state, view-only)**
- Connection-line wording `Band connected · settling…` / `· reading breaths`, from `bridge.streaming` and `game.settling` (P2, P5).
- Speaker glyph next to **Said** when a word is spoken, from `game.said.count` changes (P2).
- Settle countdown in the hint never shows below 1 s (P3).
- Picked state `Said: “…”` with speaker plus Clear on Conversation, from `ex.picked.slot` (P4).
- Reduce Motion on the start-overlay paced circle and beat pulse (P2, P3).

**Skipped / needs backend**
- **Use in Cross-off** button, or auto-forward with "Replies are ready on the Game tab". `ConversationModel` has no path to `GameModel`; reply rounds reach the Game through the Mac reply server and `BridgeModel` routing.
- **Hide Morse codes when forwarding to Cross-off.** It depends on that forwarding. (Breath/hold mode already hides Morse.)
- **Demo settle 15–20 s.** That's a model/detector constant (`settleSeconds = 30`).
- **"holding" → "wait…"**: the ring label is produced by `GameModel`. Renaming only the cell label would make the two disagree.
- **Model puts the neutral/later reply last.** That's server/prompt work.
- **Speak "Started" on the success flash.** That needs a speech call in the model; it's an open question in the spec.
- **Tab bar top indicator bar.** The native `TabView` can't draw it. A custom bar would re-implement selection and accessibility, so it isn't worth the risk.
- **Compact option word 18 pt.** This is a single `Theme` constant. Leave it at 16 (frame value) and raise it only after a device check shows 8 rows still fit.

---

## Risks

- **The typecheck is not an iOS build.** It compiles against macOS 15 with an SDK stand-in, so iOS-only API misuse can slip through or false-fail. Keep UIKit out of `Theme.swift`. Where Xcode is available, an `xcodegen` + simulator build is the real proof.
- **Removing the forced dark scheme** changes the look in a dim room. Tokens built on `.primary` and `.background` still give a proper dark mode when the phone is in dark mode, but Steven should confirm that following the system setting is wanted.
- **Waves mode stays dark** inside a light screen, because it has no frame. That's a deliberate island, not an oversight.
- **Vertical fit:** `GameView` doesn't scroll. The added status line and capsule cost about 50 pt. 8-option rounds on small phones (SE, 667 pt) may squeeze. Mitigate with the compact sizes and the existing `minHeight: 240`, and check on the smallest supported device.
- **TimelineView at 30 fps** redraws the rows and strip. Keep fades computed from `eliminatedAt` (no `.animation` on rows), and keep the view tree per row shallow.
- **Moving Go into the overlay (P3)** relies on the guide being shown iff `game.waitingForStart`, which holds in the current code. Never put `allowsHitTesting(false)` on the guide.
- **Form → ScrollView (P4)** loses `Form` row styling and section semantics. Watch keyboard avoidance for the typed field and the server field.
- **Copy drift:** the spec's copy is partly older than the code. Never "fix" model-produced strings to match the spec.
- **On-screen IP:** the Reply server field inside Setup can show an address when expanded. It stays collapsed by default; removing it would remove a function.
- **Name collisions:** `PhraseBoardView.swift` has file-private `CountdownRing` and `Morse`, and `GameView.swift` has `StartGuide`, `ConfirmScan`, `BallMotion` and `WaveLayout`. The new types are `ThemeRing`, `BeatCell`, `BeatChip`, `PacedCircle`, `StatusLine` and friends.

## Out of scope
- **Story slide 04.** It's a 16:9 pitch slide, not an app screen.
- Any change to models, detection, packages (BreathCore, BreathLink, BreathView), networking, ports 7468/7470/8765, `/pick`, OpenAI/model APIs, `project.yml`, `Info.plist`, or entitlements.
- New features: Conversation-to-Game forwarding, the settle-time change, new speech.
- Replacing the system tab bar; Dynamic Type scaling of the fixed sizes (`@ScaledMetric`), which could be a follow-up; app icon or launch screen.
- Removing the Calibrate tab to match the spec's 3 tabs.

## Session handoff
After each phase, update `BreathTalk/.claude/handoffs/ui-combination.md` (one doc, edited in place) with what shipped, the files, the typecheck result and any gotchas. Then tell Steven the import line: `@BreathTalk/.claude/handoffs/ui-combination.md`.
