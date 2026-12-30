import json
import runpy
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts'))
first = runpy.run_path(str(ROOT / 'scripts/prepare-mobile-first.py'))
keys = {
    'regional9-history': '34413241132432312243',
    'regional9-english': '41311221433234242233',
    'regional9-korean': '12433131231134343224',
    'psat5-constitution': '3342413212211113243212443',
    'psat5-judgment': '3425113321243514322154211234342325531554',
    'psat5-datainterpretation': '3441351214235125151344314212434451322535',
    'psat5-verbal': '2434353251554122143545414544325123222133',
    'psat7-datainterpretation': '2441354155324335212122154',
    'psat7-judgment': '4343233544135525411315242',
    'psat7-verbal': '4345413455351223351542213',
}


class FirstStage(unittest.TestCase):
    def test_originals_and_final_sheets(self):
        for name, expected in keys.items():
            with self.subTest(paper=name):
                exam, subject = name.split('-')
                r = first['read'](f'mobile/content/reviews/{exam}-2026-{subject}.json')
                self.assertEqual(''.join(map(str, r['answers'])), expected)
                first['validate'](r)
                self.assertEqual(len(r['regions']) + len(r['pending']), len(expected))

    def test_changed_answer_is_rejected(self):
        paper = first['read']('mobile/content/reviews/psat7-2026-verbal.json')
        paper['answers'][0] = 1
        with self.assertRaisesRegex(ValueError, '정답표 대조'):
            first['validate'](paper)

    def test_fifth_choice_note_is_required(self):
        paper = first['read']('mobile/content/reviews/psat7-2026-verbal.json')
        paper['solutions'][0]['choiceNotes'].pop()
        with self.assertRaisesRegex(ValueError, '선지별 풀이'):
            first['validate'](paper)

    def test_future_ruling_is_rejected(self):
        paper = first['read']('mobile/content/reviews/psat5-2026-constitution.json')
        paper['solutions'][2]['evidence'][-1]['date'] = '2026-03-08'
        with self.assertRaisesRegex(ValueError, '시험일'):
            first['validate'](paper)
