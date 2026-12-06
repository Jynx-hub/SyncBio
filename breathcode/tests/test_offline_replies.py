import subprocess
import sys
import unittest
from pathlib import Path
from breath_language import encode_responses
from offline_replies import alternatives, is_yes_no, offline_replies, rank_offered

# Shared with Tests/BreathCoreTests/FewerBreathsTests.swift (HeardQuestion parsing).
FIXTURES = [
    ('Do you want some water?', [], True),
    ('Would you like water or juice?', ['water', 'juice'], False),
    ('Tea or coffee?', ['tea', 'coffee'], False),
    ('Tea, coffee or milk?', ['tea', 'coffee', 'milk'], False),
    ('Are you in pain?', [], True),
    ('How are you feeling?', [], False),
]


class OfflineRepliesTests(unittest.TestCase):
    def test_shared_fixtures(self):
        for question, options, yes_no in FIXTURES:
            with self.subTest(question=question):
                self.assertEqual(alternatives(question), options)
                self.assertEqual(is_yes_no(question), yes_no)

    def test_yes_no(self):
        self.assertEqual(offline_replies('Are you thirsty?'), ['Yes.', 'No.', 'I am not sure.', 'Please repeat.'])

    def test_two_alternatives_in_order_asked(self):
        self.assertEqual(offline_replies('Would you like water or juice?'),
                         ['Water, please.', 'Juice, please.', 'Neither, thank you.', 'Something else.'])

    def test_three_alternatives(self):
        self.assertEqual(offline_replies('Tea, coffee or milk?'),
                         ['Tea, please.', 'Coffee, please.', 'Milk, please.', 'Neither, thank you.'])

    def test_offer_is_not_a_yes_no_question(self):
        self.assertFalse(is_yes_no('Do you want water or juice?'))
        self.assertEqual(offline_replies('Do you want water or juice?')[0], 'Water, please.')

    def test_how_are_you(self):
        self.assertEqual(offline_replies('How are you feeling?')[0], 'I feel good.')

    def test_what_do_you_need(self):
        self.assertEqual(offline_replies('What do you need?'),
                         ['I need water.', 'I am in pain.', 'I need the bathroom.', 'Something else.'])

    def test_fallback(self):
        self.assertEqual(offline_replies('The doctor is here.')[0], 'I need water.')

    def test_always_four_distinct_nonblank(self):
        questions = ['Are you cold?', 'Is it too loud?', 'Do you want the TV on?', 'Water or juice?',
                     'Tea, coffee or milk?', 'Red, blue, green or yellow?', 'How do you feel?',
                     'What would you like?', 'Anything you need?', 'Hello.', '', '   ', 'or', 'A or a?',
                     'Can I help?', 'Did you sleep?', 'Should I call the nurse?', 'Left or right?',
                     'Will you eat now or later?', 'Is it hot or cold?']
        for q in questions:
            with self.subTest(q=q):
                cards = offline_replies(q)
                self.assertTrue(1 <= len(cards) <= 4)
                self.assertTrue(all(c.strip() for c in cards))
                self.assertEqual(len({c.casefold().rstrip('.!?') for c in cards}), len(cards))
                self.assertEqual(len(encode_responses(cards)), len(cards))

    def test_rank_offered_moves_options_first(self):
        ranked = rank_offered(['Yes.', 'No.', 'Neither.', 'Juice, please.', 'Water, please.'], 'Water or juice?')
        self.assertEqual(ranked[:2], ['Water, please.', 'Juice, please.'])
        ranked = rank_offered(['I am thirsty.', 'No.', 'Yes.'], 'Are you thirsty?')
        self.assertEqual(ranked[:2], ['Yes.', 'No.'])
        self.assertEqual(rank_offered(['A', 'B'], 'Hello.'), ['A', 'B'])

    def test_module_never_imports_openai(self):
        here = Path(__file__).resolve().parent.parent
        code = 'import sys, offline_replies, reply_assist_v1; print("openai" in sys.modules)'
        out = subprocess.run([sys.executable, '-c', code], cwd=here, capture_output=True, text=True, check=True)
        self.assertEqual(out.stdout.strip(), 'False')


if __name__ == '__main__':
    unittest.main()
