# BreathTalk end-state spec (iPhone)

Exported read-only from the Figma file "BreathTalk — End-State Screens" (section "End state — iPhone" 6:70 plus "08 SOS" 11:677/59:724, and Components 3:2) on 2026-12-06. The wireframes at y ≥ 3300 were ignored.

All screens are 393×852 pt. Every screen has its verbatim Figma reference code (`NN-slug.tsx.txt`, React and Tailwind; treat it as a reference only, with exact values) and a 2× PNG render (`NN-slug.png`). Colours are given as hex along with the Figma variable name. In 8-digit hex the last two digits are alpha. Letter spacing is already converted to points. Fonts: **Inter** and **Manrope** (bundle both). This is a light-only design.

Contents: 01 Connect · 02 Calibrate · 03 Talk · 04 Board · 05 Word Waves · 06 Word Waves · Challenge · 07 Reply · 08 SOS · 09 Me · Design tokens · Components.

Shared chrome on every screen: the Status Bar (54 pt) at the top and the Home Indicator (34 pt) at the bottom. Screens 03–07 and 09 also show the floating glass Tab Bar (see Components), with the active tab marked in each section. 01 Connect, 02 Calibrate and 08 SOS have no tab bar.

Known gaps:
- The Figma motion keyframes for the animated "Breathing halo" (02, 03, 05, 06) were not exported. Only its static look is specified.
- Some colours on 05 Word Waves that exist only inside SVG assets were estimated from the render and are marked *(screenshot)*. 06 Challenge uses the same artwork, read exactly from its SVGs, so use 06's values where they overlap.
- The icon set, Status Bar and Home Indicator in Components are partly estimated. Their exact sizes and colours appear in each screen's code (e.g. the Status Bar and Home Indicator in 01).

---

## 01 Connect (node 6:74)

Frame 393×852, fill `bg/base` #F8FBFF, 1 px border `stroke/strong` #B5C9DF, corner radius 44, clips content. (The border and radius only frame the mockup; on device the screen is full-bleed.) Coordinates below are relative to the frame.

**Status bar** (shared component 3:100) at y=0, 393×54: padding left 44 / right 34 / top 6, space-between. "9:41" Inter SemiBold 17/22, tracking −0.068 px, #24344A. Glyphs on the right, gap 6: cellular 18×12, Wi‑Fi 16×12, battery 27×13, all #24344A. On device, use the system status bar.

**Content column** at y=53, width 393, padding top 8 / horizontal 20, vertical stack, left-aligned. Fixed spacers sit between the blocks:
1. **Brand row**, gap 8: `Icon/Waves` 24×24 (wave glyph, brand blue), then "BreathTalk" in Inter SemiBold 17/22 (Headline), tracking −0.068 px, `brand/wordmark` #446B96.
2. Spacer 28.
3. **Headline**, two lines: "Speak with" / "your breath.". Manrope Bold 34, line height 40, tracking −1.02 px (Display/Large), `text/primary` #24344A.
4. Spacer 12.
5. **Body**: "BreathTalk turns deliberate breaths, read from your Sensor Bio band, into words and says them out loud. No tube in your mouth, no camera." Inter Regular 15/20, tracking −0.03 px (Callout), `text/secondary` #465970. Full width (353), wraps to 3 lines.
6. Spacer 24.
7. **Band card**, full width (353): fill `surface/card` #FFFFFF, 1 px border `stroke/subtle` #DCE7F3, radius 22, padding 16, vertical stack with gap 14:
   - **Band row**, gap 12, vertically centred:
     - Circle 48×48 (radius 24), fill `breath/dot-soft` #ECE4F8, with `Icon/Band` 24×24 centred (watch/band glyph, purple `breath/dot` #864C86).
     - Name stack (fills the remaining width), gap 2: "Sensor Bio band" in Inter SemiBold 17/22, tracking −0.068 px, #24344A; "S030CG7 · paired" in Inter Regular 13/18 (Footnote), #465970.
     - "82%" in Inter SemiBold 15/20, tracking −0.03 px (Subhead/Strong), `status/good` #286451, right side.
   - **Divider**: 1 px, full width, #DCE7F3.
   - **Three check rows**, each with gap 12 and vertically centred: a 24×24 circle (radius 12) filled `status/good-soft` #DCEEE7 holding `Icon/Check` 16×16 (#286451 check), then a text stack with no gap: a title in Inter SemiBold 15/20, tracking −0.03 px, #24344A, and a subtitle in Inter Regular 13/18, `text/tertiary` #546880.
     - "Band paired" / "Bluetooth, through this iPhone"
     - "Snug on your wrist" / "Sensor flat against the skin"
     - "Clean signal for 10 s" / "9.4 dB · fit check passed"
8. Spacer 16.
9. **Tip row**, gap 10, top-aligned: `Icon/Hand` 20×20 (#546880 outline hand), then "Rest your arm and stay still while you talk. Movement blurs the heartbeat signal." in Inter Regular 13/18, #546880, filling the width (2 lines).

**Primary button** (Button component, primary variant), absolute at x=19 (20 on device), y=639, 353×56. Radius 28 (pill), fill `accent/primary` #A6C9EF, horizontal padding 24, content centred, gap 8. Label "Start calibration · 2 min" in Inter SemiBold 17/22, tracking −0.068 px, `text/on-accent` #25304A. No shadow.

**Disclaimer**, centred horizontally at y=707: "Assistive communication aid. Not a medical device." Inter Medium 12/16 (Caption), #546880.

**Home indicator** (3:116) at y=817, 393×34: bar 139×5, radius 3, #24344A, bottom padding 8. On device, use the system indicator.

No tab bar on this screen (onboarding).


---

## 02 Calibrate (node 6:157)

Source: `02-calibrate.tsx.txt` (Figma get_design_context, node 6:157). Render: `02-calibrate.png` (786 x 1704, a 2x export of a 393 x 852 frame).

Coordinate note: the code positions absolute children against the frame's padding box, which sits inside a 1 px border. That is why the code shows `left-[-1px]` and `top-[-1px]`. All "outer" x/y values below are measured from the frame's outer top-left corner, so outer = code + 1. Positions inside a container are local to that container.

### Frame
- Name "02 Calibrate", 393 x 852 pt (iPhone 15/16 class).
- Background: `bg/base` #F8FBFF.
- Border: 1 px solid `stroke/strong` #B5C9DF, inside.
- Corner radius: 44. Clips its content (`overflow-clip`).
- No tab bar on this screen. Calibration is a full-screen flow step. Shared components on screen: Status Bar, Home Indicator, Ring Timer (size L), Morse Symbol (Dot/Dash, S/M).

### Design tokens used
| Token | Value |
|---|---|
| bg/base | #F8FBFF |
| stroke/strong | #B5C9DF |
| stroke/subtle | #DCE7F3 |
| surface/card | #FFFFFF |
| text/primary | #24344A |
| text/secondary | #465970 |
| breath/dot | #864C86 |
| breath/dot-soft | #ECE4F8 |
| breath/dash | #A44570 |
| breath/dash-soft | #F7D9E7 |
| overlay/track | rgba(152,111,148,0.35), i.e. #986F94 at 35% |
| overlay/highlight | #F5DEE9 |
| (untokenized in SVG) ring progress | #A6C9EF |
| (untokenized in SVG) threshold dash | #546880 |

### Text styles (from Figma styles; tracking converted to px)
| Style | Family / weight | Size | Line height | Tracking |
|---|---|---|---|---|
| Display/Large | Manrope Bold 700 | 34 | 40 | -3% = -1.02 px |
| Title | Manrope Bold 700 | 24 | 30 | -2% = -0.48 px |
| Headline | Inter Semi Bold 600 | 17 | 22 | -0.4% = -0.068 px |
| Callout | Inter Regular 400 | 15 | 20 | -0.2% = -0.03 px |
| Footnote | Inter Regular 400 | 13 | 18 | 0 |
| Caption | Inter Medium 500 | 12 | 16 | 0 |
| Overline | Inter Semi Bold 600 | 11 | 14 | +6% = +0.66 px, UPPERCASE |

---

### 1. Status Bar (shared component "Status Bar", 3:100)
- Outer x 0, y 0, 393 x 54. Horizontal row with space-between, vertically centered. Padding: left 44, right 34, top 6.
- Left: "9:41" in Headline (Inter Semi Bold 17/22, -0.068 px), `text/primary` #24344A, no wrapping.
- Right: "Glyphs" row with 6 gap, centered vertically:
  - Icon/Cellular 18 x 12
  - Icon/Wifi 16 x 12
  - Icon/Battery 27 x 13
  - The glyphs render dark (#24344A-looking) on the light background.

### 2. Content column ("Content", 6:158)
- Absolute at outer x 0, y 54. Width 393, height hugs content. Vertical stack, leading-aligned, clips.
- Padding: top 8, left 20, right 20, bottom 0. Inner width 353.
- Fixed-height "Spacer" nodes set the vertical spacing, listed in order below. The stack itself has no gap. Computed outer y ranges appear in brackets.

#### 2a. Header (6:159) [y 62-92]
- Full-width row, space-between, vertically centered, no wrapping.
- Left: "Calibration". Title style (Manrope Bold 24/30, -0.48 px), `text/primary` #24344A.
- Right: "Step 3 of 4". Footnote (Inter Regular 13/18), `text/secondary` #465970.

#### Spacer 4 (6:162) [y 92-96]

#### 2b. Progress segments (6:163) [y 96-100]
- Full-width row (353), gap 6, 4 equal flexible bars. Each bar is about 83.75 wide x 4 tall, corner radius 2.
  1. `breath/dot` #864C86, opacity 100%
  2. `breath/dot` #864C86, opacity 100%
  3. `breath/dot` #864C86, opacity 50% (current step)
  4. `overlay/track` rgba(152,111,148,0.35)

#### Spacer 24 (6:168) [y 100-124]

#### 2c. Ring row (6:169) [y 124-272]
- Full-width row that centers its content. Holds one Ring Timer (component 3:140, size L), 148 x 148, at outer x 122.5-270.5.
- Ring Timer anatomy:
  - Track: full annulus, outer radius 74, inner radius 65 (9 pt thick), fill #986F94 at 35% opacity (`overlay/track`).
  - Progress arc: the same 9 pt annulus band, fill #A6C9EF, flat (butt) ends. It starts at 12 o'clock (x 74, y 0) and runs clockwise to about 223 deg, ending at lower-left (about x 23.3, y 127.9 within the 148 box). That is roughly 62% of the circle. Its SVG layer sits at inset left 15.77% (x 23.34 to 148, full height). Component note: "Edit the Progress arc end angle per instance."
  - Centered vertical text stack (centered both axes, no gap):
    - Value "4": Display/Large (Manrope Bold 34/40, -1.02 px), `text/primary` #24344A, center-aligned.
    - Label "seconds": Footnote (Inter Regular 13/18), `text/secondary` #465970, center-aligned.

#### Spacer 20 (6:175) [y 272-292]

#### 2d. Prompt (6:176) [y 292-378]
- Full-width vertical stack, centered horizontally, gap 6, no wrapping.
  1. "Long breath · 2 of 4" (the separator is a middle dot, U+00B7). Overline (Inter Semi Bold 11/14, +0.66 px), rendered UPPERCASE as "LONG BREATH · 2 OF 4", color `breath/dot` #864C86. [y 292-306]
  2. "Slow, full inhale". Display/Large (Manrope Bold 34/40, -1.02 px), `text/primary` #24344A. [y 312-352]
  3. "Count to five, then let it all out." Callout (Inter Regular 15/20, -0.03 px), `text/secondary` #465970. [y 358-378]

#### Spacer 20 (6:180) [y 378-398]

#### 2e. Trace card (6:181) [y 398-536]
- Full width 353 x 138. Fill `surface/card` #FFFFFF. Border 1 px `stroke/subtle` #DCE7F3. Corner radius 22. Padding 12. Clips. No shadow.
- Contains "Breathing trace" (6:182), 327 x 112, at outer x 33, y 411. Every coordinate below is local to this 327 x 112 box. Layers are listed back to front:
  1. Short breath bands (4x). Fill `breath/dot-soft` #ECE4F8, 34 x 104, radius 10, top 8, at left 4, 44, 84, 124 (40 pt pitch, 6 pt gaps).
  2. A Morse Symbol Dot, size S, on each short band: 8 x 8, radius 4, `breath/dot` #864C86, top 16, left 17, 57, 97, 137 (centered in each band).
  3. Long breath band. Fill `breath/dash-soft` #F7D9E7, 86 x 104, radius 10, left 168, top 8.
  4. A Morse Symbol Dash, size S, on the long band: 20 x 8, radius 4, `breath/dash` #A44570, left 201, top 16.
  5. Threshold: horizontal dashed line across the full 327 width at y 58, 1 pt stroke #546880. Dashes are about 4.95 long with about 4.95 gaps. The end segments are half-length (about 2.48) at both x 0 and x 327.
  6. Trace: a 327 x 112 vector stroke, 3 pt wide, round caps and joins, clipped to the box.
     - Stroke color is a linear gradient running left to right from x 0 to x 300: #A44570 at 0 to #7556A0 at 1.
     - Glow from two stacked zero-offset drop shadows:
       - blur stdDeviation 4 (Figma radius 8), color rgba(211,115,167,0.46)
       - blur stdDeviation 7 (Figma radius 14), color rgba(161,138,207,0.33)
     - Shape, per the render: it starts low at the far left near the band bottoms. It makes one tall narrow spike inside each of the 4 short bands, peaking just above the threshold. Then it rises in one broad rounded hump across the long band, peaking around y 40, falls to a low trough near x 280, and climbs to the ball at (300, 44.67).
  7. Breathing halo (41:734, animated motion node): circle 56 x 56 at left 272, top 16.67 (center 300, 44.67). Layer opacity 0.82. Radial gradient from the center out to r 28:
     - white at 63% alpha at 0
     - #D9ECFF at 46% alpha at 0.43
     - white at 0% alpha at 1

     It carries keyframe animation, most likely a breathing scale/opacity pulse. Exact timing was not exported (get_motion_context was not run).
  8. Ball (6:196): 14 x 14 at left 293, top 37.67 (center 300, 44.67). Drawn circle radius 6.25: fill #FFFAFC, 1.5 pt stroke #8E4177. Glow: zero-offset drop shadow, blur stdDeviation 4.5 (Figma radius 9), color rgba(202,115,170,0.34). The SVG canvas is 32 x 32 (inset -64.29%) so the glow has room.

#### Spacer 16 (6:197) [y 536-552]

#### 2f. Pips row (6:198) [y 552-564]
- Full-width row that centers its content. Inner row "Morse ....----" (6:199): gap 8, vertically centered, total 224 wide. It starts at outer x 84.5.
- Left to right:
  1-4. Four Morse Symbol Dots, size M: 12 x 12, radius 6, `breath/dot` #864C86 (done).
  5. Morse Symbol Dash, size M: 30 x 12, radius 6, `breath/dash` #A44570, opacity 100% (done).
  6. Current dash, outline only: 30 x 12, radius 6, no fill, 2 pt inside border `breath/dash` #A44570.
  7-8. Two Morse Symbol Dashes, size M: 30 x 12, radius 6, `breath/dash` #A44570 at opacity 30% (upcoming).

#### Spacer 20 (6:208) [y 564-584]

#### 2g. "Learned so far" stats card (6:209) [y 584-666]
- Full width 353 x 82. Fill `overlay/highlight` #F5DEE9. Border 1 px `stroke/subtle` #DCE7F3. Corner radius 20. Padding 16. Clips. No shadow.
- Horizontal row, top-aligned, three equal flexible columns (about 106.3 wide each), no gap. Each column is a vertical stack, centered horizontally, gap 2, no wrapping:
  | Column (layer) | Value (Title: Manrope Bold 24/30, -0.48 px, #24344A) | Label (Caption: Inter Medium 12/16, #465970) |
  |---|---|---|
  | normal breathing | "14/min" | "resting rate" |
  | deep-breath swing | "+18 bpm" | "deep breath" |
  | your cutoff | "2.4 s" | "your cutoff" |

### 3. Buzz tip (8:191), absolutely positioned outside the content column
- Outer x 33, y 684, height 18. A hug-width row, gap 8, centered both axes.
- Icon/Buzz, 18 x 18: an outlined phone/band shape with vibration ticks. All strokes are #465970 (`text/secondary`), 1.8 pt wide, round caps and joins.
  - Body: rounded rect from (6,3) to (12,15), corner radius about 1.65.
  - Inner ticks: vertical lines at x 3.375 and x 14.625, from y 6.75 to y 11.25.
  - Outer ticks: vertical lines at x 1.5 and x 16.5, from y 8.25 to y 9.75.
- Text: "Wait for the band to buzz before the next breath." Footnote (Inter Regular 13/18), `text/secondary` #465970, single line. The row looks horizontally centered in the frame.
- 18 pt gap below the stats card (666 to 684).

### 4. Home Indicator (shared component "Home Indicator", 3:116)
- Outer x 0, y 818, 393 x 34. Vertical stack: content sits at the bottom, horizontally centered, bottom padding 8.
- Bar: 139 x 5, corner radius 3, fill `text/primary` #24344A.

### Layering (back to front)
Frame background, then Content column, then Status Bar, then Home Indicator, then Buzz tip. None of them overlap visually.

### SwiftUI notes
- Build the content as a VStack(spacing: 0) with explicit spacers (4, 24, 20, 20, 16, 20) and horizontal padding 20. Place the status bar at top and the home indicator at bottom with safe areas. Pin the buzz tip 18 pt below the stats card.
- Manrope and Inter need bundled fonts. Do not substitute SF Pro.
- Use Canvas or a Path for the trace (gradient stroke plus two `.shadow(radius:)` glows), for the threshold dash pattern ([4.95, 4.95]), and for the ring arcs (stroke width 9, radius 69.5 centerline).


---

## 03 Talk (node 6:240)

Reference files: `03-talk.tsx.txt` (verbatim Figma code), `03-talk.png` (2x export, 786 x 1704).

Coordinates are in pt inside the frame. The frame has a 1 px border, and the code places its absolute children at `left:-1` / `top:-1`, so x = 0 is the frame's outer left edge. Y values for auto-layout children are worked out from the paddings and gaps below, and they match the screenshot to within 1 px.

### Frame
- 393 x 852 (iPhone 15/16 Pro canvas). `overflow: clip`.
- Background: `bg/base` #F8FBFF.
- Border: 1 px solid `stroke/strong` #B5C9DF.
- Corner radius: 44.
- Z-order, back to front: Content column, Status Bar, Tab Bar, Home Indicator.

### Typography tokens used (Figma text styles; tracking given in px)
| Style | Family / weight | Size | Line height | Tracking |
|---|---|---|---|---|
| Caption | Inter Medium 500 | 12 | 16 | 0 |
| Overline | Inter SemiBold 600, UPPERCASE | 11 | 14 | +0.66 px (6%) |
| Display/Composer | Manrope SemiBold 600 | 30 | 36 | -0.6 px (-2%) |
| Title | Manrope Bold 700 | 24 | 30 | -0.48 px (-2%) |
| Subhead/Strong | Inter SemiBold 600 | 15 | 20 | -0.03 px |
| Headline | Inter SemiBold 600 | 17 | 22 | -0.068 px |
| Tab | Inter Medium 500 | 10 | 12 | 0 |

### Color tokens used
`bg/base` #F8FBFF; `surface/card` #FFFFFF; `surface/card-strong` #EDF5FF; `surface/glass` rgba(245,250,255,0.96); `stroke/subtle` #DCE7F3; `stroke/strong` #B5C9DF; `text/primary` #24344A; `text/secondary` #465970; `text/tertiary` #546880; `text/on-accent` #25304A; `accent/primary` #A6C9EF; `accent/primary-soft` #E2F1FF; `breath/dot` #864C86; `breath/dot-soft` #ECE4F8; `breath/dash` #A44570; `breath/dash-soft` #F7D9E7; `wave/sky` #8E4177 (the token is named sky but holds a plum value); `status/good` #286451; `overlay/highlight` #F5DEE9.

### Shared components on this screen
Status Bar (3:100), Signal Badge (3:159), Morse Symbol (3:124; variants Dot/Dash x S/L), Ring Timer (3:140), Suggestion Chip (4:34; one Highlighted instance with overrides, one Default), Button (primary, with icon), Tab Bar (4:178, **Talk tab active**), Home Indicator (3:116).

Morse Symbol variants:
- Dot S: 8x8, radius 4, `breath/dot` #864C86
- Dot L: 16x16, radius 8, #864C86
- Dash S: 20x8, radius 4, `breath/dash` #A44570
- Dash L: 44x16, radius 8, #A44570

---

### 1. Status Bar (component 3:100) — x 0, y 0, 393 x 54
- HStack, space-between. Padding: leading 44, trailing 34, top 6. Vertically centered.
- Left: "9:41", Inter SemiBold 17 / 22, tracking -0.068, `text/primary` #24344A.
- Right: "Glyphs" HStack with gap 6, containing Icon/Cellular 18x12, Icon/Wifi 16x12, Icon/Battery 27x13 (all dark #24344A in the screenshot).

### 2. Content column (6:241) — x 0, y 53, width 393
- VStack, leading-aligned, spacing **12**. Padding: top 8, horizontal 20, so the inner width is 353. Clips its content.
- Sections from top to bottom: Header, Composer card, Breathing card, Suggestions, Actions, Command hints.

#### 2.1 Header (6:242) — y ≈ 61, 353 wide, HStack space-between, vertically centered
- **Signal Badge** (left, approx. 30 tall): capsule (radius 100), fill `surface/card` #FFFFFF, 1 px border `stroke/subtle` #DCE7F3. Padding: leading 10, trailing 12, vertical 6. HStack gap 6.
  - Status dot: 8x8 circle #286451 (`status/good`). The component note says it turns amber/red when the signal degrades.
  - "Heartbeats": Caption (Inter Medium 12/16), `text/primary` #24344A.
  - "9.4 dB": Caption, `text/secondary` #465970.
- **Band** (right): HStack gap 6.
  - Icon/Band 18x18: a watch/band outline (straps, a rounded 8.25 square body, a center circle), stroke 1.8 #465970, round caps and joins.
  - "82%": Caption, `text/secondary` #465970.

#### 2.2 Composer card (6:256) — y ≈ 103, 353 x ≈178
- Fill `surface/card` #FFFFFF, 1 px border `stroke/subtle` #DCE7F3, radius **22**, padding **18** on all sides. VStack, leading-aligned, spacing **12**. Clips its content.
- **Label row** (HStack space-between):
  - "YOUR MESSAGE" (layer text "Your message", uppercased): Overline, Inter SemiBold 11/14, tracking +0.66, `text/secondary` #465970.
  - "3 words · 1:42": Caption, `text/tertiary` #546880. The separator is a middle dot (U+00B7).
- **Sentence** (HStack, gap 3, vertically centered, bottom padding 3):
  - "I need my gl": Display/Composer, Manrope SemiBold 30/36, tracking -0.6, `text/primary` #24344A. Single line.
  - Caret: 3 x 30 rectangle, radius 2, `accent/primary` #A6C9EF. It sits right after the text.
- **Divider**: full width, 1 px, `stroke/subtle` #DCE7F3.
- **Forming letter** row (HStack space-between, vertically centered; height 48 from the ring):
  - Left, "Symbols" HStack gap 12:
    - "Morse .-" HStack gap 8: Dot L (16x16 #864C86), then Dash L (44x16 #A44570).
    - "→ A": Title, Manrope Bold 24/30, tracking -0.48, `accent/primary` #A6C9EF. The arrow is U+2192 followed by a space.
  - Right, "Letter gap" HStack gap 8:
    - "letter in": Caption, `text/secondary` #465970.
    - **Ring Timer** (48x48):
      - Track: full ring, outer radius 24, inner radius 19.5 (4.5 thick), fill #986F94 at 35% opacity.
      - Progress arc: #A6C9EF, the same 4.5 thickness. It starts at 12 o'clock and runs clockwise to about 5 o'clock (roughly 160 degrees). The code places it in the right half of the frame (left 50%, bottom 2.45%).
      - Centered "4": Subhead/Strong, Inter SemiBold 15/20, tracking -0.03, `text/primary` #24344A, center-aligned.

#### 2.3 Breathing card (6:277) — y ≈ 293, 353 x ≈198
- Fill #FFFFFF, 1 px border #DCE7F3, radius **22**, padding **16**. VStack, leading-aligned, spacing **10**. Clips its content.
- **Header** (HStack space-between, vertically centered):
  - "BREATHING": Overline, `text/secondary` #465970.
  - **Ready pill**: capsule (radius 100), fill `accent/primary-soft` #E2F1FF, no border. Padding: leading 8, trailing 10, vertical 4. HStack gap 6.
    - 6x6 circle, #A6C9EF.
    - "Ready · breathe next": Caption, `wave/sky` #8E4177.
- **Breathing trace** (6:283): fixed 321 x 104 canvas. All children are absolutely positioned (x/y relative to the canvas), listed back to front:
  1. Short breath band: x 12, y 8, 44 x 96, radius 10, `breath/dot-soft` #ECE4F8.
  2. Dot S marker: x 30, y 16, 8x8, radius 4, #864C86.
  3. Long breath band: x 90, y 8, 130 x 96, radius 10, `breath/dash-soft` #F7D9E7.
  4. Dash S marker: x 145, y 16, 20x8, radius 4, #A44570.
  5. Threshold: horizontal dashed line at y 54, full 321 width, 1 px stroke `text/tertiary` #546880. Dash about 5.0, gap about 5.0. It starts with a 2.5 px half-dash at each end.
  6. Trace: polyline, stroke width 3, round caps and joins.
     - Stroke is a horizontal linear gradient from x 0 to x 315: #A44570, then #7556A0.
     - Two stacked zero-offset glows: blur stdDev 4 in rgb(211,115,167) at 46% alpha, and blur stdDev 7 in rgb(161,138,207) at 33% alpha.
     - The line is clipped to the 321x104 canvas.
     - Shape: a flat baseline around y 84–88. One sharp peak to y ≈ 39.7 centered at x ≈ 33 (over the short band). Then a broad hump from x ≈ 100 to 207 that peaks at y ≈ 35.3 near x 148–150 (over the long band). Then low ripple back to y ≈ 84.5 at x 315.
     - Exact path (SVG, 321x104 space), sampled every 1.5 px: `M0 86.9 L1.5 87.5 L3 87.7 L4.5 87.6 L6 87.2 L7.5 86.8 L9 86.6 L10.5 86.5 L12 86.7 L13.5 87 L15 87.4 L16.5 87.6 L18 87.5 L19.5 86.1 L21 82.5 L22.5 77 L24 70.3 L25.5 63.1 L27 56 L28.5 49.7 L30 44.7 L31.5 41.3 L33 39.7 L34.5 40 L36 42 L37.5 45.5 L39 50.4 L40.5 56.2 L42 62.8 L43.5 69.5 L45 76 L46.5 81.6 L48 85.7 L49.5 88 L51 88.5 H52.5 L54 88.1 L55.5 87.4 L57 86.5 L58.5 85.5 L60 84.8 L61.5 84.4 L63 84.3 L64.5 84.6 L66 84.9 L67.5 85.3 L69 85.5 L70.5 85.4 L72 85.2 L73.5 84.8 L75 84.5 L76.5 84.4 L78 84.6 L79.5 85.2 L81 86 L82.5 87 L84 87.8 L85.5 88.4 L87 88.6 L88.5 88.4 L90 87.8 L91.5 87.1 L93 86.4 L94.5 85.9 L96 85.7 H97.5 L99 85.6 L100.5 85.4 L102 85 L103.5 84.1 L105 82.8 L106.5 81.1 L108 79.3 L109.5 77.5 L111 75.9 L112.5 74.6 L114 73.5 L115.5 72.7 L117 71.9 L118.5 70.9 L120 69.6 L121.5 68 L123 65.9 L124.5 63.6 L126 61.2 L127.5 58.9 L129 56.9 L130.5 55.1 L132 53.5 L133.5 52 L135 50.5 L136.5 48.7 L138 46.8 L139.5 44.5 L141 42.2 L142.5 40 L144 38.1 L145.5 36.6 L147 35.7 L148.5 35.3 H150 L151.5 35.6 L153 35.9 L154.5 36.2 L156 36.3 L157.5 36.4 L159 36.5 L160.5 36.9 L162 37.5 L163.5 38.6 L165 40.1 L166.5 41.9 L168 43.8 L169.5 45.5 L171 47.1 L172.5 48.3 L174 49.3 L175.5 50.1 L177 51 L178.5 52.1 L180 53.5 L181.5 55.4 L183 57.5 L184.5 59.9 L186 62.2 L187.5 64.5 L189 66.4 L190.5 68.1 L192 69.6 L193.5 71.1 L195 72.6 L196.5 74.5 L198 76.5 L199.5 78.8 L201 81 L202.5 83.1 L204 84.9 L205.5 86.1 L207 86.7 L208.5 86.9 L210 86.7 L211.5 86.3 L213 86 L214.5 85.7 H216 L217.5 85.9 L219 86.1 L220.5 86.2 L222 86.1 L223.5 85.7 L225 85.1 L226.5 84.4 L228 83.8 L229.5 83.5 H231 L232.5 84 L234 84.8 L235.5 85.8 L237 86.7 L238.5 87.3 L240 87.6 H241.5 L243 87.3 L244.5 87 L246 86.6 L247.5 86.5 L249 86.6 L250.5 86.9 L252 87.3 L253.5 87.6 H255 L256.5 87.3 L258 86.6 L259.5 85.8 L261 84.8 L262.5 84 L264 83.5 L265.5 83.4 L267 83.7 L268.5 84.3 L270 85.1 L271.5 85.7 L273 86.1 L274.5 86.3 L276 86.2 L277.5 86 L279 85.8 H280.5 L282 86 L283.5 86.6 L285 87.2 L286.5 87.9 L288 88.4 L289.5 88.6 L291 88.3 L292.5 87.7 L294 86.8 L295.5 85.8 L297 85 L298.5 84.5 L300 84.3 L301.5 84.5 L303 84.8 L304.5 85.2 L306 85.5 H307.5 L309 85.3 L310.5 84.9 L312 84.6 L313.5 84.4 L315 84.5`
  7. Breathing halo (41:735, **animated** motion node): 56x56 circle at x 288, y 56.76, so its center is at (316, 84.76), the trace end. Opacity 0.82.
     - Radial gradient fill from the center out: white at 63% alpha, then #D9ECFF at 46% alpha at stop 0.43, then white at 0% alpha at the edge.
     - The keyframes were not pulled. Run get_motion_context on 41:735 for them; a gentle pulse/scale is likely.
  8. Ball (6:291): 14x14 at x 309, y 77.76, centered at (316, 84.76).
     - Circle r 6.25 filled #FFFAFC, with a 1.5 stroke in #8E4177.
     - Glow: zero-offset drop shadow, blur stdDev 4.5, rgb(202,115,170) at 34% alpha. The glow box extends 9 px on every side (inset -64.29%).
- **Legend** (6:292): HStack gap 14.
  - Item 1 (HStack gap 6): Dot S (8x8 #864C86), then "short · 1–2 s deep" (Caption, `text/tertiary` #546880; en dash U+2013).
  - Item 2 (HStack gap 6): Dash S (20x8 #A44570), then "long · 5–6 s slow" (Caption, #546880).

#### 2.4 Suggestions (6:301) — y ≈ 503, 353 wide, no card background
- VStack, leading-aligned, spacing **8**.
- **Header** (HStack space-between):
  - "SUGGESTIONS": Overline, #465970.
  - Accept hint (HStack gap 6):
    - "Morse ..--" HStack gap 4: Dot S, Dot S, Dash S, Dash S.
    - "accept": Caption, `text/tertiary` #546880.
- **Chips** (HStack gap 8, leading-aligned; each chip is approx. 45 tall):
  - Chip 1, "glasses" (Suggestion Chip instance with overrides; this is the highlighted pick):
    - Fill `breath/dot-soft` #ECE4F8, **1.5 px** border `breath/dot` #864C86, radius **16**. Padding: horizontal 14, vertical 10. HStack gap 8.
    - "glasses": Headline, Inter SemiBold 17/22, tracking -0.068, #24344A.
    - "saves 6": Caption, `text/secondary` #465970.
    - The component's default Highlighted variant uses a blue fill and stroke. This screen overrides it to the plum dot palette.
  - Chip 2, "Grace" (Default variant):
    - Fill #FFFFFF, 1 px border `stroke/subtle` #DCE7F3, radius 16. Padding: horizontal 14, vertical 10. Gap 8.
    - "Grace": Headline, #24344A.
    - "saves 3": Caption, `status/good` #286451.

#### 2.5 Actions (6:321) — y ≈ 584, 353 x 56, HStack gap **10**
- **Speak** button (primary; fills the remaining width, ≈ 221 wide):
  - Height 56, radius 28 (capsule), fill `accent/primary` #A6C9EF, no border. Horizontal padding 24. HStack centered, gap 8.
  - Icon/Speaker 24x24: speaker with two sound arcs, stroke 1.8 #25304A, round caps and joins.
  - "Speak": Headline, Inter SemiBold 17/22, tracking -0.068, `text/on-accent` #25304A.
- **Delete** (6:331): 56x56 circle (radius 28), fill `surface/card-strong` #EDF5FF, 1 px border #DCE7F3. Icon/Delete 24x24 centered: a backspace tag shape with an X, stroke 1.8 #24344A.
- **Next** (6:336): 56x56 circle, fill #EDF5FF, 1 px border #DCE7F3. Icon/Next 24x24 centered: a right arrow, stroke 1.8 #24344A.

#### 2.6 Command hints (6:340) — y ≈ 652, 353 x ≈30
- HStack gap 10 with three equal-width columns (flex 1). Each column is a VStack, center-aligned, spacing 6: a Morse row (HStack gap 4, Dot S / Dash S) above a Caption label in `text/tertiary` #546880.
  - Column 1: Morse ".-.-" (Dot, Dash, Dot, Dash), label "speak".
  - Column 2: Morse "----" (4 Dashes), label "delete".
  - Column 3: Morse "---." (Dash, Dash, Dash, Dot), label "next".
- The three columns line up under the Speak / Delete / Next controls only approximately: they are equal thirds, not matched to the button widths.

There is empty bg/base space from y ≈ 682 to the tab bar at 755.

### 3. Tab Bar (component 4:178, instance 6:378) — x 15, y 755, 361 x 64. Floating.
- Fill `surface/glass` rgba(245,250,255,0.96) with a **12 px backdrop blur**.
- 1 px border `stroke/strong` #B5C9DF.
- Radius **32**. Padding 6.
- Drop shadow: x 0, y 10, blur 15, rgba(0,0,0,0.35).
- HStack gap 2 with 5 equal tabs (flex 1). Each tab is full height (52), radius 26, vertical padding 6, VStack centered with gap 2: a 24x24 icon above a Tab label (Inter Medium 10/12).
  - **Talk (active)**: background `overlay/highlight` #F5DEE9. Icon/Talk is a speech bubble, stroke 1.8 #864C86. Label "Talk" in `breath/dot` #864C86.
  - Board: no background. Icon/Board is a 2x2 grid of rounded squares, stroke #465970. Label "Board" #465970.
  - Waves: Icon/Waves is a sine squiggle, #465970. Label "Waves" #465970.
  - Reply: Icon/Reply is two overlapping speech bubbles, #465970. Label "Reply" #465970.
  - Me: Icon/Me is a person outline, #465970. Label "Me" #465970.

### 4. Home Indicator (3:116) — x 0, y 817, 393 x 34
- VStack bottom-aligned with bottom padding 8.
- Bar: 139 x 5, radius 3, `text/primary` #24344A, horizontally centered, bar y ≈ 838–843.

### Notes
- Only the trace (gradient and double glow), the ball glow, the halo radial gradient, and the tab bar (shadow and blur) use shadows, blur, or gradients. All cards are flat with no shadow.
- The forming letter ".- → A" in the composer uses the large Morse variants. Everywhere else uses the small ones.


---

## 04 Board (node 8:202)

Source: `get_design_context` on node 8:202 (raw code saved verbatim in `04-board.tsx.txt`). Render: `04-board.png`.

### Coordinate convention
The code places children inside a frame with a 1px border, so the absolute offsets are relative to the padding box (`left-[-1px]` = outer edge). The positions below are **outer-frame coordinates** (code value + 1). The code values are shown in brackets.

### Frame
- Size 393 x 852 (iPhone 15/16 portrait).
- Background `#F8FBFF` (`bg/base`).
- Border 1px solid `#B5C9DF` (`stroke/strong`).
- Corner radius **44px**, clips content (`overflow-clip`).
- Z-order, back to front: Content column, Status Bar, Tab Bar, Home Indicator.

### Typography styles used (from Figma text styles)
| Style | Family / weight | Size | Line height | Tracking |
|---|---|---|---|---|
| Display/Large | Manrope Bold (700) | 34 | 40 | -3% = **-1.02px** |
| Headline | Inter Semi Bold (600) | 17 | 22 | -0.4% = **-0.068px** |
| Subhead/Strong | Inter Semi Bold (600) | 15 | 20 | -0.2% = **-0.03px** |
| Footnote | Inter Regular (400) | 13 | 18 | 0 |
| Caption | Inter Medium (500) | 12 | 16 | 0 |
| Tab | Inter Medium (500) | 10 | 12 | 0 |

### Color tokens referenced
- `bg/base` #F8FBFF
- `stroke/strong` #B5C9DF
- `stroke/subtle` #DCE7F3
- `surface/card` #FFFFFF
- `surface/glass` rgba(245,250,255,0.96)
- `text/primary` #24344A
- `text/secondary` #465970
- `text/tertiary` #546880
- `accent/primary` #A6C9EF
- `accent/primary-soft` #E2F1FF
- `status/danger` #A12D4A
- `status/danger-soft` #FAD1DB
- `breath/dot` #864C86
- `breath/dash` #A44570
- `overlay/highlight` #F5DEE9

---

### 1. Status Bar (shared component "Status Bar", node 3:100)
- Position x=0, y=0 [code left -1, top -1]. Size 393 x 54.
- HStack with `justify-between` and center alignment. Padding: leading 44, trailing 34, top 6.
- Left: "9:41", Inter Semi Bold 17/22, tracking -0.068px, `text/primary` #24344A, no wrap.
- Right: "Glyphs" HStack, gap 6, center-aligned:
  - `Icon/Cellular` 18 x 12
  - `Icon/Wifi` 16 x 12
  - `Icon/Battery` 27 x 13

  All three are SVG assets drawn in dark `text/primary` glyph color (per the screenshot).
- No background fill: transparent over the frame bg.

### 2. Content column (node 8:203 "Content")
- Position x=0, y=54 [code left -1, top 53]. Width 393. Clips its content.
- VStack, leading-aligned, **gap 10**. Padding: top 8, horizontal 20, bottom 0. Inner width is 353.

#### 2a. Header (node 8:204)
- y=62, x=20, width 353, height 40.
- HStack with `justify-between` and vertical centering.
- Title "Board": Manrope Bold 34/40, tracking -1.02px, `text/primary` #24344A, no wrap.
- **SOS pill** (node 8:206, name "SOS"), right-aligned:
  - Fill `status/danger-soft` #FAD1DB. Border 1px `status/danger` #A12D4A. Corner radius 100 (capsule).
  - Padding: leading 12, trailing 14, vertical 8. HStack gap 8, centered. Height is about 38 (20 + 16 + 2 border).
  - Label "SOS": Inter Semi Bold 15/20, tracking -0.03px, color `status/danger` #A12D4A.
  - Morse row (node 8:208, "Morse ...---..."): HStack, **gap 3**, 9 symbols, each filled `status/danger` #A12D4A with corner radius 4.
    - Order: dot, dot, dot, dash, dash, dash, dot, dot, dot.
    - Dot is 8 x 8. Dash is 20 x 8.
    - Row width: 6x8 + 3x20 + 8x3 = 132.

#### 2b. "Speaking soon" banner (node 8:218)
- y=112, x=20, width 353 (full). Height is about 90: the text runs to 2 lines.
- Fill `accent/primary-soft` #E2F1FF. Border 1px `accent/primary` #A6C9EF. Corner radius **20**. Padding 14 on all sides.
- HStack, **gap 14**, vertically centered.
- **Ring Timer** (shared component "Ring Timer", node 8:219), 48 x 48:
  - Track: SVG filling the full 48 x 48 (asset `imgRingTimer`). In the screenshot it is a light grey-blue full ring.
  - Progress arc: a separate SVG layer (asset `imgRingTimer1`). Its box sits at left 50%, right 0, top 0, bottom 34.55%, so it covers the right half and the top 65.45% of the height. The arc runs clockwise from 12 o'clock to about 4 o'clock and is light blue in the screenshot. Component note: "Edit the Progress arc end angle per instance."
  - Center label "7": Inter Semi Bold 15/20, tracking -0.03px, `text/primary`, centered.
- Text VStack (node 8:224): fills the remaining width (flex 1), gap 2, leading-aligned.
  - "I need water": Inter Semi Bold 17/22, tracking -0.068px, `text/primary` #24344A, no wrap.
  - "Speaking in 7 s. Breathe again to keep spelling.": Inter Regular 13/18, `text/secondary` #465970. Wraps to 2 lines in the design: "Speaking in 7 s. Breathe again to keep" / "spelling."

#### 2c. Phrase grid (node 8:227)
- y=212, x=20, width 353.
- VStack, **row gap 8**, 6 rows. Each row is an HStack with **column gap 9** and two equal-width cards (flex 1). Card size is **172 x 80**.
- Row y positions: 212, 300, 388, 476, 564, 652. The grid ends at y=732.
- Column x positions: 20 and 201.

**Phrase Card (shared component "Phrase Card", node 4:18), default state**
- Fill `surface/card` #FFFFFF. Border 1px `stroke/subtle` #DCE7F3. Corner radius **18**.
- Padding: horizontal 14, vertical 12. Fixed height 80.
- VStack, leading-aligned, `justify-between`: the phrase is pinned top and the footer pinned bottom.
- Phrase: Inter Semi Bold 15/20, tracking -0.03px, `text/primary` #24344A, full width. It wraps to 2 lines when needed (for example "Can you repeat" / "that?").
- Footer: HStack, full width, `justify-between`, vertically centered.
  - Code: HStack, **gap 4**, center-aligned. Each slot holds one Morse Symbol (shared component "Morse Symbol", size S):
    - Dot: 8 x 8, radius 4, `breath/dot` #864C86.
    - Dash: 20 x 8, radius 4, `breath/dash` #A44570.
  - Shortcut letter: Inter Medium 12/16, `text/tertiary` #546880, no wrap, right-aligned.

**Phrase Card, selected/active state** ("I need water", node 8:250)
- Fill `accent/primary-soft` #E2F1FF. Border **1.5px** `accent/primary` #A6C9EF. Radius 18.
- Everything else matches the default state.

**Cards (exact copy, Morse code, letter).** `.` = dot, `-` = dash.
| Row | Left card | Right card |
|---|---|---|
| 1 | "No": `- .`, letter "N" | "Please move me": `- -`, letter "M" |
| 2 | "I need water" (**selected**): `. - -`, letter "W" | "I’m uncomfortable": `. . -`, letter "U" |
| 3 | "Can you repeat that?": `. - .`, letter "R" | "Yes": `- . - -`, letter "Y" |
| 4 | "I’m in pain": `. - - .`, letter "P" | "I need the bathroom": `- . . .`, letter "B" |
| 5 | "Please call the nurse": `- . - .`, letter "C" | "Please get my family": `. . - .`, letter "F" |
| 6 | "I love you": `. - . .`, letter "L" | "Thank you": `- - . - -`, letter "TY" |

Copy notes:
- The apostrophes in "I’m uncomfortable" and "I’m in pain" are typographic (U+2019).
- These phrases wrap to 2 lines: "Can you repeat that?", "I need the bathroom", "Please call the nurse", "Please get my family".

### 3. Tab Bar (shared component "Tab Bar", node 8:370), floating glass
- Position x=16, y=756 [code left 15, top 755]. Size **361 x 64**. Bottom edge at y=820.
- Fill `surface/glass` rgba(245,250,255,0.96). Background blur 12px (`backdrop-blur-[12px]`).
- Border 1px `stroke/strong` #B5C9DF. Corner radius **32**.
- Drop shadow: x 0, y 10, blur 15, color rgba(0,0,0,0.35).
- Padding 6. HStack gap 2, centered. 5 equal tabs (flex 1), each about 67.8 x 50 at full inner height.
- Each tab: VStack gap 2, centered, vertical padding 6, corner radius 26. Icon 24 x 24, label Tab style (Inter Medium 10/12).

| Tab | Icon layer | Label color | State |
|---|---|---|---|
| "Talk" | `Icon/Talk` 24 | `text/secondary` #465970 | inactive |
| "Board" | `Icon/Board` 24 | `breath/dot` #864C86 | **active**: tab fill `overlay/highlight` #F5DEE9, radius 26 |
| "Waves" | `Icon/Waves` 24 | `text/secondary` #465970 | inactive |
| "Reply" | `Icon/Reply` 24 | `text/secondary` #465970 | inactive |
| "Me" | `Icon/Me` 24 | `text/secondary` #465970 | inactive |

Icon artwork comes from SVG assets. In the screenshot the inactive icons are dark slate line icons and the active Board icon (a 2x2 rounded-square grid) is plum, matching #864C86.

### 4. Home Indicator (shared component "Home Indicator", node 3:116)
- Position x=0, y=818 [code left -1, top 817]. Size 393 x 34.
- Bar is bottom-aligned with bottom padding 8.
- Bar: 139 x 5, corner radius 3, fill `text/primary` #24344A, centered horizontally.

### Layering / scroll notes
- Only the Content column scrolls. The grid ends at y=732, just above the tab bar at y=756, so no content is hidden in this mock.
- Status Bar, Tab Bar and Home Indicator are overlays above the content.
- No gradients and no glow on this screen. The only effects are the tab-bar background blur and drop shadow.


---

## 05 Word Waves (node 8:401)

Source: `05-word-waves.tsx.txt` (Figma get_design_context code, verbatim) and `05-word-waves.png` (2x export, 786 x 1704). All values come from the code unless marked *(screenshot)*. Colors that live only inside SVG assets are not in the code; they are marked *(screenshot)* and are approximate.

### Coordinate note
- Frame size 393 x 852 pt (export is 786 x 1704 @2x).
- The frame has a 1 px inside border, so absolutely positioned children in the code are offset from the padding box. `left:-1` / `top:-1` means flush with the outer frame edge. To get outer-frame coordinates, add 1 to the code's x and y. Values below are the code values; outer-frame values are given in brackets where helpful.

### Frame "05 Word Waves" (8:401)
- Background: `bg/base` #F8FBFF.
- Border: 1 px solid `stroke/strong` #B5C9DF.
- Corner radius: 44 px. `overflow: clip` (children clipped to the rounded rect).
- Z-order, bottom to top: Content (header block), Word Waves canvas, "You said" card, Status Bar, Tab Bar, Home Indicator.

### Typography tokens used (from Figma text styles)
| Style | Family / weight | Size | Line height | Tracking (px) |
|---|---|---|---|---|
| Title | Manrope Bold 700 | 24 | 30 | -0.48 (-2%) |
| Footnote | Inter Regular 400 | 13 | 18 | 0 |
| Caption | Inter Medium 500 | 12 | 16 | 0 |
| Numeric/Ring | Manrope SemiBold 600 | 28 | 32 | -0.56 (-2%) |
| Subhead/Strong | Inter SemiBold 600 | 15 | 20 | -0.03 (-0.2%) |
| Headline | Inter SemiBold 600 | 17 | 22 | -0.068 (-0.4%) |
| Overline | Inter SemiBold 600, UPPERCASE | 11 | 14 | +0.66 (+6%) |
| Display/Composer | Manrope SemiBold 600 | 30 | 36 | -0.6 (-2%) |
| Tab | Inter Medium 500 | 10 | 12 | 0 |

### Color tokens used
| Token | Hex |
|---|---|
| bg/base | #F8FBFF |
| surface/card | #FFFFFF |
| surface/glass | rgba(245,250,255,0.96) |
| stroke/subtle | #DCE7F3 |
| stroke/strong | #B5C9DF |
| text/primary | #24344A |
| text/secondary | #465970 |
| text/tertiary | #546880 |
| text/on-accent | #25304A |
| accent/primary | #A6C9EF |
| accent/primary-soft | #E2F1FF |
| overlay/highlight | #F5DEE9 |
| breath/dot | #864C86 |
| breath/dash | #A44570 |

---

### 1. Status Bar (shared component "Status Bar", 3:100)
- Position x -1, y -1 [outer 0,0]; size 393 x 54.
- Horizontal layout, `justify-between`, items centered; padding left 44, right 34, top 6.
- Left: "9:41" - Inter SemiBold 17 / 22, tracking -0.068 px, `text/primary` #24344A.
- Right: "Glyphs" row, gap 6, items centered: `Icon/Cellular` 18 x 12, `Icon/Wifi` 16 x 12, `Icon/Battery` 27 x 13 (SVG assets; dark glyphs *(screenshot)*).
- No background fill (sits on frame bg).

### 2. Content block (8:402) - header, ring, breath status
- Position x -1, y 53 [outer 0, 54]; width 393; vertical stack, items leading; padding top 8, left/right 20; no gaps between children (explicit spacers are used). Clipped.

#### 2a. Header (8:403) - y 61 to 111 (code coords), full width 353
- Horizontal, `justify-between`, items vertically centered.
- **Title group (8:404)**: vertical stack, gap 2, leading aligned, no wrapping.
  - "Word Waves" - Title style: Manrope Bold 24 / 30, tracking -0.48 px, `text/primary` #24344A.
  - "Round 3 · after “I need”" (exact copy, middle dot U+00B7 and curly quotes U+201C/U+201D) - Footnote: Inter Regular 13 / 18, `text/secondary` #465970.
  - Group height 50.
- **Signal Badge** (shared component "Signal Badge", 3:159), trailing:
  - Capsule: bg `surface/card` #FFFFFF, 1 px border `stroke/subtle` #DCE7F3, radius 100 (full pill).
  - Padding: left 10, right 12, top/bottom 6. Horizontal, gap 6, items centered. Height about 30 (16 text + 12 padding + 2 border).
  - "Status dot" 8 x 8 (SVG; green dot *(screenshot)*, approx #2E7D5B-ish dark green). Component note: dot turns amber/red when signal degrades.
  - "Heartbeats" - Caption: Inter Medium 12 / 16, `text/primary` #24344A.
  - "9.4 dB" - Caption: Inter Medium 12 / 16, `text/secondary` #465970.

#### 2b. Spacer (8:411) - 4 pt tall.

#### 2c. Ring row (8:412) - full width, content centered horizontally. y 115 to 211.
- **Ring Timer** (shared component "Ring Timer", 8:413 instance of 3:140): 96 x 96, vertical stack, content centered both axes.
  - Layer 1 (track): SVG filling the full 96 x 96. Track ring in a soft grey/mauve *(screenshot)*.
  - Layer 2 (progress arc): SVG positioned with insets top 0, right 0, bottom 0, left 20.61% (i.e. occupies x 19.79 to 96 of the ring box). Arc is a light blue (`accent/primary` #A6C9EF tone) running clockwise from top round to roughly the 8 o'clock position *(screenshot)*; the arc end angle is set per instance. Ring stroke width about 8 *(screenshot)*.
  - "18" - Numeric/Ring: Manrope SemiBold 28 / 32, tracking -0.56 px, `text/primary` #24344A, centered.
  - "new words" - Caption: Inter Medium 12 / 16, `text/secondary` #465970, centered, directly below (no gap).

#### 2d. Spacer (8:418) - 8 pt tall.

#### 2e. Breath status row (8:419) - full width, horizontal, gap 8, centered horizontally, items vertically centered. y 219 to 239.
- "Breath 1" - Footnote: Inter Regular 13 / 18, `text/secondary` #465970.
- "Morse ." container holding one **Morse Symbol** (shared component, Dot, size M): 12 x 12, radius 6 (circle), fill `breath/dot` #864C86.
- "short ✓" (check mark U+2713) - Subhead/Strong: Inter SemiBold 15 / 20, tracking -0.03 px, color `breath/dot` #864C86.
- "· now breath 2" (leading middle dot U+00B7 + space) - Footnote: Inter Regular 13 / 18, `text/secondary` #465970.

### 3. Word Waves canvas (8:425)
- Position x -1, y 247 [outer 0, 248]; size 393 x 380. All children absolute within it (coordinates below are canvas-local).

#### 3a. "Wave field · porcelain" card (41:730) - bottom layer
- x 12, y 1, size 369 x 373. Fill `surface/card` #FFFFFF, 1 px border `stroke/subtle` #DCE7F3, radius 28. No shadow.

#### 3b. "Wave field · ambient light" (41:731)
- x 18, y 22, size 335 x 317. SVG asset: a very soft, blurred radial glow (faint lavender/blue haze centred around x 230, y 200 of the canvas) *(screenshot)*. Treat as a large blurred ellipse at low opacity (exact values are baked into the SVG).

#### 3c. "Lines" (8:426)
- x 0, y 0, size 393 x 380 (full canvas). SVG with four smooth bezier wave paths, all starting from the Start dot at the left (about x 26, y 196) and each ending horizontally at the left edge of its word chip on the right (*(screenshot)*):
  - To "water" (ending about y 58): rises steeply to a peak near y 40 at x 130, levels at y 58 to x 292. Color `breath/dot` #864C86, opaque, stroke about 3-4 pt, with a vertical gradient that brightens/lightens toward its lower left part near the ball. This is the active/selected path.
  - To "help" (ending about y 150): rises to a hump near y 95 at x 70, another hump near y 95 at x 160, dips and ends level at y 150. Color `breath/dash` #A44570, opaque, stroke about 3-4 pt.
  - To "nurse" (ending about y 241): falls to a trough near y 255 at x 140, peaks around y 205 at x 185, settles at y 241. Light grey-blue, low opacity (about 30-40%).
  - To "family" (ending about y 331): falls through y 265 at x 140 and descends to y 331. Light pink/mauve, low opacity (about 30-40%).
  - The two top paths carry a soft glow/blur halo behind them *(screenshot)*.

#### 3d. "Start" dot (8:432)
- x 20, y 190, 12 x 12. SVG (small filled magenta/purple dot, gradient #864C86 to #A44570 tone) *(screenshot)*.

#### 3e. Word chips (four, all at x 292; right edge clips slightly beyond the card on wide words)
Common chip spec: horizontal, gap 7, items centered; padding left 9, right 11, top/bottom 7; radius 14; 1 px border; clipped. Inside: an 8 x 8 "Ellipse" dot (SVG), then a "Text" vertical stack (gap 4, leading) containing the word (Headline: Inter SemiBold 17 / 22, tracking -0.068 px) and a Morse row (horizontal, gap 4, items centered). Chip height 50 (7 + 22 + 4 + 8 + 7 + 2 border).
Morse Symbol sizes (size S): Dot = 8 x 8, radius 4, `breath/dot` #864C86. Dash = 20 x 8, radius 4, `breath/dash` #A44570.

| Chip | Node | y | Fill | Border | Word color | Ellipse color *(screenshot)* | Morse |
|---|---|---|---|---|---|---|---|
| "water" | 8:433 | 33 | `accent/primary-soft` #E2F1FF | `stroke/strong` #B5C9DF | `text/primary` #24344A | purple #864C86 | Dot, Dot |
| "help" | 8:440 | 125 | `accent/primary-soft` #E2F1FF | `stroke/strong` #B5C9DF | `text/primary` #24344A | magenta #A44570 | Dot, Dash |
| "nurse" | 8:447 | 216 | `surface/card` #FFFFFF | `stroke/subtle` #DCE7F3 | `text/tertiary` #546880 | purple #864C86 (muted) | Dash, Dot |
| "family" | 8:454 | 306 | `surface/card` #FFFFFF | `stroke/subtle` #DCE7F3 | `text/tertiary` #546880 | magenta #A44570 (muted) | Dash, Dash |

The first two chips (blue-soft fill, strong border, primary text) are the "reachable/highlighted" candidates; the last two are the dimmed candidates.

#### 3f. "Breathing halo" (41:736) - animated
- x 90, y 40.37, 60 x 60. SVG: soft radial glow around the ball (translucent purple/lavender) *(screenshot)*. It is a `motion.div` in the code, i.e. it has Figma motion/keyframes (a breathing pulse - scale/opacity loop). Animation data was not exported in this pass.

#### 3g. "Ball" (8:461) - top layer of canvas
- Layout box x 111, y 61.37, 18 x 18 (centered on the halo: centre at x 120, y 70.37). The SVG is drawn with inset -50%, i.e. rendered at 36 x 36 centred on the box, because it includes an effect (glow/shadow) margin.
- Look *(screenshot)*: white fill circle with an approximately 2 pt `breath/dot` #864C86 stroke, sitting on the "water" path.

### 4. "You said" card (8:462)
- Position x 19, y 641 [outer 20, 642]; width 353; height 90 (56 button + 32 padding + 2 border).
- Fill `overlay/highlight` #F5DEE9, 1 px border `stroke/subtle` #DCE7F3, radius 22, padding 16 all sides, horizontal, gap 12, items vertically centered. Clipped.
- **Sentence (8:463)**: flexible width (fills remaining), vertical stack, gap 2, leading.
  - "You said" rendered UPPERCASE as "YOU SAID" - Overline: Inter SemiBold 11 / 14, tracking +0.66 px, `text/secondary` #465970.
  - "I need …" (space then ellipsis U+2026) - Display/Composer: Manrope SemiBold 30 / 36, tracking -0.6 px, `text/primary` #24344A.
- **Button (8:466)**, trailing: height 56, padding left/right 24, horizontal, gap 8, centered; radius 28 (pill); fill `accent/primary` #A6C9EF; no border.
  - "Icon" 24 x 24 SVG (raised hand / hold glyph, dark #25304A stroke) *(screenshot)*.
  - "Hold" - Headline: Inter SemiBold 17 / 22, tracking -0.068 px, `text/on-accent` #25304A.

### 5. Tab Bar (shared component "Tab Bar", 8:491 instance of 4:178)
- Position x 15, y 755 [outer 16, 756]; size 361 x 64.
- Fill `surface/glass` rgba(245,250,255,0.96); background blur 12; 1 px border `stroke/strong` #B5C9DF; radius 32; drop shadow x 0, y 10, blur 15, color rgba(0,0,0,0.35).
- Padding 6 all sides, horizontal, gap 2, items centered.
- Five equal-width tabs (each about 67.8 x 52): vertical stack, gap 2, centered, padding top/bottom 6, radius 26, clipped. Each has a 24 x 24 icon and a label in Tab style (Inter Medium 10 / 12).
  - "Talk" - `Icon/Talk` (speech bubble), label `text/secondary` #465970.
  - "Board" - `Icon/Board` (2x2 rounded squares grid), label #465970.
  - **"Waves" - ACTIVE**: tab fill `overlay/highlight` #F5DEE9; `Icon/Waves` (sine wave, `breath/dot` purple *(screenshot)*); label color `breath/dot` #864C86.
  - "Reply" - `Icon/Reply` (two overlapping speech bubbles), label #465970.
  - "Me" - `Icon/Me` (person), label #465970.
  - Inactive icons draw in `text/secondary` dark slate *(screenshot)*.

### 6. Home Indicator (shared component "Home Indicator", 3:116)
- Position x -1, y 817 [outer 0, 818]; size 393 x 34; vertical, content aligned bottom-centre, padding bottom 8.
- Bar: 139 x 5, radius 3, fill `text/primary` #24344A (bar sits at code y 838 to 843).

### Shared components used
Status Bar, Signal Badge (Heartbeats / 9.4 dB), Ring Timer (18 / new words), Morse Symbol (Dot M, Dot S, Dash S), word chip pattern (x4), "You said" composer card with primary pill Button ("Hold" + hand icon), floating glass Tab Bar (Waves active), Home Indicator.

### Effects summary
- Tab Bar: backdrop blur 12, drop shadow 0 / 10 / 15 rgba(0,0,0,0.35).
- Ambient light: blurred glow baked into SVG (41:731).
- Breathing halo: animated glow SVG (41:736); Ball SVG carries a 9 pt effect margin on every side.
- No other shadows. Cards and chips are flat with 1 px strokes.


---

## 06 Word Waves · Challenge (node 8:522)

Source: `get_design_context` on 8:522 (verbatim code in `06-word-waves-challenge.tsx.txt`), plus the exported SVG assets it references, read for gradient, glow and stroke values. Render: `06-word-waves-challenge.png`.

Coordinate note: the frame has a 1 px inside border, and the code places children relative to the padding box, so the full-width bands sit at `left:-1`. All x/y values below are copied from the code (padding-box space). Add 1 to get outer-frame coordinates (for example, the canvas `top:223` is y=224 in the outer frame). The frame is 393 wide. It is about 852 tall: the home indicator sits at top 817 with height 34.

### Frame
- Name "06 Word Waves · Challenge". Fill `bg/base` #F8FBFF. Border 1 px solid `stroke/strong` #B5C9DF. Corner radius 44. Clips its content (`overflow-clip`).
- Z-order, back to front: Content column (header, score, target), Word Waves canvas, Hit toast, Status Bar, Tab Bar, Home Indicator.

### Typography styles used (Figma text styles)
| Style | Family / weight | Size | Line height | Tracking (px, as emitted in code) |
|---|---|---|---|---|
| Title | Manrope Bold 700 | 24 | 30 | -0.48 (Figma value: -2%) |
| Headline | Inter Semi Bold 600 | 17 | 22 | -0.068 (Figma value: -0.4%) |
| Footnote | Inter Regular 400 | 13 | 18 | 0 |
| Caption | Inter Medium 500 | 12 | 16 | 0 |
| Overline | Inter Semi Bold 600, UPPERCASE | 11 | 14 | 0.66 (Figma value: 6%) |
| Tab | Inter Medium 500 | 10 | 12 | 0 |

### Color tokens referenced
`bg/base` #F8FBFF · `surface/card` #FFFFFF · `surface/glass` rgba(245,250,255,0.96) · `stroke/strong` #B5C9DF · `stroke/subtle` #DCE7F3 · `text/primary` #24344A · `text/secondary` #465970 · `text/tertiary` #546880 · `accent/primary` #A6C9EF · `accent/primary-soft` #E2F1FF · `overlay/highlight` #F5DEE9 · `breath/dot` #864C86 · `breath/dash` #A44570 · `status/good` #286451 · `status/good-soft` #DCEEE7. Raw (unbound) colors appear only inside SVGs: #7556A0, #695C89, #8E4177, #FFFAFC, #D9ECFF, #25304A.

### 1. Status Bar (shared component "Status Bar", 3:100)
- Absolute at x=-1, y=-1. Size 393×54. HStack, space-between, vertically centred. Padding left 44, right 34, top 6.
- Left: "9:41", Inter Semi Bold 17/22, tracking -0.068, `text/primary` #24344A.
- Right: "Glyphs" HStack, gap 6, centred:
  - Icon/Cellular 18×12, fill #24344A
  - Icon/Wifi 16×12, fill #24344A
  - Icon/Battery 27×13: body outline and cap #B5C9DF, inner level fill #24344A
- Component description: "iPhone status bar (dark content background, light glyphs)". In this light screen the glyphs render dark (#24344A).

### 2. Content column ("Content", 8:523)
- Absolute at x=-1, y=53, width 393. VStack, leading-aligned. Padding top 8, left/right 20 (inner width 353). Children follow with no gap; the spacing comes from explicit spacer views.

**2a. Header (8:524)**: full width (353), HStack, space-between, vertically centred. y≈61–111 (height 50).
- Title block (8:525): VStack, leading, gap 2, no wrapping.
  - "Challenge": Title style (Manrope Bold 24/30, tracking -0.48), `text/primary` #24344A.
  - "Practice · your vocabulary stays as it is": Footnote (Inter Regular 13/18), `text/secondary` #465970. The separator is a middle dot U+00B7 with a space on each side.
- Trailing: Toggle component (3:154), state "On", 51×31.
  - Track: rounded rect 51×31, radius 15.5, fill #286451 (`status/good`).
  - Knob: circle with 27 px diameter (r 13.5), fill #FFFAFC, centre at x=35.5 within the track (right side, so it reads as ON).
  - Knob shadow: y-offset 2, blur stdDeviation 3 (about 6 px radius), black at 25% opacity.
  - The asset frame overflows the track by 6.45% top, 7.84% right and 19.35% bottom to make room for the shadow. In SwiftUI, a stock `Toggle` tinted #286451 is equivalent.

**2b. Spacer**: height 4 (8:530).

**2c. Score row (8:531)**: full width, HStack, gap 8, centred. y≈115–181. Four equal-width tiles (flex 1, each ≈82.25 wide):
- Each tile: fill `overlay/highlight` #F5DEE9, corner radius 16, padding 10 all sides, VStack centred with no gap, no border, no shadow. Tile height = 10 + 30 + 16 + 10 = 66.
  - Value: Title style (Manrope Bold 24/30, tracking -0.48), #24344A.
  - Label: Caption (Inter Medium 12/16), #465970.
- Tiles in order (value / label):
  1. "7" / "hits"
  2. "3" / "streak"
  3. "88%" / "accuracy"
  4. "19 s" / "per word" (with a space between 19 and s)

**2d. Spacer**: height 12 (8:544).

**2e. Target row (8:545)**: full width, HStack, gap 8, centred horizontally and vertically. y≈193–215.
- "Target", rendered as "TARGET": Overline (Inter Semi Bold 11/14, uppercase, tracking 0.66), colour `accent/primary` #A6C9EF.
- "family": Headline (Inter Semi Bold 17/22, tracking -0.068), #24344A.
- Morse "--" (8:548): HStack, gap 4, with two Morse Symbol Dash S capsules. Each is 20×8, radius 4, fill `breath/dash` #A44570.

### 3. Word Waves canvas (8:551)
Absolute at x=-1, y=223. Size 393×380. Every child below is positioned in canvas-local coordinates.

**3a. Wave field · porcelain (41:732)**: card at x=12, y=1, size 369×373. Fill `surface/card` #FFFFFF, border 1 px `stroke/subtle` #DCE7F3, corner radius 28. No shadow.

**3b. Wave field · ambient light (41:733)**: ellipse at x=18, y=47, size 335×317, layer opacity 0.55.
- Fill: radial gradient centred in the ellipse, radii 167.5 × 158.5:
  - stop 0: white at 0.63 alpha
  - stop 0.43: #D9ECFF at 0.46 alpha
  - stop 1: white at 0 alpha
- Result: a soft blue-white glow in the middle of the card.

**3c. Lines (8:552)**: a vector group covering the canvas (x=0, y=0, 393×380). It holds four candidate paths and one trail. Every path starts at (26,196), runs right, and ends at x=284 at its word chip's centre line. All strokes use round caps and joins. Each path is sampled at 1.5 px x-steps (smooth waves), and ends in a flat horizontal run from about x=165–220 to x=284.
- "Line · water (..)": stroke #7556A0, width 4, opacity 0.18.
  - Rises steeply to a first peak at about (69.5,106), dips to (96.5,124), then climbs to a higher peak at about (138.5,39.6).
  - Settles to a flat run at y=58 from x≈165.5 to 284.
- "Line · help (.-)": stroke #A44570, width 4, opacity 0.18.
  - First peak at about (69.5,114), shallow dip to (96.5,132), then a broad hump peaking at about (153.5,94.6).
  - Falls to a flat run at y=150 from x≈219.5 to 284.
- "Line · nurse (-.)": stroke #695C89, width 4, opacity 0.18.
  - Gentle rise to about (75.5,174.8), deep valley at about (149,258), sharp peak at about (186.5,202.6).
  - Settles to a flat run at y=240 from x≈219.5 to 284.
- "Line · family (--)", the target path:
  - Stroke width 4, linear gradient left to right: #7556A0 at x=26 to #8E4177 at x=284 (y=255.1).
  - Glow: drop shadow with 0 offset, blur stdDeviation 4, colour rgb(161,138,207) = #A18ACF at 0.24 alpha.
  - Shape: small rise to (72.5,180.2), valley at (149,266), soft hump at about (198.5,246.9), descent to a flat run at y=330 from x≈273.5 to 284.
- "Trail (breathed so far)": drawn on top, same geometry as the family line, at full length in this frame.
  - Stroke width 3.5, same gradient #7556A0 to #8E4177.
  - Two stacked 0-offset glows:
    - blur stdDeviation 4, rgb(211,115,167) = #D373A7 at 0.46 alpha
    - blur stdDeviation 7, #A18ACF at 0.33 alpha
- In the render, the three non-target lines are pale lavender or pink washes. The family line plus trail is the saturated purple-to-magenta line.

**3d. Start (8:558)**: 12×12 at x=20, y=190, centred on the path origin (26,196). Circle r=5, stroke 2 px #FFFAFC, no fill. It shows as a ring where the lines start.

**3e. Word chips** ("Word · …"). All four share this layout:
- Absolute at x=292. HStack, gap 7, vertically centred. Padding left 9, right 11, top/bottom 7. Corner radius 14. Hugs its content.
- Content: 8×8 ellipse dot, then a "Text" VStack (leading, gap 4) holding the word (Headline: Inter Semi Bold 17/22, tracking -0.068) and a Morse row (HStack, gap 4) of Morse Symbol S items:
  - Dot: 8×8, radius 4, `breath/dot` #864C86
  - Dash: 20×8, radius 4, `breath/dash` #A44570
- Height is about 48 plus border (about 50 with the 1 px border, 52 with the 2 px border).

| Chip | y | Fill | Border | Dot colour | Word | Word colour | Morse |
|---|---|---|---|---|---|---|---|
| water (8:559) | 34 | `surface/card` #FFFFFF | 1 px `stroke/subtle` #DCE7F3 | #7556A0 | "water" | `text/tertiary` #546880 | dot, dot |
| help (8:566) | 126 | #FFFFFF | 1 px #DCE7F3 | #A44570 | "help" | #546880 | dot, dash |
| nurse (8:573) | 216 | #FFFFFF | 1 px #DCE7F3 | #695C89 | "nurse" | #546880 | dash, dot |
| family (8:580), selected/target | 304 | `accent/primary-soft` #E2F1FF | **2 px** `accent/primary` #A6C9EF | #8E4177 | "family" | `text/primary` #24344A | dash, dash |

Each chip's vertical centre lines up with the flat end of its line (y = 58, 150, 240, 330).

**3f. Breathing halo (41:737)**: 62×62 at x=253, y=299, centred on (284,330), the end of the family path.
- Circle with layer opacity 0.82. Fill is a radial gradient centred in the circle, radius 31:
  - stop 0: white at 0.63 alpha
  - stop 0.43: #D9ECFF at 0.46 alpha
  - stop 1: white at 0 alpha
- It is a `motion.div`, so the halo is animated (a breathing pulse). The keyframe data was not fetched because the call limit was reached. Implement a slow scale/opacity pulse.

**3g. Ball (8:587)**: 20×20 at x=274, y=320, centred on (284,330), on top of the halo.
- Circle r=9.25 (about 18.5 px diameter plus stroke), fill #FFFAFC, stroke 1.5 px #8E4177.
- Glow: 0 offset, blur stdDeviation 4.5, rgb(202,115,170) = #CA73AA at 0.34 alpha.
- The asset box is inflated by 45% on each side (38×38) to hold the glow.

### 4. Hit toast (8:588)
- Absolute at x=19, y=619, width 353. Height is about 72 (14 + 42 + 14 plus a 1 px border on each side).
- Fill `status/good-soft` #DCEEE7, border 1 px `status/good` #286451, corner radius 20, padding 14 all sides.
- HStack, gap 12, vertically centred. No shadow.
- Check badge (8:589):
  - 36×36 circle (radius 18), fill `status/good` #286451. Contents centred.
  - Icon/Check 20×20: polyline (4.17,10.42) → (8.33,14.58) → (15.83,5.83), stroke 1.8, round caps and joins.
  - The check's stroke colour is **#25304A** (dark navy), not white, so it reads as a dark check on dark green, as the screenshot confirms.
- Text block (8:592): flex 1, VStack, leading, gap 2, no wrapping.
  - "Hit! “family”": Headline (Inter Semi Bold 17/22, tracking -0.068), #24344A. The quotes are curly U+201C and U+201D.
  - "Spoken aloud · band buzzed · 18 s": Footnote (Inter Regular 13/18), #465970.
- Trailing Icon/Buzz (8:595), 24×24:
  - Phone/band outline: rounded rect from x=8 to 16, y=4 to 20, corner radius about 2.2.
  - Two vibration bars at x=4.5 and x=19.5 (y 9–15), plus short ticks at x=2 and x=22 (y 11–13).
  - Stroke 1.8 #286451, round caps.

### 5. Tab Bar (shared component "Tab Bar", 4:178, instance 8:617), Waves tab active
- Absolute at x=15, y=755. Size 361×64. Corner radius 32. Padding 6. HStack, gap 2, vertically centred.
- Fill `surface/glass` rgba(245,250,255,0.96), background blur 12 px, border 1 px `stroke/strong` #B5C9DF.
- Drop shadow: x 0, y 10, blur 15, rgba(0,0,0,0.35).
- Five tabs, each flex 1 (≈67.8 wide) and full height (52). VStack, gap 2, centred. Padding top/bottom 6. Corner radius 26.
  - Icon: 24×24, stroke 1.8.
  - Label: Tab style (Inter Medium 10/12).
- Tabs in order:
  1. "Talk": Icon/Talk, stroke #465970, label #465970, no fill.
  2. "Board": Icon/Board (four rounded squares), stroke #465970, label #465970.
  3. **"Waves" (active)**:
     - Pill fill `overlay/highlight` #F5DEE9 (radius 26).
     - Icon/Waves: one wave path `M2.5 14 C4.7 14 5.1 8 7.5 8 C9.9 8 10.3 16 13 16 C15.7 16 16 8 18.5 8 C20.1 8 20.5 10 21.5 11`, stroke #864C86 (`breath/dot`).
     - Label "Waves" #864C86.
  4. "Reply": Icon/Reply (two speech bubbles), stroke #465970, label #465970.
  5. "Me": Icon/Me (person), stroke #465970, label #465970.
- Component description: "Floating glass tab bar: Talk (Morse), Board (phrases), Waves (game), Reply (conversation), Me."

### 6. Home Indicator (shared component, 3:116)
- Absolute at x=-1, y=817. Size 393×34. VStack, bottom-aligned, padding bottom 8.
- Bar: 139×5, radius 3, fill `text/primary` #24344A.

### Shared components used
- Status Bar
- Toggle (On)
- Morse Symbol: Dot S and Dash S. Description: "One breath. Dot = short, deep 1–2 s inhale. Dash = slow 5–6 s inhale."
- Tab Bar (Waves active)
- Home Indicator

Screen-specific pieces: score tiles, Word chips, the Wave canvas (card, ambient glow, lines, trail, start ring, halo, ball), and the Hit toast.


---

## 07 Reply (node 11:538)

Reference files: `07-reply.tsx.txt` (verbatim Figma code), `07-reply.png` (2x export, 786x1704).

### Frame
- Node "07 Reply", iPhone frame 393 x 852 pt (code coordinates are relative to the inside of a 1px border, which is why children sit at x = -1 / y = -1).
- Background: `bg/base` #F8FBFF.
- Border: 1px solid `stroke/strong` #B5C9DF (inside).
- Corner radius: 44px, clips content (`overflow-clip`).
- Layer order, bottom to top: Content column, Status Bar, Tab Bar (floating), Home Indicator.

### Design tokens used
| Token | Value |
|---|---|
| bg/base | #F8FBFF |
| stroke/strong | #B5C9DF |
| stroke/subtle | #DCE7F3 |
| surface/card | #FFFFFF |
| surface/card-strong | #EDF5FF |
| surface/glass | rgba(245,250,255,0.96) (#F5FAFF at 96%) |
| text/primary | #24344A |
| text/secondary | #465970 |
| text/tertiary | #546880 |
| text/on-accent | #25304A |
| accent/primary | #A6C9EF |
| breath/dot | #864C86 |
| breath/dot-soft | #ECE4F8 |
| breath/dash | #A44570 |
| overlay/highlight | #F5DEE9 |

### Text styles (Figma styles; tracking converted to px)
| Style | Family / weight | Size | Line height | Tracking |
|---|---|---|---|---|
| Display/Large | Manrope Bold 700 | 34 | 40 | -1.02px (-3%) |
| Headline | Inter Semi Bold 600 | 17 | 22 | -0.068px (-0.4%) |
| Body | Inter Regular 400 | 17 | 22 | -0.068px (-0.4%) |
| Subhead/Strong | Inter Semi Bold 600 | 15 | 20 | -0.03px (-0.2%) |
| Footnote | Inter Regular 400 | 13 | 18 | 0 |
| Caption | Inter Medium 500 | 12 | 16 | 0 |
| Overline | Inter Semi Bold 600 | 11 | 14 | +0.66px (6%), UPPERCASE |
| Tab | Inter Medium 500 | 10 | 12 | 0 |

### 1. Status Bar (shared component "Status Bar", 3:100)
- Absolute at x -1, y -1; 393 x 54. HStack, space-between, vertically centered; padding left 44, right 34, top 6.
- Left: "9:41" in Headline (Inter Semi Bold 17/22, -0.068px), `text/primary` #24344A.
- Right: "Glyphs" HStack, gap 6, centered:
  - Icon/Cellular 18 x 12 (bars #24344A; inactive bars white)
  - Icon/Wifi 16 x 12 (#24344A, white parts)
  - Icon/Battery 27 x 13 (outline stroke #B5C9DF, cap #B5C9DF, fill level #24344A)

### 2. Content column (node 11:539)
- Absolute at x -1, y 53; width 393; VStack, leading aligned, gap 12; padding top 8, left/right 20 (inner width 353). Clips.
- Computed vertical positions (frame coordinates, from stacking): Header 61-121, Conversation 133-265, Reply header 277-325, Reply cards 337-601, Source 613-629, Actions 641-697, Privacy 709-725.

#### 2a. Header (11:540): VStack, leading, gap 2, no wrapping
- "Reply": Display/Large, Manrope Bold 34/40, tracking -1.02px, `text/primary` #24344A.
- "With Dana · today": Footnote, Inter Regular 13/18, `text/secondary` #465970.

#### 2b. Conversation (11:543): VStack, gap 8, full width
Shared component "Chat Bubble". Bubble: VStack gap 4, padding horizontal 14, vertical 10, hugs content (no wrap). Bubble height = 10 + 22 + 4 + 16 + 10 = 62.
1. Row · you (11:544): HStack full width, trailing aligned (`justify-end`).
   - Bubble variant Me: fill `breath/dot-soft` #ECE4F8; corners TL 20, TR 20, BL 20, BR 6; contents trailing aligned.
   - Message "Not well": Body (Inter Regular 17/22, -0.068px), #24344A.
   - Meta "You · board · 9:03": Caption (Inter Medium 12/16), `breath/dot` #864C86.
   - Position from screenshot: right edge at x 373, y 133-195.
2. Row · partner (11:548): HStack full width, leading aligned.
   - Bubble variant Partner: fill `surface/card` #FFFFFF; corners TL 20, TR 20, BL 6, BR 20; contents leading aligned. No stroke, no shadow.
   - Message "Do you want water or juice?": Body, #24344A.
   - Meta "Dana · heard on this phone · 9:04": Caption, `text/tertiary` #546880.
   - y 203-265, left edge x 20.

#### 2c. Reply header (11:552): HStack full width, space-between, vertically centered, height 48
- Left: "Reply in 1–2 breaths" (en dash), Overline: Inter Semi Bold 11/14, tracking 0.66px, uppercase (renders "REPLY IN 1–2 BREATHS"), `text/secondary` #465970.
- Right: "Window" HStack, gap 8, centered:
  - "window": Caption Inter Medium 12/16, `text/tertiary` #546880.
  - Ring Timer (shared component, 3:140), 48 x 48, two stacked layers plus a centered label:
    - Track: full ring, outer diameter 48, ring thickness 4.5 (inner radius 19.5), fill #986F94 at 35% opacity.
    - Progress: arc of the same thickness, fill `accent/primary` #A6C9EF, starts at 12 o'clock and runs clockwise to about 288 degrees (ends at the left-upper point ~(1.17,16.58)), i.e. 80% filled; the remaining 72-degree gap is at the top-left between ~10 o'clock and 12 o'clock. Flat (butt) ends.
    - Label "48": Subhead/Strong Inter Semi Bold 15/20, tracking -0.03px, centered, #24344A.
    - Component note: "Countdown ring ... Edit the Progress arc end angle per instance." (progress is dynamic).

#### 2d. Reply cards (11:561): VStack, gap 8, full width; 4 cards
Shared component "Reply Card" (4:35): "Suggested reply, picked with 1–2 breaths while the reply window is open (slots ., -, .., --)."
- Card: full width (353) x 60; fill `surface/card` #FFFFFF; 1px stroke `stroke/subtle` #DCE7F3; corner radius 18; padding 16 all sides; HStack gap 14, vertically centered. No shadow.
- Children:
  1. "Code" HStack, fixed width 66, gap 6, centered, clips; contains 1 or 2 slots, each holding a Morse Symbol.
     - Dot (Morse Symbol, size M): 12 x 12 circle (radius 6), `breath/dot` #864C86.
     - Dash: 30 x 12 capsule (radius 6), `breath/dash` #A44570.
  2. Reply text: Headline Inter Semi Bold 17/22, -0.068px, #24344A, fills remaining width (flex 1), leading.
  3. Cost: Caption Inter Medium 12/16, `text/tertiary` #546880, no wrap, trailing.
- Rows (y in frame coordinates):
  | # | y | Code | Reply text | Cost |
  |---|---|---|---|---|
  | 1 | 337-397 | 1 dot | "Water" | "1 breath" |
  | 2 | 405-465 | 1 dash | "Juice" | "1 breath" |
  | 3 | 473-533 | 2 dots (gap 6) | "Not right now" | "2 breaths" |
  | 4 | 541-601 | 2 dashes (gap 6) | "Something else" | "2 breaths" |
- Text column starts at x 20+1+16+66+14 = 117 for all cards, so labels align regardless of code length.

#### 2e. Source line (11:602): HStack, gap 8, centered, height 16
- Icon/Sparkle 16 x 16, stroke #546880, stroke width 1.8, no fill.
- "Instant from rules · tailored by AI when you allow it": Caption Inter Medium 12/16, #546880.

#### 2f. Actions (11:607): HStack, gap 10, full width, height 56
Shared component "Button" (two variants), both height 56, corner radius 28 (capsule), padding horizontal 24, HStack gap 8 centered, icon 24 x 24.
1. Primary "Listen" (11:608): expands to fill (flex 1). Fill `accent/primary` #A6C9EF, no stroke. Icon (microphone, layer "Icon") stroke #25304A, width 1.8. Label "Listen" Headline Inter Semi Bold 17/22, -0.068px, `text/on-accent` #25304A.
2. Secondary "Suggest" (11:617): hugs content. Fill `surface/card-strong` #EDF5FF, 1px stroke `stroke/subtle` #DCE7F3. Icon (sparkle, layer "Icon") stroke #24344A, width 1.8. Label "Suggest" Headline, `text/primary` #24344A.
- Screenshot: Listen spans about x 20-212, Suggest about x 222-373.

#### 2g. Privacy line (11:625): HStack, gap 8, centered, height 16
- Icon/Lock 16 x 16, stroke #546880, width 1.8.
- "Audio stays on this phone. Only text is ever sent.": Caption Inter Medium 12/16, #546880.

### 3. Tab Bar (shared component "Tab Bar", 4:178; instance 11:646), active tab = Reply
- Absolute at x 15, y 755; 361 x 64; corner radius 32 (capsule).
- Fill `surface/glass` rgba(245,250,255,0.96); background blur 12px (`backdrop-blur-[12px]`); 1px stroke `stroke/strong` #B5C9DF.
- Drop shadow: x 0, y 10, blur 15, color rgba(0,0,0,0.35).
- HStack, padding 6, gap 2, vertically centered; 5 equal-width tabs (flex 1, about 67.8 wide), each fills height (about 50).
- Tab: VStack gap 2, centered, padding vertical 6, corner radius 26, clips. Icon 24 x 24 (stroke width 1.8); label Tab style Inter Medium 10/12.
  | Tab | Icon layer | Icon stroke | Label | Label color | Background |
  |---|---|---|---|---|---|
  | Talk | Icon/Talk (speech bubble) | #465970 | "Talk" | #465970 | none |
  | Board | Icon/Board (2x2 grid) | #465970 | "Board" | #465970 | none |
  | Waves | Icon/Waves (wave line) | #465970 | "Waves" | #465970 | none |
  | Reply (active) | Icon/Reply (two chat bubbles) | #864C86 | "Reply" | `breath/dot` #864C86 | `overlay/highlight` #F5DEE9 pill, radius 26 |
  | Me | Icon/Me (person) | #465970 | "Me" | #465970 | none |

### 4. Home Indicator (shared component, 3:116)
- Absolute at x -1, y 817; 393 x 34; VStack, bottom aligned, padding bottom 8.
- Bar 139 x 5, corner radius 3, fill `text/primary` #24344A.
- The tab bar bottom (y 819) overlaps the indicator's top by 2pt; the bar itself (y ~838-843) sits clear below the tab bar.

### Notes
- No gradients and no glow on this screen; the only effects are the tab bar's background blur and drop shadow, and the ring track's 35% opacity.
- All text is single-line (`whitespace-nowrap`) except the reply-card labels, which flex.
- Content column does not scroll in the mock; it ends at y 725, leaving about 30pt above the tab bar.


---

## 08 SOS (frame 11:677 + content group 59:724)

Source: `get_design_context` on 59:724 (content) and 11:677 (frame), the Pulse SVG asset, and `get_metadata` for absolute positions. The code is in `08-sos.tsx.txt`. `08-sos.png` renders the content group on a transparent background. `08-sos-background.png` is the empty frame with its pink fill. Lay the content over the background.

**Frame (11:677):** 393×852, fill `emergency/bg` **#FBE2E8** (pale pink; this token is used only here), 1 px border `stroke/strong` #B5C9DF, radius 44. A full-screen takeover with **no tab bar**.

Layers, bottom to top: Content (11:678), Button "Say it again" (11:715), Button "I'm okay — stop alert" (11:724), Status Bar (11:730), Home Indicator (11:746).

**Status bar** (3:100) at y=0, 393×54: the standard bar, "9:41" Inter SemiBold 17/22, #24344A.

### Content (11:678)
x=0, y=54, 393×534. Vertical stack, **horizontally centred**, padding top 8 / horizontal 20. Spacers set the gaps. The y values below are relative to Content.

1. **Spacer 22.**
2. **Label** (y=30, 91×14), HStack gap 8, centred:
   - Dot 8×8 circle, fill `status/danger` #A12D4A.
   - "EMERGENCY" (layer text "Emergency" rendered uppercase): Overline, Inter SemiBold 11/14, tracking +0.66 px (6%), `status/danger` #A12D4A.
3. **Spacer 16.**
4. **Pulse** (y=60, 280×280, centred). All circles share the centre (140,140):
   - Ring 280: circle r=139, stroke 2 px #A12D4A at **14%** opacity, no fill.
   - Ring 216: r=107, stroke 2 px #A12D4A at **28%** opacity.
   - Ring 156: r=77, stroke 2 px #A12D4A at **50%** opacity.
   - Core: filled circle r=56 (112×112), #A12D4A, with a **glow**: drop shadow offset 0,0, Gaussian stdDeviation 20 (Figma blur 40), colour **#FF8B7B at 60%** (rgba 255,139,123,0.6). In SwiftUI: `.shadow(color: Color(hex:0xFF8B7B).opacity(0.6), radius: 20)`.
   - Icon/Speaker 48×48 centred in the core: outline speaker with two sound waves, stroke **#FFFAFC**, width 1.8, round caps and joins.
   - The rings are static in Figma. A gentle outward pulse animation suits the screen's intent, but no motion data is defined for it.
5. **Spacer 16.**
6. **Headline** (y=356, 182×96), centred, two lines "I need" / "help now". Style **Display/Hero**: Manrope Bold **44**, line height 48, tracking −1.32 px (−3%), `text/primary` #24344A, text-align centre.
7. **Spacer 10.**
8. **Said row** (y=462, 273×20), HStack gap 8, centred: Icon/Speaker 18×18 (#465970 outline), then "Spoken aloud twice · band buzzing" in Callout, Inter Regular 15/20, tracking −0.03 px, `text/secondary` #465970.
9. **Spacer 16.**
10. **Detected chip** (y=498, 281×36): capsule (radius 100), fill `status/danger-soft` #FAD1DB, padding 14 horizontal / 10 vertical, HStack gap 10, centred:
    - Morse "...---..." row, gap 3: nine Morse Symbol shapes, all `status/danger` #A12D4A, radius 4. Dots are 8×8 (×3), then dashes 20×8 (×3), then dots 8×8 (×3).
    - "9 breaths · 2:31 PM": Caption, Inter Medium 12/16, `text/secondary` #465970.

### Buttons (shared Button component)
- **Secondary**, "Say it again" (11:715): x=20, y=654, 353×56, radius 28, fill `surface/card` #FFFFFF, 1 px border `stroke/subtle` #DCE7F3, padding horizontal 24, HStack gap 8, centred. Icon/Speaker 24×24 (#24344A), then the label in Headline, Inter SemiBold 17/22, tracking −0.068 px, `text/primary` #24344A.
- **Primary**, "I’m okay — stop alert" (11:724): x=20, y=720, 353×56, radius 28, fill `accent/primary` #A6C9EF, no border, label only (Headline) in `text/on-accent` #25304A. The copy uses a curly apostrophe (U+2019) and an em dash (U+2014).
- Gap between the buttons: 10. Gap from the last button to the home indicator: 42.

**Home indicator** (3:116) at y=818: bar 139×5, radius 3, #24344A.


---

## 09 Me (node 11:751)

### Frame
- Name "09 Me", 393 x 852 (iPhone 15/16 canvas). Corner radius **44px**, `overflow: clip`.
- Background `bg/base` **#F8FBFF**. Border 1px solid `stroke/strong` **#B5C9DF** (inside stroke).
- Coordinates: the code positions children relative to the border padding box (`left:-1`, `top:-1` = frame 0,0). Below, frame-space coordinates are given (code value + 1).
- Z-order (bottom to top): Content column, Status Bar, Tab Bar, Home Indicator.

### Status Bar (shared component "Status Bar", 3:100)
- x 0, y 0, 393 x 54. HStack, `justify-between`, align center, padding L 44 / R 34 / top 6.
- Time "9:41": Inter SemiBold 17 / line 22 / tracking -0.068px, `text/primary` #24344A.
- Glyphs HStack gap 6, center: Icon/Cellular 18x12, Icon/Wifi 16x12, Icon/Battery 27x13 (SVG, dark #24344A glyphs per screenshot).

### Content column (11:752)
- x 0, y 54, width 393, VStack align leading, **gap 12**, padding top 8, horizontal 20 (inner width 353). Clipped.
- Computed vertical layout: title y 62-102; Profile card y 114-260; Vocabulary header y 272-292; Vocabulary card y 304-464; "SETTINGS" label y 476-490; Settings card y 502-715.

#### 1. Large title (11:753)
- "Me" — Manrope Bold 34 / line 40 / tracking -1.02px (style Display/Large, -3%), `text/primary` #24344A. Single line, leading-aligned at x 20.

#### 2. Profile card (11:754)
- Full width 353, hug height (146). Fill `surface/card` #FFFFFF, border 1px `stroke/subtle` #DCE7F3, radius **22**, padding 16, VStack gap 12, leading. No shadow.
- **Who row (11:755)**: HStack gap 12, align center, full width.
  - Avatar (11:756): 52x52 circle (radius 26), fill `breath/dash-soft` #F7D9E7, centered text "AR" Inter SemiBold 17 / 22 / -0.068px, #24344A.
  - Name stack (11:758): VStack gap 2, fills remaining width.
    - "Alex Rivera" — Inter SemiBold 17 / 22 / -0.068px (Headline), #24344A.
    - "Laryngectomy · since March 2026" — Inter Regular 13 / 18 / 0 tracking (Footnote), `text/secondary` #465970. (Middle dot U+00B7 with spaces.)
- **Stats row (11:761)**: HStack, three equal-width columns (each flex 1), align center, no gap. Each column VStack gap 2, leading-aligned, no wrapping:
  - "312" / "words this week"
  - "1,204" / "breaths saved"
  - "88%" / "accuracy"
  - Number: Manrope Bold 24 / line 30 / tracking -0.48px (Title), #24344A.
  - Label: Inter Medium 12 / 16 / 0 (Caption), #465970.

#### 3. Vocabulary header (11:771)
- HStack full width, `justify-between`, align center, height 20.
- Left "Vocabulary" rendered uppercase as "VOCABULARY": Inter SemiBold 11 / line 14 / tracking +0.66px (Overline, 6%), #465970.
- Right "Edit": Inter SemiBold 15 / line 20 / tracking -0.03px (Subhead/Strong), `breath/dot` #864C86 (plum accent). Tappable text button.

#### 4. Vocabulary card (11:774)
- Full width 353, fill #FFFFFF, border 1px #DCE7F3, radius **18**, VStack no gap, clipped. Height 160.
- Three List Rows (Value variant) separated by 1px dividers (`stroke/subtle` #DCE7F3, full width, no inset):
  1. "water" — value "41× · board"
  2. "glasses" — value "12× · learned"
  3. "Dana" — value "9× · learned"
  (× is U+00D7; · is U+00B7.)

#### 5. "Settings" section label (11:798)
- "Settings" rendered uppercase "SETTINGS": Inter SemiBold 11 / 14 / +0.66px, #465970, leading.

#### 6. Settings card (11:799)
- Same card style as Vocabulary (white, 1px #DCE7F3, radius 18, clipped). Height 213. Four rows, three 1px #DCE7F3 dividers:
  1. "Share text for suggestions" — Toggle (On)
  2. "Rest reminder after 2 min" — Toggle (On)
  3. "Letter buzz strength" — value "60" + chevron
  4. "Export my replies" — value "JSONL" + chevron

### Shared component: List Row (4:179 Value / 4:184 Toggle)
- Height 52, HStack gap 12, align center, padding L 16 / R 14 / vertical 12, full card width.
- Label (fills width): Inter Regular 17 / 22 / -0.068px (Body), #24344A.
- Value variant: value text Inter Regular 15 / 20 / -0.03px (Callout), `text/secondary` #465970, no wrap; then "Chevron" icon 16x16 (SVG right chevron, #465970-ish per screenshot).
- Toggle variant: Toggle component (3:154) 51x31, state On. The SVG overflows its box (top -6.45%, right -7.84%, bottom -19.35%) to include the knob's drop shadow. Screenshot: dark green track (iOS-style, approx deep forest green) with a near-white, faintly pink knob on the right. Equivalent to a SwiftUI `Toggle` tinted dark green, 51x31.

### Tab Bar (shared component "Tab Bar", 4:178 instance 11:837) — "Me" active
- Floating: x 16, y 756, 361 x 64. Radius **32**. HStack gap 2, padding 6, align center.
- Fill `surface/glass` rgba(245,250,255,0.96); background blur 12px (`backdrop-blur`); border 1px `stroke/strong` #B5C9DF; drop shadow x 0, y 10, blur 15, color rgba(0,0,0,0.35).
- Five equal tabs (flex 1, full height 52), each VStack gap 2, centered, padding vertical 6, radius 26, clipped:
  - "Talk" (Icon/Talk 24x24), "Board" (Icon/Board 24x24), "Waves" (Icon/Waves 24x24), "Reply" (Icon/Reply 24x24): label Inter Medium 10 / 12 / 0 (Tab), `text/secondary` #465970; icons in the same slate tone.
  - "Me" (Icon/Me 24x24) **active**: tab background `overlay/highlight` #F5DEE9 pill (radius 26), label color `breath/dot` #864C86, icon tinted plum.

### Home Indicator (shared component, 3:116)
- x 0, y 818, 393 x 34, VStack bottom-aligned, padding bottom 8. Bar 139 x 5, radius 3, fill `text/primary` #24344A. Sits on top of the tab bar region (below it visually).

### Tokens used
- bg/base #F8FBFF; surface/card #FFFFFF; surface/glass rgba(245,250,255,0.96); stroke/strong #B5C9DF; stroke/subtle #DCE7F3; text/primary #24344A; text/secondary #465970; breath/dot #864C86; breath/dash-soft #F7D9E7; overlay/highlight #F5DEE9.
- Fonts: Manrope Bold (34, 24); Inter SemiBold (17, 15, 11), Regular (17, 15, 13), Medium (12, 10).
- No gradients, no glows. Only effects: tab bar blur 12 + drop shadow, toggle knob shadow (baked into SVG).


---

## Design tokens

Source: `get_variable_defs` on section 6:70 (End state — iPhone). The file has **one colour mode (light)**. No dark-mode values are defined in Figma, because the Starter plan allows only one variable mode. Any dark theme is up to the developer and is not part of this spec.

Hex values written with 8 digits are `#RRGGBBAA`. The alpha is given as a percentage next to each one.

### Colours

| Token | Hex | Use |
|---|---|---|
| `bg/base` | #F8FBFF | Screen background |
| `bg/elevated` | #FFFFFF | Elevated surfaces, sheets |
| `surface/card` | #FFFFFF | Cards |
| `surface/card-strong` | #EDF5FF | Selected/filled card, chips |
| `surface/glass` | #F5FAFF at 96% (`#F5FAFFF5`) | Tab bar / floating glass panels |
| `stroke/subtle` | #DCE7F3 | Card borders, dividers |
| `stroke/strong` | #B5C9DF | Device frame border, strong outlines |
| `text/primary` | #24344A | Primary text, status bar, home indicator |
| `text/secondary` | #465970 | Secondary text |
| `text/tertiary` | #546880 | Tertiary text, captions, inactive icons |
| `text/on-accent` | #25304A | Text on `accent/primary` |
| `brand/wordmark` | #446B96 | "BreathTalk" wordmark and brand glyph |
| `accent/primary` | #A6C9EF | Primary button fill, active accents |
| `accent/primary-soft` | #E2F1FF | Soft accent backgrounds |
| `status/good` | #286451 | Good / connected text and icons |
| `status/good-soft` | #DCEEE7 | Good badge background |
| `status/danger` | #A12D4A | SOS / danger |
| `status/danger-soft` | #FAD1DB | Danger soft background |
| `emergency/bg` | #FBE2E8 | SOS screen background (used only on 08 SOS; not returned by get_variable_defs on 6:70 because the SOS frame sits outside that section) |
| `status/toggle-thumb` | #FFFAFC | Toggle knob |
| `breath/dot` | #864C86 | Short-breath "dot" symbol (purple) |
| `breath/dot-soft` | #ECE4F8 | Dot background, band icon circle |
| `breath/dash` | #A44570 | Long-breath "dash" symbol (rose) |
| `breath/dash-soft` | #F7D9E7 | Dash background |
| `breath/ball` | #FFFAFC | Breath ball fill |
| `wave/teal` | #7556A0 | Word Waves lane colour (violet, despite the name) |
| `wave/amber` | #A44570 | Word Waves lane colour (rose) |
| `wave/sky` | #8E4177 | Word Waves lane colour (plum) |
| `wave/rose` | #695C89 | Word Waves lane colour (slate violet) |
| `overlay/track` | #986F94 at 35% (`#986F9459`) | Ring/progress track |
| `overlay/highlight` | #F5DEE9 | Highlight band / selected row |
| `glow/rose` | #FFFFFF at 63% (`#FFFFFFA1`) | Glow gradient inner stop |
| `glow/lavender` | #D9ECFF at 46% (`#D9ECFF75`) | Glow gradient middle stop |
| `glow/clear` | #FFFFFF at 0% (`#FFFFFF00`) | Glow gradient outer stop |

### Typography

Fonts are **Inter** (UI) and **Manrope** (display and numbers). Figma stores letter spacing as a **percentage of the font size**. The px value is size × % / 100, and it maps directly to SwiftUI `.tracking()`.

| Style | Family / weight | Size | Line height | Tracking (Figma %) | Tracking (pt) |
|---|---|---|---|---|---|
| Display/Hero | Manrope Bold 700 | 44 | 48 | −3% | −1.32 |
| Display/Large | Manrope Bold 700 | 34 | 40 | −3% | −1.02 |
| Display/Composer | Manrope SemiBold 600 | 30 | 36 | −2% | −0.60 |
| Numeric/Ring | Manrope SemiBold 600 | 28 | 32 | −2% | −0.56 |
| Title | Manrope Bold 700 | 24 | 30 | −2% | −0.48 |
| Headline | Inter SemiBold 600 | 17 | 22 | −0.4% | −0.068 |
| Body | Inter Regular 400 | 17 | 22 | −0.4% | −0.068 |
| Subhead/Strong | Inter SemiBold 600 | 15 | 20 | −0.2% | −0.03 |
| Callout | Inter Regular 400 | 15 | 20 | −0.2% | −0.03 |
| Footnote | Inter Regular 400 | 13 | 18 | 0 | 0 |
| Caption | Inter Medium 500 | 12 | 16 | 0 | 0 |
| Overline | Inter SemiBold 600, UPPERCASE | 11 | 14 | +6% | +0.66 |
| Tab | Inter Medium 500 | 10 | 12 | 0 | 0 |

In SwiftUI, set line height with `.lineSpacing(lineHeight − font.lineHeight)` or a custom modifier. Bundle Inter and Manrope as app fonts.

### Device chrome and layout

- Frame 393×852 (iPhone 15/16 logical size). Mockup corner radius 44 with a 1 px `stroke/strong` border; on device the screen is full-bleed with no border.
- Status bar 54 high. Home indicator area 34 high (bar 139×5, radius 3, #24344A).
- Standard horizontal margin: **20**. Content width: **353**.
- Common radii: 44 (device), 28 (56-high pill button), 22 (cards), 24 / 12 (circles at 48 / 24), plus the per-component radii in Components.

### Shadows, blur and glow

The effects used in the whole design are listed here. **Every card is flat, with no shadow.**

| Effect | Where | Values | SwiftUI |
|---|---|---|---|
| Glass tab bar | Tab Bar on 03–07 and 09 | fill `surface/glass` #F5FAFF at 96%, backdrop blur 12, 1 px border `stroke/strong` #B5C9DF, drop shadow x 0, y 10, blur 15, black at 35% | `.background(.ultraThinMaterial)` tinted with #F5FAFF at 0.96, `.shadow(color: .black.opacity(0.35), radius: 7.5, y: 10)` |
| Toggle knob | Toggle | soft drop shadow, blur 6, black at 25% (see Components) | `.shadow(color: .black.opacity(0.25), radius: 3)` |
| Breath trace glow | Calibrate / Talk / Word Waves traces | gradient stroke #A44570 → #7556A0 (or #7556A0 → #8E4177 on Word Waves), plus two stacked zero-offset glows, e.g. stdDev 4 in rgb(211,115,167) at 46% and stdDev 7 in rgb(161,138,207) at 33% (exact values per screen are in its section) | two `.shadow(color:radius:)` modifiers on the stroked Path |
| Breath ball | Calibrate / Talk / Word Waves | fill `breath/ball` #FFFAFC, 1.5 px stroke `wave/sky` #8E4177, zero-offset glow, stdDev 4.5, about rgb(202,115,170) at 34% | `.shadow(radius: 4.5)` |
| Breathing halo (animated in Figma) | around the ball | circle with layer opacity 0.82, radial gradient: `glow/rose` (white at 63%) at 0, `glow/lavender` (#D9ECFF at 46%) at 0.43, `glow/clear` at 1. Animated (breathing pulse); the keyframes were not exported | `RadialGradient` plus a repeating scale/opacity animation |
| SOS core glow | 08 SOS | zero-offset drop shadow, stdDev 20, #FF8B7B at 60% | `.shadow(color: Color(hex:0xFF8B7B).opacity(0.6), radius: 20)` |

Figma's shadow "blur" is 2× the SVG stdDeviation. The SwiftUI `radius` is roughly the stdDeviation, i.e. half the Figma blur.


---

## Components (section 3:2)

Section frame: "Components", 1788 x 1730, canvas origin (0, 1300). Light theme only. The section has no light/dark variants, no color-swatch frame and no type-style specimen frame. Tokens are known only from variables used inside the components that were exported.

### How sure each value is

- **CODE**: exact, from `get_design_context` output (verbatim in `00-components.tsx.txt`). Covers Signal Badge (3:159), Reply Card (4:35), Morse Symbol (3:124, all six variants), Ring Timer (3:140), Button (3:153), Toggle (3:158), Phrase Card (4:18), Suggestion Chip (4:34), Chat Bubble (4:47), List Row (4:188) and Tab Bar (4:178).
- **SVG**: exact, read from the SVG assets the code references (Toggle track, knob and shadow; Ring Timer track and arc; Button, chevron and tab icon strokes). Downloaded to /tmp only.
- **META**: exact node sizes and positions, from section metadata.
- **EST**: read off the 2x PNG export (`00-components.png`). This now applies only to the icon row, Status Bar, Home Indicator, the Signal Badge dot color, and the panel/backdrop fills of the Ring Timer and Tab Bar frames. Check these against Figma before shipping.

### Design tokens (variables seen in code)

| Token | Value | Use |
|---|---|---|
| `surface/card` | #FFFFFF | Card, badge, default chip and partner chat bubble background |
| `surface/card-strong` | #EDF5FF | Secondary button fill |
| `surface/glass` | rgba(245, 250, 255, 0.96) | Tab bar fill (with 12 pt backdrop blur) |
| `stroke/subtle` | #DCE7F3 | 1 pt card, badge, chip and secondary button border |
| `stroke/strong` | #B5C9DF | 1 pt tab bar border |
| `text/primary` | #24344A | Main text |
| `text/secondary` | #465970 | Secondary values (badge quality, list-row value, ring "sec", inactive tab label) |
| `text/tertiary` | #546880 | Meta and captions (reply cost, phrase letter, partner bubble meta) |
| `text/on-accent` | #25304A | Primary button label |
| `accent/primary` | #A6C9EF | Primary button fill, highlighted chip border and meta, active tab label |
| `accent/primary-soft` | #E2F1FF | Highlighted chip fill |
| `overlay/highlight` | #F5DEE9 | Active tab pill |
| `status/good` | #286451 | Default chip "saves" meta (same hex as the Toggle On track) |
| `breath/dot` | #864C86 | Morse dot fill, "Me" bubble meta |
| `breath/dot-soft` | #ECE4F8 | "Me" chat bubble fill |
| `breath/dash` | #A44570 | Morse dash fill |

Raw colors inside SVG assets (no token name exposed):
- Toggle On track #286451, Off track #EDF5FF, knob #FFFAFC.
- Ring track #986F94 at 35% opacity. Ring progress arc #A6C9EF.
- Primary button icon stroke #25304A; secondary button icon stroke #24344A. List-row chevron stroke #546880. Tab icons: active #A6C9EF, inactive #465970. All 1.8 pt, round caps and joins.

Colors still seen only in the screenshot (EST, no token name available):
- Ring Timer frame panel fill: about #F5F9FD.
- Tab Bar frame backdrop: very light grey-blue, about #F1F4F8.
- Signal Badge "good" dot: dark green (probably status/good #286451, not confirmed).

### Type styles (from code)

Tracking in Figma is a percent of the size; the px value is what the code applies.

| Style | Family | Weight | Size | Line height | Tracking |
|---|---|---|---|---|---|
| Display/Large | Manrope | Bold 700 | 34 | 40 | -3% (-1.02 px) |
| Numeric/Ring | Manrope | SemiBold 600 | 28 | 32 | -2% (-0.56 px) |
| Headline | Inter | SemiBold 600 | 17 | 22 | -0.4% (-0.068 px) |
| Body | Inter | Regular 400 | 17 | 22 | -0.4% (-0.068 px) |
| Subhead/Strong | Inter | SemiBold 600 | 15 | 20 | -0.2% (-0.03 px) |
| Callout | Inter | Regular 400 | 15 | 20 | -0.2% (-0.03 px) |
| Footnote | Inter | Regular 400 | 13 | 18 | 0 |
| Caption | Inter | Medium 500 | 12 | 16 | 0 |
| Tab | Inter | Medium 500 | 10 | 12 | 0 |

Other text sizes seen (EST): status-bar time "9:41" (about 17 pt semibold). Use Inter for UI text and Manrope for the ring-timer numerals (SF Pro does not render in this file).

---

### Icons (24 x 24 symbols, META)
Outline stroke icons, 1.8 pt stroke with round caps and joins (SVG, from the Speaker, Chevron and tab icons). Default color text/primary #24344A (EST for the icon row itself). All sit on one row at y=120, 72 pt apart.
- Icon/Chevron 3:5 (right chevron)
- Icon/Check 3:8
- Icon/Heart 3:11
- Icon/Speaker 3:16 (speaker with waves)
- Icon/Mic 3:21
- Icon/Sparkle 3:25 (four-point star plus a small star)
- Icon/Talk 3:28 (speech bubble)
- Icon/Board 3:34 (2x2 rounded squares)
- Icon/Waves 3:37 (zig-zag wave line)
- Icon/Reply 3:41 (two overlapping bubbles)
- Icon/Me 3:45 (person)
- Icon/Buzz 3:52 (phone with vibration marks)
- Icon/Delete 3:57 (backspace key with an x)
- Icon/Next 3:61 (right arrow)
- Icon/Band 3:69 (watch or band)
- Icon/Hand 3:74 (raised hand)
- Icon/Lock 3:78
- Icon/Export 3:83 (share: box with up arrow)
- Icon/Cellular 3:89, 18 x 12 (four ascending bars)
- Icon/Wifi 3:94, 16 x 12
- Icon/Battery 3:99, 27 x 13 (filled body with a nub)
SwiftUI: SF Symbols are close equivalents: chevron.right, checkmark, heart, speaker.wave.2, mic, sparkles, bubble.left, square.grid.2x2, waveform.path, bubble.left.and.bubble.right, person, iphone.radiowaves.left.and.right, delete.left, arrow.right, applewatch, hand.raised, lock, square.and.arrow.up.

### Status Bar (3:100), META 393 x 54
Left: "9:41", about 17 pt semibold, #24344A (EST). Right: Cellular, Wifi and Battery icons, about 6 pt apart. Transparent background.

### Home Indicator (3:116), META 393 x 34
Centered pill, about 134 x 5, radius 100, #24344A (EST), about 8 pt above the bottom.

### Morse Symbol (frame 3:124, 242 x 48), variant set Kind x Size, CODE
Description: "One breath. Dot = short, deep 1–2 s inhale. Dash = slow 5–6 s inhale."

| Variant | Node | Size | Radius | Fill |
|---|---|---|---|---|
| Dot S | 3:118 | 8 x 8 | 4 | breath/dot #864C86 |
| Dot M | 3:119 | 12 x 12 | 6 | breath/dot #864C86 |
| Dot L | 3:120 | 16 x 16 | 8 | breath/dot #864C86 |
| Dash S | 3:121 | 20 x 8 | 4 | breath/dash #A44570 |
| Dash M | 3:122 | 30 x 12 | 6 | breath/dash #A44570 |
| Dash L | 3:123 | 44 x 16 | 8 | breath/dash #A44570 |

All are capsules (radius = height / 2). No stroke or effects.

### Ring Timer (frame 3:140, 372 x 180), variant Size, CODE + SVG
Description: "Countdown ring: settle progress, letter gap, phrase countdown, new-words timer. Edit the Progress arc end angle per instance."
The frame has a pale panel fill, about #F5F9FD (EST; not in the code).
Each size is a VStack, centered, no gap, with the ring drawn behind it as two SVG layers.
- Size=L 3:125: 148 x 148. Ring thickness 9. Value "18" in Display/Large (Manrope Bold 34/40, -1.02 px), text/primary #24344A. Label "sec" in Footnote (Inter Regular 13/18), text/secondary #465970.
- Size=M 3:130: 96 x 96. Ring thickness 7. "18" in Numeric/Ring (Manrope SemiBold 28/32, -0.56 px), text/primary. "sec" in Caption (Inter Medium 12/16), text/secondary.
- Size=S 3:135: 48 x 48. Ring thickness 4.5. "18" only, Subhead/Strong (Inter SemiBold 15/20, -0.03 px), text/primary. No label.
Ring: the track is a filled annulus (not a stroke), #986F94 at 35% opacity. The progress arc is a filled segment of the same thickness, #A6C9EF (accent/primary hex), starting at 12 o'clock and running clockwise to about 223 degrees (about 62%) in the sample. Ends are flat (butt), not round. In SwiftUI: `Circle().trim(...).stroke(lineWidth: 9/7/4.5, lineCap: .butt)` inset by half the width.

### Button (frame 3:153), variant Style, CODE. Only default states exist (no pressed or disabled variants).
Layout for both: HStack, centered, gap 8, horizontal padding 24, fixed height 56, radius 28 (capsule), width hugs content (131 and 133, META). Props: label (default "Speak"), showIcon, icon.
- Style=Primary 3:141: fill accent/primary #A6C9EF, no stroke. Icon/Speaker 24, stroke #25304A 1.8. Label "Speak" in Headline (Inter SemiBold 17/22, -0.068 px), text/on-accent #25304A.
- Style=Secondary 3:147: fill surface/card-strong #EDF5FF. 1 pt border, stroke/subtle #DCE7F3. Icon/Speaker 24, stroke #24344A. Label in Headline, text/primary #24344A.

### Toggle (frame 3:158), variant State, CODE + SVG
The component is a flattened SVG (51 x 31; the asset is 55 x 39 to include the shadow).
- State=On 3:154: track 51 x 31, radius 15.5, fill #286451 (status/good hex). Knob: circle 27 x 27 (r 13.5), fill #FFFAFC, centered at x 35.5 (2 pt inset on the right).
- State=Off 3:156: track fill #EDF5FF (surface/card-strong hex), no border. Knob on the left, centered at x 15.5.
- Knob shadow (both): drop shadow, offset y 2, Gaussian stdDeviation 3 (Figma blur 6), black at 25%.
Matches the iOS UISwitch geometry.

### Signal Badge (3:159), CODE, 147 x 30
Description: "Live signal source (heartbeats → heart rate → PPG) and quality. Dot turns amber/red when the signal degrades."
- HStack, alignment center, gap 6. Padding: leading 10, trailing 12, top/bottom 6.
- Fill surface/card #FFFFFF. Border 1 pt stroke/subtle #DCE7F3. Radius 100 (capsule).
- Status dot (3:160): 8 x 8 SVG circle, green (EST, probably status/good #286451) when good. Amber and red when degraded (per the description; no variant is drawn).
- Source text (3:161): "Heartbeats", Caption (Inter Medium 12/16, 0 tracking), text/primary #24344A, no wrap.
- Quality text (3:162): "9.4 dB", Caption, text/secondary #465970, no wrap.

### Phrase Card (4:18), CODE, 172 x 84
Description: "Phrase board entry: the phrase, its Morse shortcut (show/hide and swap the Sym slots), and the shortcut letter."
- Fill surface/card #FFFFFF. 1 pt border, stroke/subtle #DCE7F3. Radius 18.
- Padding 14 horizontal, 12 vertical. VStack, alignment leading, space-between (fixed height 84).
- Top (10:448): phrase "I need water", Subhead/Strong (Inter SemiBold 15/20, -0.03 px), text/primary #24344A, full width.
- Footer (4:20): HStack, space-between, clipped. Code (10:449): HStack gap 4 with three slots: Dot S (8 x 8, #864C86) then two Dash S (20 x 8, breath/dash #A44570). Letter "W" (4:27), Caption (Inter Medium 12/16), text/tertiary #546880, trailing.

### Suggestion Chip (frame 4:34), variant State, CODE
Description: "Word/phrase suggestion ranked by breaths saved. Highlighted = what ACCEPT (..--) picks."
Layout for both: HStack, alignment center, gap 8. Padding 14 horizontal, 10 vertical. Radius 16. Word in Headline (Inter SemiBold 17/22, -0.068 px), text/primary #24344A. Meta in Caption (Inter Medium 12/16).
- State=Highlighted 4:28: 146 x 45. Fill accent/primary-soft #E2F1FF. 1.5 pt border, accent/primary #A6C9EF. Word "glasses". Meta "saves 6" in accent/primary #A6C9EF.
- State=Default 4:31: 145 x 44. Fill surface/card #FFFFFF. 1 pt border, stroke/subtle #DCE7F3. Meta "saves 6" in status/good #286451. (In the export it renders under the Reply Card.)

### Reply Card (4:35), CODE, 353 x 60
Description: "Suggested reply, picked with 1–2 breaths while the reply window is open (slots ., -, .., --)."
- HStack, alignment center, gap 14, padding 16 on all sides. Fixed height 60, width 353.
- Fill surface/card #FFFFFF. Border 1 pt stroke/subtle #DCE7F3. Radius 18.
- "Code" slot (10:465): fixed width 66, HStack gap 6, clipped. It holds the code slot (10:466), which shows that reply's morse code. Sample: one Dot M, 12 x 12, radius 6, #864C86. Other slots: "-" (dash), ".." (two dots), "--" (two dashes).
- Reply text (11:532): "Water", Headline, Inter SemiBold 17 / line 22 / tracking -0.4% (-0.068 pt), text/primary #24344A. Fills the remaining width (flex 1, min width 1).
- Cost (4:40): "1 breath", Caption, Inter Medium 12/16, text/tertiary #546880, no wrap, trailing.

### Chat Bubble (frame 4:47), variant Who, CODE
Layout for both: VStack, gap 4, padding 14 horizontal, 10 vertical. Top corners radius 20; the "tail" bottom corner is radius 6, the other bottom corner 20. Message in Body (Inter Regular 17/22, -0.068 px), text/primary #24344A. Meta in Caption (Inter Medium 12/16).
- Who=Partner 4:41: 306 x 62. Fill surface/card #FFFFFF. Tail corner bottom-left (6). Leading-aligned. Message "Good morning! How did you sleep?". Meta "Dana · heard on this phone" in text/tertiary #546880.
- Who=Me 4:44: 306 x 62. Fill breath/dot-soft #ECE4F8. Tail corner bottom-right (6). Trailing-aligned. Meta in breath/dot #864C86.

### Tab Bar (frame 4:178, 393 x 416, backdrop about #F1F4F8 EST), variant Active = Talk | Board | Waves | Reply | Me, CODE
Description: "Floating glass tab bar: Talk (Morse), Board (phrases), Waves (game), Reply (conversation), Me."
Each variant (4:48 Talk, 4:74 Board, 4:100 Waves, 4:126 Reply, 4:152 Me) is 361 x 64.
- Container: HStack, gap 2, padding 6, radius 32 (capsule). Fill surface/glass rgba(245, 250, 255, 0.96) with backdrop blur 12. 1 pt border, stroke/strong #B5C9DF. Drop shadow: x 0, y 10, blur 15, black at 35%.
- 5 equal items (flex 1, about 67.8 wide, 52 tall = full inner height). Each item is a VStack, centered, gap 2, vertical padding 6, radius 26, clipped: icon 24 (Icon/Talk, Board, Waves, Reply, Me) and label in Tab (Inter Medium 10/12, 0 tracking), no wrap.
- Active item: fill overlay/highlight #F5DEE9 (the pill is the item itself, radius 26). Icon stroke #A6C9EF and label accent/primary #A6C9EF.
- Inactive items: no fill. Icon stroke #465970 and label text/secondary #465970.

### List Row (frame 4:188), variant Trailing, CODE
Layout for both: HStack, alignment center, gap 12. Padding leading 16, trailing 14, vertical 12. Fixed height 52, width 353. No fill or divider.
- Trailing=Value 4:179: title (11:533) "Send conversation for suggestions", Body (Inter Regular 17/22, -0.068 px), text/primary #24344A, fills the remaining width (flex 1, min width 1) and can wrap. Value (4:181) "41×", Callout (Inter Regular 15/20, -0.03 px), text/secondary #465970, no wrap. Chevron (4:182) 16 x 16, stroke #546880 (text/tertiary hex) 1.8 pt.
- Trailing=Toggle 4:184: same title, with a Toggle State=On (51 x 31) trailing.

### Missing or unverified
- Not exported with code: the icons (3:5 to 3:99), Status Bar 3:100 and Home Indicator 3:116. Their colors and sizes beyond META are EST.
- The Ring Timer and Tab Bar frame fills (panel and backdrop) are not in the component code and remain EST.
- The Signal Badge dot color (SVG asset) was not downloaded; green is EST.
- Toggle, ring and icon colors come from SVG assets, so no token names are attached to them (they match the hex of status/good, surface/card-strong, accent/primary, text/secondary and text/tertiary).
- No pressed, disabled or dark-mode variants exist in this section.
