import importlib.util
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts'))
spec = importlib.util.spec_from_file_location('seven', ROOT/'scripts/prepare-mobile-seven.py')
seven = importlib.util.module_from_spec(spec)
spec.loader.exec_module(seven)


class Seven(unittest.TestCase):
    def test_review_preserves_existing_webp(self):
        from unittest.mock import patch
        with patch.object(Path, 'write_bytes', side_effect=AssertionError('기존 이미지 덮어쓰기')):
            seven.build('taxfull')

    def test_answer_and_crop(self):
        stored = {q['id']: q for q in seven.read('mobile/content/questions.json')['questions']}
        images = {a['path']: a for a in seven.read('mobile/content/assets.json')['images']}
        keys = {
            'penology': '2121413144434222323314421',
            'procedure': '2122323314321231442441343',
            'criminal': '2412433233243241214241343',
            'publicadmin': '1124121243244333221443423',
            'publiclaw': '1343241341322324243234431',
            'personnel': '2134343221412142343123113',
            'psychology': '4431432343233213411241231',
            'pedagogy': '2324143141113124432323341',
            'election': '4321324121434223314214233',
            'disasterlaw': '4431111212232432431344144',
            'urban': '2314413111322334242332244',
            'safety': '3243421421343212134343224',
            'disaster': '4112434112144214323333212',
            'landscape': '2434333232221444133221141',
            'forestry': '2424411313214113214222323',
            'silviculture': '2343343144213142124341412',
            'soilscience': '3314322444232422211432111',
            'foodcrops': '3221131123424133214443132',
            'cultivation': '4142313241242132314112214',
            'biointro': '2242441113313424314313212',
            'ecology': '2124124244333313422243121',
            'envplan': '1431142313324422343442131',
            'enveng': '4442221421441343221322131',
            'reactions': '4332341222123142241143331',
            'transport': '2131432342423134224432311',
            'chemthermo': '4331321421414324234341231',
            'chemintro': '1322212434332214431342112',
            'soilmechanics': '3332114234232132231134242',
            'hydraulics': '2314433231221121124241312',
            'mechanicsfull': '4323413241443211442311222',
            'archwork': '2113123114423122344234214',
            'archstructure': '4121213222424333114341423',
            'archplan': '3222344123134341123322143',
            'artificialintelligence': '4421313212341431324123231',
            'algorithms': '2144314321131432232432143',
            'security': '1233241233124414343134322',
            'software': '3221233441213442422143323',
            'database': '4432114241122231432233144',
            'structures': '3213242121343443443223123',
            'electroniccircuits': '4323432113334113412242143',
            'communications': '1421332234144131441312312',
            'control': '3442423212432341123113123',
            'design': '3321213131443221244344123',
            'machining': '2441223311214423411224343',
            'machines': '3113124243443321413322143',
            'circuits': '3431323131422124412132432',
            'electromagnetism': '3322232232114243314441424',
            'physics': '3243443413221243331414214',
            'correctionfull': '4241343424321111223243331',
            'trade': '3334223411243241343422314',
            'customsfull': '3424131313324341342412314',
            'taxfull': '2142244421132441323313233',
            'accounting': '1342422241132123243431231',
            'civilprocedure': '1142234223443141213213234',
            'civillaw': '2411434422124223344142312',
            'politics': '3231224344314312312131412',
            'internationalfull': '3144214411314223321344134',
            'statistics': '1233441233441221124213444',
            'business': '3123413112313424232332424',
            'labor': '4214422141332413242232331',
            'economics': '2213413233143243214234214',
            'constitution': '2341214133443231322314442',
        }
        self.assertEqual(set(keys), set(seven.PAPERS))
        local_keys = {
            'economics': '13432144232422232111',
            'korean': '33222341134443211434',
            'labor': '23313221134134424423',
            'physics': '22312143434213421443',
            'biointro': '13442114234123243431',
            'regional': '24431224313322113134',
            'developmentlocal': '24132144433412423311',
            'publiclaw': '23131234423424141231',
            'publicadmin': '23424114114324332124',
            'constitution': '11223433314321442144',
            'chemintro': '31124432212311233432',
        }
        self.assertEqual(set(local_keys), set(seven.LOCAL))
        for local, subject, answers in [
            (flag, key, value)
            for flag, group in [(False, keys), (True, local_keys)]
            for key, value in group.items()
        ]:
            with self.subTest(subject=subject, local=local):
                rows, assets = seven.build(subject, local)
                numbers = [i for i in range(1, len(answers) + 1)
                           if local or (subject, i) != ('hydraulics', 21)]
                self.assertEqual([q['number'] for q in rows], numbers)
                if subject == 'silviculture':
                    self.assertTrue(all(not q['verification']['pendingOriginalNumbers'] for q in rows))
                    restored = stored['official-2026-national7-silviculture-24']
                    self.assertEqual(restored['answer'], 0)
                    self.assertIn('2026년 7월 9일', restored['explanation'])
                    self.assertIn('서어나무', restored['explanation'])
                    self.assertIn('2023년', restored['explanation'])
                    self.assertEqual(len(restored['references']), 2)
                if subject == 'hydraulics':
                    self.assertNotIn('official-2026-national7-hydraulics-21', stored)
                    self.assertTrue(all(q['verification']['pendingOriginalNumbers'] == [21] for q in rows))
                self.assertEqual(len(assets), len(rows))
                for a in assets:
                    self.assertTrue(a['lossless'])
                    self.assertEqual(images[a['path']], a)
                for q in rows:
                    self.assertEqual(q, stored[q['id']])
                    self.assertEqual(q['verification']['originalQuestionCount'], len(answers))
                    self.assertEqual(q['answer'] + 1, int(answers[q['number'] - 1]))
                    self.assertEqual(len(q['choiceNotes']), 4)
                    self.assertFalse(q['verification']['expertReviewed'])

    def test_local_economics_duplicate_must_match(self):
        r = seven.read('mobile/content/reviews/economics-2026-local7-economics.json')
        r['samePaper']['serial'] = 2
        with self.assertRaisesRegex(ValueError, '중복 시험지'):
            seven.validate(r)

    def test_missing_continuation_rejected(self):
        r = seven.read('mobile/content/reviews/algorithms-2026-national7-algorithms.json')
        del r['regions'][18]['continuation']
        with self.assertRaisesRegex(ValueError, '문항 영역'):
            seven.validate(r)

    def test_constitution_evidence(self):
        r = seven.read('mobile/content/reviews/constitution-2026-national7-constitution.json')
        self.assertEqual(r['solutions'][19]['evidence'][0]['date'], '2026-01-02')
        r['solutions'][3]['evidence'][0]['date'] = '2026-09-20'
        with self.assertRaisesRegex(ValueError, '시험일 이후'):
            seven.validate(r)

    def test_modified_key_rejected(self):
        r = seven.read('mobile/content/reviews/constitution-2026-national7-constitution.json')
        r['answers'][0] = 1
        with self.assertRaisesRegex(ValueError, '25개 정답'):
            seven.validate(r)
