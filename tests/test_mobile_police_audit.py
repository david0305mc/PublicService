import hashlib
import json
import re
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


    def test_first_session_review_only(self):
        audit = build(1)
        self.assertFalse(audit['finalAnswerConfirmed'])
        self.assertFalse(audit['redistributionConfirmed'])
        for tag, title, counts in [
            ('const', '헌법', {2: 6, 3: 6, 4: 5, 5: 3}),
            ('criminal', '형사법', {6: 6, 7: 6, 8: 6, 9: 6, 10: 6, 11: 6, 12: 4}),
            ('science', '경찰학', {13: 8, 14: 10, 15: 9, 16: 9, 17: 4}),
        ]:
            with self.subTest(subject=title):
                file = ROOT / f'mobile/content/reviews/police-2026-1-{tag}-review.md'
                text = file.read_text(encoding='utf8')
                self.assertIn('검토 대기', text)
                self.assertIn(audit['paperUrl'], text)
                self.assertIn(audit['keyUrl'], text)
                self.assertFalse((ROOT / f'mobile/content/guidebooks/police1{tag}.json').exists())
                digest = hashlib.sha256(audit['answers'][title].encode('ascii')).hexdigest()
                self.assertIn(f'`{digest}`', text)
                rows = [line.split('|')[1:-1] for line in text.splitlines() if re.match(r'^\|\d+\|', line)]
                pages = [page for page, count in counts.items() for _ in range(count)]
                self.assertEqual(len(rows), len(audit['answers'][title]))
                self.assertEqual([int(row[0]) for row in rows], list(range(1, len(rows)+1)))
                self.assertEqual([int(row[1]) for row in rows], pages)
                self.assertEqual(len(set(row[3] for row in rows)), len(rows))
                if tag == 'science':
                    self.assertIn('9번은 최초 가답안 ④에서 정정 가답안 ③', text)
                    self.assertEqual(audit['answers'][title][8], '3')
                for row in rows:
                    self.assertEqual(len(row), 5)
                    self.assertTrue(row[2] and row[3])
                    self.assertRegex(row[4], r'^\[.+\]\(https://[^/]+/.+\)$')
