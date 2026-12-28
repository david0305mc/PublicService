# coding: utf-8
import importlib.util,re,unittest
from decimal import Decimal,ROUND_HALF_EVEN
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
sp=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)
class Realtor2025TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2025-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,art):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==art);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_all_forty_keys_and_complete_annual_two_hundred(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),40);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertEqual(self.k['answers'],[1,1,1,4,1,2,4,5,3,3,5,4,1,4,4,2,5,3,3,1,2,1,2,5,5,5,5,5,4,1,3,3,4,4,5,2,2,1,3,2]);doc=m.fitz.open(ROOT/self.r['sourceFile'])
  for q in rows:
   self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['subjectNumber'],q['number']);self.assertEqual(q['answerPage'],2);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed']);self.assertEqual(len(q['choiceNotes']),5);m.common.source_regions(doc,self.q[q['number']])
  self.assertEqual(sum(len(m.common.read(p)['questions'])for p in m.REVIEW_FILES if '/2025-'in p),200)
 def test_primary_law_case_and_formula_hashes(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2025-10-25');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2025-10-25');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
 def test_rounding_uses_measured_tail_and_original_continuations(self):
  self.assertEqual(Decimal('928.651').quantize(Decimal('0.1'),rounding=ROUND_HALF_EVEN),Decimal('928.7'));self.assertEqual(self.q[4]['options'][3],'928.7㎡');self.assertIn('0.05제곱미터를초과',self.text(4,'공간정보의 구축 및 관리 등에 관한 법률 시행령','60'))
  for n in [5,12,28,33,38]:self.assertEqual(len(self.q[n]['continuationBounds']),1)
  self.assertIn('광역철도',self.q[5]['options'][1]);self.assertTrue(self.q[33]['options'][2].endswith('신고하여야 한다.'));self.assertTrue(self.q[38]['options'][1].endswith('해당한다.'))
 def test_farm_certificate_holding_and_trust_registry_exceptions(self):
  e=next(e for e in self.q[15]['legalEvidence']if e.get('sourceType')=='court-decision');self.assertIn('2014두36518',e.get('caseNumber',e.get('article','')));s=re.sub(r'\s','',(ROOT/e['textFile']).read_text());self.assertIn('소유권을취득하지못',s);self.assertEqual(self.q[15]['answer'],4);self.assertIn('합유',self.text(22,'부동산등기법','84'));self.assertIn('수탁자의변경으로인한이전등기',self.text(22,'부동산등기법','85-2'));self.assertIn('임차권설정등기',self.text(23,'부동산등기규칙','148'))
 def test_penalty_original_forty_percent_and_trust_tax_timing(self):
  self.assertIn('100분의40',self.q[26]['options'][1]);self.assertIn('100분의40',self.text(26,'지방세기본법','53'));self.assertIn('미리알고',self.text(26,'지방세기본법','57'));self.assertIn('신탁설정일이후',self.text(28,'지방세법','119-2'));self.assertIn('설정일 전',self.q[28]['choiceNotes'][4])
 def test_exam_year_ratio_and_renovation_exemption_use_correct_base(self):
  s=self.text(31,'지방세법 시행령','109');self.assertIn('2025년도',s);self.assertIn('6억원을초과하는주택:시가표준액의100분의45',s);s=self.text(32,'지방세법 시행령','12-2');self.assertIn('개수로인한취득당시',s);self.assertIn('시가표준액이9억원이하',s);self.assertEqual(self.q[31]['answer'],3);self.assertEqual(self.q[32]['answer'],3)
 def test_burdened_gift_apportions_acquisition_and_unregistered_exception(self):
  debt=Decimal(200000000);gift=Decimal(1000000000);cost=Decimal(500000000);self.assertEqual(debt-cost*debt/gift,Decimal(100000000));self.assertEqual(self.q[40]['options'][1],'1억원');self.assertIn('甲의 동생인 거주자 乙',self.q[40]['prompt']);self.assertIn('채무액/증여가액',self.text(40,'소득세법 시행령','159 취득가액 산식'));self.assertIn('토지구획환지처분공고전에',self.text(39,'소득세법 시행령','168'));self.assertIn('공고 후',self.q[39]['explanation'])
