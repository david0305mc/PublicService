import importlib.util
import json
import math
import sys
import unittest
import copy
from unittest.mock import patch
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

    def test_complete_final_key_and_original_choice_images(self):
        self.assertEqual([q['number'] for q in self.records], list(range(1, 21)))
        review = module.read(module.REVIEW)
        for q in self.records:
            self.assertEqual(q['answer'] + 1, review['answers'][q['number'] - 1])
            self.assertEqual(len(q['choiceNotes']), 4)
            self.assertFalse(q['verification']['expertReviewed'])
            self.assertEqual(q['verification']['pendingOriginalNumbers'], [])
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
        q = self.records[6]
        self.assertEqual(q['options'], ['3', '5', '8', '10'])
        self.assertEqual([int(f) - horizontal for f in q['options']], [-5, -3, 0, 2])
        self.assertEqual(q['answer'], 1)
        self.assertEqual(int(q['options'][q['answer']]), lower)
        self.assertIn('5~11 N', q['explanation'])
        self.assertIn('직전', q['explanation'])
        self.assertNotIn('최소', q['prompt'])
        self.assertEqual(len(q['media']), 1)
        self.assertTrue(all(lower <= f <= upper for f in [5, 8, 10]))

    def test_checked_authoring_matches_app_only_output(self):
        rows = module.read('mobile/content/questions.json')['questions']
        self.assertEqual([q for q in rows if q['id'].startswith('official-2021-national-mechanics-')], self.records)
        assets = module.read('mobile/content/assets.json')['images']
        self.assertEqual([a for a in assets if a['path'].startswith('images/national/2021/mechanics/')], self.images)


class MobileCivilDesignHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.records, cls.images = module.build(module.DESIGN_REVIEW)

    def test_twenty_original_keys_and_loss_table_associations(self):
        review = module.read(module.DESIGN_REVIEW)
        self.assertEqual([q['number'] for q in self.records], list(range(1, 21)))
        self.assertEqual([q['answer'] + 1 for q in self.records], review['answers'])
        self.assertEqual(len(self.images), 9)
        for q in self.records:
            self.assertEqual(q['verification']['paperReviewStatus'], 'complete-self-reviewed')
            self.assertEqual(q['verification']['pendingOriginalNumbers'], [])
            self.assertFalse(q['solution']['expertReviewed'])
        table, = [t for b in self.records[6]['content']['prompt'] for t in b if t['type'] == 'table']
        self.assertEqual(table['rows'][1], ['도입 중', '콘크리트의 탄성수축 손실', '27.0'])
        self.assertEqual([r[-1] for r in table['rows'][2:]], ['34.0', '49.0', '25.0'])
        equations = [t for b in self.records[5]['content']['prompt'] for t in b if t['type'] == 'equation']
        self.assertEqual(next(t['label'] for t in equations if t['sourceScript'] == 'SigmaW'), 'ΣW')

    def test_independent_design_calculations_and_stage_of_prestress_loss(self):
        self.assertAlmostEqual(15 * 2 / (1 + 50 * 600 / (200 * 300)), 20)
        self.assertEqual((720 - 34 - 49 - 25) / 720 * 100, 85)
        self.assertNotEqual((720 - 27 - 34 - 49 - 25) / 720 * 100, 85)
        self.assertEqual(300 / 3 * (1 + 6 * .5 / 3), 200)
        threshold = .75 * 120 / 2
        edge = (45 * 6 / 2 - threshold) / 45
        self.assertEqual(6 - 2 * edge, 2)
        self.assertAlmostEqual(.8 * .65 * (.85 * 30 * (500**2 - 50000) + 400 * 50000) / 1000, 13052)
        self.assertEqual(360000 / (12 * 400), 75)
        self.assertAlmostEqual(200 / math.sin(math.pi / 4), 200 * math.sqrt(2))
        self.assertEqual(20 * 20**2 / (8 * 2500), .4)
        self.assertEqual(600 * 1000**2 / 4, 1.5e8)
        self.assertEqual((.5 / 3 * 18 * 6**2) * 2 + (10 / 3 * 6) * 3, 276)

    def test_wrong_standard_hash_edition_or_clause_is_rejected(self):
        original_read = module.read
        for field, value in [('responseSha256', '0' * 64), ('documentYear', '2099'), ('revisionDate', '2099-01-01'), ('contentSeqs', ['missing'])]:
            review = copy.deepcopy(original_read(module.DESIGN_REVIEW))
            review['standardClauseChecks'][0][field] = value
            def read(path):
                return review if path == module.DESIGN_REVIEW else original_read(path)
            with self.subTest(field=field), patch.object(module, 'read', side_effect=read), self.assertRaises((AssertionError, ValueError)):
                module.build(module.DESIGN_REVIEW)

    def test_both_app_authoring_outputs_match_reproducible_source(self):
        rows = module.read('mobile/content/questions.json')['questions']
        self.assertEqual([q for q in rows if q['id'].startswith('official-2021-national-civil-')], self.records)
        assets = module.read('mobile/content/assets.json')['images']
        self.assertEqual([a for a in assets if a['path'].startswith('images/national/2021/civil/')], self.images)


class LocalCivilHistoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.mechanics, cls.figures = module.build(module.LOCAL_MECHANICS)
        cls.design, cls.diagrams = module.build(module.LOCAL_DESIGN)

    def test_local_keys_and_identity(self):
        for rows, answers in [(self.mechanics, '14412314223213323124'), (self.design, '24433231241214441342')]:
            self.assertEqual(''.join(str(q['answer'] + 1) for q in rows), answers)
            for n, q in enumerate(rows, 1):
                self.assertEqual(q['id'], f"official-2021-local-{q['subjectId']}-{n:02}")
                self.assertEqual((q['examId'], q['booklet'], q['examDate'], q['answerPublished']),
                                 ('local-9-2021', 'A', '2021-06-05', '2021-06-11'))
                self.assertEqual(len(q['choiceNotes']), 4)
                self.assertFalse(q['verification']['expertReviewed'])

    def test_influence_line_split_and_equations(self):
        self.assertEqual((len(self.figures), len(self.diagrams)), (24, 5))
        media = self.mechanics[2]['media']
        self.assertEqual([m['optionIndex'] for m in media], [None, 0, 1, 2, 3])
        self.assertEqual(len({m['path'] for m in media}), 5)
        self.assertIn('ωL^(3))/(6EI)', self.mechanics[19]['prompt'])
        self.assertIn('ωL^(4))/(8EI)', self.mechanics[19]['prompt'])
        self.assertIn('sinθ≃tanθ', self.design[8]['prompt'])
        self.assertEqual(self.design[8]['options'][1], '(1)/(12)(PeL^(2))/(EI)')

    def test_local_calculations(self):
        self.assertAlmostEqual(.6 / (1 + 2000 * 2000 / (200000 * 100)), .5)
        self.assertEqual(math.hypot(250 - 130, 2 * 235 - 250 - 130), 150)
        self.assertEqual(200 / (550 - 150), .5)
        self.assertGreater(550 * .15, 200 * .4)
        self.assertAlmostEqual(1/8 - (2/3)**4/8 - (2/3)**3/18, 163/1944)
        self.assertAlmostEqual(.45 * ((400/300)**2 - 1) * 25/500 * 100, 1.75)
        self.assertEqual(.85 * 1275 * 400 * (550 - 50) / 1e6, 216.75)
        self.assertAlmostEqual(min(math.pi * 19**2/4 * 120, 170 * 19 * 10)/1000, 32.3)
        self.assertAlmostEqual(.6 * 31.8 * 400 / 5, 1526.4)
        self.assertEqual(3400 * 400 * (550 - 50) / 1e6, 680)


class Civil2020Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.papers = [module.build(path) for path in module.REVIEWS_2020]

    def test_booklets_and_all_four_keys(self):
        keys = ['42343213221213433144', '42132423421231323421', '43411223221422133213', '12421124412233242143']
        for i, (rows, images) in enumerate(self.papers):
            self.assertEqual(''.join(str(q['answer'] + 1) for q in rows), keys[i])
            self.assertEqual(len(images), [18, 7, 19, 18][i])
            for n, q in enumerate(rows, 1):
                self.assertEqual(q['booklet'], '가' if i < 2 else 'B')
                self.assertEqual(q['examId'], 'national-9-2020' if i < 2 else 'local-9-2020')
                self.assertEqual(q['number'], n)
                self.assertEqual(len(q['choiceNotes']), 4)
                self.assertFalse(q['verification']['expertReviewed'])

    def test_formula_transcription_and_image_options(self):
        nm, nd, lm, ld = [rows for rows, _ in self.papers]
        self.assertIn('(M)/(EI)', nm[9]['options'][1])
        self.assertIn('≤', nd[0]['options'][3])
        self.assertIn('(200)/(f_(y))', nd[7]['options'][2])
        self.assertEqual(lm[7]['prompt'].count('ΔT'), 2)
        self.assertIn('(배근 철근량)/(소요 철근량)', ld[15]['prompt'])
        self.assertEqual([m['optionIndex'] for m in ld[11]['media']], [None, 0, 1, 2, 3])

    def test_calculations_at_exam_dates(self):
        self.assertEqual(84 * 3/7 / 2, 18)
        self.assertAlmostEqual((60/100000 + 40/40000) * 2000, 3.2)
        self.assertEqual(min(320-2*25, 320-3*25+2*80**2/(4*100))*10, 2700)
        self.assertEqual(3200 / 16 * (.43 + 350 / 700), 186)
        self.assertEqual(27 * (4/6) / (4/6 + 3/9) / 2, 9)
        self.assertAlmostEqual(360 * (5/6)**2, 250)
        self.assertAlmostEqual(1.3 * .6 * 25 * 500 / 5, 1950)
        self.assertEqual(.75 * 6 / 12 * (400**2)**2 / 1600 / 1e6, 6)


class Civil2019Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.papers = [module.build(path) for path in module.REVIEWS_2019]

    def test_booklets_and_all_four_keys(self):
        keys = ['43311241224132132321', '41333214242431243223', '23422434133423341214', '24342313313123314141']
        for i, (rows, images) in enumerate(self.papers):
            self.assertEqual(''.join(str(q['answer'] + 1) for q in rows), keys[i])
            self.assertEqual(len(images), [23, 5, 20, 6][i])
            for n, q in enumerate(rows, 1):
                self.assertEqual(q['booklet'], '나' if i < 2 else 'A')
                self.assertEqual(q['examId'], 'national-9-2019' if i < 2 else 'local-9-2019')
                self.assertEqual(q['number'], n)
                self.assertEqual(len(q['choiceNotes']), 4)
                self.assertFalse(q['verification']['expertReviewed'])


    def test_diagram_choices_and_geometry(self):
        nm, nd, lm, ld = [rows for rows, _ in self.papers]
        media = nm[3]['media']
        self.assertEqual([m['optionIndex'] for m in media], [None, 0, 1, 2, 3])
        self.assertEqual(len({m['path'] for m in media}), 5)
        for rows, numbers in [(nd, [4, 6, 7, 8, 9]), (ld, [8, 9, 12, 14, 15, 17])]:
            self.assertEqual([q['number'] for q in rows if q.get('media')], numbers)
        self.assertTrue(all(len(q['media']) == 1 for q in lm))

    def test_calculations(self):
        rb = (6*7 + 5*10) / 16
        self.assertEqual((11-rb, rb), (21/4, 23/4))
        self.assertEqual(2000*3000*(3*10000**2-4*3000**2)/(48*2e12), 16.5)
        self.assertEqual(10*210000*(200*100**3/12)/2000**2/1000, 8750)
        self.assertEqual(round(150*(4/3 + 2.5)/(20*6**2/6*2), 2), 2.40)
        self.assertAlmostEqual(.85*.8*35/255*3/7, .04)


class Civil2018Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.papers = [module.build(path) for path in module.REVIEWS_2018]

    def test_final_keys_and_voided_question(self):
        keys = ['14341122243112344324', '33224311214231344232', '23341242343211221231', '1413324X144422313231']
        for i, (rows, images) in enumerate(self.papers):
            self.assertEqual(''.join('X' if q.get('voided') else str(q['answer'] + 1) for q in rows), keys[i])
            for n, q in enumerate(rows, 1):
                self.assertEqual(q['booklet'], '가' if i < 2 else 'B')
                self.assertEqual(q['number'], n)
                self.assertEqual(len(q['choiceNotes']), 4)
                self.assertFalse(q['verification']['expertReviewed'])
        void = self.papers[3][0][7]
        self.assertIsNone(void['answer'])
        self.assertIsNone(void['solution']['answer'])
        self.assertIn('정답 없음', void['solution']['formula'])

    def test_full_originals(self):
        for rows, images in self.papers:
            self.assertEqual(len({a['path'] for a in images}), 20)
            for q, image in zip(rows, images):
                self.assertTrue(q['original']['includesChoices'])
                self.assertEqual(q['original']['format'], 'pdf')
                self.assertEqual(image['sourceSha256'], q['sourceSha256'])
                self.assertEqual(q['content']['prompt'][0][0]['path'], image['path'])
                self.assertEqual(q['media'][0]['path'], image['path'])
                self.assertTrue(image['lossless'])
                self.assertFalse(image['resized'])

    def test_changed_key_or_pixels_rejected(self):
        path = module.REVIEWS_2018[3]
        for change in ['key', 'pixels']:
            review = module.read(path)
            if change == 'key':
                review['answers'][7] = 2
            else:
                review['regions'][0]['pixels'][0] += 1
            with patch.object(module, 'read', return_value=review), self.assertRaises(AssertionError):
                module.build(path)

    def test_calculations(self):
        self.assertEqual(10*1.2 + 3*.4, 13.2)
        self.assertEqual((4050-1500)*300/(.85*30*200), 150)
        self.assertEqual(10*(190-50+44**2/(4*110)), 1444)
        self.assertAlmostEqual((200/200000 + 50/10000)*1000, 6)
        self.assertEqual(.75*(min(.6*400*800, .6*200*1300) + 400*200)/1000, 177)
        horizontal = (300e6/(300*500**2/6) - 12)/(1/(300*500) + 250/(300*500**2/6))
        self.assertAlmostEqual(horizontal/12000, 37.5)


class Civil2017Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.papers = [module.build(path) for path in module.REVIEWS_2017]

    def test_regular_booklets_and_final_keys(self):
        keys = ['23223442121233434124', '34112143124443331244', '31114213314434212244', '33124332113124142324']
        for i, (rows, images) in enumerate(self.papers):
            self.assertEqual(''.join(str(q['answer'] + 1) for q in rows), keys[i])
            self.assertEqual(len({a['path'] for a in images}), 20)
            for n, (q, image) in enumerate(zip(rows, images), 1):
                self.assertEqual(q['booklet'], '나' if i < 2 else 'B')
                self.assertEqual(q['examDate'], '2017-04-08' if i < 2 else '2017-06-17')
                self.assertEqual(q['number'], n)
                self.assertEqual(len(q['choiceNotes']), 4)
                self.assertFalse(q['verification']['expertReviewed'])
                self.assertTrue(q['original']['includesChoices'])
                self.assertEqual(q['original']['sha256'], image['sourceSha256'])
                self.assertEqual(q['content']['prompt'][0][0]['path'], image['path'])
                self.assertTrue(image['lossless'])

    def test_second_booklet_keys_rejected(self):
        for path, other in zip(module.REVIEWS_2017, ['33233412124232431124', '24142113121442334244',
                                                   '34111212314134312344', '32121333113424442224']):
            review = module.read(path)
            review['answers'] = list(map(int, other))
            with patch.object(module, 'read', return_value=review), self.assertRaises(AssertionError):
                module.build(path)

    def test_mechanics_and_design_calculations(self):
        self.assertEqual(1.5*15*16*1000/(400*600), 1.5)
        self.assertEqual(60*3-20*3**2/2, 90)
        self.assertEqual(.85*20*300*100/300, 1700)
        self.assertEqual(round(.65+.2*(.003*(500/(170/.85)-1)-.002)/.003, 3), .817)
        self.assertEqual(120*(1+2.5*500/200000/.003), 370)
        self.assertAlmostEqual(199800/(2*(1+(.0055/50)/.001)), 90000)
        self.assertEqual(10*6**3/(3*100000)*1000, 7.2)
        self.assertEqual(60*(5-.6)-.75*5*400*600/6000, 114)
        self.assertEqual((3000+2700)/(240-24*.5), 25)


if __name__ == '__main__':
    unittest.main()
