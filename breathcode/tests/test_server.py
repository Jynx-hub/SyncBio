import json
import threading
import unittest
from http.server import HTTPServer
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from breath_language import ResponseSelector
from breath_language_server import make_handler

class ServerTests(unittest.TestCase):
    def setUp(self):
        self.server=HTTPServer(('127.0.0.1',0),make_handler(ResponseSelector()))
        self.thread=threading.Thread(target=self.server.serve_forever,daemon=True)
        self.thread.start()
        self.url=f'http://127.0.0.1:{self.server.server_port}'

    def tearDown(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()

    def post(self,path,body):
        req=Request(self.url+path,data=json.dumps(body).encode(),headers={'Content-Type':'application/json'})
        with urlopen(req,timeout=2) as r:
            return json.load(r)

    def test_full_json_roundtrip(self):
        menu=self.post('/menu',{'responses':['Water','Juice','Neither','Later']})
        mid=menu['menu_id']
        for index,symbol in enumerate('.-.'):
            result=self.post('/symbol',{'menu_id':mid,'event_id':str(index),'symbol':symbol,'uncertain':False,'signal_ok':True})
            if index<2:
                self.assertIsNone(result['selected'])
        self.assertEqual(result['selected'],'Juice')
        with urlopen(self.url+'/state',timeout=2) as response:
            state=json.load(response)
        self.assertEqual(state['phase'],'completed')
        self.assertIsNone(state['selected']) # selected is a one-shot event, not repeated on polling
        self.assertNotIn('transcript',state) # a manual menu has no caregiver words

    def test_requires_quality_flags(self):
        menu=self.post('/menu',{'responses':['Water']})
        with self.assertRaises(HTTPError) as err:
            self.post('/symbol',{'menu_id':menu['menu_id'],'event_id':'1','symbol':'.'})
        self.assertEqual(err.exception.code,400)

    def test_active_menu_cannot_be_replaced(self):
        self.post('/menu',{'responses':['Water']})
        with self.assertRaises(HTTPError) as err:
            self.post('/menu',{'responses':['Juice']})
        self.assertEqual(err.exception.code,409)

    def test_offline_suggest_serves_rule_cards_best_first(self):
        menu=self.post('/suggest',{'transcript':'Would you like water or juice?'})
        self.assertEqual(menu['source'],'offline')
        self.assertEqual([r['code'] for r in menu['responses']],['..','.-','-.','--'])
        self.assertEqual([r['text'] for r in menu['responses']][:2],['Water, please.','Juice, please.'])
        with urlopen(self.url+'/state',timeout=2) as response:
            state=json.load(response)
        self.assertEqual(state['transcript'],'Would you like water or juice?')
        self.assertEqual(state['menu_id'],menu['menu_id'])

    def test_offline_suggest_needs_a_transcript(self):
        with self.assertRaises(HTTPError) as err:
            self.post('/suggest',{'transcript':'  '})
        self.assertEqual(err.exception.code,400)

    def test_offline_listen_is_disabled(self):
        with self.assertRaises(HTTPError) as err:
            self.post('/listen',{})
        self.assertEqual(err.exception.code,503)

if __name__=='__main__':
    unittest.main()
