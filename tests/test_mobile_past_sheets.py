import json
import unittest
from pathlib import Path

CONTENT = Path(__file__).resolve().parents[1] / 'mobile/content'


class PastSheets(unittest.TestCase):
    def setUp(self):
        self.sheets = json.loads((CONTENT / 'past-sheets.json').read_text())

    def test_answer_keys(self):
        self.assertEqual(len(self.sheets), 40)
        self.assertEqual(len({s['paperUrl'] for s in self.sheets}), 40)
        for sheet in self.sheets:
            self.assertIn(int(sheet['examDate'][:4]), range(2022, 2026))
            for key in ('paperSha256', 'answerSha256'):
                self.assertRegex(sheet[key], '^[a-f0-9]{64}$')
            for subject, answers in sheet['subjects'].items():
                self.assertEqual(len(answers), 50 if 'points' in sheet else 20 if subject == '헌법' else 40)
                for i, answer in enumerate(answers, 1):
                    if (sheet['examDate'], subject, i) == ('2022-08-20', '경찰학', 31):
                        self.assertEqual(answer, '-')
                    elif (sheet['examDate'], subject, i) == ('2023-02-11', '심화', 42):
                        self.assertEqual(answer, '*')
                    else:
                        self.assertIn(answer, '12345'[:sheet['choices']])
            if 'points' in sheet:
                self.assertRegex(sheet['points'], '^[1-3]{50}$')
                self.assertEqual(sum(map(int, sheet['points'])), 100)

    def test_notes(self):
        paths = list((CONTENT / 'paper-notes').glob('*.json'))
        self.assertEqual({p.stem for p in paths}, {
            s['paperUrl'].rsplit('/', 1)[1] for s in self.sheets if 'points' in s
        })
        for path in paths:
            doc = json.loads(path.read_text())
            sheet, = [s for s in self.sheets if s['paperUrl'] == doc['paperUrl']]
            self.assertTrue(doc['paperUrl'].endswith('/' + path.stem))
            self.assertFalse(doc['expertReviewed'])
            self.assertFalse(doc['currentStandardReviewed'])
            rows = doc['items']
            self.assertEqual(len(rows), len(sheet['subjects'][doc['subject']]))
            self.assertEqual(len(set(r['summary'] for r in rows)), len(rows))
            self.assertEqual([r['number'] for r in rows], list(range(1, len(rows)+1)))
            self.assertEqual(sorted(set(r['page'] for r in rows)), list(range(1, 13)))
            pages = [r['page'] for r in rows]
            self.assertEqual(pages, sorted(pages), path.name)
            for row in rows:
                self.assertTrue(row['topic'])
                self.assertGreater(len(row['summary']), 35)
