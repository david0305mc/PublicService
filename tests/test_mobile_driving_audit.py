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

    def test_published_text_and_order(self):
        from scripts.mobile_driving_text import DIRECTORY, load_source, verify
        source = load_source()
        documents = [json.loads(p.read_text()) for p in DIRECTORY.glob('*.json')]
        seen = verify(source, documents)
        self.assertEqual(len(source), 700)
        self.assertIn('“DOT YO A1 BC 2726”', source[1012]['prompt'])
        self.assertNotRegex(json.dumps(source, ensure_ascii=False), r'[\ue000-\uf8ff\ufffd]')
        self.assertEqual({n for n in seen if n <= 37}, set(range(1, 38)) - {8, 15, 18, 29})
        self.assertTrue(seen.isdisjoint(range(681, 1001)))
        item = documents[0]['items'][0]
        item['options'].reverse()
        with self.assertRaises(ValueError):
            verify(source, documents)

    def test_single_choice_review_boundary(self):
        entries = json.loads(OUTPUT.read_text())['rows']
        expected = {n: (page, int(key)) for n, page, _, key, mode in entries
                    if mode == 'one' and not 681 <= n <= 1000}
        published = [item['number'] for p in (ROOT / 'mobile/content/driving').glob('*.json')
                     for item in json.loads(p.read_text())['items']]
        report = OUTPUT.with_name('driving-ko-single-holds.md').read_text()
        rows = re.findall(r'^\| (\d+) \| (\d+) \| ([①②③④]) \|', report, re.M)
        held = {int(n): (int(page), '①②③④'.index(mark)+1) for n, page, mark in rows}
        self.assertEqual(len(held), len(rows))
        self.assertEqual(len(published), len(set(published)))
        self.assertEqual(held, {n: expected[n] for n in expected.keys() - set(published)})
        self.assertEqual(len(expected), len(published) + len(rows))
        self.assertIn(f'{len(expected)}문항 중 {len(published)}문항을 수록', report)

    def test_2026_ko_coverage_partition(self):
        content = ROOT / 'mobile/content'
        rows = json.loads(OUTPUT.read_text())['rows']
        reports = content / 'reviews'
        review = (reports / 'driving-ko-coverage.md').read_text()
        candidates = re.findall(
            r'^\| (\d+) \| (\d+) \| ([1-4]) \| \[(\d{4}-\d\d(?:-\d\d)? (?:MP4|WMV))\]'
            r'\(https://www\.safedriving\.or\.kr/subExamBoard/selectSubExamBoardMovie\.do'
            r'\?bbscttSn=(\d+)&menuCd=MN-PO-1153\) \| ([^|]+) \| ([^|\n]+) \|$',
            review, re.M)
        self.assertEqual([(int(n), int(page), key) for n, page, key, *_ in candidates],
                         [(n, page, key) for n, page, _, key, _ in rows if 966 <= n <= 1000])
        self.assertEqual(len({r[4] for r in candidates}), 35)
        self.assertEqual(len({r[-1] for r in candidates}), 35)
        self.assertEqual({int(r[0]): r[5] for r in candidates if r[5] not in
                          ('번호만', '질문·보기·답 일치')},
                         {981: '질문 변경', 985: '② 변경', 986: '부기 삭제'})
        self.assertEqual(sum(r[5] == '질문·보기·답 일치' for r in candidates), 11)

        def numbers(files):
            return [item['number'] for path in files
                    for item in json.loads(path.read_text())['items']]

        scored = numbers((content / 'driving').glob('*.json'))
        guides = numbers((content / 'guidebooks').glob('driving*.json'))
        singles = (reports / 'driving-ko-single-holds.md').read_text()
        held = [int(n) for n in re.findall(r'^\| (\d+) \|', singles, re.M)]
        ambiguous = [n for n, *_, mode in rows if mode == 'hold']
        videos = [int(r[0]) for r in candidates]
        groups = (scored, guides, held, ambiguous, videos)
        self.assertEqual(list(map(len, groups)), [688, 400, 12, 1, 35])
        self.assertEqual(sorted(n for group in groups for n in group), list(range(1, 1137)))

    def test_reject_malformed(self):
        example = '1. 예시\n① 가 ② 나 ③ 다 ④ 라\n■ 정답：3\n'
        for old, new in [('①', '②'), ('3', '5'), ('3', '2, 3'),
                         ('3', '3, 3'), ('1.', '2.'), ('3', '3, 4, 5')]:
            with self.subTest(new=new), self.assertRaises(ValueError):
                extract([example.replace(old, new)])
