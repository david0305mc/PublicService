import json
import unittest
from collections import Counter
from datetime import date
from urllib.parse import urlparse

from scripts.mobile_seven_history import ARCHIVES, SHEETS, verify


class SevenHistoryTest(unittest.TestCase):
    def test_inventory(self):
        counts = Counter()
        seen = set()
        for sheet in json.loads(SHEETS.read_text()):
            agency = sheet['agency']
            day = date.fromisoformat(sheet['examDate'])
            self.assertLess(day, date.fromisoformat(sheet['answerPublished']))
            self.assertIn(day.year, range(2020, 2026))
            for field in ('paperUrl', 'keyUrl'):
                url = urlparse(sheet[field])
                self.assertEqual(url.scheme, 'https')
                self.assertIn(url.hostname, ('local.gosi.go.kr', 'gongmuwon.gosi.kr'))
            for field in ('paperSha256', 'answerSha256'):
                self.assertRegex(sheet[field], r'^[0-9a-f]{64}$')
            size = 25 if agency == '7급 PSAT' or (agency == '국가직 7급' and day.year > 2020) else 20
            self.assertEqual(sheet['choices'], 5 if agency == '7급 PSAT' else 4)
            for name, answers in sheet['subjects'].items():
                key = (agency, day, name)
                self.assertNotIn(key, seen)
                seen.add(key)
                self.assertEqual(len(answers), size)
                self.assertRegex(answers, r'^[1-5]+$' if agency == '7급 PSAT' else r'^[1-4+-]+$')
                counts[agency, day.year] += 1
        for agency, years in {
            '국가직 7급': [63, 61, 61, 63, 57, 60],
            '지방직 7급': [14, 19, 19, 18, 10, 10],
            '서울특별시': [0, 0, 0, 37, 45, 40],
            '7급 PSAT': [0, 3, 0, 3, 3, 6],
        }.items():
            self.assertEqual([counts[agency, y] for y in range(2020, 2026)], years)

    @unittest.skipUnless(ARCHIVES.exists(), 'Original archives are local only')
    def test_originals(self):
        for sheet in json.loads(SHEETS.read_text()):
            with self.subTest(exam=sheet['exam']):
                verify(sheet)
