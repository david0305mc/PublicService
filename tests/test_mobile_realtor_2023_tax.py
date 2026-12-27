import importlib.util,re,unicodedata,unittest
from decimal import Decimal,ROUND_HALF_EVEN
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2023TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2023-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_forty_complete_originals_and_two_primary_dual_answers(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),40);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
  for n,choices in [(22,[2,5]),(28,[3,5])]:self.assertEqual(self.k['answers'][n-1],choices);self.assertEqual(self.q[n]['officialDecisionCheck']['acceptedChoices'],choices);self.assertFalse(self.q[n]['officialDecisionCheck']['inferDecisionReason'])
 def test_original_prompts_and_all_choices_match_independent_pdf(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s))
  for q in self.q.values():
   text='\n'.join(doc[e['page']-1].get_text(clip=m.fitz.Rect(e['bounds']),sort=True)for e in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_half_even_rounding_and_small_home_exclusion(self):
  d=self.q[4]['numericCheck'];self.assertEqual(Decimal(d['measuredSquareMeters']).quantize(Decimal('0.1'),rounding=ROUND_HALF_EVEN),Decimal(d['registeredSquareMeters']));self.assertIn('짝수이면버리고',self.text(4,'공간정보의 구축 및 관리 등에 관한 법률 시행령','60'));d=self.q[35]['numericCheck'];self.assertEqual(d['countForDeemedRent'],2);self.assertEqual(d['deemedRentWon'],0);self.assertEqual(d['monthlyRentWon']*12,18000000);self.assertIn('40제곱미터이하',self.text(35,'소득세법','25'));self.assertIn('2억원이하',self.text(35,'소득세법','25'))
 def test_high_price_tax_uses_actual_values_deductions_and_native_tables(self):
  d=self.q[40]['numericCheck'];gain=d['saleWon']-d['acquisitionWon']-d['costsWon'];taxable=Decimal(gain)*(d['saleWon']-d['highPriceThresholdWon'])/d['saleWon'];income=taxable*(1-Decimal(d['longTermDeductionRate']));self.assertEqual(taxable,260000000);self.assertEqual(income-d['basicDeductionWon'],153500000)
  for n in [35,40]:self.assertEqual(len([t for p in self.q[n]['content']['prompt']for t in p if t['type']=='table']),1)
  self.assertEqual(self.q[35]['content']['prompt'][1][0]['rows'][2],['B주택(40m²)','1억원','-','2억원'])
 def test_registration_and_tax_exceptions_use_exam_day_primary_text(self):
  self.assertIn('5개이상',self.text(17,'부동산등기법','78'));self.assertIn('소유권보존등기를신청',self.text(22,'부동산등기법','47'));self.assertIn('그등기일또는등록일',self.text(28,'지방세법 시행령','20'));self.assertIn('소유권이전고시일의다음날',self.text(28,'지방세법 시행령','20'));self.assertIn('해당연도에만적용',self.text(31,'지방세법','111'));self.assertIn('7월16일부터7월31일까지',self.text(32,'지방세법','115'));self.assertIn('등기소에이의신청서를제출',self.text(20,'부동산등기법','101'))
 def test_all_primary_evidence_hashes_dates_and_provenance(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2023-10-28');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2023-10-28');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
  self.assertEqual({e['caseNumber']for e in self.q[23]['legalEvidence']if e.get('sourceType')=='court-decision'},{'83다카1152','2000다73445','2012마1206'})
