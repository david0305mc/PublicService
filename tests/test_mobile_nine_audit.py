import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import mobile_nine_audit as audit


class NineAuditTest(unittest.TestCase):
    def test_stored_report(self):
        self.assertEqual(audit.report(), audit.REPORT.read_text(encoding='utf8'))
        records, _ = audit.inventory()
        self.assertEqual(len(records), 446)
        for y in audit.YEARS:
            for label, count in [('regional9', 3), ('national', [51,51,49,48,46][2026-y]),
                                 ('local', [37,37,37,37,38][2026-y])]:
                self.assertEqual(sum(k[:2] == (label, y) for k in records), count)
            for exam in ('national', 'local'):
                for subject in ('computer', 'security'):
                    self.assertIn((exam, y, subject), records)
        self.assertEqual(records['national', 2022, 'electrical'][3][7], ())
        self.assertEqual(records['local', 2022, 'security'][3][18], (1, 2))
        self.assertEqual(records['national', 2023, 'history'][3][7], (1, 2))
        self.assertEqual(records['local', 2022, 'education'][4], set(range(1, 21)))

    def test_stored_earlier_report(self):
        self.assertEqual(audit.report(audit.EARLIER_YEARS), audit.EARLIER.read_text(encoding='utf8'))
        records, _ = audit.inventory(audit.EARLIER_YEARS)
        for y in audit.EARLIER_YEARS:
            for label, count in (('national', 46), ('local', 33), ('regional9', 3)):
                self.assertEqual(sum(k[:2] == (label, y) for k in records), count)
        self.assertEqual(records['national', 2021, 'structure'][3][19], (1, 4))
        self.assertEqual(records['local', 2021, 'korean'][3][2], ())

    def test_reject_partial_key_wrong_book_duplicate_and_misaligned_number(self):
        key = [(1, 2)] + [(3,)]*19
        q = dict(number=1, id='example', answer=0, acceptedAnswers=[0, 1])
        paper = dict(examId='exam', booklet='A', questions=[q])
        self.assertEqual(audit.compare(paper, 'A', key), {1})
        for edited in [dict(paper, booklet='B'), dict(paper, questions=[q, q]),
                       dict(paper, questions=[dict(q, number=2)]),
                       dict(paper, questions=[dict(q, acceptedAnswers=[0])])]:
            with self.assertRaises(ValueError):
                audit.compare(edited, 'A', key)
