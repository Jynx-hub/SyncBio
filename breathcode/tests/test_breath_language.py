import unittest
import itertools
from breath_language import CODES, Phase, ResponseSelector, encode_responses
from reply_assist_v1 import offline_replies

class SelectorTests(unittest.TestCase):
    def setUp(self):
        self.s = ResponseSelector(menu_timeout=90, symbol_timeout=20, confirmation_timeout=20)
        self.menu = self.s.open_menu(['Water', 'Juice', 'Neither', 'Something else'], now=0).menu_id
        self.counter = itertools.count()

    def feed(self, symbol, now, **kwargs):
        kwargs.setdefault('menu_id', self.menu)
        kwargs.setdefault('event_id', str(next(self.counter)))
        return self.s.feed(symbol, now=now, **kwargs)

    def test_all_four_codes_select_exact_response(self):
        for code, text in zip(CODES, ['Water', 'Juice', 'Neither', 'Something else']):
            with self.subTest(code=code):
                s = ResponseSelector()
                mid = s.open_menu(['Water','Juice','Neither','Something else'], now=0).menu_id
                first = s.feed(code[0], menu_id=mid, event_id='a', now=1)
                self.assertIsNone(first.selected)
                preview = s.feed(code[1], menu_id=mid, event_id='b', now=2)
                self.assertEqual(preview.candidate, text)
                self.assertIsNone(preview.selected)
                final = s.feed('.', menu_id=mid, event_id='c', now=3)
                self.assertEqual(final.selected, text)
                self.assertEqual(final.phase, Phase.COMPLETED)

    def test_cancel_confirmation_and_retry(self):
        self.feed('.',1); self.feed('.',2)
        self.assertEqual(self.feed('-',3).event,'rejected')
        self.feed('.',4); self.feed('-',5)
        self.assertEqual(self.feed('.',6).selected,'Juice')

    def test_uncertain_symbol_clears_partial(self):
        self.feed('.',1)
        self.assertEqual(self.feed('-',2, uncertain=True).event,'uncertain_input')
        self.assertEqual(self.s.pattern,'')
        self.assertEqual(self.s.phase,Phase.READY)

    def test_uncertain_confirmation_does_not_speak(self):
        self.feed('.',1); self.feed('.',2)
        r = self.feed('.',3, uncertain=True)
        self.assertIsNone(r.selected)
        self.assertIsNone(r.candidate)

    def test_bad_quality_clears_candidate(self):
        self.feed('.',1); self.feed('.',2)
        self.assertEqual(self.feed('.',3,signal_ok=False).event,'poor_signal')
        self.assertEqual(self.s.phase, Phase.READY)

    def test_duplicate_event_not_a_second_breath(self):
        self.feed('.',1,event_id='same')
        self.assertEqual(self.feed('.',2,event_id='same').event,'duplicate_event')
        self.assertEqual(self.s.pattern,'.')

    def test_confirm_cannot_be_replayed(self):
        self.feed('.',1); self.feed('.',2)
        self.assertEqual(self.feed('.',3,event_id='confirm').selected,'Water')
        self.assertIsNone(self.feed('.',4,event_id='confirm').selected)
        self.assertIsNone(self.feed('.',5).selected)

    def test_stale_menu_does_not_modify_state(self):
        self.assertEqual(self.feed('.',1,menu_id='old').event,'stale_menu')
        self.assertEqual(self.s.phase,Phase.READY)

    def test_menu_freezes_until_finished(self):
        self.feed('.',1)
        with self.assertRaises(RuntimeError):
            self.s.open_menu(['New text'],now=2)
        self.assertEqual(self.feed('.',3).candidate,'Water')

    def test_partial_expiry_rejects_late_symbol(self):
        self.feed('.',1)
        self.assertEqual(self.feed('-',21).event,'selection_expired')
        self.assertEqual(self.s.pattern,'')

    def test_confirmation_expiry(self):
        self.feed('.',1); self.feed('.',2)
        self.assertEqual(self.feed('.',22).event,'selection_expired')
        self.assertIsNone(self.s.candidate)

    def test_whole_menu_expiry(self):
        self.assertEqual(self.feed('.',90).event,'menu_expired')
        self.assertEqual(self.s.phase,Phase.EXPIRED)
        self.assertIsNone(self.feed('.',91).selected)

    def test_cancel_and_new_menu(self):
        self.feed('.',1)
        self.s.cancel(menu_id=self.menu,now=2)
        new = self.s.open_menu(['No'],now=3)
        self.assertNotEqual(new.menu_id,self.menu)
        self.assertEqual(self.feed('.',4).event,'stale_menu')

    def test_unassigned_code(self):
        self.s.cancel(menu_id=self.menu,now=1)
        self.menu = self.s.open_menu(['One'],now=2).menu_id
        self.feed('-',3)
        self.assertEqual(self.feed('-',4).event,'unassigned_code')

    def test_invalid_symbol(self):
        with self.assertRaises(ValueError):
            self.feed('x',1)

    def test_nonmonotonic_timestamp(self):
        self.feed('.',3)
        with self.assertRaises(ValueError):
            self.feed('-',2)

    def test_quality_flags_must_be_boolean(self):
        with self.assertRaises(ValueError):
            self.feed('.',1,signal_ok='false')

    def test_deduplication_and_max_four(self):
        actual = encode_responses(['  Yes.  ','yes',' ', 'No','Water','Juice','Other'])
        self.assertEqual([x.text for x in actual],['Yes.','No','Water','Juice'])
        self.assertEqual(tuple(x.code for x in actual),CODES)

    def test_invalid_responses(self):
        for data in [[],[' '], 'water', [3]]:
            with self.subTest(data=data), self.assertRaises(ValueError):
                encode_responses(data)

    def test_offline_choice_question(self):
        self.assertEqual(offline_replies('Would you like water or juice?')[:2], ['Water, please.','Juice, please.'])

if __name__ == '__main__':
    unittest.main()
