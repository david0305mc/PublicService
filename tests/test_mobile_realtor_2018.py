"""Independent original-text, calculation and historical-evidence checks for 2018."""
import copy,importlib.util,json,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history2018',ROOT/'scripts/prepare-mobile-realtor-history.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2018Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2018-stage1-a-review.json')
  self.k=m.common.read(self.r['keyFile'])
  self.rows={q['number']:q for q in self.r['questions']}
 def test_booklet_originals_final_key_and_subject_coverage(self):
  m.validate(self.r,self.k)
  self.assertEqual(self.r['examDate'],'2018-10-27');self.assertEqual(self.r['booklet'],'A')
  self.assertEqual(len(self.k['answers']),80);self.assertEqual(sorted(self.rows),list(range(1,81)))
  self.assertEqual(self.r['pendingOriginalNumbers'],[])
  self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-29-stage1-A-')
  self.assertTrue(all(q['subjectId']==('realtor-realty'if q['number']<=40 else'realtor-civil')and q['year']==2018 and q['verification']['subjectReviewStatus']=='complete-self-reviewed'and q['verification']['paperReviewStatus']=='complete-self-reviewed'for q in rows))
  self.assertEqual(rows[0]['id'],'realtor-29-stage1-A-01');self.assertEqual(rows[-1]['id'],'realtor-29-stage1-A-80')
 def test_every_prompt_and_four_hundred_choices_match_the_pdf_independently(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile'])
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s))
  for q in self.r['questions']:
   regions=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[])
   text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions)
   parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number'])
   self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(original,own)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(original),norm(own),(q['number'],i+1))
  self.assertEqual(self.rows[11]['continuationBounds'][0]['page'],2)
  self.assertEqual(self.rows[26]['continuationBounds'][0]['page'],4)
 def test_calculations_use_original_given_values_and_correct_periods(self):
  c=lambda n:self.rows[n]['numericCheck']
  self.assertEqual((-4)/5,c(7)['crossElasticity']);self.assertEqual(1/(1/2),c(7)['aSupplySlope'])
  self.assertEqual((-1-(-0.6*5))/0.5,c(10)['incomeChangePercent'])
  self.assertAlmostEqual((605_000_000-(605_000_000+302_500_000)/2)/1.1**2,c(14)['informationValue'])
  self.assertEqual((30_000_000+1_000_000_000*0.02)/1_000_000_000,c(24)['noDebtReturn'])
  self.assertEqual((30_000_000+20_000_000-500_000_000*0.04)/500_000_000,c(24)['halfDebtReturn'])
  gross=1_500_000_000/6;expense=gross*0.4;noi=gross-expense;after=noi-60_000_000-10_000_000
  self.assertEqual(gross,c(28)['effectiveGrossIncome']);self.assertEqual(1_500_000_000/noi,c(28)['netIncomeMultiplier'])
  self.assertEqual((expense+60_000_000)/gross,c(28)['breakEvenRatio']);self.assertEqual(400_000_000/after,c(28)['afterTaxCashFlowMultiplier'])
  balance=400_000_000;payment=balance*0.087;principal=[];interest=[]
  for _ in range(3):
   interest.append(balance*0.06);principal.append(payment-interest[-1]);balance-=principal[-1]
  self.assertEqual(principal[1],c(34)['secondPrincipal']);self.assertEqual(interest[2],c(34)['thirdInterest'])
  self.assertAlmostEqual(1.05*0.97*1.04,c(36)['product']);self.assertEqual(round(1.05*0.97*1.04,3),c(36)['rounded'])
  self.assertEqual(round(300_000_000*1.05**2*(1-2/50)),c(39)['value'])
  self.assertEqual(300_000_000//100*104//100*95//100*120,c(40)['value'])
 def test_historical_statutes_and_repeals_are_preserved_with_real_dates(self):
  for n in [3,5,18,20,21,22,31,32,35,37,38,39,40]:
   self.assertTrue(self.rows[n]['legalEvidence'],n)
   for e in self.rows[n]['legalEvidence']:
    path=m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    self.assertEqual(e['asOf'],self.r['examDate'])
    observed=e['decisionDate']if e.get('sourceType')=='court-decision'else e['observedEffectiveDate']
    self.assertLessEqual(observed,self.r['examDate']);self.assertTrue(path.read_bytes())
  repeal=next(e for e in self.rows[18]['legalEvidence']if e.get('sourceType')=='official-repeal-statute')
  text=(ROOT/repeal['rawFile']).with_suffix('.txt').read_text();self.assertIn('토지초과이득세법은 이를 폐지한다',text)
  self.assertEqual(repeal['observedEffectiveDate'],'1998-12-28')
  reit=next(e for e in self.rows[31]['legalEvidence']if e['article']=='19')
  self.assertIn('최저자본금 이상을 갖추기 전에는',(ROOT/reit['textFile']).read_text())
 def test_wrong_booklet_key_future_evidence_and_overclaimed_paper_are_rejected(self):
  for change in ['booklet','answer','future','pending','complete']:
   r=copy.deepcopy(self.r)
   if change=='booklet':r['booklet']='B'
   if change=='answer':r['questions'][0]['answer']=5
   if change=='future':r['questions'][2]['legalEvidence'][0]['observedEffectiveDate']='2018-10-28'
   if change=='pending':r['pendingOriginalNumbers'].append(41)
   if change=='complete':r['fullPaperReviewed']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
 def test_all_civil_law_and_case_receipts_precede_the_exam(self):
  for n in range(41,81):
   q=self.rows[n];self.assertTrue(q['legalEvidence']);self.assertEqual(q['answer'],self.k['answers'][n-1])
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    observed=e['decisionDate']if e.get('sourceType')=='court-decision'else e['observedEffectiveDate']
    self.assertLessEqual(observed,self.r['examDate']);self.assertEqual(e['asOf'],self.r['examDate'])
  for n in [44,51,58,65]:self.assertEqual(len(self.rows[n]['continuationBounds']),1)
  self.assertEqual(self.rows[53]['answer'],3)
  e=next(e for e in self.rows[53]['legalEvidence']if e.get('caseNumber')=='2017마1093')
  self.assertEqual(e['decisionDate'],'2018-01-25')
  self.assertIn('전세권 존속기간이 시작되기 전에',(ROOT/e['textFile']).read_text())
 def test_remaining_joint_mortgage_limit_is_independently_calculated(self):
  q=self.rows[63];c=q['numericCheck'];remaining=120_000_000-80_000_000
  self.assertEqual(remaining,c['remainingMaximum']);self.assertEqual(min(remaining,55_000_000),c['preferredDistribution'])
  self.assertEqual(q['answer'],2);self.assertEqual(c['preferredDistribution'],40_000_000)
  e=next(e for e in q['legalEvidence']if e.get('caseNumber')=='2013다16992')
  self.assertEqual(e['decisionDate'],'2017-12-21')
  self.assertIn('최초의 채권최고액에서',(ROOT/e['textFile']).read_text())
 def test_housing_shop_and_enforcement_rules_use_the_historical_scope(self):
  q=self.rows[61]
  self.assertEqual({e['caseNumber']for e in q['legalEvidence']if e.get('sourceType')=='court-decision'},{'2005다22688','2011다55214','2008다70763','2009다19246'})
  self.assertEqual(q['answer'],3)
  e=next(e for e in self.rows[79]['legalEvidence']if e.get('article')=='10-4')
  text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('1년 6개월 이상',text)
  self.assertEqual(e['observedEffectiveDate'],'2018-10-16')
  self.assertEqual(self.rows[79]['answer'],5)
  self.assertIn('2년',self.rows[78]['choiceNotes'][0])
 def test_post_exam_judgment_cannot_validate_a_2018_explanation(self):
  r=copy.deepcopy(self.r);e=next(e for q in r['questions']if q['number']==63 for e in q['legalEvidence']if e.get('sourceType')=='court-decision')
  e['decisionDate']='2018-10-28'
  with self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
