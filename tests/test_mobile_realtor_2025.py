# coding: utf-8
import importlib.util,re,hashlib,json,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2025RealtyTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2025-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_original_pdf_key_and_all_forty_reviewed_choice_sets(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);rows=[q for q in rows if q['number']<=40];self.assertEqual(len(rows),40);self.assertEqual(self.k['answers'][:40],[1,1,3,3,4,3,5,1,3,5,1,5,2,1,4,2,5,3,2,2,4,2,4,5,5,1,3,4,2,3,2,3,5,1,2,5,4,4,3,1]);self.assertEqual(self.r['examDate'],'2025-10-25');self.assertEqual(self.r['answerPublished'],'2025-11-26');self.assertEqual(len(m.fitz.open(ROOT/self.r['sourceFile'])),12)
  for q in rows:self.assertEqual(q['subjectId'],'realtor-realty');self.assertEqual(len(q['options']),5);self.assertEqual(len(q['choiceNotes']),5);self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_image_glyph_original_requires_visual_correction_and_preserved_local_ocr(self):
  t=self.r['transcriptionEvidence'];raw=m.common.preserved(t['rawFile'],t['sha256'],'data/staging/realtor-2025/');records=[json.loads(x)for x in raw.read_text().splitlines()];self.assertEqual(len(records),32);self.assertTrue(t['ocrAloneApprovesNothing']);self.assertTrue(set(range(1,7))<=set(self.r['visuallyInspectedPages']));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertLess(len(doc[0].get_text()),200);self.assertGreater(len(doc[0].get_images()),100)
  for q in self.q.values():self.assertRegex(q['ocrCandidateSha256'],r'^[a-f0-9]{64}$');self.assertEqual(q['transcriptionMethod'],'local-ocr-with-complete-visual-correction');m.common.source_regions(doc,q)
  self.assertIn('40%이하',re.sub(r'\s','',self.q[31]['prompt']));self.assertIn('甲',self.q[31]['prompt']);self.assertIn('ㄱ, ㄷ, ㅁ',self.q[19]['options'][1]);self.assertNotIn('중개에관련되는가정',re.sub(r'\s','',self.q[40]['options'][4]))
 def test_all_statutory_evidence_dates_hashes_and_selected_annex(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2025-10-25');self.assertLessEqual(e['observedEffectiveDate'],'2025-10-25');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  self.assertIn('나.다중주택',self.text(3,'건축법 시행령','별표 1'));self.assertIn('2025.10.1.',self.text(3,'건축법 시행령','별표 1'));self.assertIn('차입하거나사채를발행할수있다',self.text(33,'부동산투자회사법','29'));self.assertIn('7월1일',self.text(38,'부동산 가격공시에 관한 법률 시행령','16'))
 def test_huff_weights_and_horizontal_demand_sum(self):
  old=[Decimal(a)/(Decimal(d)**2)for a,d in [(500,5),(2000,10),(1000,5)]];new=[Decimal(a)/(Decimal(d)**2)for a,d in [(2500,5),(2000,10),(1000,5)]];market=Decimal(400000000)/(old[0]/sum(old));self.assertEqual(market*new[0]/sum(new),1000000000)
  for price in [0,20,80,100]:quantity=(100-price)+(100-price)/2;self.assertAlmostEqual(100-2*quantity/3,price)
  q=self.q[11];self.assertEqual(len(q['content']['options']),5);self.assertIn('mfrac',str(q['content']));self.assertEqual([t for p in self.q[16]['content']['prompt']for t in p if t['type']=='table'][0]['rows'][1],['매장면적(2022년 기준)','500m²','2,000m²','1,000m²'])
 def test_leverage_rent_ceiling_and_debt_constraints(self):
  self.assertEqual((1000-2*120)-(100+4*120),180);self.assertEqual(Decimal(40000000-32000000+40000000)/Decimal(160000000),Decimal('.3'));self.assertEqual(min(400000000*.6,70000000*.4/.2)-50000000,90000000);self.assertEqual((900000000-9*30000000)*.03,18900000);self.assertEqual(2000*.8*60000*.9*.5,43200000);self.assertEqual(round(1/.7,2),1.43)
 def test_comparable_land_uses_zoning_rate_and_depreciation_uses_six_years(self):
  price=Decimal(5000000)*Decimal('1.05')*Decimal('.95')*Decimal('1.08')*Decimal('1.60');self.assertEqual(price,8618400);value=Decimal(1400000)*Decimal('1.25')*200*(1-Decimal(6)/50);self.assertEqual(value,308000000);self.assertEqual(self.q[37]['answer'],4);self.assertEqual(self.q[39]['answer'],3)
 def test_appraisal_methods_and_income_vs_cost_rent_are_not_reversed(self):
  self.assertIn('수익분석법',self.text(35,'감정평가에 관한 규칙','2'));self.assertIn('기초가액',self.text(35,'감정평가에 관한 규칙','2'));self.assertIn('임대사례비교법',self.text(40,'감정평가에 관한 규칙','22'));self.assertIn('수익환원법',self.text(40,'감정평가에 관한 규칙','19'));self.assertIn('거래사례비교법',self.text(40,'감정평가에 관한 규칙','18'));self.assertEqual(self.q[40]['answer'],1)
