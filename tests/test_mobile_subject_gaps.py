import sys
import hashlib
from urllib.parse import parse_qs, urlparse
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

    def test_current_year_report_links_to_historical_audit(self):
        self.assertEqual(list(gaps.YEARS), [2026])
        report = gaps.report()
        self.assertIn('2026년 시행 시험', report)
        self.assertIn('[5개년 대조표](nine-2022-2026.md)', report)
        self.assertNotRegex(report.replace('nine-2022-2026.md', ''), r'(?<![0-9a-z])20(?!26)\d{2}(?![0-9a-z])')

    def test_regular_year_keys_and_paper_gaps(self):
        bank, _, _, _ = gaps.inventory()
        coverage = gaps.regular_coverage(bank)
        self.assertEqual(len(coverage), 88)
        self.assertEqual({pair: numbers for pair, (_, numbers) in coverage.items() if numbers},
                         {('local', 'localtax'): [17]})
        # Earlier exam years or the other authority must never hide an absent paper.
        bank['questions'] = [q for q in bank['questions']
                             if not q['id'].startswith('official-2026-local-forest-')]
        coverage = gaps.regular_coverage(bank)
        self.assertEqual(coverage['local', 'forest'][1], list(range(1, 21)))
        self.assertEqual(coverage['national', 'forest'][1], [])
        self.assertIn('조림 전체', '\n'.join(gaps.regular_report(bank)))
        q = next(q for q in bank['questions'] if q['id'] == 'official-2026-national-forest-01')
        q['answer'] = (q['answer'] + 1) % 4
        with self.assertRaisesRegex(ValueError, '정답'):
            gaps.regular_coverage(bank)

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

    def test_pending_article_dates_and_sources(self):
        doc = gaps.read('mobile/content/reviews/legal-2026-pending.json')
        self.assertFalse(doc['publishReady'])
        self.assertFalse(doc['versionSelectionVerified'])
        seen = set()
        for q in doc['questions']:
            identity = (q['subjectId'], q['examType'], q['number'])
            self.assertNotIn(identity, seen)
            seen.add(identity)
            date = {'national': '2026-04-04', 'local': '2026-06-20'}[q['examType']]
            self.assertEqual(q['examDate'], date)
            self.assertTrue(q['articles'])
            for ref in q['articles']:
                url = urlparse(ref['sourceUrl'])
                self.assertEqual(url.hostname, 'www.law.go.kr')
                params = parse_qs(url.query)
                self.assertEqual(params['efYd'], [date.replace('-', '')])
                self.assertEqual(params['lsNm'], [ref['law']])
                article, _, branch = ref['article'].partition('-')
                self.assertEqual(params['joNo'], [article.zfill(4) + branch.zfill(2)])
                self.assertLessEqual(ref['observedEffectiveDate'], date)
                key = hashlib.sha256(ref['sourceUrl'].encode()).hexdigest()
                file = gaps.ROOT / f'data/staging/law-review/{key}.html'
                if file.exists():
                    gaps.verified(file, ref['sha256'])

    def test_rule_mentions_use_question_numbers_and_keep_multiple_titles(self):
        rows = [x for x in gaps.read('data/expansion/sources.json')['entries'] if x['year'] == 2026]
        def source(exam, subject):
            row, = [x for x in rows if x['examType'] == exam and x['subjectId'] == subject
                    and gaps.original(x)]
            return gaps.rule_mentions(row)
        self.assertEqual(source('local', 'safety')['위험물안전관리법 시행령'], [5, 14])
        self.assertEqual(source('national', 'disaster')['자연재해대책법령'], [12, 16, 19])
        titles = source('national', 'criminology')
        self.assertIn(12, titles['소년법'])
        self.assertIn(12, titles['보호소년 등의 처우에 관한 법률'])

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
