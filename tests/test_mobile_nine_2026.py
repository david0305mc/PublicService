"""Rebuild the remaining 2026 grade 9 papers from the original exam files."""
import importlib.util
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
spec = importlib.util.spec_from_file_location('nine26', ROOT / 'scripts/prepare-mobile-dev-2026.py')
dev = importlib.util.module_from_spec(spec)
spec.loader.exec_module(dev)

# The published 1-based answer rows are independent of the app's 0-based keys.
PAPERS = {
    'local-libraryorganization': ('42433221131221412312', 20),
    'national-forest': ('24311343431341221243', 0),
    'local-forest': ('31431344221233424423', 20),
    'national-crop': ('41332322121422443332', 2),
    'local-crop': ('12442211234334323321', 20),
}


class NinePapers(unittest.TestCase):
    def test_crop_figures_and_key(self):
        bank = {q['id']: q for q in dev.read('mobile/content/nine-2026.json')['questions']}
        crop = [bank[f'official-2026-national-crop-{n:02}'] for n in range(1, 21)]
        self.assertEqual([q['number'] for q in crop if q['media']], [9, 12])
        self.assertIn('접목', crop[8]['media'][0]['alt'])
        self.assertIn('토양수분', crop[11]['media'][0]['alt'])
        self.assertEqual([opt.split() for opt in crop[8]['options']], [
            ['합접', '삽접', '호접'], ['합접', '핀접', '삽접'],
            ['핀접', '삽접', '호접'], ['호접', '핀접', '합접']])
        item = crop[16]
        self.assertEqual(item['answer'], 2)
        self.assertNotIn('acceptedAnswers', item)
        self.assertIn('접촉성', item['choiceNotes'][0])
        self.assertIn('요소계', item['choiceNotes'][2])
        self.assertTrue(any('mafra.go.kr/' in r['url'] for r in item['references']))

    def test_papers(self):
        stored = dev.read('mobile/content/nine-2026.json')['questions']
        existing = {q['id'] for q in dev.read('mobile/content/questions.json')['questions']}
        assets = {a['path']: a for a in dev.read('mobile/content/assets.json')['images']}
        rebuilt = []
        for paths in dev.BACKFILL.values():
            for path in paths:
                questions, images = dev.build(path)
                rebuilt.extend(questions)
                paper = questions[0]['examType'] + '-' + questions[0]['subjectId']
                keys, image_count = PAPERS[paper]
                with self.subTest(paper=paper):
                    self.assertEqual(len(images), image_count)
                    for image in images:
                        self.assertTrue(image['lossless'])
                        self.assertEqual(assets[image['path']], image)
                    self.assertEqual([q['number'] for q in questions], list(range(1, 21)))
                    self.assertEqual(''.join(str(q['answer'] + 1) for q in questions), keys)
                    for q in questions:
                        self.assertEqual(q['id'], f"official-2026-{paper}-{q['number']:02}")
                        self.assertNotIn(q['id'], existing)
                        self.assertEqual(len(set(q['choiceNotes'])), 4)
                        self.assertTrue(q['explanation'])
                        self.assertTrue(q['publishReady'])
                        self.assertFalse(q['verification']['expertReviewed'])
                        self.assertFalse(q['verification']['currentStandardReviewed'])
                        self.assertNotRegex(q['prompt'] + ''.join(q['options']), r'[\ue000-\uf8ff\ufffd]')
        self.assertEqual(len({q['id'] for q in rebuilt}), len(PAPERS) * 20)
        self.assertEqual(stored, rebuilt)


if __name__ == '__main__':
    unittest.main()
