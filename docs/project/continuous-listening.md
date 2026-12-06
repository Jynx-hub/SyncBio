# Continuous conversational listening (experimental)

This opt-in Mac companion keeps listening for partner turns across a conversation. It uses local WebRTC voice activity detection (30 ms mono PCM frames, 16 kHz, 1.5 seconds of trailing silence), Ryan's transcription model and the existing /suggest endpoint. It does not change Steven's hardware, Swift code, the vector optimizer, or the existing server. The existing server owns history, the four immutable response choices, and confirmation. This is turn-based, not full-duplex streaming.

## Run on a Mac with microphone access

Use consenting demo participants only; no patient data. Audio for completed turns and the transcript are sent to OpenAI. No audio is written to disk by the listener. In the repository:

    git switch continuous-listening
    cd breathcode
    python3 -m venv .venv
    source .venv/bin/activate
    pip install -r requirements.txt
    pip install -r requirements-listener.txt
    python3 breath_language_server.py --live-ai --ryan-script ../speech_response.py

Set OPENAI_API_KEY privately or use the existing repository-root .env. Leave that terminal running. In a second terminal, from the repository root:

    cd breathcode
    source .venv/bin/activate
    python3 continuous_listener.py

Answer the consent prompt only if all participants agree. Use the existing Steven iPhone/Word Waves setup in another terminal. No need to call /listen or /suggest manually while the companion is running.

## Conversation and stop policy

- LISTENING: the microphone opens. Brief noise below 300 ms of voiced frames is discarded; unfinished turns reaching approximately 30 seconds are discarded until silence. Completed turns are sent to transcription. The microphone is closed during transcription and generation.
- REPLY READY / PAUSED: the microphone stays closed while a reply menu is active. The user selects two symbols and confirms with a third short breath. The listener never replaces the menu. New speech during the pause is not captured, intentionally.
- When confirmed: wait eight seconds by default for speech playback; then listen again. The next exact normalized repetition of the confirmed text is ignored as a possible echo. This can also suppress a legitimate repeated utterance. This is not real echo cancellation, speaker identification, or playback-completion detection. The partner should wait for LISTENING.
- On cancel or menu expiry: resume without the playback delay. The existing menu timeouts are unchanged.
- Stop anytime using Ctrl+C in the listener terminal. While LISTENING, say the entire phrase "BreathTalk stop listening" (or "Breath Talk stop listening"). It is recognized after cloud transcription, not an offline wake word. It will not be heard during pauses; use Ctrl+C then.
- Auto-stop after five minutes of listening without a usable new turn, or a thirty-minute session. Idle time restarts after the active menu finishes, so the user is not hurried while selecting. The microphone closes if the server, microphone or cloud fails. A request already sent may still finish and produce a menu after shutdown; the listener does not cancel existing menus or stop the server.
- Tune with --idle-seconds 300 --session-seconds 1800 --cooldown-seconds 8. Limits are checked around bounded I/O; an in-flight request can finish after a deadline, with the microphone closed.

## Verification and limitations

Run python3 -m unittest discover -s tests -p test_continuous_listener.py -v from breathcode. Eleven tests passed locally with fake clocks, injected speech flags and mocked server/transcription. Actual WebRTC VAD, PortAudio, microphone, cloud requests and iPhone integration were not executed in the test environment. Verify live microphone permissions, turn segmentation, response latency, and real speaker playback before the demo. The existing /suggest endpoint still performs cloud generation synchronously; recording itself does not occupy the reply server, and menu selection is not interrupted by transcription. This is not clinical-grade assistive communication.
