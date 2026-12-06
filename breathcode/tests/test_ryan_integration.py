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

if __name__ == '__main__':
    unittest.main()
