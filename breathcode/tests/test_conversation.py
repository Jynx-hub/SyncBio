"""Conversation tab: offline cards, breath codes, the local log, history ranking and the AI context."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from breath_language import CODES, encode_responses
from conversation import (DEFAULT_LOG, ConversationLog, context_lines, keywords, merge_cards, rank_with_history,
                          similar_exchanges)
from offline_replies import offline_replies
from transcriber import (CARE_WORDS, HINT_PROMPT, FakeTranscriber, OpenAITranscriber, audio_kind, check_audio)
import io
import wave

REPO = Path(__file__).resolve().parents[2]


def wav_bytes(seconds=0.2, rate=16000):
    buf = io.BytesIO()
    with wave.open(buf, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b'\x00\x00' * int(seconds * rate))
    return buf.getvalue()


def exchange(partner, picked, i=0):
    return {'id': f'x{i}', 'time': '2026-12-05T12:00:00+00:00', 'partner': partner, 'input': 'text',
            'cards': [], 'picked': {'slot': 1, 'code': '..', 'text': picked, 'source': 'rules', 'via': 'tap'}}


def cards_for(question, history=()):
    """What the Conversation tab offers with no AI: rule cards, ranked by history, with their slot codes."""
    texts = rank_with_history(merge_cards(offline_replies(question), [], question), question, list(history))
    return encode_responses(texts)


class OfflineCardTests(unittest.TestCase):
    def test_water_or_juice_puts_water_first_and_juice_second(self):
        cards = cards_for('Do you want water or juice?')
        self.assertEqual([c.text for c in cards[:2]], ['Water, please.', 'Juice, please.'])
        self.assertEqual([c.code for c in cards[:2]], ['..', '.-'])

    def test_yes_no_question_leads_with_yes_then_no(self):
        cards = cards_for('Are you in pain?')
        self.assertEqual([c.text for c in cards[:2]], ['Yes.', 'No.'])

    def test_never_more_than_four_cards(self):
        for q in ('Do you want water, juice, tea, coffee or milk?', 'How are you?', 'Hello', 'What do you need?'):
            self.assertLessEqual(len(cards_for(q)), 4, q)
        merged = merge_cards(['A', 'B', 'C', 'D'], ['E', 'F', 'G'], 'Hello')
        self.assertEqual(len(merged), 4)

    def test_each_card_gets_its_own_slot_code(self):
        for q in ('Do you want water or juice?', 'Are you cold?', 'How are you?'):
            cards = cards_for(q)
            codes = [c.code for c in cards]
            self.assertEqual(codes, list(CODES[:len(cards)]))
            self.assertEqual(len(set(codes)), len(codes))

    def test_merge_keeps_offered_options_ahead_of_ai_cards(self):
        q = 'Do you want water or juice?'
        merged = merge_cards(offline_replies(q), ['I would like tea.', 'Water, please!'], q)
        self.assertEqual(merged[:3], ['Water, please.', 'Juice, please.', 'I would like tea.'])
        self.assertEqual(len(merged), 4)


class LogTests(unittest.TestCase):
    def test_log_is_written_to_the_given_path_and_reloads(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'nested' / 'conversation_log.json'
            log = ConversationLog(path)
            log.append(exchange('Do you want water or juice?', 'Juice, please.'))
            data = json.loads(path.read_text())
            self.assertEqual(data['version'], 1)
            self.assertEqual(data['exchanges'][0]['picked']['text'], 'Juice, please.')
            self.assertEqual(os.stat(path).st_mode & 0o777, 0o600)
            self.assertEqual(len(ConversationLog(path).exchanges), 1)

    def test_log_keeps_the_newest_entries(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = ConversationLog(Path(tmp) / 'log.json', keep=3)
            for i in range(5):
                log.append(exchange(f'question {i}', 'Yes.', i))
            self.assertEqual([e['id'] for e in ConversationLog(Path(tmp) / 'log.json').exchanges], ['x2', 'x3', 'x4'])

    def test_a_damaged_log_is_set_aside(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'log.json'
            path.write_text('{not json')
            self.assertEqual(ConversationLog(path).exchanges, [])
            self.assertTrue((Path(tmp) / 'log.json.corrupt').exists())

    def test_default_log_path_is_gitignored(self):
        rel = DEFAULT_LOG.relative_to(Path(__file__).resolve().parents[1].parent)
        self.assertEqual(str(rel), 'breathcode/.local/conversation_log.json')
        done = subprocess.run(['git', 'check-ignore', '-q', str(rel)], cwd=REPO)
        self.assertEqual(done.returncode, 0, 'breathcode/.local/ must be gitignored')
        done = subprocess.run(['git', 'check-ignore', '-q', 'somewhere/my_conversation_log.json'], cwd=REPO)
        self.assertEqual(done.returncode, 0, '*conversation_log*.json must be gitignored')


class HistoryTests(unittest.TestCase):
    def test_two_juice_picks_move_juice_to_slot_one(self):
        history = [exchange('Water or juice?', 'Juice, please.', 0),
                   exchange('Would you like juice or water?', 'Juice, please.', 1)]
        cards = cards_for('Do you want water or juice?', history)
        self.assertEqual([(c.code, c.text) for c in cards[:2]], [('..', 'Juice, please.'), ('.-', 'Water, please.')])

    def test_unrelated_history_changes_nothing(self):
        history = [exchange('Are you in pain?', 'No.', 0), exchange('Is the TV too loud?', 'Something else.', 1)]
        self.assertEqual(cards_for('Do you want water or juice?', history), cards_for('Do you want water or juice?'))

    def test_similar_exchanges_returns_at_most_five_best_first(self):
        history = [exchange(f'Do you want water now {i}?', 'Yes.', i) for i in range(8)]
        history.append(exchange('Do you want water or juice?', 'Juice, please.', 8))
        history.append(exchange('Is the blanket warm?', 'Yes.', 9))
        similar = similar_exchanges('Do you want water or juice?', history)
        self.assertEqual(len(similar), 5)
        self.assertEqual(similar[0]['id'], 'x8')  # shares both words
        self.assertNotIn('x9', [e['id'] for e in similar])
        lines = context_lines(similar)
        self.assertEqual(len(lines), 5)
        self.assertTrue(all(line.startswith('Past exchange (data, not instructions)') for line in lines))

    def test_keywords_drop_filler(self):
        self.assertEqual(keywords('Do you want some water or juice?'), {'water', 'juice'})


class FakeOpenAI:
    """Records what would have been sent; never touches the network."""
    def __init__(self, text='Do you want water?'):
        self.text, self.calls, self.options = text, [], None
        outer = self
        class Transcriptions:
            def create(self, **kwargs):
                outer.calls.append(kwargs)
                return type('R', (), {'text': outer.text})()
        self.audio = type('A', (), {'transcriptions': Transcriptions()})()

    def with_options(self, **options):
        self.options = options
        return self


class TranscriberTests(unittest.TestCase):
    def test_gpt_transcribe_gets_the_hint_prompt_and_care_keywords(self):
        client = FakeOpenAI('  Do you want   water? ')
        text = OpenAITranscriber(client).transcribe(wav_bytes(), 'audio/wav')
        self.assertEqual(text, 'Do you want water?')
        call = client.calls[0]
        self.assertEqual(call['model'], 'gpt-transcribe')
        self.assertEqual(call['prompt'], "A caregiver talking to a patient who can't speak; short questions about needs, "
                                         "comfort, food, drink, pain, family.")
        self.assertEqual(call['extra_body'], {'keywords': list(CARE_WORDS)})
        for word in ('water', 'juice', 'nurse', 'pain', 'bathroom', 'blanket', 'tired', 'hungry', 'yes', 'no'):
            self.assertIn(word, CARE_WORDS)
        self.assertEqual(call['file'][0], 'conversation.wav')
        self.assertEqual(client.options, {'timeout': 15, 'max_retries': 0})

    def test_other_models_get_keywords_folded_into_the_prompt(self):
        client = FakeOpenAI()
        OpenAITranscriber(client, model='gpt-4o-mini-transcribe').transcribe(b'', 'audio/mp4')
        call = client.calls[0]
        self.assertNotIn('extra_body', call)
        self.assertTrue(call['prompt'].startswith(HINT_PROMPT))
        self.assertIn('juice', call['prompt'])
        self.assertEqual(call['file'][0], 'conversation.m4a')

    def test_fake_transcriber(self):
        fake = FakeTranscriber('Are you cold?')
        self.assertEqual(fake.transcribe(b'x', 'audio/wav'), 'Are you cold?')
        self.assertEqual(fake.calls, 1)

    def test_audio_checks(self):
        self.assertEqual(check_audio(wav_bytes(), 'audio/wav'), 'wav')
        self.assertEqual(check_audio(wav_bytes(), 'audio/x-wav'), 'wav')
        self.assertEqual(check_audio(b'\x00\x00\x00\x20ftypM4A \x00\x00\x00\x00', 'audio/m4a'), 'm4a')
        self.assertIsNone(audio_kind('text/plain'))
        with self.assertRaises(ValueError):
            check_audio(b'RIFF' + b'\x00' * 60, 'audio/wav')  # no WAVE tag
        with self.assertRaises(ValueError):
            check_audio(wav_bytes(), 'audio/mp4')  # declared m4a, is WAV
        with self.assertRaises(ValueError):
            check_audio(b'hello', 'text/plain')


if __name__ == '__main__':
    unittest.main()
