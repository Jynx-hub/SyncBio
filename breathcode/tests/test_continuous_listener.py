import io
import unittest
import wave
from continuous_listener import (TurnDetector, FRAME_BYTES, RATE, wav_buffer, is_stop,
                                  ConversationListener, Limits, ReplyServer)
from unittest.mock import patch
from urllib.error import HTTPError

FRAME = b'\x00' * FRAME_BYTES


class DetectorTests(unittest.TestCase):
    def test_speech_then_silence(self):
        detector = TurnDetector()
        for flag in [False]*5 + [True]*15 + [False]*49:
            self.assertIsNone(detector.push(FRAME, flag))
        audio = detector.push(FRAME, False)
        self.assertTrue(audio)
        with wave.open(wav_buffer(audio), 'rb') as source:
            self.assertEqual((source.getframerate(), source.getnchannels(), source.getsampwidth()), (RATE, 1, 2))
            self.assertEqual(source.getnframes()*2, len(audio))
    def test_noise_is_not_turn(self):
        detector = TurnDetector()
        for flag in [False]*5 + [True]*3 + [False]*60:
            self.assertIsNone(detector.push(FRAME, flag))
    def test_overlong_turn_discarded_until_silence(self):
        detector = TurnDetector(max_frames=20, min_voiced=5, silence_frames=5)
        for flag in [True]*35 + [False]*5:
            self.assertIsNone(detector.push(FRAME, flag))
        for flag in [True]*8 + [False]*4:
            self.assertIsNone(detector.push(FRAME, flag))
        self.assertIsNotNone(detector.push(FRAME, False))
    def test_stop_phrase_exact(self):
        self.assertTrue(is_stop('Breath Talk, stop listening!'))
        self.assertFalse(is_stop('Please do not say BreathTalk stop listening.'))
        self.assertFalse(is_stop('Goodbye'))
    def test_invalid_limits(self):
        with self.assertRaises(ValueError):
            Limits(idle=0)


class FakeClock:
    def __init__(self): self.now = 0
    def __call__(self): return self.now
    def sleep(self, dt): self.now += dt


class Server:
    def __init__(self):
        self.phase = 'inactive'
        self.suggestions = []
        self.candidate = None
    def state(self): return {'phase': self.phase, 'candidate': self.candidate}
    def suggest(self, text):
        self.suggestions.append(text)
        self.phase = 'ready'
        return {'menu_id':'example'}


class SessionTests(unittest.TestCase):
    def test_multiple_turns_pause_resume_echo_stop(self):
        clock, server = FakeClock(), Server()
        turns = iter(['Water or juice?', 'Water, please.', 'Are you comfortable?', 'BreathTalk stop listening'])
        captures, messages = [], []
        def capture(deadline, pause):
            self.assertFalse(pause())
            captures.append(clock())
            clock.sleep(.1)
            return 'turn', FRAME
        def sleep(dt):
            clock.sleep(dt)
            if server.phase == 'ready':
                server.phase = 'completed'
                server.candidate = 'Water, please.' if len(server.suggestions)==1 else 'Yes.'
        session = ConversationListener(server, lambda _: next(turns), capture=capture,
            clock=clock, sleep=sleep, notice=messages.append, limits=Limits(cooldown=8))
        self.assertEqual(session.run(), 'spoken stop command')
        self.assertEqual(server.suggestions, ['Water or juice?', 'Are you comfortable?'])
        self.assertGreaterEqual(captures[1]-captures[0], 8)
        self.assertGreaterEqual(captures[3]-captures[2], 8)
    def test_idle_timeout(self):
        clock, server = FakeClock(), Server()
        def capture(deadline, pause):
            clock.now = deadline
            return 'deadline', None
        listener = ConversationListener(server, lambda _: self.fail('must not transcribe'), capture=capture,
            clock=clock, sleep=clock.sleep, notice=lambda _: None, limits=Limits(idle=5))
        self.assertEqual(listener.run(), 'idle timeout')
    def test_session_limit_even_while_menu_active(self):
        clock, server = FakeClock(), Server()
        server.phase = 'ready'
        listener = ConversationListener(server, lambda _: self.fail(), capture=lambda *_: self.fail(),
            clock=clock, sleep=clock.sleep, notice=lambda _: None, limits=Limits(session=2))
        self.assertEqual(listener.run(), 'session limit')
        self.assertEqual(server.phase, 'ready')
    def test_manual_menu_appears_during_capture(self):
        clock, server = FakeClock(), Server()
        calls = []
        def capture(deadline, pause):
            calls.append(1)
            if len(calls)==1:
                server.phase = 'ready'
                self.assertTrue(pause())
                return 'paused', None
            return 'turn', FRAME
        def sleep(dt):
            clock.sleep(dt)
            server.phase = 'cancelled'
        listener = ConversationListener(server, lambda _: 'BreathTalk stop listening', capture=capture,
            clock=clock, sleep=sleep, notice=lambda _: None)
        self.assertEqual(listener.run(), 'spoken stop command')
        self.assertFalse(server.suggestions)
    def test_deadline_during_transcription_does_not_submit(self):
        clock, server = FakeClock(), Server()
        def transcribe(_):
            clock.sleep(10)
            return 'Hello'
        listener = ConversationListener(server, transcribe, capture=lambda *_: ('turn', FRAME),
            clock=clock, sleep=clock.sleep, notice=lambda _: None, limits=Limits(session=2))
        self.assertEqual(listener.run(), 'session limit')
        self.assertFalse(server.suggestions)
    def test_409_not_retried(self):
        with patch('continuous_listener.urlopen', side_effect=HTTPError('url', 409, 'busy', {}, io.BytesIO())) as call:
            self.assertIsNone(ReplyServer().suggest('Hello'))
            self.assertEqual(call.call_count, 1)


if __name__ == '__main__':
    unittest.main()
