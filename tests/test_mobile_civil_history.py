import importlib.util
import json
import math
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'scripts'))
spec = importlib.util.spec_from_file_location('mobile_civil_history', ROOT / 'scripts/prepare-mobile-civil-history.py')
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


class MobileCivilHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.records, cls.images = module.build()

    def test_final_key_gap_and_original_choice_images(self):
        self.assertEqual([q['number'] for q in self.records], [n for n in range(1, 21) if n != 7])
        review = module.read(module.REVIEW)
        for q in self.records:
            self.assertEqual(q['answer'] + 1, review['answers'][q['number'] - 1])
            self.assertEqual(len(q['choiceNotes']), 4)
            self.assertFalse(q['verification']['expertReviewed'])
            self.assertEqual(q['verification']['pendingOriginalNumbers'], [7])
        q = next(q for q in self.records if q['number'] == 15)
        self.assertEqual(len(q['media']), 5)
        self.assertEqual([m['optionIndex'] for m in q['media']], [None, 0, 1, 2, 3])
        self.assertEqual(len({m['path'] for m in q['media']}), 5)

    def test_load_moment_stiffness_and_units_independent_checks(self):
        self.assertEqual(4 * 50 * (200 * 600**2 / 6) / 2000 / 1000, 1200)
        self.assertAlmostEqual((6 * 2 + 8 * 4) / 14, 22 / 7)
        self.assertEqual((.75 + 1.5 / 2) / .5, 3)
        self.assertAlmostEqual(200000000 * math.pi * .2**4 / 64 / (1000 * math.pi), 5)
        self.assertEqual(abs(300 * .15 - 400 * .3) / math.hypot(.3, .4), 150)
        self.assertEqual((20 / .2 / 1000) / (.0004 / 2), 500)
        self.assertEqual(280 / (2 * (1 + (.008 / 20) / (1 / 1000))), 100)
        self.assertEqual(16 * 1 / (4 + 1 + 2 + 1) / 2, 1)
        self.assertEqual(60 * (60 / 50) / 2, 36)
        self.assertAlmostEqual(math.degrees(math.atan2(60, 60)) / 2, 22.5)

    def test_stationary_friction_does_not_determine_one_spring_force(self):
        tension = 10
        normal = 16 - tension * 3 / 5
        horizontal = tension * 4 / 5
        lower, upper = horizontal - .3 * normal, horizontal + .3 * normal
        self.assertEqual((lower, upper), (5, 11))
        self.assertTrue(all(lower <= f <= upper for f in [5, 8, 10]))

    def test_checked_authoring_matches_app_only_output(self):
        rows = module.read('mobile/content/questions.json')['questions']
        self.assertEqual([q for q in rows if q['id'].startswith('official-2021-national-mechanics-')], self.records)
        assets = module.read('mobile/content/assets.json')['images']
        self.assertEqual([a for a in assets if a['path'].startswith('images/national/2021/mechanics/')], self.images)


if __name__ == '__main__':
    unittest.main()
