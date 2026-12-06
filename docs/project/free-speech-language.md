# Free speech language V2 (private review)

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

## V2: adapter to Steven's existing code

FreeSpeechSession is a main-actor adapter using the existing Vocabulary, VocabularyStore, MorseTable, Symbol, WaveChoice and WaveGame.Timing types. No original Steven files were edited. All 360 permanent dictionary codes are unchanged. Word suggestions prioritize learned previous-word pairs (or previously used words at sentence start), then local grammar fallback and the available word bank. A learned word becomes searchable after Steven's existing two-use threshold; its row has standard letter-by-letter Morse instructions when representable, not a new permanent word code. Use the breath-controlled alphabet search to spell new words in this mode. Morse spelling instructions are a reference for the separate Morse mode, not a direct Morse decoder in FreeSpeechSession. Menu codes are separate from both dictionary and Morse codes.

Learning occurs only on explicitly confirmed Speak, not previews, undo, or partial drafts. The adapter records word counts and pairs using Vocabulary.learnWord. Memory only by default. An explicitly opted-in dedicated VocabularyStore can persist them; never silently use the shared vocabulary file, and never log a user's draft or utterances. A save error is available to the host.

The adapter exposes waveChoices and remaining for the existing renderer. Do NOT call WaveGame.receive for these cards: Word Waves auto-speaks picks. FreeSpeechSession receives classified Symbol values and rejects uncertain/duplicate/stale input, disarms on weak signal or source change, holds the step timer while a breath is pending, resets a timed-out selection, and disarms after 45 seconds of inactivity. Source-specific step timeouts use Steven's timings (10s direct, 16s heart-rate, 24s per-second heart-rate). Stop preserves the confirmed draft but drops a partial selection.

## Host integration contract (not yet wired)

1. Enter Free speech only at a clean mode boundary, stop incoming contextual rounds and the continuous microphone listener, and drain prior breath events. Use the existing calibrated input and intentional start gate; call arm only when the signal is ready and the previous mode is clean. Consume the start gesture, do not pass it as a symbol.
2. Forward each classified symbol exactly once, with a monotonically increasing event sequence across mode changes and capture/arrival timestamps on one monotonic clock. Pass actual signal quality; uncertainty alone is not enough. Call tick periodically even when no breath is received, with the current pending/relaxing state, and stop on disconnect, exit, or interruption.
3. Display the session's draft, search rows, choices, remaining indices and candidate. Use existing wave rendering, not automatic pick speech. Only .composition(.spoken(text)) can be routed to existing TTS. No other event authorizes speech.
4. Stop on source changes; select the new timing and re-arm. Do not reuse buffered events. The host remains responsible for exclusivity with Morse/contextual modes and actual Bluetooth/TTS behavior.

## Verification scope

The 19 original standalone checks still pass. A new Swift Testing case exercises 34 focused assertions, including real Vocabulary word-pair learning, learned-word search, stable code lookups, local store reload, wave mapping, frozen selections, confirmation-only speech, stale/duplicate rejection, timeouts, weak-signal disarm and draft preservation. Executed successfully in a Linux focused harness using the exact existing Vocabulary, SeedVocabulary, PhraseBoard, MorseTable and VocabularyStore sources, extracted Symbol/WaveChoice/Timing declarations and a local Foundation compatibility shim. No shim or copied Steven source is committed. Run the actual package test on the Mac with:

```sh
cd BreathTalk
swift test --filter FreeSpeechSessionTests
```

The complete Apple app build, live classifier/SDK integration and wristband test are still outstanding. No changes to existing iPhone UI, hardware pipeline, contextual server, dev, or main. This is an integration-ready core adapter, not a shipped phone feature.
