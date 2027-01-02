"""Portable checks for the PDF-backed papers; no copyrighted originals required."""
import runpy
import unittest
from pathlib import Path

audit = runpy.run_path(str(Path(__file__).resolve().parents[1]/'scripts/verify-mobile-hann.py'))
content = audit['CONTENT']
read = audit['read']


class HistoryPapers(unittest.TestCase):
    def setUp(self):
        self.rows = read(content/'hann-papers.json')

    def test_keys_scores_and_explanations(self):
        past = {s['paperUrl']: s for s in read(content/'past-sheets.json')}
        seen = set()
        for row in self.rows:
            name = audit['audit'](row, past)
            self.assertNotIn(name, seen)
            seen.add(name)
            self.assertRegex(row['eras'], '^[ABCDEFX]{50}$')
        self.assertEqual(len({p['sha256'] for p in self.rows}), len(seen))
        self.assertEqual({p['round'] for p in self.rows if p['level'] == '심화'}, set(range(57, 80)))
        self.assertEqual({p['round'] for p in self.rows if p['level'] == '기본'}, {55, 57, 58, 60, 61, 63, 64, 66, 67, 69, 71, 73, 75, 77, 79})

    def test_standalone_questions_keep_their_shared_passage(self):
        starts = {72: 47, 69: 47, 67: 47, 66: 30, 63: 47, 62: 49, 61: 29, 57: 35}
        for row in self.rows:
            if row['round'] == 55:
                self.assertEqual(len(row['images']), 50)
                self.assertNotIn('boxes', row)
                continue
            n = starts.get(row['round']) if row['level'] == '심화' else None
            if n is None:
                self.assertEqual(row['shared'], {})
                continue
            self.assertEqual(set(row['shared']), {str(n), str(n+1)})
            first = row['shared'][str(n)]
            self.assertEqual(first, row['shared'][str(n+1)])
            self.assertEqual(first[0], row['boxes'][n-1][0])
            self.assertLessEqual(first[-1], row['boxes'][n-1][2])

    def test_offline_frames_preserve_source_scale_and_all_illustrations(self):
        from io import BytesIO
        from PIL import Image

        ledger = read(content/'hann-offline.json')
        for row in self.rows:
            key = Path(row['reading']).stem
            boxes = row.get('boxes') or [
                [n, 0, 0, w, h] for n, (_, _, w, h) in enumerate(row['images'], 1)]
            sizes = {}
            offsets = {}
            for box in boxes + list(row.get('shared', {}).values()):
                _, x, y, right, bottom = box
                sizes[tuple(box)] = (right-x, bottom-y)
            for box, layout in zip(boxes, read(content/row['reading'])):
                top, end = layout[:2]
                if end-top <= 24:
                    continue
                width, height = sizes[tuple(box)]
                if isinstance(layout[4][0], int):
                    end = height
                    for _, y, _, bottom in layout[4:]:
                        self.assertTrue(top <= y < bottom <= end)
                sizes[tuple(box)] = (width, end-top)
                offsets[tuple(box)] = top
            expected = {key+'-'+'-'.join(map(str, box))+'.webp': (box, size)
                        for box, size in sizes.items()}
            with (content/'images/hann-offline'/f'{key}.webp-pack').open('rb') as pack:
                for name in sorted(expected):
                    entry = ledger.pop(name)
                    box, (w, h) = expected[name]
                    digest = row['images'][box[0]-1][0] if 'images' in row else row['sha256']
                    self.assertEqual(entry['sourceSha256'], digest)
                    self.assertEqual(entry['sourceTop'], offsets.get(box, 0))
                    self.assertEqual((entry['sourceWidth'], entry['sourceHeight']), (w, h))
                    limit = {'photo': 480, 'diagram': 560, 'mixed': 560, 'text': w}[entry['category']]
                    width = min(w, limit)
                    self.assertAlmostEqual(entry['scale'], width/w)
                    self.assertEqual(entry['quality'], 65)
                    length = entry['bytes']
                    with Image.open(BytesIO(pack.read(length))) as frame:
                        self.assertEqual(frame.size, (width, round(h*width/w)), name)
                        self.assertEqual(frame.size, (entry['width'], entry['height']))
                        self.assertEqual(frame.format.lower(), entry['format'])
                self.assertFalse(pack.read(1))
        self.assertFalse(ledger)
