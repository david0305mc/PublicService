"""Portable checks for the PDF-backed papers; no copyrighted originals required."""
import runpy
import unittest
from pathlib import Path

audit = runpy.run_path(str(Path(__file__).resolve().parents[1]/'scripts/verify-mobile-hann.py'))
content = audit['CONTENT']
read = audit['read']


class HistoryPapers(unittest.TestCase):
    def setUp(self):
        self.rows = read(content/'hann-papers.json')

    def test_keys_scores_and_explanations(self):
        past = {s['paperUrl']: s for s in read(content/'past-sheets.json')}
        seen = set()
        for row in self.rows:
            name = audit['audit'](row, past)
            self.assertNotIn(name, seen)
            seen.add(name)
            self.assertRegex(row['eras'], '^[ABCDEFX]{50}$')
        self.assertEqual(len({p['sha256'] for p in self.rows}), len(seen))
        self.assertEqual({p['round'] for p in self.rows if p['level'] == '심화'}, set(range(57, 80)))
        self.assertEqual({p['round'] for p in self.rows if p['level'] == '기본'}, {55, 57, 58, 60, 61, 63, 64, 66, 67, 69, 71, 73, 75, 77, 79})

    def test_standalone_questions_keep_their_shared_passage(self):
        starts = {72: 47, 69: 47, 67: 47, 66: 30, 63: 47, 62: 49, 61: 29, 57: 35}
        for row in self.rows:
            if row['round'] == 55:
                self.assertEqual(len(row['images']), 50)
                self.assertNotIn('boxes', row)
                continue
            n = starts.get(row['round']) if row['level'] == '심화' else None
            if n is None:
                self.assertEqual(row['shared'], {})
                continue
            self.assertEqual(set(row['shared']), {str(n), str(n+1)})
            first = row['shared'][str(n)]
            self.assertEqual(first, row['shared'][str(n+1)])
            self.assertEqual(first[0], row['boxes'][n-1][0])
            self.assertLessEqual(first[-1], row['boxes'][n-1][2])
