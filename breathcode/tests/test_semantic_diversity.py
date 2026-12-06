import json
from collections import deque
from types import SimpleNamespace as NS
import unittest
from semantic_diversity import Candidate, select, parse_candidate, SemanticReplyOptimizer
from ryan_adapter import RyanAdapter


def c(text, intent, polarity='neutral', relevance=.9, generality=.9):
    return Candidate(text, intent, polarity, relevance, generality)


def raw(text, intent, polarity='neutral', **kw):
    return dict(text=text, intent=intent, polarity=polarity, relevance=.9, generality=.9, grounded=True) | kw


class FakeClient:
    def __init__(self, candidates, kind='open'):
        self.candidates, self.kind = candidates, kind
        self.chat = NS(completions=NS(create=self.generate))
        self.embeddings = NS(create=self.embed)
        self.calls = []
    def with_options(self, **kw):
        return self
    def generate(self, **kw):
        self.calls.append('generate')
        return NS(choices=[NS(message=NS(content=json.dumps(dict(question_type=self.kind, candidates=self.candidates))))])
    def embed(self, **kw):
        self.calls.append('embed')
        n = len(kw['input'])
        return NS(data=[NS(index=i, embedding=[float(i==j) for j in range(n)]) for i in reversed(range(n))])


class DiversityTests(unittest.TestCase):
    def test_vector_paraphrase(self):
        items = [c('I feel fine','fine'), c('Doing well','well'), c('I need rest','rest'), c('I want company','company'), c('I need privacy','privacy')]
        result = select(items, [[1,0,0,0],[.99,.01,0,0],[0,1,0,0],[0,0,1,0],[0,0,0,1]])
        self.assertEqual(len(result),4)
        self.assertEqual(len(set(result)&{'I feel fine','Doing well'}),1)
    def test_opposition(self):
        items = [c('I want water','water','positive'),c('I do not want water','water','negative'),c('Water please','water','positive')]
        result = select(items, [[1,0],[1,0],[1,0]])
        self.assertIn('I do not want water', result)
        self.assertEqual(len(set(result) & {'I want water','Water please'}), 1)
        self.assertEqual(len(result),2)
    def test_specificity_and_malformed(self):
        self.assertIsNone(parse_candidate(raw('Chicken Alfredo','food',grounded=False)))
        self.assertIsNone(parse_candidate(raw('A\nB','food')))
        self.assertIsNone(parse_candidate(raw('word '*13,'food')))
        self.assertIsNone(parse_candidate(raw('Food','food',relevance=.1)))
        self.assertIsNone(parse_candidate(raw('Food','food',generality=float('nan'))))
    def test_batched_four_and_binary(self):
        client = FakeClient([raw('I need a minute','delay'),raw('I am not sure','uncertain'),raw('Maybe later','delay')], 'binary')
        replies = SemanticReplyOptimizer(client).suggest(['Other speaker: Are you ready?'])
        self.assertEqual(replies[:2],['Yes.','No.'])
        self.assertEqual(len(replies),4)
        self.assertEqual(client.calls,['generate','embed'])
    def test_fallback_without_fabrication(self):
        client = FakeClient([raw('Specific diagnosis','diagnosis',grounded=False)])
        replies = SemanticReplyOptimizer(client).suggest(['Other speaker: How are you?'])
        self.assertEqual(len(set(replies)),4)
        self.assertNotIn('Specific diagnosis',replies)
    def test_actual_adapter_cloud_path(self):
        client = FakeClient([raw('Water','water'),raw('Juice','juice'),raw('Neither','neither'),raw('Later','later')], 'alternatives')
        history = deque(maxlen=10)
        adapter = RyanAdapter(namespace={'client':client,'history':history})
        replies = adapter.suggest('Water or juice?')
        self.assertEqual(set(replies),{'Water','Juice','Neither','Later'})
        self.assertEqual(list(history),['Other speaker: Water or juice?'])
        adapter.confirmed('Water')
        self.assertEqual(history[-1],'User: Water')
    def test_invalid_embedding_fails(self):
        with self.assertRaises(ValueError):
            select([c('Water','water')],[[0,0]])

if __name__ == '__main__':
    unittest.main()
