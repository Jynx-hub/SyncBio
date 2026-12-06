from collections import deque
import json
from http.server import HTTPServer
import threading
import unittest
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from breath_language import ResponseSelector
from breath_language_server import make_handler
from ryan_adapter import RyanAdapter


class RyanIntegrationTests(unittest.TestCase):
    def setUp(self):
        self.history = deque(maxlen=10)
        self.calls = []
        def predict():
            self.calls.append('predict')
            return ['Yes.', 'No.', 'Water, please.', 'Juice, please.', 'Neither.', 'Later.', 'Extra.']
        self.ryan = RyanAdapter(namespace={'history': self.history, 'predict_responses': predict,
            'record_audio': lambda: b'fake audio', 'transcribe_audio': lambda audio: 'Water or juice?'})
        self.server = HTTPServer(('127.0.0.1', 0), make_handler(ResponseSelector(), self.ryan))
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.url = f'http://127.0.0.1:{self.server.server_port}'

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()

    def post(self, path, body):
        req = Request(self.url+path, data=json.dumps(body).encode(), headers={'Content-Type':'application/json'})
        with urlopen(req, timeout=2) as response:
            return json.load(response)

    def test_live_suggestions_and_confirm(self):
        menu = self.post('/suggest', {'transcript': 'Water or juice?'})
        self.assertEqual([x['text'] for x in menu['responses']], ['Water, please.', 'Juice, please.', 'Neither.', 'Later.'])
        self.assertEqual(self.calls, ['predict'])
        for i, symbol in enumerate('.-.'):
            result = self.post('/symbol', {'menu_id':menu['menu_id'], 'event_id':str(i), 'symbol':symbol, 'uncertain':False, 'signal_ok':True})
            if i<2:
                self.assertIsNone(result['selected'])
                self.assertEqual(len(self.history),1)
        self.assertEqual(result['selected'], 'Juice, please.')
        self.assertEqual(list(self.history), ['Other speaker: Water or juice?', 'User: Juice, please.'])
        result = self.post('/symbol', {'menu_id':menu['menu_id'], 'event_id':'2', 'symbol':'.', 'uncertain':False, 'signal_ok':True})
        self.assertIsNone(result['selected'])
        self.assertEqual(len(self.history),2)

    def test_state_carries_the_transcript_of_an_ai_menu(self):
        menu = self.post('/suggest', {'transcript': 'Water or juice?'})
        with urlopen(self.url+'/state', timeout=2) as response:
            state = json.load(response)
        self.assertEqual(state['menu_id'], menu['menu_id'])
        self.assertEqual(state['transcript'], 'Water or juice?')

    def test_binary_question_preserves_yes_no(self):
        menu = self.post('/suggest', {'transcript':'Are you thirsty?'})
        self.assertEqual([x['text'] for x in menu['responses'][:2]], ['Yes.', 'No.'])

    def test_active_menu_blocks_new_cloud_call(self):
        self.post('/suggest', {'transcript':'Water or juice?'})
        with self.assertRaises(HTTPError) as exc:
            self.post('/suggest', {'transcript':'Another question?'})
        self.assertEqual(exc.exception.code,409)
        self.assertEqual(self.calls,['predict'])

    def test_mock_microphone(self):
        menu = self.post('/listen', {})
        self.assertEqual(menu['responses'][0]['text'],'Water, please.')
        self.assertEqual(self.history[0],'Other speaker: Water or juice?')

    def test_no_unconfirmed_history(self):
        menu=self.post('/suggest', {'transcript':'Water or juice?'})
        for i, symbol in enumerate('..-'):
            self.post('/symbol', {'menu_id':menu['menu_id'], 'event_id':str(i), 'symbol':symbol, 'uncertain':False, 'signal_ok':True})
        self.assertEqual(len(self.history),1)
        self.post('/cancel', {'menu_id':menu['menu_id']})
        self.assertEqual(len(self.history),1)

    def test_cloud_failure_does_not_open_menu(self):
        def fail():
            raise RuntimeError('fake network failure')
        self.ryan.namespace['predict_responses'] = fail
        with self.assertRaises(HTTPError) as exc:
            self.post('/suggest', {'transcript':'Water or juice?'})
        self.assertEqual(exc.exception.code,502)
        with urlopen(self.url+'/state', timeout=2) as response:
            self.assertEqual(json.load(response)['phase'],'inactive')

    def test_ai_menu_reports_its_source(self):
        menu = self.post('/suggest', {'transcript': 'Water or juice?'})
        self.assertEqual(menu['source'], 'ai')

    def test_offered_options_take_the_quickest_codes(self):
        self.ryan.namespace['predict_responses'] = lambda: ['Yes.', 'No.', 'Neither.', 'Juice, please.', 'Water, please.']
        menu = self.post('/suggest', {'transcript': 'Would you like water or juice?'})
        self.assertEqual([(x['code'], x['text']) for x in menu['responses'][:2]], [('..', 'Water, please.'), ('.-', 'Juice, please.')])


class OptimizerOrderTests(unittest.TestCase):
    """Mocked OpenAI client: no network. The optimizer returns at most four, most relevant first."""
    def test_best_first_and_capped(self):
        import json as _json
        from types import SimpleNamespace as NS
        from semantic_diversity import SemanticReplyOptimizer
        candidates = [
            {'text': 'Later, thanks.', 'intent': 'later', 'polarity': 'neutral', 'relevance': .6, 'generality': .5, 'grounded': True},
            {'text': 'Juice, please.', 'intent': 'juice', 'polarity': 'positive', 'relevance': .95, 'generality': .9, 'grounded': True},
            {'text': 'Water, please.', 'intent': 'water', 'polarity': 'positive', 'relevance': .9, 'generality': .9, 'grounded': True},
            {'text': 'Neither.', 'intent': 'neither', 'polarity': 'negative', 'relevance': .7, 'generality': .8, 'grounded': True},
            {'text': 'Something warm.', 'intent': 'warm', 'polarity': 'neutral', 'relevance': .55, 'generality': .4, 'grounded': True},
        ]
        class Client:
            def with_options(self, **_):
                return self
            @property
            def chat(self):
                content = _json.dumps({'question_type': 'alternatives', 'candidates': candidates})
                return NS(completions=NS(create=lambda **_: NS(choices=[NS(message=NS(content=content))])))
            @property
            def embeddings(self):
                def create(input, **_):
                    return NS(data=[NS(index=i, embedding=[1.0 if j == i else 0.0 for j in range(len(input))]) for i in range(len(input))])
                return NS(create=create)
        replies = SemanticReplyOptimizer(Client()).suggest(['Other speaker: Water or juice?'])
        self.assertLessEqual(len(replies), 4)
        self.assertEqual(replies[0], 'Juice, please.')

if __name__ == '__main__':
    unittest.main()
