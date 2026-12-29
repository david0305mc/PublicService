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
        self.assertEqual(list(gaps.YEARS), [2026])
        report = gaps.report()
        self.assertIn('2026년 시행 시험', report)
        self.assertNotRegex(report, r'(?<![0-9a-z])20(?!26)\d{2}(?![0-9a-z])')

    def test_review_queue_matches_outstanding_papers(self):
        bank, missing, matches, _ = gaps.inventory()
        subjects = sorted(missing.keys() & matches.keys())
        lines = gaps.review_queue(bank, missing, matches, subjects)
        rows = [line.split('|') for line in lines if '|[' in line]
        self.assertEqual(len(rows), sum(len(matches[s]) for s in subjects))
        self.assertEqual(len({(r[1], r[2]) for r in rows}), len(rows))
        for row in rows:
            self.assertRegex(row[4], r'^`[1-4]{20}`$')
            self.assertRegex(row[5], r'^`[0-9a-f]{64}`$')
        with gaps.fitz.open(gaps.ROOT / 'public/exams/local-2026-answers.pdf') as doc:
            name = '정보봉사개론'
            self.assertIn((name, 2, '23142213141243113224'), list(gaps.candidate_keys(doc.name, 'D')))

    def test_years_exclude_other_exams(self):
        cases = {('local', 2025), ('local', 2027), ('national', 2025), ('national', 2026)}
        self.assertEqual(gaps.years(cases, 'local'), '—')
        self.assertEqual(gaps.years(cases, 'national'), '2026')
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
