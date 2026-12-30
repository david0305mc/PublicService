import collections
import json
import re
import unittest

import fitz

from scripts.mobile_driving_audit import ROOT, PDF, OUTPUT, build, extract


class DrivingTests(unittest.TestCase):
    def test_stored_bank(self):
        data = json.loads(OUTPUT.read_text(encoding='utf-8'))
        self.assertEqual(data, build())
        rows = data['rows']
        self.assertEqual([row[0] for row in rows], list(range(1, 1137)))
        self.assertEqual(collections.Counter(row[-1] for row in rows),
                         {'one': 834, 'both': 301, 'hold': 1})
        self.assertEqual(rows[388], [389, 112, 4, '13', 'both'])
        self.assertEqual(rows[737], [738, 223, 5, '24', 'hold'])
        self.assertEqual(rows[930], [931, 309, 4, '34', 'both'])
        self.assertFalse(data['graded'])
        self.assertFalse(data['redistributionConfirmed'])

    def test_keys_independently_by_page(self):
        data = json.loads(OUTPUT.read_text(encoding='utf-8'))
        by_page = collections.defaultdict(list)
        for number, page, count, answer, mode in data['rows']:
            by_page[page].append((number, answer))
        with fitz.open(ROOT / PDF) as doc:
            for i, page in enumerate(doc, 1):
                lines = [line.strip() for line in page.get_text().splitlines()]
                actual = [''.join(re.findall('[0-9]', line)) for line in lines
                          if re.match(r'^■\s*정답', line)]
                self.assertEqual(actual, [a for _, a in by_page[i]], i)
                for n, _ in by_page[i]:
                    self.assertTrue(any(line.startswith(f'{n}.') for line in lines), n)

    def test_reject_malformed(self):
        example = '1. 예시\n① 가 ② 나 ③ 다 ④ 라\n■ 정답：3\n'
        for old, new in [('①', '②'), ('3', '5'), ('3', '2, 3'),
                         ('3', '3, 3'), ('1.', '2.'), ('3', '3, 4, 5')]:
            with self.subTest(new=new), self.assertRaises(ValueError):
                extract([example.replace(old, new)])
