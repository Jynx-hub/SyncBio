# Free speech language V1 (private review)

Offline Swift composer, with 360 curated English words. Not the contextual reply system, not a trained language model. Words are composed independently, and the user's confirmed Speak action is the only event that emits a full utterance.

## Dictionary and search

Dot = short breath; dash = long breath, using the existing classifier's measured durations. Do not force or prolong breaths. The dictionary is versioned and independent of Morse and transient menu codes. Eight frequent words receive four-symbol permanent codes; the remaining words have ten-symbol permanent codes. These are prefix-free, so lookup/decoding never requires guessing the end. Append to the frozen list only; never reorder. Current capacity 520 unique entries; a larger version needs a backward-compatible extension. The longer codes are not intended as the fastest communication path; use two-symbol suggestions and search instead.

Examples: i = ...., you = ...-, want = ..-., need = ..--. The menu code depends on the currently shown card and is NOT a permanent word code. Both direct dictionary entry and card selection require a separate short confirmation; long rejects.

Start with three locally ranked words and Controls. Controls offers Speak, Search / spell, Undo word and More controls. More controls offers More words, Dictionary code, Clear draft and Back. Search narrows by prefix with breath-selected alphabet groups; use Search controls to page matches, erase a letter, append the literal spelling or return to the draft. This allows names and new words without AI. Spelling supports ASCII letters, digits, apostrophe and hyphen. The text bank's instruction property provides the short/long sequence for every word.

## Terminal prototype

From repo root:
```sh
swiftc BreathTalk/Sources/BreathCore/Language/FreeSpeech.swift tools/free-speech-demo/main.swift -o /tmp/breathtalk-free-speech
/tmp/breathtalk-free-speech
```

Enter go to arm, search wa to list dictionary matches and instructions, code water for a single word, .. or .- or -. or -- to preview a menu item, then enter . to confirm or - to reject. stop disarms and returns to words, preserving the draft; quit exits. The terminal prints SPEAK rather than playing audio.

## Checks

```sh
swiftc BreathTalk/Sources/BreathCore/Language/FreeSpeech.swift tools/free-speech-check/main.swift -o /tmp/breathtalk-free-speech-check
/tmp/breathtalk-free-speech-check
```

19 checks executed locally against this exact source: 360 entries, uniqueness, prefix-free codes, full dictionary round-trip, search, explicit arming, frozen menu, preview/reject, word composition, undo, breath-only prefix search, out-of-bank spelling, direct code preview/confirm, explicit speech, uncertainty rejection, disarm.

## Integration remaining

This branch adds a Foundation-only core and keyboard demonstration; it does not change the existing phone screen, live reply server, or detector. Wire classified reliable symbols into feed, display cards, prefix and draft in a dedicated Free speech screen, and route only .spoken(text) to existing TTS. Reuse Steven's intentional start gate and timed idle/disconnect disarming, reject stale events, serialize mode switches, and disable incoming contextual rounds and microphone listening while composing independently. The host must provide those guards; this core does not implement a real-time timeout or Bluetooth connection. Do not claim physical-band validation. Search navigation may require many breaths; optimize after measuring real use. No cloud requests, data collection, or publication.
