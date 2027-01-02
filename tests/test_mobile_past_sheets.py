import hashlib
import json
import zipfile
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
import mobile_past_sheets as sheets

CONTENT = Path(__file__).resolve().parents[1] / 'mobile/content'
# Advanced rounds whose five choices all have their own explanation.
NOTED = set(range(57, 77))
# Basic rounds with the same detail, four choices each.
NOTED_BASIC = {55, 57, 58, 60, 61, 63, 64, 66, 67, 69, 71, 73, 75}
# Served question by question on the official practice pages, so there are no page numbers.
ONLINE = {'55'}
NOTED_POLICE = {140811, 140531, 140237, 140028, 139902, 139716, 134406, 131517}
# Nine-subject rounds before 2022, located by question number instead of page.
NINE = {5506, 5460, 5433, 5410}
# Questions whose final key accepts more than one answer.
MULTIPLE = {('2020-09-19', '한국사', 17): [1, 3], ('2020-05-30', '한국사', 9): [3, 4],
            ('2020-05-30', '사회', 14): [1, 4]}


def nine(sheet):
    return sheet['paperUrl'].startswith(sheets.NINE_BOARD)


class PastSheets(unittest.TestCase):
    def setUp(self):
        self.all = json.loads((CONTENT / 'past-sheets.json').read_text())
        self.sheets = [s for s in self.all if s['agency'] != '서울특별시']

    def test_seoul_keys_match_the_official_sheet(self):
        sheet, = [s for s in self.all if s['agency'] == '서울특별시']
        self.assertEqual(sheet, sheets.seoul())
        self.assertEqual(len(sheet['subjects']), 46)
        for answers in sheet['subjects'].values():
            self.assertRegex(answers, '^[1-4]{20}$')

    def test_answer_keys(self):
        self.assertEqual(len(self.sheets), 41 + len(NINE))
        self.assertEqual(len({s['paperUrl'] for s in self.sheets}), 41 + len(NINE))
        self.assertEqual({int(s['paperUrl'].rsplit('=', 1)[1]) for s in self.sheets if nine(s)}, NINE)
        for sheet in self.sheets:
            self.assertIn(int(sheet['examDate'][:4]), range(2020, 2026))
            for key in ('paperSha256', 'answerSha256'):
                self.assertRegex(sheet[key], '^[a-f0-9]{64}$')
            if nine(sheet):
                self.assertEqual(list(sheet['subjects']), list(sheets.NINE_SUBJECTS.values()))
            several = {(sheet['examDate'], subject, int(n)): accepted
                       for subject, rows in sheet.get('multiple', {}).items() for n, accepted in rows.items()}
            self.assertEqual(several, {k: v for k, v in MULTIPLE.items() if k[0] == sheet['examDate']})
            for subject, answers in sheet['subjects'].items():
                self.assertEqual(len(answers), 50 if 'points' in sheet
                                 else 20 if subject == '헌법' or nine(sheet) else 40)
                for i, answer in enumerate(answers, 1):
                    if (sheet['examDate'], subject, i) == ('2022-08-20', '경찰학', 31):
                        self.assertEqual(answer, '-')
                    elif (sheet['examDate'], subject, i) == ('2023-02-11', '심화', 42):
                        self.assertEqual(answer, '*')
                    elif (sheet['examDate'], subject, i) in MULTIPLE:
                        self.assertEqual(answer, '+')
                    else:
                        self.assertIn(answer, '12345'[:sheet['choices']])
            if 'points' in sheet:
                self.assertRegex(sheet['points'], '^[1-3]{50}$')
                self.assertEqual(sum(map(int, sheet['points'])), 100)

    def test_notes(self):
        paths = list((CONTENT / 'paper-notes').glob('[0-9]*.json'))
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
            if path.stem in ONLINE:
                self.assertIn('/practice/exams/', doc['paperUrl'])
                self.assertFalse([r for r in rows if 'page' in r])
            else:
                self.assertEqual(sorted(set(r['page'] for r in rows)), list(range(1, 13)))
                pages = [r['page'] for r in rows]
                self.assertEqual(pages, sorted(pages), path.name)
            for row in rows:
                self.assertTrue(row['topic'])
                self.assertGreater(len(row['summary']), 35)

    def test_seoul_commentary_sources(self):
        sheet, = [s for s in self.all if s['agency'] == '서울특별시']
        ends = {'소프트웨어공학': [9, 14, 20], '자료구조론': [7, 12, 15, 20],
                '알고리즘': [7, 12, 16, 20], '데이터베이스론': [6, 10, 12, 16, 19, 20],
                '디지털공학': [6, 11, 17, 20], '인공지능': [7, 11, 17, 20],
                '통신이론': [8, 16, 20], '회로이론': [7, 12, 17, 20],
                '전기자기학': [10, 18, 20], '자동제어': [6, 10, 15, 20],
                '기계설계': [7, 13, 20], '기계공작법': [9, 16, 20],
                '경영학': [6, 11, 16, 20], '경제학원론': [8, 14, 20],
                '회계학': [6, 10, 14, 20], '건축계획학': [7, 13, 20],
                '건축구조학': [6, 12, 18, 20], '건축시공학': [7, 14, 20],
                '응용역학': [6, 12, 16, 20], '토질역학': [7, 12, 16, 20],
                '수리수문학': [10, 17, 20], '지적학': [10, 16, 20],
                '지적측량학': [8, 15, 20], '지적전산학': [6, 14, 20],
                '환경계획': [5, 11, 15, 20], '환경공학': [7, 14, 20],
                '생태학': [9, 20], '화학개론': [10, 20],
                '화공열역학': [6, 14, 20], '반응공학': [6, 11, 17, 20],
                '전달현상': [7, 13, 20], '전기기기': [8, 15, 20],
                '정보보호론': [9, 15, 20], '조경학': [8, 14, 20],
                '조림학': [10, 20], '임업경영학': [9, 17, 20],
                '지방자치론': [8, 13, 20], '지방세법': [5, 11, 16, 20],
                '약물학': [10, 20],
                '약전학': [10, 20],
                '약제학': [10, 20],
                '수의보건학': [10, 20],
                '수의미생물학': [10, 20],
                '수의병리학': [10, 20],
                '수의약리학': [10, 20],
                '수의전염병학': [10, 20]}
        self.assertEqual(set(ends), set(sheet['subjects']))
        files = list((CONTENT / 'paper-notes').glob('seoul-4028-*.json'))
        original = json.loads((CONTENT/'reviews/guide-localfinance.json').read_text())
        archive = sheets.ROOT / original['originals'][0]['archive']['path']
        with zipfile.ZipFile(archive) as bundle:
            for path in files:
                doc = json.loads(path.read_text())
                subject = doc['subject']
                limits = ends.pop(subject)
                self.assertEqual(doc['archiveSha256'], sheet['paperSha256'])
                self.assertEqual(doc['answerSha256'], sheet['answerSha256'])
                self.assertTrue(doc['member'].startswith(subject + '(7급'))
                raw = bundle.read(doc['member'])
                self.assertEqual(hashlib.sha256(raw).hexdigest(), doc['paperSha256'])
                with sheets.fitz.open(stream=raw, filetype='pdf') as pdf:
                    self.assertEqual(len(pdf), len(limits))
                for field in ('examDate', 'booklet', 'paperUrl'):
                    self.assertEqual(doc[field], sheet[field])
                self.assertFalse(doc['expertReviewed'])
                self.assertFalse(doc['currentStandardReviewed'])
                rows = doc['items']
                self.assertEqual(len({row['summary'] for row in rows}), 20, subject)
                self.assertEqual(set(doc['sources']), {ref for row in rows for ref in row['sources']}, subject)
                for ref in doc['sources'].values():
                    self.assertTrue(ref['label'].strip(), subject)
                    self.assertTrue(ref['url'].startswith('https://'), subject)
                self.assertEqual([q['number'] for q in rows], list(range(1, 21)))
                for i, row in enumerate(rows, 1):
                    self.assertEqual(row['page'], 1 + sum(i > n for n in limits))
                    self.assertTrue(row['topic'])
                    self.assertGreater(len(row['summary']), 35)
                    self.assertEqual(len(row['notes']), 4)
        self.assertFalse(ends)

    def test_choice_notes(self):
        seen = {}
        rounds = set()
        basic = set()
        police = set()
        for path in sorted((CONTENT / 'paper-notes').glob('*.json')):
            doc = json.loads(path.read_text())
            if not any('notes' in row for row in doc['items']):
                continue
            seven = path.stem.startswith('seven-')
            if seven:
                seven_sheets = json.loads((CONTENT / 'seven-sheets.json').read_text())
                sheet, = [s for s in seven_sheets if s['paperUrl'] == doc['paperUrl']]
                self.assertFalse(doc['expertReviewed'])
                self.assertFalse(doc['currentStandardReviewed'])
                for field in ('answerSha256', 'paperSha256'):
                    self.assertEqual(doc[field], sheet[field])
                key = sheet['paperSha256'][:16]
                book = json.loads((CONTENT / 'seven-reading' / (key + '.json')).read_text())
                text = book['subjects'][doc['subject']]['items']
                answers = sheet['subjects'][doc['subject']]
                numbers = [q['number'] for q in doc['items']]
                self.assertEqual(numbers, sorted(set(numbers)))
                self.assertTrue(numbers)
                pending = doc.get('pending', [])
                self.assertEqual(sorted(numbers + [q['number'] for q in pending]),
                                 [i for i, a in enumerate(answers, 1) if a != '-'])
                for q in pending:
                    self.assertTrue(q['reason'].strip())
                    self.assertEqual(str(q['answer']), answers[q['number'] - 1])
                for q in doc['items']:
                    i = q['number'] - 1
                    self.assertIn(i, range(len(answers)))
                    self.assertEqual(str(q['answer']), answers[i])
                    self.assertEqual(q['page'], text[i]['page'])
                    self.assertTrue(q['topic'].strip())
                    self.assertGreater(len(q['summary']), 35)
            elif path.stem.startswith('fire-'):
                sheet, = json.loads((CONTENT / 'fire-sheets.json').read_text())
                self.assertEqual(doc['paperUrl'], sheet['paperUrl'])
                self.assertFalse(doc['expertReviewed'])
                self.assertFalse(doc['currentStandardReviewed'])
                self.assertEqual([q['number'] for q in doc['items']], list(range(1, 41)))
                self.assertEqual(''.join(str(q['answer']) for q in doc['items']), sheet['subjects'][doc['subject']])
            else:
                sheet, = [s for s in self.all if s['paperUrl'] == doc['paperUrl']]
            if seven or sheet['agency'] in ('서울특별시', '소방청'):
                self.assertIn(doc['subject'], sheet['subjects'])
            elif sheet['agency'] == '경찰청':
                # A round counts only when every scored question of the subject has notes.
                scored = [n for n, k in enumerate(sheet['subjects'][doc['subject']], 1) if k in '1234+']
                self.assertEqual([row['number'] for row in doc['items'] if 'notes' in row], scored)
                police.add((int(path.stem.split('-')[1]), doc['subject']))
            else:
                found = rounds if doc['subject'] == '심화' else basic
                found.add(int(sheet['exam'].split('제')[1].split('회')[0]))
            for row in doc['items']:
                where = (path.stem, row['number'])
                self.assertEqual(len(row['notes']), sheet['choices'], where)
                for note in row['notes']:
                    self.assertEqual(note, note.strip(), where)
                    self.assertGreater(len(note), 15, where)
                    self.assertTrue(note.endswith('.'), where)
                    self.assertNotIn(note, seen, (where, seen.get(note)))
                    seen[note] = where
        self.assertEqual(rounds, NOTED)
        self.assertEqual(basic, NOTED_BASIC)
        self.assertEqual(police, {(post, subject) for post in NOTED_POLICE
                                  for subject in ('헌법', '형사법', '경찰학')}
                         | {(post, subject) for post in NINE for subject in sheets.NINE_SUBJECTS.values()})

    def test_police_notes(self):
        paths = list((CONTENT / 'paper-notes').glob('police-*.json'))
        docs = [json.loads(path.read_text()) for path in paths]
        self.assertEqual(len(docs), len({(d['paperUrl'], d['subject']) for d in docs}))
        self.assertTrue(docs)
        for path, doc in zip(paths, docs):
            sheet, = [s for s in self.sheets if s['paperUrl'] == doc['paperUrl']]
            self.assertEqual(sheet['agency'], '경찰청')
            self.assertFalse(doc['expertReviewed'])
            self.assertFalse(doc['currentStandardReviewed'])
            if nine(sheet):
                self.check_nine(path, doc, sheet)
                continue
            self.assertIn('QANdx=' + path.stem.split('-')[1] + '&', sheet['paperUrl'])
            self.assertRegex(doc['readingCopySha256'], '^[a-f0-9]{64}$')
            self.assertTrue(doc['readingCopyUrl'].startswith('https://'))
            key = sheet['subjects'][doc['subject']]
            rows = doc['items']
            self.assertTrue(rows)
            nums = [row['number'] for row in rows]
            self.assertEqual(nums, sorted(set(nums)))
            pages = [row['page'] for row in rows]
            self.assertEqual(pages, sorted(pages))
            self.assertGreater(min(pages), 0)
            self.assertEqual(set(doc['sources']), {k for row in rows for k in row['sources']})
            for row in rows:
                self.assertGreater(row['number'], 0)
                self.assertIn(key[row['number'] - 1], '1234')
                self.assertTrue(row['topic'])
                self.assertGreater(len(row['summary']), 35)
                self.assertTrue(row['sources'])
                for reference in row['sources']:
                    source = doc['sources'][reference]
                    self.assertTrue(source['label'])
                    self.assertTrue(source['url'].startswith('https://'))

    def check_nine(self, path, doc, sheet):
        # Written from the official file itself, so there is no reading copy to cite.
        self.assertTrue(sheet['paperUrl'].endswith('=' + path.stem.split('-')[1]))
        self.assertNotIn('readingCopyUrl', doc)
        rows = doc['items']
        self.assertEqual([row['number'] for row in rows], list(range(1, 21)))
        self.assertEqual(len({row['summary'] for row in rows}), 20)
        self.assertEqual(set(doc['sources']), {k for row in rows for k in row.get('sources', [])})
        for row in rows:
            where = (path.stem, row['number'])
            self.assertNotIn('page', row, where)
            self.assertTrue(row['topic'], where)
            self.assertGreater(len(row['summary']), 35, where)
            # Law questions always cite what was opened for them.
            if doc['subject'] in ('형법', '형사소송법', '경찰학개론'):
                self.assertTrue(row.get('sources'), where)
        for source in doc['sources'].values():
            self.assertTrue(source['label'])
            self.assertTrue(source['url'].startswith('https://'))
