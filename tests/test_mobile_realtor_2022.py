# coding: utf-8
"""2022 realty: final all-answer key, exact original text and independent calculations."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal as D
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('realtor2022',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2022RealtyTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2022-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_official_keys_original_ids_and_honest_review_flags(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[3,1,4,4,2,4,4,2,2,[1,2,3,4,5],5,3,1,3,5,1,3,3,2,5,5,1,3,1,5,4,1,5,4,1,5,4,1,2,4,4,3,2,2,3]);self.assertEqual(self.k['answers'][55],[3,5]);self.assertEqual(self.r['examDate'],'2022-10-29');self.assertEqual(self.r['answerPublished'],'2022-11-30');self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed']);prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-33-stage1-A-');self.assertEqual(len([q for q in rows if q['number']<=40]),40);self.assertEqual(rows[9]['acceptedAnswers'],[0,1,2,3,4])
  for q in rows[:40]:self.assertEqual(q['subjectId'],'realtor-realty');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_original_forty_prompts_options_and_question24_continuation(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertTrue(set(range(1,7))<=set(self.r['visuallyInspectedPages']));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[24])
  for q in self.q.values():
   regs=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];t='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number'])
   if q['number']!=8:self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_law_receipts_and_hwp_extraction_are_preserved(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2022-10-29');self.assertLessEqual(e['observedEffectiveDate'],'2022-10-29')
    for f,h in [('selectionFile','selectionSha256'),('extractionFile','extractionSha256')]:
     if e.get(f):m.common.preserved(e[f],e[h],'data/staging/law-review/')
    if e.get('sourceType'):continue
    for line in (ROOT/e['textFile']).read_text().splitlines():
     if '개정'not in line and'신설'not in line:continue
     for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2022-10-29')
 def test_all_answer_huff_key_is_not_an_inferred_decision_reason(self):
  c=self.q[10]['officialDecisionCheck'];self.assertTrue(c['allChoicesAccepted']);self.assertFalse(c['officialReasonProvided']);self.assertFalse(c['inferDecisionReason']);self.assertIn('추정하지',self.q[10]['explanation']);self.assertEqual(len(self.q[10]['choiceNotes']),5)
 def test_demand_elasticity_and_native_subscripts_fraction(self):
  c=self.q[5]['numericCheck'];income=(D(c['quantityChangePercent'])+D(c['ownElasticity'])*D(c['priceChangePercent'])-D(c['crossElasticity'])*D(c['priceChangePercent']))/D(c['priceChangePercent']);self.assertEqual(income,D(c['incomeElasticity']));c=self.q[8]['numericCheck'];self.assertEqual(120-2*c['oldPrice'],c['oldQuantity']);self.assertEqual(2*c['oldPrice']-20,c['oldQuantity']);self.assertEqual(D(120)-D('1.5')*c['newPrice'],c['newQuantity']);self.assertEqual(2*c['newPrice']-20,c['newQuantity']);self.assertEqual(c['newPrice']-c['oldPrice'],5);self.assertEqual(c['newQuantity']-c['oldQuantity'],10);self.assertTrue(self.q[8]['formulaTranscriptionSelfChecked']);serialized=__import__('json').dumps(self.q[8]['content']);self.assertIn('mfrac',serialized);self.assertIn('msub',serialized);self.assertFalse(re.search('[\ue000-\uf8ff]',self.q[8]['prompt']))
 def test_information_value_and_reilly_gravity(self):
  c=self.q[12]['numericCheck'];p=D(c['probability']);discount=(1+D(c['discountRate']))**c['years'];market=(p*c['developedFutureWon']+(1-p)*c['undevelopedFutureWon'])/discount;known=D(c['developedFutureWon'])/discount;self.assertEqual(market,c['expectedPresentWon']);self.assertEqual(known,c['developedPresentWon']);self.assertEqual(known-market,c['informationPresentWon']);self.assertEqual(known-market,330000000);c=self.q[14]['numericCheck'];attractions=[D(p)/D(d)**2 for p,d in zip(c['populations'],c['distancesKm'])];self.assertEqual([a/sum(attractions)*c['monthlySpendingWon']for a in attractions],c['citySpendingWon'])
 def test_multiplier_and_leverage_use_noi_before_debt_service(self):
  c=self.q[25]['numericCheck'];noi=c['egiManWon']-c['oeManWon'];self.assertEqual(noi,c['noiManWon']);self.assertEqual(D(c['totalManWon'])/noi,c['netIncomeMultiplier']);c=self.q[26]['numericCheck'];price=D(c['priceManWon']);debt=price*D(c['debtRate']);equity=price-debt;gain=price*D(c['growthRate']);interest=debt*D(c['interestRate']);self.assertEqual(equity,c['equityManWon']);self.assertEqual((c['noiManWon']+gain-interest)/equity,D(c['leveredReturn']));self.assertEqual((c['noiManWon']+gain)/price,D(c['unleveredReturn']))
 def test_remaining_balance_uses_given_factor_then_truncates(self):
  c=self.q[29]['numericCheck'];balance=D(c['monthlyPaymentManWon'])*D(c['remainingAnnuityFactor']);self.assertEqual(balance,D(c['unroundedBalanceManWon']));self.assertEqual(int(balance),c['truncatedBalanceManWon']);self.assertEqual(int(balance),9237)
 def test_income_and_comparable_appraisals_are_recomputed(self):
  c=self.q[37]['numericCheck'];noi=c['pgiWon']*(1-D(c['vacancyRate'])-D(c['oeRate']));cap=D(c['landWeight'])*D(c['landCapRate'])+D(c['buildingWeight'])*D(c['buildingCapRate']);self.assertEqual(noi,c['noiWon']);self.assertEqual(cap,D(c['combinedCapRate']));self.assertEqual(noi/cap,c['valueWon']);c=self.q[39]['numericCheck'];v=D(c['saleWon'])/c['saleAreaM2']*c['targetAreaM2']
  for a in ['circumstance','time','region','individual']:v*=D(c[a])
  self.assertEqual(v,c['valueWon']);self.assertEqual(v,538650000)
 def test_historical_policy_classification_and_financial_authority(self):
  evidence=self.q[18]['legalEvidence'];e=next(e for e in evidence if e['law']=='개발이익환수에관한법률');self.assertEqual(e['observedEffectiveDate'],'1990-01-01');self.assertIn('1989.12.30',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));e=next(e for e in evidence if e.get('sourceType')=='official-repeal');self.assertIn('이를폐지한다',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));self.assertIn('자기관리',self.text(17,'부동산투자회사법','2'));self.assertIn('주택담보노후연금보증',self.text(28,'한국주택금융공사법','22'));self.assertIn('유한회사',self.text(31,'자산유동화에 관한 법률','17'));e=next(e for e in self.q[31]['legalEvidence']if e.get('sourceType')=='official-financial-policy');self.assertIn('2020-05-18',(ROOT/e['textFile']).read_text());self.assertIn('비등록유동화(ABCP',re.sub(r'\s','',(ROOT/e['textFile']).read_text()))
 def test_building_annex_and_appraisal_exceptions_are_not_flattened(self):
  e=next(e for e in self.q[20]['legalEvidence']if e.get('sourceType')=='official-annex-hwp');t=re.sub(r'\s','',(ROOT/e['textFile']).read_text());self.assertIn('다세대주택',t);self.assertIn('660제곱미터이하',t);self.assertIn('4개층이하',t);self.assertTrue(e['textExtractionSelfChecked']);self.assertTrue(e['extractionSha256']);self.assertIn('다만',self.text(38,'부동산 가격공시에 관한 법률','3'));self.assertIn('하나의감정평가법인등',self.text(38,'부동산 가격공시에 관한 법률','3'));self.assertIn('성격과특징',self.text(36,'감정평가에 관한 규칙','5'));self.assertRegex(self.text(40,'감정평가에 관한 규칙','11'),r'2\.비교방식:.*공시지가기준법')
 def test_wrong_final_key_future_receipt_and_missing_coverage_are_rejected(self):
  for change in ['key','future','booklet','pending','hash']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][9]['answer']=1
   if change=='future':r['questions'][19]['legalEvidence'][0]['observedEffectiveDate']='2022-10-30'
   if change=='booklet':r['booklet']='B'
   if change=='pending':r['pendingOriginalNumbers']=[40]
   if change=='hash':r['questions'][19]['legalEvidence'][-1]['sha256']='0'*64
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
