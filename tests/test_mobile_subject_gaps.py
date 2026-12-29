import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import mobile_subject_gaps as gaps


class SubjectGapTests(unittest.TestCase):
    def test_same_paper_across_formats_and_prefixes(self):
        for name in ('나책형/컴퓨터일반(9)-나.pdf', '컴퓨터일반_나.hwpx',
                     '250405 국가 9급 컴퓨터일반-나 .hwp'):
            self.assertEqual(gaps.original({'displayName': name}), ('컴퓨터일반', '나'))

    def test_variants_and_booklets_are_not_interchangeable(self):
        row = {'displayName': '컴퓨터일반-B.hwp'}
        for variant in ('education-office', 'additional-recruitment'):
            self.assertIsNone(gaps.original(dict(row, sourceExamVariant=variant)))
        with self.assertRaises(ValueError):
            gaps.original(dict(row, sourceBooklet='D'))
        self.assertIsNone(gaps.original({'displayName': '컴퓨터일반.pdf'}))

    def test_normalization_keeps_distinct_subjects(self):
        self.assertEqual(gaps.normalize('직업상담ㆍ심리학개론'), gaps.normalize('직업상담·심리학개론'))
        for short, long in [('형법', '형법총론'), ('경제학', '경제학개론'), ('회계학', '회계학(감사)')]:
            self.assertNotEqual(gaps.normalize(short), gaps.normalize(long))

    def test_new_subject_year_limits(self):
        self.assertEqual(list(gaps.YEARS), list(range(2020, 2027)))
        report = gaps.report()
        self.assertIn('2020~2026년', report)
        self.assertNotRegex(report, r'\b(?:201[789]|202[789])\b')

    def test_years_do_not_fill_gaps(self):
        cases = {('local', 2019), ('local', 2020), ('local', 2022), ('local', 2027), ('national', 2024), ('national', 2025)}
        self.assertEqual(gaps.years(cases, 'local'), '2022, 2020')
        self.assertEqual(gaps.years(cases, 'national'), '2024~2025')
        self.assertEqual(gaps.years({}, 'national'), '—')

    def test_exception_notes_match_selected_booklet_and_answer_cell(self):
        for (exam, year, name), (book, number, expected) in gaps.SPECIAL.items():
            path = gaps.ROOT / f'public/exams/{exam}-{year}-answers.pdf'
            with self.subTest(subject=name), gaps.fitz.open(path) as doc:
                page, = [p for p in doc if name in p.get_text().split()]
                words = page.get_text('words')
                label, = [w for w in words if w[4] == name]
                row = min((w for w in words if gaps.normalize(w[4]) == book),
                          key=lambda w: abs(w[1]-label[1]))
                self.assertLess(abs(row[1]-label[1]), 14)
                # These six tables have 30-point columns. A multiple answer
                # can span two words, and 정답 없음 is stacked in one cell.
                center = 225 + 30 * (number-1)
                cell = ''.join(w[4] for w in words if abs(w[1]-row[1]) < 9
                               and abs((w[0]+w[2])/2-center) < 15)
                self.assertEqual(gaps.normalize(cell.replace(',', '')), gaps.normalize(expected))
