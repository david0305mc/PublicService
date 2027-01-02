import hashlib
import json
from pathlib import Path
import unittest

import fitz
from PIL import Image, ImageOps

from scripts.mobile_seven_history import ARCHIVES, SHEETS, canonical, paper_files

ROOT = SHEETS.parent


class SevenReadingTest(unittest.TestCase):
    def test_images_have_clear_margins_and_no_duplicate_clips(self):
        for path in (ROOT/'reviews/seven-layout').glob('*.json'):
            for strips in json.loads(path.read_text())['files'].values():
                seen = set()
                for strip in strips:
                    with Image.open(ROOT/'images/seven'/strip['file']) as src:
                        ink = ImageOps.invert(src.convert('L'))
                    for clip in strip['clips']:
                        identity = (clip['page'], tuple(clip['bounds144']))
                        self.assertNotIn(identity, seen, strip['file'])
                        seen.add(identity)
                        y, h = clip['offset'], clip['height']
                        art = ink.crop((0, y, ink.width, y+h))
                        box = art.point(lambda v: 255 if v > 101 else 0).getbbox()
                        self.assertIsNotNone(box, strip['file'])
                        self.assertTrue(0 < box[0] < box[2] < art.width, strip['file'])
                        self.assertTrue(0 < box[1] < box[3] < h, strip['file'])

    @unittest.skipUnless(ARCHIVES.exists(), 'Original PDFs are local only')
    def test_each_booklet_maps_to_its_actual_pdf(self):
        proof = json.loads((ROOT/'reviews/seven-originals.json').read_text())['files']
        checked = set()
        for sheet in json.loads(SHEETS.read_text()):
            key = sheet['paperSha256'][:16]
            data = json.loads((ROOT/'seven-reading'/(key+'.json')).read_text())
            names = {canonical(n): n for n in sheet['subjects']}
            for title, name, raw in paper_files(sheet):
                if title not in names:
                    continue
                subject = names[title]
                book = data['subjects'][subject]
                sha = hashlib.sha256(raw).hexdigest()
                self.assertEqual(book['sha'], sha)
                self.assertEqual(book['name'], name)
                self.assertEqual(book['bytes'], len(raw))
                self.assertNotIn(sha, checked)
                checked.add(sha)
                with fitz.open(stream=raw, filetype='pdf') as doc:
                    self.assertEqual(book['pages'], len(doc))
                if sheet['agency'] == '서울특별시':
                    self.assertNotIn(sha, proof)
                    self.assertNotIn('images', book)
                    last = (0, 0, 0)
                    for item in book['items']:
                        page, x, y, right, end = item['region']
                        self.assertGreater((page, x, y), last)
                        self.assertGreater(right, x)
                        self.assertGreater(end, y)
                        last = (page, x, end-1)
                else:
                    self.assertIn('책형_'+sheet['booklet']+'/', proof[sha]['pdf'])
                    self.assertIn(sheet['examDate'][:4], proof[sha]['pdf'])
                    digest = proof[sha]['hwpSha256']
                    file = ARCHIVES/'reading'/(digest+'.hwp')
                    if file.exists():
                        self.assertEqual(hashlib.sha256(file.read_bytes()).hexdigest(), digest)
        self.assertEqual(len(checked), 592)

    def test_examples(self):
        papers = json.loads(SHEETS.read_text())
        def book(i, name):
            path = ROOT/'seven-reading'/(papers[i]['paperSha256'][:16]+'.json')
            return json.loads(path.read_text())['subjects'][name]['items']
        reading = book(1, '언어논리')
        self.assertTrue(reading[20]['shared'])
        self.assertEqual(reading[20]['shared'], reading[21]['shared'])
        self.assertNotIn('shared', reading[19])
        self.assertNotIn('shared', reading[22])
        self.assertIn('｢노인복지법｣', book(0, '건축계획학')[0]['stem'])
        self.assertIn('유치원 계획에 대한', book(15, '건축계획학')[0]['stem'])
        self.assertIn('학교건축 계획 중', book(18, '건축계획학')[0]['stem'])
        self.assertEqual(len(book(1, '자료해석')[2]['art']), 2)
        self.assertIn('art', book(0, '전기자기학')[0])
        self.assertEqual(len(book(0, '건축구조학')[2]['options']), 4)
        self.assertIn('def test(n):\n    if(n<0):\n        return 0',
                      book(5, '알고리즘')[13]['stem'])
        self.assertIn('def say(self):\n  kor = Korea()',
                      book(0, '소프트웨어공학')[17]['stem'])
