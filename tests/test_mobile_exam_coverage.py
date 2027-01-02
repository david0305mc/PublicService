import re
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import mobile_exam_coverage as coverage


class CoverageTests(unittest.TestCase):
    def test_scope_and_distinct_counts(self):
        result = coverage.report()
        self.assertEqual(coverage.REPORT.read_text(encoding='utf8'), result)
        additions = sum(len(coverage.read(path)['questions']) for path in
                        (coverage.ROOT / 'mobile/content/nine-history').glob('*.json'))
        for row in (f'|9급|{6189+additions+4+11:,}|1,820|340|', '|한국사능력검정시험|100|100|250|',
                    '|공인중개사|2,000|200|—|', '|경찰 순경 공채|0|0|100|',
                    '|소방 공채·경채|0|0|206|', '|운전면허 한국어|688|688|400|',
                    '|자료조직개론|—|20|—|', '|재배학개론|20|20|—|', '|조림|20|20|—|',
                    '|지방세법|—|20|—|', '|소방관계법규|25|40|없음|'):
            self.assertIn(row, result)
        self.assertIn('자료실 33권의 해설 1,216개', result)
        self.assertIn('선지별 풀이를 합하면 5,198개', result)
        self.assertEqual(result.count('[쪽수·쟁점](police-2026-1-'), 3)
        self.assertNotIn('해양경찰', result)
        self.assertNotIn('5급', result)

    def test_overlapping_and_incomplete_groups_fail(self):
        for published, pending in [({1, 2}, {2, 3}), ({1}, {3})]:
            with self.assertRaises(ValueError):
                coverage.partition(published, pending, {1, 2, 3}, '문항')
        with self.assertRaises(ValueError):
            coverage.numbered([{'number': 2}, {'number': 2}], '자료실')

    def test_common_national_pdfs(self):
        matching = coverage.common_papers()
        self.assertEqual([name for name, _ in matching], ['국어', '영어', '한국사'])
        self.assertEqual(len({value for _, value in matching}), 3)

    def test_emergency_pending_page_index(self):
        book = coverage.guide('emergency')
        review = coverage.read('mobile/content/reviews/guide-emergency.json')
        file = coverage.REPORT.with_name('fire-2026-emergency-holds.md')
        rows = re.findall(r'^\|(\d+)\|(\d+)\|(\d+)\|([①②③④])\|', file.read_text(encoding='utf8'), re.M)
        self.assertEqual([int(r[0]) for r in rows], [i['number'] for i in book['pending']])
        source = review['originals'][0]
        for number, pdf_page, printed, key in rows:
            self.assertTrue(source['startPage'] <= int(pdf_page) <= source['endPage'])
            self.assertEqual(int(pdf_page), int(printed) + 4)
            self.assertEqual(key, '①②③④'[int(review['answers'][int(number) - 1]) - 1])
