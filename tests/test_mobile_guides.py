import hashlib
import json
import re
import sys
import unittest
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

import fitz

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
from mobile_subject_gaps import ROOT, verified

CONTENT = ROOT / 'mobile/content'


def read(path):
    return json.loads(path.read_text())


def original(entry):
    return verified(entry['path'], entry['sha256'])


class GuideTests(unittest.TestCase):
    def setUp(self):
        self.guides = {p.stem: read(p) for p in (CONTENT / 'guidebooks').glob('*.json')}
        self.records = {k: read(CONTENT / 'reviews' / f'guide-{k}.json') for k in self.guides}

    def test_coverage(self):
        self.assertIn('firetheory', self.guides)
        for key, guide in self.guides.items():
            record = self.records[key]
            self.assertEqual(record['id'], key)
            self.assertTrue(guide['examDate'].startswith('2026-'))
            driving = guide['agency'] == '한국도로교통공단'
            if driving:
                self.assertIn(key, {'drivingboth', 'drivingsigns', 'drivingphotos', 'drivingscenes'})
                self.assertLessEqual(guide['answerPublished'], guide['examDate'])
            elif not guide['answerPublished'].startswith('일자 미확인'):
                self.assertLessEqual(guide['examDate'], guide['answerPublished'])
            else:
                self.assertEqual(guide['agency'], '국사편찬위원회')
            for field in ('examDate', 'answerPublished'):
                self.assertEqual(record[field], guide[field])
            self.assertFalse(record['expertReviewed'])
            self.assertFalse(record['currentStandardReviewed'])
            option_count = 5 if guide["subject"] == "한국사 심화" or key in {"drivingphotos", "drivingscenes"} else 4
            answers = record['answers']
            numbers = [i['number'] for i in guide['items'] + guide['pending']]
            if 'shared' in guide:
                shared = guide['shared']
                source = self.guides[shared['guide']]
                self.assertEqual(source['examDate'], guide['examDate'])
                self.assertNotIn('shared', source)
                self.assertEqual(len(shared['numbers']), len(answers))
                by_number = {item['number']: item for item in source['items']}
                for number, other in enumerate(shared['numbers'], 1):
                    if other is not None:
                        self.assertEqual(str(by_number[other]['answer']), answers[number - 1])
                        numbers.append(number)
            if driving:
                self.assertEqual(numbers, list(map(int, answers)))
                self.assertFalse(guide['pending'])
            else:
                self.assertEqual(sorted(numbers), list(range(1, len(answers) + 1)))
            for item in guide['pending']:
                answer = answers[item['number'] - 1]
                if key in {'emergency', 'kma7dynamics', 'kma7physical'}:
                    self.assertEqual(item['officialAnswer'], int(answer))
                label = '①②③④⑤'[int(answer) - 1]
                self.assertTrue(item['reason'].startswith(f'공식 정답은 {label}이다. '), (key, item))
                self.assertGreater(len(item['reason'].split('. ', 1)[1]), 10)
            for item in guide['items']:
                self.assertEqual(set(item), {'number', 'topic', 'answer', 'summary', 'notes', 'sources'})
                choices = item['answer']
                if driving and isinstance(choices, str):
                    self.assertRegex(choices, r'^[1-5]·[1-5]$')
                    choices = list(map(int, choices.split('·')))
                if isinstance(choices, list):
                    self.assertGreater(len(choices), 1)
                    self.assertEqual(choices, sorted(set(choices)))
                else:
                    choices = [choices]
                self.assertTrue(all(c in range(1, option_count + 1) for c in choices))
                index = str(item['number']) if driving else item['number'] - 1
                self.assertEqual(''.join(map(str, choices)), answers[index])
                self.assertEqual(len(item['notes']), option_count)
                self.assertEqual(len(set(item['notes'])), option_count)
                self.assertGreater(len(item['summary']), 12)
                self.assertTrue(all(len(n) > 7 for n in item['notes']))

    def test_driving_pair_keys(self):
        from mobile_driving_audit import build
        source = build()
        guide = self.guides['drivingboth']
        record = self.records['drivingboth']
        self.assertEqual(guide['examDate'], source['effectiveDate'])
        self.assertEqual(guide['answerPublished'], source['published'])
        self.assertEqual([link['url'] for link in guide['links']],
                         [source['sourceUrl'], source['downloadUrl']])
        self.assertEqual(record['originals'], [{k: source[k] for k in ('path', 'sha256')}])
        self.assertEqual(record['mode'], 'both')
        self.assertFalse(record['graded'])
        pairs = [(str(n), page, key) for n, page, count, key, mode in source['rows']
                 if mode == 'both' and count == 4 and not 681 <= n <= 1000]
        self.assertEqual(len(pairs), 116)
        self.assertEqual(record['answers'], {n: key for n, _, key in pairs})
        self.assertEqual(record['pages'], {n: page for n, page, _ in pairs})
        self.assertEqual([item['answer'] for item in guide['items']],
                         ['·'.join(key) for _, _, key in pairs])

    def test_driving_media_keys(self):
        from mobile_driving_audit import build, PDF
        source = build()
        for name, start, end, mode in [
            ('drivingphotos', 681, 780, 'both'),
            ('drivingscenes', 781, 865, 'both'),
            ('drivingsigns', 866, 965, 'mixed'),
        ]:
            guide, record = self.guides[name], self.records[name]
            self.assertEqual(guide['examDate'], source['effectiveDate'])
            self.assertEqual(guide['answerPublished'], source['published'])
            self.assertEqual([link['url'] for link in guide['links']],
                             [source['sourceUrl'], source['downloadUrl']])
            self.assertEqual(record['originals'], [{k: source[k] for k in ('path', 'sha256')}])
            self.assertFalse(record['graded'])
            self.assertEqual(record['mode'], mode)
            rows = [r for r in source['rows'] if start <= r[0] <= end and r[-1] != 'hold']
            self.assertEqual(record['answers'], {str(n): k for n, _, _, k, _ in rows})
            self.assertEqual(record['pages'], {str(n): p for n, p, *_ in rows})
            self.assertEqual(len(guide['items']), len(rows))
            with fitz.open(ROOT / PDF) as doc:
                for page in set(record['pages'].values()):
                    self.assertTrue(doc[page - 1].get_image_info(), page)
            for item, (n, page, count, digits, kind) in zip(guide['items'], rows):
                self.assertEqual(item['number'], n)
                self.assertEqual(len(item['notes']), count)
                self.assertEqual(item['answer'], int(digits) if kind == 'one' else '·'.join(digits))

    def test_hann_guide_keys(self):
        for key, guide in self.guides.items():
            if guide['agency'] != '국사편찬위원회':
                continue
            record = self.records[key]
            src, = record['originals']
            basic = key.startswith('hannbasic')
            paper_id = key.removeprefix('hannbasic' if basic else 'hann')
            level = 'basic' if basic else 'advanced'
            meta = read(CONTENT / 'reviews' / f'hann-{level}-{paper_id}-source.json')
            self.assertEqual(meta['level'], '기본' if basic else '심화')
            self.assertEqual(guide['subject'], '한국사 ' + meta['level'])
            self.assertEqual(meta['id'], f'hann-{level}-{paper_id}')
            self.assertTrue(meta['finalAnswerConfirmed'])
            self.assertEqual(guide['links'][0]['url'], meta['sourceUrl'])
            if meta.get('answerLookup'):
                self.assertEqual(meta['lookupPairs'], [f'{a}{p}' for _, a, p in meta['rows']])
            if not meta['finalAnswerNotice']:
                self.assertTrue(meta['answerLookup'])
                self.assertIsNone(meta['answerPublished'])
                self.assertEqual(guide['links'][1]['url'], meta['answerLookup'])
                self.assertLessEqual(meta['examDate'], meta['lookupDate'])
                self.assertEqual(guide['answerPublished'], f"일자 미확인 ({meta['lookupDate']} 공식 정답 대조)")
            else:
                self.assertEqual(guide['links'][1]['url'], meta['finalAnswerNotice'])
                self.assertEqual(guide['answerPublished'], meta['answerPublished'])
            self.assertEqual(guide['examDate'], meta['examDate'])
            self.assertEqual(src['paper']['sha256'], meta['questionSha256'])
            self.assertEqual(src['final']['sha256'], meta['answerSha256'])
            with fitz.open(original(src['paper'])) as doc:
                self.assertEqual(len(doc), src['endPage'])
            with fitz.open(original(src['final'])) as doc:
                text = doc[src['answerPage'] - 1].get_text()
            rows = sorted([int(i), '①②③④⑤'.index(a) + 1, int(p)] for i, a, p in
                          re.findall(r'(?m)^(\d{1,2})\n([①②③④⑤])\n([123])$', text))
            self.assertEqual([r[0] for r in rows], list(range(1, 51)))
            self.assertEqual(sum(r[2] for r in rows), 100)
            self.assertEqual(rows, meta['rows'])
            self.assertEqual(''.join(str(r[1]) for r in rows), record['answers'])

    def test_police_regular_keys(self):
        from mobile_police_audit import build

        meta = build(2)
        self.assertTrue(meta['finalAnswerConfirmed'])
        self.assertIn('police2const', self.guides)
        for key, guide in self.guides.items():
            if guide['agency'] != '경찰청':
                continue
            record = self.records[key]
            src, = record['originals']
            subject = guide['subject']
            self.assertEqual(record['answers'], meta['answers'][subject])
            for field in ('examDate', 'answerPublished'):
                self.assertEqual(guide[field], meta[field])
            self.assertEqual([link['url'] for link in guide['links']], [meta['paperUrl'], meta['keyUrl']])
            self.assertEqual(src['paper'], meta['originals']['questions'])
            self.assertEqual(src['final'], meta['originals']['final'])
            with fitz.open(original(record['readingCopy'])) as doc:
                self.assertIn(subject, ''.join(doc[0].get_text().split()))
                for n in range(src['startPage'], src['endPage'] + 1):
                    self.assertTrue(doc[n].get_text().startswith(f'- {n} -'))

    def test_evidence(self):
        for key, guide in self.guides.items():
            record = self.records[key]
            used = {s for item in guide['items'] for s in item['sources']}
            self.assertEqual(used, set(guide['sources']))
            self.assertEqual(used, set(record['evidence']))
            for link in guide['links'] + list(guide['sources'].values()):
                self.assertTrue(link['url'].startswith('https://'))
            for name, ref in record['evidence'].items():
                if ref.get('kind') == 'reading':
                    self.assertEqual(ref['url'], guide['sources'][name]['url'])
                    continue
                original(ref)
                self.assertLessEqual(ref['date'], guide['examDate'])

    def test_fire_papers_and_final_answers(self):
        for key, guide in self.guides.items():
            if guide['agency'] != '소방청':
                continue
            record = self.records[key]
            self.assertEqual(len(record['originals']), 2 if key in ('firetheory', 'firelaw') else 1)
            for src in record['originals']:
                with fitz.open(original(src['paper'])) as doc:
                    text = '\n'.join(doc[i].get_text() for i in range(src['startPage'] - 1, src['endPage']))
                self.assertIn(guide['subject'], re.sub(r'\s', '', text))
                numbers = iter(map(int, re.findall(r'^\s*(\d+)\s*\.(?!\d)', text, re.M)))
                answers = record['answers']
                if 'numbers' in src:
                    self.assertEqual(src['numbers'], guide['publicNumbers'])
                    self.assertEqual(len(set(src['numbers'])), 25)
                    answers = ''.join(answers[i - 1] for i in src['numbers'])
                expected = list(range(1, len(answers) + 1))
                self.assertTrue(all(n in numbers for n in expected))
                with fitz.open(original(src['final'])) as doc:
                    text = doc[src['answerPage'] - 1].get_text()
                self.assertIn(guide['subject'], re.sub(r'\s', '', text))
                values = list(map(int, re.findall(r'^\d+$', text, re.M)))
                pairs = sorted(zip(values[::2], values[1::2]))
                self.assertEqual([n for n, _ in pairs], expected)
                self.assertEqual(''.join(str(v) for _, v in pairs), answers)

    def test_postal_archive_booklet_and_answer_columns(self):
        for key, guide in self.guides.items():
            if guide['agency'] != '우정사업본부':
                continue
            record = self.records[key]
            src, = record['originals']
            paper = original(src['paper'])
            with zipfile.ZipFile(original(src['archive'])) as archive:
                member, = archive.namelist()
                self.assertEqual(archive.read(member), paper.read_bytes())
            self.assertEqual(guide['booklet'], '가')
            title = re.sub(r'\s+', '', guide['subject'])
            with fitz.open(paper) as pdf:
                pages = [pdf[i].get_text() for i in range(src['startPage'] - 1, src['endPage'])]
            self.assertEqual(len(pages), 4)
            for page in pages:
                compact = re.sub(r'\s+', '', page)
                self.assertIn('가책형', compact)
                self.assertIn(title, compact)
            numbers = re.findall(r'^\s*([1-9]\d*)\s*\.', '\n'.join(pages), re.M)
            self.assertEqual(list(map(int, numbers)), list(range(1, 21)))
            for version in ('provisional', 'final'):
                with fitz.open(original(src[version])) as pdf:
                    text = pdf[src['answerPage'] - 1].get_text()
                self.assertIn(title, re.sub(r'\s+', '', text))
                rows = re.findall(r'^(\d+)\n([①②③④])$', text, re.M)
                self.assertEqual(len(rows), 80)
                column = rows[src['column'] - 1::4]
                self.assertEqual([n for n, _ in column], numbers)
                answers = ''.join(str('①②③④'.index(v) + 1) for _, v in column)
                self.assertEqual(answers, record['answers'])

    def test_seoul_scans_and_confirmed_answer_rows(self):
        self.assertIn('localfinance', self.guides)
        for key, guide in self.guides.items():
            if guide['agency'] != '서울특별시':
                continue
            record = self.records[key]
            src, = record['originals']
            paper = original(src['paper'])
            title = guide['subject'] + '(7급)'
            with zipfile.ZipFile(original(src['archive'])) as archive:
                matches = [name for name in archive.namelist() if archive.read(name) == paper.read_bytes()]
                member, = matches
                if title not in member:
                    member = member.encode('cp437').decode('cp949')
                self.assertEqual(member, title + '.pdf')
            with fitz.open(paper) as pdf:
                self.assertEqual(len(pdf), len(src['pageNumbers']))
                self.assertTrue(all(page.get_images() for page in pdf))
            numbers = [n for lo, hi in src['pageNumbers'] for n in range(lo, hi + 1)]
            self.assertEqual(numbers, list(range(1, 21)))
            notice = original(src['notice']).read_text()
            self.assertIn('정답가안을 최종정답으로 확정', notice)
            self.assertIn(guide['answerPublished'].replace('-', '.'), notice)
            with fitz.open(original(src['final'])) as doc:
                words = doc[src['answerPage'] - 1].get_text('words')
            label, = [w for w in words if w[4] == title]
            row = [w[4] for w in sorted(words) if abs(w[1] - label[1]) < 4]
            self.assertEqual(row, [title, guide['booklet'], *record['answers']])

    def test_graduate_papers_and_final_keys(self):
        self.assertIn('biology', self.guides)
        self.assertIn('graduate-archplan', self.guides)
        seen = set()
        for key, guide in self.guides.items():
            if guide['exam'] != '2026 지방직 9급 고졸 경채 A책형':
                continue
            record = self.records[key]
            src, = record['originals']
            with self.subTest(subject=guide['subject']):
                self.assertNotIn(src['serial'], seen)
                seen.add(src['serial'])
                self.assertEqual(guide['examDate'], '2026-10-31')
                self.assertEqual(guide['answerPublished'], '2026-11-09')
                self.assertEqual(guide['booklet'], 'A')
                self.assertEqual(src['answerPage'], 2)
                self.assertEqual([link['url'].split('pstId=')[-1] for link in guide['links']], ['6025', '6026'])
                paper = original(src['paper'])
                with zipfile.ZipFile(original(src['archive'])) as archive:
                    member, = [n for n in archive.namelist()
                               if n.encode('cp437').decode('cp949') == f"261031 고졸 경임 {guide['subject']}-A.pdf"]
                    self.assertEqual(archive.read(member), paper.read_bytes())
                numbers = []
                with fitz.open(paper) as pdf:
                    if key == 'biology':
                        self.assertEqual(len(pdf), 3)
                    for page in pdf:
                        text = re.sub(r'\s+', '', page.get_text())
                        self.assertIn('2026년도지방공무원9급등경력경쟁임용필기시험'+guide['subject']+'책형', text)
                        numbers.extend(int(w[4][:-1]) for w in page.get_text('words')
                                       if re.fullmatch(r'\d{1,2}\.', w[4])
                                       and (w[0] < 34 or 367 < w[0] < 396))
                self.assertEqual(numbers, list(range(1, 21)))
                with fitz.open(original(src['final'])) as doc:
                    text = doc[src['answerPage'] - 1].get_text()
                self.assertIn('고졸(예정)자', text)
                self.assertEqual(len(record['answers']), 20)
                self.assertIn(f"\n{src['serial']}\n{guide['subject']}\nⒶ\n" +
                              '\n'.join(record['answers']) + '\n', text)

    def test_weather_papers_and_hwpx_final_keys(self):
        self.assertIn('kma9intro', self.guides)
        seen = set()
        for key, guide in self.guides.items():
            if guide['agency'] != '기상청':
                continue
            record = self.records[key]
            src, = record['originals']
            seven = '7급' in guide['exam']
            date, published, booklet, notice, final, size = (
                ('09-19', '09-29', '나', '3623', '6022', 25) if seven else
                ('04-04', '04-13', '가', '3482', '5990', 20))
            with self.subTest(key=key):
                self.assertEqual(guide['examDate'], '2026-' + date)
                self.assertEqual(guide['answerPublished'], '2026-' + published)
                self.assertEqual(guide['booklet'], booklet)
                self.assertTrue(guide['links'][0]['url'].endswith('num=' + notice))
                self.assertTrue(guide['links'][1]['url'].endswith('pstId=' + final))
                self.assertNotIn((date, src['serial']), seen)
                seen.add((date, src['serial']))
                paper = original(src['paper'])
                with zipfile.ZipFile(original(src['archive'])) as archive:
                    member, = [n for n in archive.namelist() if n.endswith('.pdf')
                               and archive.read(n) == paper.read_bytes()]
                    self.assertTrue(member)
                with fitz.open(paper) as pdf:
                    self.assertEqual(len(pdf), 13 if seven else 8)
                    self.assertIn('㉯' if seven else '㉮', pdf[0].get_text())
                    start, end = src['pages']
                    self.assertTrue(2 <= start <= end <= len(pdf))
                    self.assertIn(guide['subject'].replace(' ', ''), ''.join(pdf[start-1].get_text().split()))
                with zipfile.ZipFile(original(src['final'])) as doc:
                    root = ET.fromstring(doc.read('Contents/section0.xml'))
                cells = [''.join(c.itertext()) for c in root.iter() if c.tag.endswith('}t')]
                self.assertIn('최종정답표', ''.join(cells[:4]))
                self.assertIn(''.join(str(int(v))+u for v, u in zip(date.split('-'), '월일')),
                              ''.join(cells[:4]).replace(' ', ''))
                index = cells.index(guide['subject'])
                self.assertEqual(cells[index-1:index+2+size],
                                 [str(src['serial']), guide['subject'], booklet, *record['answers']])
                self.assertEqual(len(record['answers']), size)

    def test_shared_navigation_questions_match_ship_paper(self):
        # These two specific papers use two columns and numbered left margins.
        def questions(key):
            src, = self.records[key]['originals']
            result = {}
            with fitz.open(original(src['paper'])) as pdf:
                start, end = src['pages']
                for index in range(start - 1, end):
                    page = pdf[index]
                    width = page.rect.width / 2
                    for left in (0, width):
                        markers, words = [], []
                        for x, y, _, _, text, *_ in page.get_text('words'):
                            if not left <= x < left + width:
                                continue
                            if x < left + 30 and re.fullmatch(r'\d+\.', text):
                                markers.append((y, int(text[:-1])))
                            else:
                                words.append((y, text))
                        markers.sort()
                        for j, (top, number) in enumerate(markers):
                            bottom = markers[j + 1][0] if j + 1 < len(markers) else page.rect.height
                            # The stem baseline can be slightly above the number.
                            result[number] = ''.join(t for y, t in words if top - 4 <= y < bottom - 4)
            self.assertEqual(sorted(result), list(range(1, 21)))
            return result

        nav = questions('kcg3nav')
        ship = questions('kcg3ship')
        shared = self.guides['kcg3nav']['shared']
        self.assertEqual(shared['guide'], 'kcg3ship')
        pairs = [(n, s) for n, s in enumerate(shared['numbers'], 1) if s is not None]
        self.assertEqual(len(pairs), 10)
        for n, s in pairs:
            with self.subTest(navigation=n, ship=s):
                self.assertTrue(all(mark in nav[n] for mark in '①②③④'))
                expected = ship[s]
                if (n, s) == (2, 2):
                    expected = expected.replace('중네모아래', '중아래', 1)
                if (n, s) == (13, 8):
                    expected = expected.replace('‘', '“').replace('’', '”')
                self.assertEqual(nav[n], expected)

    def test_coast_guard_revised_keys_and_papers(self):
        self.assertIn('kcg2criminal', self.guides)
        for key, guide in self.guides.items():
            if guide['agency'] != '해양경찰청':
                continue
            record = self.records[key]
            src, = record['originals']
            third = '3차' in guide['exam']
            date, pub, notice, schedule = (('10-24', '10-29', '73231', '72575') if third
                                           else ('06-13', '06-18', '69946', '69442'))
            with self.subTest(key=key):
                self.assertEqual(guide['examDate'], '2026-' + date)
                self.assertEqual(guide['answerPublished'], '2026-' + pub)
                self.assertEqual(guide['booklet'], '')
                self.assertIn('변경사항', original(src['notice']).read_text())
                self.assertIn(guide['answerPublished'].replace('-', '.'), original(src['notice']).read_text())
                day = ''.join(original(src['schedule']).read_text().split())
                self.assertIn('26.' + date.replace('-', '.').lstrip('0') + '.(토)', day)
                self.assertEqual([v['url'].split('nttSn=')[-1] for v in guide['links']], [notice, schedule])
                paper = original(src['paper'])
                with zipfile.ZipFile(original(src['archive'])) as archive:
                    self.assertEqual(sum(archive.read(n) == paper.read_bytes() for n in archive.namelist()
                                         if n.endswith('.pdf')), 1)
                track = ''.join(guide['exam'].split('차 ')[-1].split())
                paper_track = track
                if track.startswith('해경학과'):
                    paper_track = '해경학과(경장)'
                elif third:
                    paper_track = track.split('(')[0]
                paper_round = '3차' if third else '2차'
                start, end = src['pages']
                with fitz.open(paper) as pdf:
                    for i in range(start, end + 1):
                        header = ''.join(pdf[i-1].get_text().split())[:100]
                        if key == 'kcg2ems' and i == 6:
                            # This inspected page is a scan. Its first question has an empty box.
                            page = pdf[i - 1]
                            self.assertEqual(header, '')
                            scan = page.get_images()[0]
                            self.assertEqual(scan[2:4], (1516, 2143))
                            digest = hashlib.sha256(pdf.extract_image(scan[0])['image']).hexdigest()
                            self.assertEqual(digest, src['scanSha256'])
                            self.assertEqual((track, guide['subject'], start, end), ('구급(순경)', '응급구조실무', 6, 7))
                            self.assertIn(1, [item['number'] for item in guide['pending']])
                            continue
                        self.assertIn(f'2026년도{paper_round}해양경찰청', header)
                        self.assertIn('문제지' + paper_track, header)
                        self.assertIn(guide['subject'].replace(' ', ''), header)
                        self.assertIn(f'{i-start+1}/{end-start+1}', header)
                with fitz.open(original(src['final'])) as pdf:
                    data = pdf[src['answerPage']-1].get_text()
                compact = ''.join(data.split())
                if track == '해경학과항해·기관(경장)':
                    shared = original(src['sharedPaper'])
                    with zipfile.ZipFile(original(src['archive'])) as archive:
                        self.assertTrue(any(archive.read(n) == shared.read_bytes() for n in archive.namelist()))
                    with fitz.open(paper) as pdf, fitz.open(shared) as other:
                        for i in range(start - 1, end):
                            self.assertEqual(''.join(pdf[i].get_text().split()), ''.join(other[i].get_text().split()))
                    with fitz.open(original(src['final'])) as pdf:
                        other_row = ''.join(pdf[0].get_text().split()).split('□' + guide['subject'])[1].split('□')[0]
                    self.assertEqual(other_row, compact.split('□' + guide['subject'])[1].split('□')[0])
                    track = '해경학과기관(경장)'
                if track == '구조(순경)' and guide['subject'] == '잠수이론':
                    track = '중특단,구조,특공(전술)(순경)'
                if third and track == '경위공채(경위)' and src['answerPage'] in (2, 3):
                    # The officer key spans three pages with a single heading on page one.
                    with fitz.open(original(src['final'])) as pdf:
                        self.assertIn(track, ''.join(pdf[0].get_text().split()))
                        self.assertIn('순경공채(순경)', ''.join(pdf[3].get_text().split()))
                    self.assertTrue(compact.startswith('□'))
                else:
                    self.assertIn(track, compact)
                row = compact.split('□' + guide['subject'].replace(' ', ''))[1].split('□')[0]
                # The PDF can wrap a multiple-answer cell without a comma.
                expected = ''.join(str(i) + ''.join('①②③④'[int(c)-1] for c in v)
                                   for i, v in enumerate(record['answers'], 1))
                self.assertEqual(row.replace(',', ''), expected)
                for common in src.get('commonPapers', []):
                    other = original(common['paper'])
                    with zipfile.ZipFile(original(src['archive'])) as archive:
                        self.assertTrue(any(archive.read(n) == other.read_bytes() for n in archive.namelist()))
                    with fitz.open(paper) as ref, fitz.open(other) as alt:
                        for i in range(start - 1, end):
                            offset = common.get('startPage', start) - start
                            left = ''.join(ref[i].get_text().split())
                            right = ''.join(alt[i + offset].get_text().split())
                            expected_page = left.replace(paper_track, common['track'], 1)
                            if 'subject' in common:
                                # The same engineering paper has a different title and subject code.
                                self.assertIn('CODE：33', left)
                                expected_page = expected_page.replace('CODE：33', 'CODE：' + common['code'], 1)
                                expected_page = expected_page.replace(guide['subject'], common['subject'],
                                                                      2 if i == start - 1 else 1)
                            self.assertEqual(expected_page, right)
                    with fitz.open(original(src['final'])) as pdf:
                        text = ''.join(pdf[common['answerPage']-1].get_text().split())
                    self.assertIn(common['answerTrack'], text)
                    subject = common.get('subject', guide['subject'])
                    self.assertEqual(text.split('□' + subject)[1].split('□')[0], row)

    def test_hann_page_and_score(self):
        # Last question on each original PDF page, independently of the answer sheet.
        ends = {
            'hann79': [4, 9, 13, 17, 21, 25, 29, 34, 38, 42, 46, 50],
            'hann78': [4, 8, 12, 16, 20, 25, 29, 34, 38, 42, 46, 50],
            'hann77': [4, 9, 13, 17, 21, 25, 30, 34, 38, 42, 46, 50],
            'hannbasic77': [4, 9, 13, 17, 21, 26, 30, 34, 38, 42, 46, 50],
            'hannbasic79': [4, 8, 13, 17, 22, 26, 30, 34, 38, 42, 46, 50],
        }
        for key, last in ends.items():
            with self.subTest(key=key):
                level = 'basic' if 'basic' in key else 'advanced'
                meta = read(CONTENT / 'reviews' / f'hann-{level}-{key[-2:]}-source.json')
                doc = self.records[key]['originals'][0]
                with fitz.open(original(doc['paper'])) as paper:
                    self.assertEqual(len(last), len(paper))
                self.assertEqual(len(self.guides[key]['items']), last[-1])
                self.assertEqual(len(meta['rows']), last[-1])
                for item, (number, answer, score) in zip(self.guides[key]['items'], meta['rows']):
                    self.assertEqual((item['number'], item['answer']), (number, answer))
                    page = next(p for p, end in enumerate(last, 1) if number <= end)
                    heading, _, explanation = item['summary'].partition('\n')
                    self.assertEqual(heading, f'문제지 {page}쪽 · {score}점')
                    self.assertGreater(len(explanation), 12)

    def test_driving_guide_pages(self):
        from mobile_driving_audit import build
        rows = build()['rows']
        checked = [
            'drivingboth',
            'drivingphotos',
            'drivingscenes',
            'drivingsigns',
        ]
        for name in checked:
            for item in self.guides[name]['items']:
                number, page, _, _, mode = rows[item['number'] - 1]
                self.assertEqual(number, item['number'])
                self.assertIn(mode, ('one', 'both'))
                hint = '두 답 모두 선택' if mode == 'both' else '한 답 선택'
                heading, _, text = item['summary'].partition('\n')
                self.assertEqual(heading, f'원본 PDF {page}쪽 · {hint}')
                self.assertGreater(len(text), 12)

    def assertPrintedPages(self, name, first, last):
        guide = self.guides[name]
        self.assertEqual(last[-1], len(self.records[name]['answers']))
        for item in guide['items']:
            n = item['number']
            printed = next(p for p, end in enumerate(last, first) if n <= end)
            expected = f'문제지 {printed}쪽'
            if name.startswith('kma9'):
                expected += f' · PDF {printed + 1}쪽'
            if name == 'firelaw':
                expected = f'경채 {printed}쪽'
                if n in guide['publicNumbers']:
                    common = guide['publicNumbers'].index(n) + 1
                    public_ends = [2, 5, 7, 9, 12, 15, 19, 21, 25]
                    page = next(p for p, end in enumerate(public_ends, 7) if common <= end)
                    expected += f' · 공채 {page}쪽'
            heading, _, text = item['summary'].partition('\n')
            self.assertEqual(heading, expected, (name, n))
            self.assertGreater(len(text), 12)

    def test_locations_police(self):
        ends = {
            'police2const': (1, [6, 12, 17, 20]),
            'police2criminal': (5, [5, 12, 18, 24, 30, 36, 40]),
            'police2science': (12, [6, 17, 25, 34, 40]),
        }
        for name, (first, last) in ends.items():
            self.assertPrintedPages(name, first, last)

    def test_locations_fire(self):
        ends = {
            'firetheory': (1, [6, 11, 16, 21, 23, 25]),
            'firelaw': (7, [2, 6, 9, 12, 14, 17, 20, 24, 29, 32, 34, 38, 40]),
            'fireadmin': (16, [4, 7, 11, 15, 17, 19, 22, 24, 25]),
            'emergency': (20, [5, 8, 13, 19, 24, 29, 33, 38, 40]),
        }
        for name, (first, last) in ends.items():
            self.assertPrintedPages(name, first, last)

    def test_locations_graduate(self):
        ends = {
            'graduate-archplan': (1, [10, 20]),
            'graduate-archstructure': (1, [12, 20]),
            'graduate-civil': (1, [10, 20]),
            'graduate-cultivation': (1, [12, 20]),
            'graduate-drawing': (1, [11, 20]),
            'graduate-electricalmachines': (1, [11, 20]),
            'graduate-electricaltheory': (1, [8, 14, 20]),
            'graduate-machines': (1, [11, 20]),
            'graduate-physics': (1, [5, 10, 15, 20]),
            'graduate-survey': (1, [10, 17, 20]),
            'biology': (1, [8, 14, 20]),
        }
        for name, (first, last) in ends.items():
            self.assertPrintedPages(name, first, last)

    def test_locations_postal(self):
        ends = {
            'postal': (1, [5, 11, 17, 20]),
            'deposit': (5, [5, 10, 15, 20]),
            'insurance': (9, [6, 12, 17, 20]),
            'postcomputer': (13, [7, 13, 18, 20]),
        }
        for name, (first, last) in ends.items():
            self.assertPrintedPages(name, first, last)

    def test_locations_weather(self):
        ends = {
            'kma9intro': (1, [6, 15, 20]),
            'kma9forecast': (4, [7, 13, 18, 20]),
        }
        for name, (first, last) in ends.items():
            self.assertPrintedPages(name, first, last)
