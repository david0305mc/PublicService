import json
import unittest

from scripts.mobile_police_audit import ROOT, build


class PoliceSourceTests(unittest.TestCase):
    def test_regular_recruitment(self):
        for session in (1, 2):
            with self.subTest(session=session):
                actual = build(session)
                path = ROOT / f'mobile/content/reviews/police-2026-{session}-source.json'
                self.assertEqual(actual, json.loads(path.read_text(encoding='utf-8')))
                answers = actual['answers']
                self.assertEqual({k: len(v) for k, v in answers.items()},
                                 {'헌법': 20, '형사법': 40, '경찰학': 40})
                self.assertFalse(actual['redistributionConfirmed'])
                if session == 1:
                    self.assertFalse(actual['finalAnswerConfirmed'])
                    self.assertIsNone(actual['answerPublished'])
                    self.assertEqual(actual['changesFromPreliminary'], [['경찰학', 9, 4, 3]])
                    self.assertEqual(answers['경찰학'][8], '3')
                else:
                    self.assertTrue(actual['finalAnswerConfirmed'])
                    self.assertEqual(actual['changesFromPreliminary'], [])
                    self.assertEqual(answers['헌법'], '42411313411231234123')
                    self.assertEqual(answers['형사법'][19:22], '213')
                    self.assertEqual(answers['경찰학'][19:22], '131')
