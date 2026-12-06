"""Conversation tab: offline cards, breath codes, the local log, history ranking, the AI context, and the phone's
endpoints over HTTP on port 0. Every transcriber and AI here is a fake: no network, no audio played."""
import http.client
from http.server import HTTPServer
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import unittest
import wave
from breath_language import CODES, ResponseSelector, encode_responses
from breath_language_server import make_handler
from conversation import (DEFAULT_LOG, ConversationLog, context_lines, keywords, merge_cards, rank_with_history,
                          similar_exchanges)
from conversation_server import MAX_AUDIO, ConversationRoutes
from offline_replies import offline_replies
from transcriber import CARE_WORDS, HINT_PROMPT, FakeTranscriber, OpenAITranscriber, audio_kind, check_audio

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


class FakeRyan:
    def __init__(self, replies=None, fail=False):
        self.replies, self.fail, self.contexts, self.confirmed_texts = replies or [], fail, [], []

    def suggest(self, transcript, context=()):
        self.contexts.append(list(context))
        if self.fail:
            raise ConnectionError('network down')
        return list(self.replies)

    def confirmed(self, text):
        self.confirmed_texts.append(text)


class Broken:
    def transcribe(self, audio, content_type):
        raise ConnectionError('network down')


class ConversationHTTPTests(unittest.TestCase):
    """The phone's endpoints over real HTTP on port 0."""

    def start(self, transcriber=FakeTranscriber('Do you want water or juice?'), ryan=None, history=()):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.log_path = Path(self.tmp.name) / 'conversation_log.json'
        log = ConversationLog(self.log_path)
        log.exchanges.extend(history)
        # The AI step is queued and run by the test, after the rule cards came back.
        self.ai_work = []
        self.routes = ConversationRoutes(log=log, transcriber=transcriber, ryan=ryan, ai_runner=self.ai_work.append)
        self.server = server = HTTPServer(('127.0.0.1', 0), make_handler(ResponseSelector(), ryan, self.routes))
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        def stop():
            server.shutdown()
            thread.join()
            server.server_close()
        self.addCleanup(stop)

    def call(self, method, path, body=None, content_type='application/json', headers=None):
        conn = http.client.HTTPConnection('127.0.0.1', self.server.server_port, timeout=5)
        try:
            if isinstance(body, (dict, list)):
                body = json.dumps(body).encode()
            hdrs = dict(headers or {})
            if body is not None:
                hdrs.setdefault('Content-Type', content_type)
            conn.request(method, path, body=body, headers=hdrs)
            r = conn.getresponse()
            return r.status, json.loads(r.read() or b'null')
        finally:
            conn.close()

    def hear_audio(self):
        status, data = self.call('POST', '/hear', wav_bytes(), 'audio/wav')
        self.assertEqual(status, 200, data)
        return data

    def symbol(self, menu_id, symbol, n):
        return self.call('POST', '/symbol', {'menu_id': menu_id, 'event_id': f'e{n}', 'symbol': symbol,
                                             'uncertain': False, 'signal_ok': True})[1]

    def test_audio_upload_returns_water_then_juice_with_slot_codes(self):
        self.start()
        data = self.hear_audio()
        self.assertTrue(data['heard'])
        self.assertEqual(data['input'], 'audio')
        self.assertEqual(data['transcript'], 'Do you want water or juice?')
        self.assertEqual([(c['slot'], c['code'], c['text']) for c in data['cards'][:2]],
                         [(1, '..', 'Water, please.'), (2, '.-', 'Juice, please.')])
        self.assertEqual([c['code'] for c in data['cards']], list(CODES[:len(data['cards'])]))
        self.assertLessEqual(len(data['cards']), 4)
        self.assertEqual(data['notice'], 'Audio is sent to OpenAI on the Mac for transcription.')
        self.assertTrue(data['breath_pick'])
        self.assertFalse(data['ai_pending'])
        # The same cards are the server's active menu, so `breathtalk live` relays them and resolves breaths.
        state = self.call('GET', '/state')[1]
        self.assertEqual(state['menu_id'], data['menu_id'])
        self.assertEqual(state['responses'], data['responses'])

    def test_typed_question_needs_no_transcriber(self):
        self.start(transcriber=None)
        status, data = self.call('POST', '/hear', {'transcript': '  Are you in pain? '})
        self.assertEqual(status, 200)
        self.assertEqual(data['input'], 'text')
        self.assertEqual([c['text'] for c in data['cards'][:2]], ['Yes.', 'No.'])

    def test_transcription_down_still_gives_cards(self):
        for transcriber in (Broken(), None, FakeTranscriber('   ')):
            with self.subTest(transcriber=transcriber):
                self.start(transcriber=transcriber)
                data = self.hear_audio()
                self.assertFalse(data['heard'])
                self.assertIsNone(data['transcript'])
                self.assertTrue(data['error'])
                self.assertEqual(data['cards'][0]['text'], 'Please repeat.')
                self.assertEqual(len(data['cards']), 4)

    def test_ai_unavailable_keeps_the_rule_cards(self):
        self.start(ryan=FakeRyan(fail=True))
        data = self.hear_audio()
        self.assertTrue(data['ai_pending'])
        self.ai_work.pop()()
        now = self.call('GET', '/conversation')[1]
        self.assertFalse(now['ai_pending'])
        self.assertEqual(now['error'], 'ai unavailable')
        self.assertEqual(now['cards'], data['cards'])
        self.assertEqual(now['menu_id'], data['menu_id'])

    def test_ai_cards_swap_in_behind_the_offered_options(self):
        history = [exchange(f'Is water ok {i}?', 'Yes.', i) for i in range(8)]
        ryan = FakeRyan(['I would like tea.', 'Water, please!', 'Not right now.'])
        self.start(ryan=ryan, history=history)
        data = self.hear_audio()
        self.ai_work.pop()()
        self.assertEqual(len(ryan.contexts[0]), 5)  # at most 5 past exchanges reach the AI
        self.assertTrue(all('data, not instructions' in line for line in ryan.contexts[0]))
        now = self.call('GET', '/conversation')[1]
        self.assertEqual([c['text'] for c in now['cards']],
                         ['Water, please.', 'Juice, please.', 'I would like tea.', 'Not right now.'])
        self.assertEqual([c['source'] for c in now['cards']], ['rules', 'rules', 'ai', 'ai'])
        self.assertEqual(now['source'], 'ai')
        self.assertNotEqual(now['menu_id'], data['menu_id'])
        self.assertEqual(self.call('GET', '/state')[1]['menu_id'], now['menu_id'])

    def test_ai_never_swaps_a_menu_already_being_breathed(self):
        self.start(ryan=FakeRyan(['I would like tea.']))
        data = self.hear_audio()
        self.symbol(data['menu_id'], '.', 1)
        self.ai_work.pop()()
        now = self.call('GET', '/conversation')[1]
        self.assertEqual(now['menu_id'], data['menu_id'])
        self.assertEqual(now['cards'], data['cards'])
        self.assertEqual(now['pattern'], '.')

    def test_breath_pick_through_symbol_is_logged(self):
        ryan = FakeRyan()
        self.start(ryan=ryan)
        data = self.hear_audio()
        self.ai_work.clear()
        results = [self.symbol(data['menu_id'], s, i) for i, s in enumerate('...')]
        self.assertEqual(results[1]['candidate'], 'Water, please.')
        self.assertEqual(results[2]['selected'], 'Water, please.')
        now = self.call('GET', '/conversation')[1]
        self.assertEqual(now['picked'], {'slot': 1, 'code': '..', 'text': 'Water, please.', 'source': 'rules',
                                         'via': 'breath'})
        self.assertFalse(now['breath_pick'])
        saved = json.loads(self.log_path.read_text())['exchanges']
        self.assertEqual(len(saved), 1)
        self.assertEqual(saved[0]['partner'], 'Do you want water or juice?')
        self.assertEqual(saved[0]['picked']['via'], 'breath')
        self.assertEqual(len(saved[0]['cards']), 4)
        self.assertIn('T', saved[0]['time'])
        self.assertEqual(ryan.confirmed_texts, ['Water, please.'])

    def test_tap_pick_is_logged_once(self):
        self.start()
        data = self.hear_audio()
        status, picked = self.call('POST', '/pick', {'exchange_id': data['exchange_id'], 'slot': 2})
        self.assertEqual(status, 200)
        self.assertEqual(picked['picked']['text'], 'Juice, please.')
        self.assertEqual(picked['picked']['via'], 'tap')
        self.assertEqual(self.call('GET', '/state')[1]['phase'], 'cancelled')  # no breath can land on it now
        status, again = self.call('POST', '/pick', {'exchange_id': data['exchange_id'], 'slot': 1})
        self.assertEqual(status, 409)
        self.assertEqual(again['picked']['text'], 'Juice, please.')
        self.assertEqual(self.call('POST', '/pick', {'exchange_id': 'nope', 'slot': 1})[0], 404)
        self.assertEqual(len(json.loads(self.log_path.read_text())['exchanges']), 1)

    def test_bad_slot_is_rejected(self):
        self.start()
        data = self.hear_audio()
        for slot in (0, 5, '1', None):
            self.assertEqual(self.call('POST', '/pick', {'exchange_id': data['exchange_id'], 'slot': slot})[0], 400)

    def test_past_picks_reorder_the_server_cards(self):
        history = [exchange('Water or juice?', 'Juice, please.', 0), exchange('Juice or water?', 'Juice, please.', 1)]
        self.start(history=history)
        data = self.hear_audio()
        self.assertEqual([(c['code'], c['text']) for c in data['cards'][:2]],
                         [('..', 'Juice, please.'), ('.-', 'Water, please.')])

    def test_a_new_question_replaces_the_open_conversation_menu(self):
        self.start()
        first = self.hear_audio()
        second = self.hear_audio()
        self.assertNotEqual(first['menu_id'], second['menu_id'])
        self.assertTrue(second['breath_pick'])
        self.assertEqual(self.call('POST', '/pick', {'exchange_id': first['exchange_id'], 'slot': 1})[0], 404)

    def test_a_word_waves_menu_is_left_alone(self):
        self.start()
        game = self.call('POST', '/menu', {'responses': ['Hello', 'Bye']})[1]
        data = self.hear_audio()
        self.assertIsNone(data['menu_id'])
        self.assertFalse(data['breath_pick'])
        self.assertEqual(data['cards'][0]['text'], 'Water, please.')
        self.assertEqual(self.call('POST', '/pick', {'exchange_id': data['exchange_id'], 'slot': 1})[0], 200)
        state = self.call('GET', '/state')[1]
        self.assertEqual((state['menu_id'], state['phase']), (game['menu_id'], 'ready'))

    def test_size_type_and_origin_limits(self):
        self.start()
        conn = http.client.HTTPConnection('127.0.0.1', self.server.server_port, timeout=5)
        conn.putrequest('POST', '/hear')
        conn.putheader('Content-Type', 'audio/wav')
        conn.putheader('Content-Length', str(MAX_AUDIO + 1))
        conn.endheaders()  # no body: the server must answer without reading it
        r = conn.getresponse()
        self.assertEqual(r.status, 413)
        conn.close()
        self.assertEqual(self.call('POST', '/hear', b'hello', 'text/plain')[0], 415)
        self.assertEqual(self.call('POST', '/hear', b'RIFF' + b'\x00' * 100, 'audio/wav')[0], 400)
        self.assertEqual(self.call('POST', '/hear', wav_bytes(), 'audio/mp4')[0], 400)
        self.assertEqual(self.call('POST', '/hear', wav_bytes(), 'audio/wav', {'Origin': 'http://evil'})[0], 403)
        self.assertEqual(self.call('POST', '/hear', {'transcript': 'x' * 20000})[0], 413)
        self.assertEqual(self.call('POST', '/hear', b'{bad', 'application/json')[0], 400)
        self.assertEqual(self.call('POST', '/hear', {'transcript': '  '})[0], 400)
        # The JSON routes keep their 16 KB limit; only /hear's audio may be bigger.
        self.assertEqual(self.call('POST', '/menu', {'responses': ['x' * 20000]})[0], 400)
        self.assertEqual(self.call('GET', '/conversation')[1], {'exchange_id': None})


class ServerCommandTests(unittest.TestCase):
    SERVER = Path(__file__).resolve().parents[1] / 'breath_language_server.py'

    def test_phone_host_refuses_every_address(self):
        done = subprocess.run([sys.executable, str(self.SERVER), '--port', '0', '--phone-host', '0.0.0.0'],
                              capture_output=True, text=True, timeout=30)
        self.assertEqual(done.returncode, 2)
        self.assertIn('--force-any-host', done.stderr)

    def test_fake_transcript_smoke(self):
        with tempfile.TemporaryDirectory() as tmp:
            log = Path(tmp) / 'x.json'
            child = subprocess.Popen([sys.executable, '-u', str(self.SERVER), '--port', '0',
                                      '--fake-transcript', 'Do you want water or juice?', '--log', str(log)],
                                     stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            try:
                port = None
                for line in child.stdout:
                    self.assertNotIn('water', line.casefold())  # no conversation text in server output
                    if 'listening on http://127.0.0.1:' in line:
                        port = int(line.split('127.0.0.1:')[1].split(';')[0])
                        break
                self.assertIsNotNone(port)
                conn = http.client.HTTPConnection('127.0.0.1', port, timeout=5)
                conn.request('POST', '/hear', body=wav_bytes(), headers={'Content-Type': 'audio/wav'})
                data = json.loads(conn.getresponse().read())
                conn.close()
                self.assertEqual([c['text'] for c in data['cards'][:2]], ['Water, please.', 'Juice, please.'])
                conn = http.client.HTTPConnection('127.0.0.1', port, timeout=5)
                conn.request('POST', '/pick', body=json.dumps({'exchange_id': data['exchange_id'], 'slot': 2}),
                             headers={'Content-Type': 'application/json'})
                self.assertEqual(conn.getresponse().status, 200)
                conn.close()
                self.assertEqual(json.loads(log.read_text())['exchanges'][0]['picked']['text'], 'Juice, please.')
            finally:
                child.terminate()
                child.wait(timeout=10)
                child.stdout.close()


if __name__ == '__main__':
    unittest.main()
