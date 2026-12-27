"""2020 official originals, historical receipts and independently recomputed finance."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal as D
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('realtor2020',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2020Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2020-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def test_official_final_key_coverage_and_honest_review_flags(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[5,4,3,3,1,5,5,1,3,3,2,2,2,4,1,1,4,2,3,5,4,1,3,1,4,2,3,5,5,2,4,2,4,3,3,5,1,4,2,1]);self.assertEqual(self.k['answers'][78],[2,4]);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-31-stage1-A-');self.assertEqual(len(rows),80)
  for q in rows:
   self.assertEqual(q['examDate'],'2020-10-31');self.assertEqual(q['answerPage'],1);self.assertEqual(q['booklet'],'A');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed'])
 def test_original_prompts_and_two_hundred_choices_with_explicit_formula_transcriptions(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)))
  for q in self.r['questions']:
   text=doc[q['page']-1].get_text(clip=m.fitz.Rect(q['bounds']),sort=True);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number'])
   if q['number']!=10:self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   if q['number']not in [8,30]:
    for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i))
  for n in [8,10,30]:self.assertTrue(self.q[n]['formulaTranscriptionSelfChecked'])
  self.assertIn('(3/2)P',self.q[10]['prompt']);self.assertIn('1/2',self.q[8]['options'][0])
 def test_demand_supply_and_revenue_are_recomputed(self):
  self.assertEqual((150-30)/3,self.q[8]['numericCheck']['oldPrice']);self.assertEqual((150-30)/4,self.q[8]['numericCheck']['newPrice']);self.assertEqual(D(1)/2,D(self.q[8]['numericCheck']['newInverseSupplySlope']))
  price=D(600)/(2*D('1.5'));self.assertEqual(price,200);self.assertEqual(600-D('1.5')*price,self.q[10]['numericCheck']['optimalQuantity'])
  pv=10000000*D('.95')+12000000*D('.90');self.assertEqual(pv,20300000);self.assertEqual(pv/(pv*D('.8')),D(self.q[27]['numericCheck']['profitabilityIndex']))
  self.assertEqual(1000*300000-(55000000-1000*50000)/D('.05'),self.q[29]['numericCheck']['breakEvenSalesWon'])
 def test_monthly_annuity_math_tree_matches_sum_of_sixty_month_end_payments(self):
  q=self.q[30];self.assertEqual(len(q['content']['options']),5)
  def ev(t):
   kind=t[0]
   if kind=='mn':return D(t[1].replace(',',''))
   if kind=='mfrac':return ev(t[1])/ev(t[2])
   if kind=='msup':return ev(t[1])**int(ev(t[2]))
   self.assertEqual(kind,'mrow');pieces=[x for x in t[1:]if x!=['mo','(']and x!=['mo',')']];value=ev(pieces[0])
   for i in range(1,len(pieces),2):
    op=pieces[i][1];right=ev(pieces[i+1]);value=value+right if op=='+'else value-right if op=='-'else value*right
   return value
  values=[ev(o[0][0]['math'])for o in q['content']['options']];i=D('.03')/12;expected=sum(D(500000)*(1+i)**k for k in range(60));self.assertAlmostEqual(values[1],expected,places=15);self.assertEqual(q['answer'],2)
  for j in [0,2,3,4]:self.assertGreater(abs(values[j]-expected),D(1000))
 def test_amortization_loan_caps_cost_and_sales_comparison(self):
  annual=D(400000000)*D('.09');rate=(annual-10000000)/400000000;self.assertEqual(rate,D('.065'));self.assertEqual(annual-D(390000000)*rate,self.q[31]['numericCheck']['secondPrincipalWon'])
  self.assertEqual(min(D(300000000)*D('.5'),D(50000000)*D('.4')/D('.1'))-50000000,self.q[34]['numericCheck']['additionalLoanWon'])
  replacement=D(60000000)*110/100;self.assertEqual(replacement-replacement*D('.9')/40*2,self.q[38]['numericCheck']['valueWon']);self.assertEqual(D(240000000)/120*110*D('1.05')*D('1.03'),self.q[39]['numericCheck']['valueWon'])
 def test_every_primary_receipt_is_preserved_and_predates_exam(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2020-10-31');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2020-10-31')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  e=next(e for e in self.q[2]['legalEvidence']if e.get('sourceType')=='official-classification');text=(ROOT/e['textFile']).read_text();self.assertIn('68222',text);self.assertIn('6812',text)
  self.assertIn('1984',self.q[23]['explanation']);self.assertIn('1995',self.q[23]['explanation']);self.assertIn('1998',self.q[23]['explanation']);self.assertIn('2006',self.q[23]['explanation'])
 def test_exam_date_officetel_exclusion_and_valuation_method_distinctions(self):
  self.assertIn('소급하지',self.q[33]['explanation']);self.assertEqual(self.q[33]['answer'],4);self.assertIn('경제적 가치',self.q[36]['explanation']);self.assertIn('거래사례비교법',self.q[40]['explanation']);self.assertEqual(self.q[40]['answer'],1)
 def test_wrong_key_future_receipt_and_false_complete_claim_are_rejected(self):
  for kind in ['answer','future','complete','pending']:
   r=copy.deepcopy(self.r)
   if kind=='answer':r['questions'][0]['answer']=1
   if kind=='future':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2020-11-01'
   if kind=='complete':r['fullPaperReviewed']=False
   if kind=='pending':r['pendingOriginalNumbers']=[80]
   with self.subTest(kind=kind),self.assertRaises(ValueError):m.validate(r,self.k)
 def test_civil_multiple_answers_and_all_forty_final_keys(self):
  self.assertEqual(self.k['answers'][40:],[3,3,2,3,2,1,4,5,4,4,2,5,2,5,1,1,4,3,1,5,4,2,4,3,5,2,3,2,3,2,4,1,5,3,1,5,1,3,[2,4],5]);self.assertEqual(self.q[79]['answer'],[2,4]);self.assertIn('추정하여 단정하지 않는다',self.q[79]['choiceNotes'][3]);_,rows=m.paper_rows(self.r);self.assertEqual(rows[78]['acceptedAnswers'],[1,3])
  for a in [2,4,[4,2],[2,2],[]]:
   r=copy.deepcopy(self.r);r['questions'][78]['answer']=a
   with self.subTest(answer=a),self.assertRaises(ValueError):m.validate(r,self.k)
 def test_2020_shared_property_case_and_historical_lease_rules(self):
  expected={43:'2015다78703',46:'94다20617',47:'2002다28340',50:'2001다44291',52:'2015다36167',53:'2010다28604',56:'2018다287522',57:'2005다75910',58:'2006다586',59:'2012다17479',60:'2017마1093',62:'2016다234043',69:'92다41559',75:'2005다4529',76:'93다4083',79:'2006다56299'}
  for n,case in expected.items():
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==case);self.assertLessEqual(e['decisionDate'],'2020-10-31');self.assertIn(case,re.sub(r'\s','',(ROOT/e['rawFile']).read_text()))
  self.assertIn('2020-05-21',self.q[56]['choiceNotes'][4]);self.assertIn('공동사용',self.q[56]['choiceNotes'][4]);self.assertIn('선이행',self.q[75]['choiceNotes'][2]);self.assertIn('제547조',self.q[70]['choiceNotes'][4]);self.assertIn('제13조 제3항',self.q[77]['choiceNotes'][1])
 def test_future_civil_case_and_missing_evidence_are_rejected(self):
  for kind in ['future','missing']:
   r=copy.deepcopy(self.r);q=r['questions'][55]
   if kind=='future':next(e for e in q['legalEvidence']if e.get('caseNumber')=='2018다287522')['decisionDate']='2020-11-01'
   else:q['legalEvidence']=[]
   with self.subTest(kind=kind),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
