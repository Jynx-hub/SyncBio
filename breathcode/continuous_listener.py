"""Opt-in, turn-based Mac microphone companion for BreathCode's loopback server.
No audio files, credentials, or conversation logs are written by this module.
"""
import argparse
from collections import deque
from dataclasses import dataclass
import io
import json
import math
from pathlib import Path
import queue
import re
import threading
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen
import wave

RATE = 16000
FRAME_MS = 30
FRAME_SAMPLES = RATE * FRAME_MS // 1000
FRAME_BYTES = FRAME_SAMPLES * 2
ACTIVE = {'ready', 'receiving', 'confirm'}
STOP = {'breathtalk stop listening', 'breath talk stop listening'}


def normalized(text):
    return ' '.join(re.findall(r'\w+', text.casefold()))


def is_stop(text):
    return normalized(text) in STOP


def is_open(state):
    return state.get('phase') in ACTIVE


class TurnDetector:
    """Accept 30 ms PCM frames with a local VAD decision. Reject brief noise and long unfinished turns."""
    def __init__(self, *, silence_frames=50, min_voiced=10, max_frames=1000):
        self.silence_frames = silence_frames
        self.min_voiced = min_voiced
        self.max_frames = max_frames
        self.pre = deque(maxlen=10)
        self.frames = None
        self.voiced = self.quiet = 0
        self.discarding = False

    def push(self, frame, speech):
        if len(frame) != FRAME_BYTES:
            raise ValueError('expected a 30 ms PCM frame')
        if self.discarding:
            self.quiet = 0 if speech else self.quiet + 1
            if self.quiet >= self.silence_frames:
                self.discarding = False
                self.quiet = 0
            return None
        if self.frames is None:
            self.pre.append((frame, speech))
            if sum(flag for _, flag in list(self.pre)[-5:]) < 3:
                return None
            self.frames = [chunk for chunk, _ in self.pre]
            self.voiced = sum(flag for _, flag in self.pre)
            self.quiet = 0
            self.pre.clear()
        else:
            self.frames.append(frame)
            self.voiced += int(speech)
            self.quiet = 0 if speech else self.quiet + 1
        if self.quiet >= self.silence_frames:
            result = b''.join(self.frames) if self.voiced >= self.min_voiced else None
            self.frames = None
            self.voiced = self.quiet = 0
            return result
        if len(self.frames) >= self.max_frames:
            self.frames = None
            self.voiced = self.quiet = 0
            self.discarding = True
        return None


def wav_buffer(pcm):
    result = io.BytesIO()
    with wave.open(result, 'wb') as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(pcm)
    result.seek(0)
    return result


class ReplyServer:
    def __init__(self, port=8765):
        self.url = f'http://127.0.0.1:{port}'

    def state(self):
        with urlopen(self.url + '/state', timeout=2) as response:
            return json.load(response)

    def suggest(self, text):
        request = Request(self.url + '/suggest', data=json.dumps({'transcript': text}).encode(),
                          headers={'Content-Type': 'application/json'})
        try:
            with urlopen(request, timeout=30) as response:
                return json.load(response)
        except HTTPError as error:
            if error.code == 409:
                return None  # another menu won the race; never replace or retry it
            raise


def capture_turn(deadline, pause, *, clock=time.monotonic):
    """Open one continuous local stream while listening; close it on any pause or exit."""
    import sounddevice as sd
    import webrtcvad
    vad = webrtcvad.Vad(2)
    detector = TurnDetector()
    frames = queue.Queue(maxsize=128)
    failed = threading.Event()

    def callback(indata, frame_count, timing, status):
        if status or frame_count != FRAME_SAMPLES:
            failed.set()
            return
        try:
            frames.put_nowait(bytes(indata))
        except queue.Full:
            failed.set()

    with sd.RawInputStream(samplerate=RATE, channels=1, dtype='int16',
                           blocksize=FRAME_SAMPLES, callback=callback):
        next_poll = clock()
        while clock() < deadline:
            if failed.is_set():
                raise RuntimeError('microphone dropped audio; stop rather than use an incomplete turn')
            if clock() >= next_poll:
                if pause():
                    return 'paused', None
                next_poll = clock() + .5
            try:
                frame = frames.get(timeout=.1)
            except queue.Empty:
                continue
            completed = detector.push(frame, vad.is_speech(frame, RATE))
            if completed is not None:
                if failed.is_set():
                    raise RuntimeError('microphone dropped audio')
                if clock() >= deadline:
                    break
                return 'turn', completed
    return 'deadline', None


@dataclass(frozen=True)
class Limits:
    idle: float = 300
    session: float = 1800
    cooldown: float = 8

    def __post_init__(self):
        if not all(math.isfinite(v) and v > 0 for v in (self.idle, self.session, self.cooldown)):
            raise ValueError('all time limits must be finite and positive')


class ConversationListener:
    def __init__(self, server, transcribe, *, capture=capture_turn, limits=Limits(),
                 clock=time.monotonic, sleep=time.sleep, notice=print):
        self.server, self.transcribe, self.capture = server, transcribe, capture
        self.limits, self.clock, self.sleep, self.notice = limits, clock, sleep, notice

    def run(self):
        end = self.clock() + self.limits.session
        idle = self.clock() + self.limits.idle
        waiting = False
        echo = ''
        while self.clock() < end:
            state = self.server.state()
            if is_open(state):
                if not waiting:
                    self.notice('PAUSED: reply menu active; microphone closed')
                waiting = True
                self.sleep(min(.5, max(0, end - self.clock())))
                continue
            if waiting:
                waiting = False
                if state.get('phase') == 'completed':
                    echo = normalized(state.get('candidate') or '')
                    self.notice('PAUSED: allowing speech playback to finish')
                    self.sleep(min(self.limits.cooldown, max(0, end - self.clock())))
                idle = self.clock() + self.limits.idle
                continue  # recheck the server before opening the microphone
            if self.clock() >= idle:
                return 'idle timeout'
            if self.clock() >= end:
                break
            self.notice('LISTENING: say "BreathTalk stop listening" or press Ctrl+C')
            reason, pcm = self.capture(min(end, idle), lambda: is_open(self.server.state()))
            if reason == 'paused':
                waiting = True
                continue
            if reason == 'deadline':
                return 'session limit' if self.clock() >= end else 'idle timeout'
            if reason != 'turn' or not pcm:
                raise RuntimeError('invalid capture result')
            if self.clock() >= end:
                break
            if is_open(self.server.state()):
                waiting = True
                continue  # discard a turn if a manual menu appeared during capture
            self.notice('PROCESSING: microphone closed')
            text = self.transcribe(wav_buffer(pcm)).strip()
            if self.clock() >= end:
                break
            if is_stop(text):
                return 'spoken stop command'
            if not normalized(text) or (echo and normalized(text) == echo):
                continue
            echo = ''
            if is_open(self.server.state()):
                waiting = True
                continue
            # Do not call /listen: it would block the existing single-threaded server on microphone input.
            # /suggest still performs its existing bounded cloud generation while no menu is active.
            menu = self.server.suggest(text)
            waiting = True  # success or 409: wait/recheck rather than queue stale replies
            if menu is not None:
                self.notice('REPLY READY: microphone paused until the menu ends')
            idle = self.clock() + self.limits.idle
        return 'session limit'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--port', type=int, default=8765)
    parser.add_argument('--idle-seconds', type=float, default=300)
    parser.add_argument('--session-seconds', type=float, default=1800)
    parser.add_argument('--cooldown-seconds', type=float, default=8)
    args = parser.parse_args()
    try:
        limits = Limits(args.idle_seconds, args.session_seconds, args.cooldown_seconds)
        if not 1 <= args.port <= 65535:
            raise ValueError('invalid port')
    except ValueError as error:
        parser.error(str(error))
    print('Opt-in continuous listening: completed turns are sent to OpenAI for transcription and AI replies.')
    print('Use consenting demo participants only. No patient data. Microphone closes while a reply is active.')
    if input('Everyone consents to listening and cloud processing? [y/N] ').strip().lower() != 'y':
        return
    try:
        from dotenv import load_dotenv
        from openai import OpenAI
        load_dotenv(Path(__file__).resolve().parent.parent / '.env')
        client = OpenAI(timeout=15, max_retries=0)
        def transcribe(audio):
            # Same WAV format and transcription model as Ryan's speech_response.py.
            return client.audio.transcriptions.create(model='gpt-4o-mini-transcribe',
                file=('conversation.wav', audio, 'audio/wav')).text
        reason = ConversationListener(ReplyServer(args.port), transcribe, limits=limits).run()
        print('STOPPED:', reason)
    except KeyboardInterrupt:
        print('\nSTOPPED: manual stop')
    except Exception as error:
        print('STOPPED: microphone, server, or cloud unavailable (' + type(error).__name__ + ')')
        raise SystemExit(1) from None


if __name__ == '__main__':
    main()
