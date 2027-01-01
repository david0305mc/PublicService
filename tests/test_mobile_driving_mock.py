"""Check the driving practice registry with and without the original PDF."""
import hashlib
import json
import math
import unittest
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONTENT = ROOT / 'mobile/content'
META = json.loads((CONTENT / 'reviews/driving-ko-20261130.json').read_text())
SOURCE = ROOT / META['path']
REGIONS = json.loads((CONTENT / 'driving-regions.json').read_text())


class DrivingMock(unittest.TestCase):
    def test_coordinates_and_question_pool(self):
        extra = json.loads((CONTENT / 'driving-extra.json').read_text())
        base = [item for file in (CONTENT / 'driving').glob('*.json')
                for item in json.loads(file.read_text())['items']]
        self.assertEqual(len(base), 688)
        held = {q['number'] for q in extra if q.get('sourceNote') or q.get('reviewUrl')}
        self.assertEqual(len(held), 14)
        self.assertTrue({738, 994} <= held)
        self.assertEqual(set(REGIONS), {str(n) for n in range(681, 966)})
        seen = set()
        for q in base + extra:
            n = q['number']
            row = META['rows'][n - 1]
            self.assertEqual(row[:3], [n, q['page'], len(q['options'])])
            answers = q['answers'] if 'answers' in q else [q['answer']]
            self.assertEqual(sorted(answers), sorted(map(int, row[3])))
            self.assertNotIn(n, seen)
            seen.add(n)
            if str(n) in REGIONS:
                page, left, top, right, bottom = REGIONS[str(n)]
                self.assertEqual(page, q['page'])
                self.assertTrue(0 <= left < right <= 1456 and 0 <= top < bottom <= 2064)
        self.assertEqual(seen, set(range(1, 1137)))
        self.assertEqual(len(seen - held), 1122)

    @unittest.skipUnless(SOURCE.is_file(), 'local Korean driving archive required')
    def test_original_image_extents(self):
        import fitz
        self.assertEqual(SOURCE.stat().st_size, 5093003)
        self.assertEqual(hashlib.sha256(SOURCE.read_bytes()).hexdigest(), META['sha256'])
        pages = defaultdict(list)
        for number, page, *_ in META['rows']:
            if 681 <= number <= 965:
                pages[page].append(number)
        with fitz.open(SOURCE) as doc:
            for number, items in pages.items():
                page = doc[number - 1]
                self.assertEqual(page.rotation, 0)
                self.assertEqual(page.cropbox, page.mediabox)
                boxes = sorted((fitz.Rect(info['bbox']) for info in page.get_image_info()),
                               key=lambda rect: rect.y0)
                if number == 320:
                    # The small illustration after 964 belongs to its answer.
                    detail = boxes.pop(2)
                    self.assertTrue(590 < detail.y0 < 602 and detail.x1 < 355)
                self.assertEqual(len(boxes), len(items))
                for box, item in zip(boxes, items):
                    x, y = 1456 / page.rect.width, 2064 / page.rect.height
                    self.assertEqual(REGIONS[str(item)], [
                        number, math.floor(box.x0 * x), math.floor(box.y0 * y),
                        math.ceil(box.x1 * x), math.ceil(box.y1 * y),
                    ], item)
                    self.assertNotIn('정답', page.get_text(clip=box))
