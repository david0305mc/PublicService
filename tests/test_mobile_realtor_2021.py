"""2021 first-stage source fidelity, calculations and historical civil-law controls."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal as D,ROUND_HALF_UP
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('realtor2021',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2021Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2021-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_official_keys_complete_coverage_and_distinct_multiple_answers(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[4,3,4,3,5,4,4,1,2,3,1,4,2,3,5,2,4,3,1,3,1,[2,4],5,5,3,5,1,2,2,3,4,2,5,1,2,1,5,4,5,3]);self.assertEqual(self.k['answers'][76],[1,2,3,4,5]);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed']);self.assertEqual(self.r['examDate'],'2021-10-30');self.assertEqual(self.r['answerPublished'],'2022-02-03')
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-32-stage1-A-');self.assertEqual(len(rows),80);self.assertEqual(rows[21]['acceptedAnswers'],[1,3])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-realty'if q['number']<=40 else'realtor-civil');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed'])
 def test_original_prose_all_four_hundred_options_and_column_continuation(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s.replace('','x').replace('','y')));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)))
  for q in self.r['questions']:
   t='\n'.join(doc[region['page']-1].get_text(clip=m.fitz.Rect(region['bounds']),sort=True)for region in [{'page':q['page'],'bounds':q['bounds']},*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number'])
   if q['number']not in [6,8,19,24,26]:self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_native_subscripts_fraction_and_source_tables(self):
  for n in [6,7,8]:self.assertTrue(self.q[n]['formulaTranscriptionSelfChecked'])
  math=self.q[6]['content']['prompt'][2][1]['math'];self.assertIn(['mfrac',['mn','1'],['mn','2']],math);self.assertIn(['msub',['mi','Q'],['mi','s']],math)
  tables={n:next(t for para in self.q[n]['content']['prompt']for t in para if t['type']=='table')['rows']for n in [19,24,26]}
  self.assertEqual(tables[19],[['기간(년)','0','1','2','3','4','5','6','7'],['현금흐름','-1,100','120','120','120','120','120','120','1,420']]);self.assertEqual(tables[24],[['투자사업','초기 현금지출','말기 현금유입'],['A','3,800만원','6,825만원'],['B','1,250만원','2,940만원'],['C','1,800만원','4,725만원']]);self.assertEqual(tables[26][-1],['고용자수 합계','','90','100','190']);self.assertEqual(tables[26][2][2:4],['0.79','?']);self.assertEqual(tables[26][6][2:4],['?','0.76'])
  for n in tables:self.assertTrue(self.q[n]['tableTranscriptionSelfChecked'])
 def test_own_and_cross_elasticity_and_cobweb_amplitudes(self):
  c=self.q[4]['numericCheck'];self.assertEqual(abs(D(c['ownQuantityChangePercent'])/c['priceChangePercent']),D(c['ownElasticity']));self.assertEqual(D(c['crossQuantityChangePercent'])/c['priceChangePercent'],D(c['crossElasticity']));c=self.q[6]['numericCheck'];self.assertEqual([D(a)/D(b)for a,b in zip(c['supplyResponse'],c['demandResponse'])],list(map(D,c['amplitudeRatios'])))
 def test_market_horizontal_addition_and_converse_boundary(self):
  old=(D(200)+80)/5;new=(D(200)+40)/3;self.assertEqual(old,56);self.assertEqual(new,80);self.assertEqual(new-old,self.q[8]['numericCheck']['priceDifference']);c=self.q[12]['numericCheck'];d=D(c['distanceKm'])/(1+(D(c['populationB'])/c['populationA']).sqrt());self.assertEqual(d,c['boundaryFromAKm'])
 def test_terminal_cashflow_is_not_counted_twice(self):
  c=self.q[19]['numericCheck'];npv=-D(c['initialOutflowTenThousandWon'])+D(c['annualFlowTenThousandWon'])*D(c['annuityFactor'])+(c['lastFlowTenThousandWon']-c['annualFlowTenThousandWon'])*D(c['singleFactor']);self.assertEqual(npv,100);self.assertEqual(npv,c['npvTenThousandWon'])
 def test_one_year_project_npv_and_profitability_orders(self):
  c=self.q[24]['numericCheck'];pv=[D(v)/(1+D(c['discountRate']))for v in c['terminalInflows']];npv=[v-cost for v,cost in zip(pv,c['initialOutflows'])];self.assertEqual(npv,list(map(D,c['npvs'])));pi=[v/cost for v,cost in zip(pv,c['initialOutflows'])];self.assertLess(pi[0],pi[1]);self.assertLess(pi[1],pi[2]);self.assertEqual(npv[0],npv[2])
 def test_location_quotients_and_base_industry_counts(self):
  c=self.q[26]['numericCheck'];a,b=c['employmentA'],c['employmentB'];national=[x+y for x,y in zip(a,b)];lqa=[(D(x)/sum(a)/(D(y)/sum(national))).quantize(D('.01'),rounding=ROUND_HALF_UP)for x,y in zip(a,national)];lqb=[(D(x)/sum(b)/(D(y)/sum(national))).quantize(D('.01'),rounding=ROUND_HALF_UP)for x,y in zip(b,national)];self.assertEqual(lqa,list(map(D,['.79','1.06','1.27'])));self.assertEqual(lqb,list(map(D,['1.19','.95','.76'])));self.assertEqual([sum(x>1 for x in lqa),sum(x>1 for x in lqb)],c['baseCounts'])
 def test_principal_repayment_and_income_capitalization(self):
  c=self.q[27]['numericCheck'];annual=D(c['principalWon'])/c['years'];rate=(c['firstPaymentWon']-annual)/c['principalWon'];self.assertEqual(rate,D(c['rate']));self.assertEqual(annual+(c['principalWon']-annual*2)*rate,c['thirdPaymentWon']);c=self.q[38]['numericCheck'];noi=D(c['pgiWon'])*(1-D(c['vacancyRate']))*(1-D(c['expenseRate']));self.assertEqual(noi,c['noiWon']);self.assertEqual(noi/D(c['capitalizationRate']),c['valueWon']);c=self.q[40]['numericCheck'];v=D(c['standardPriceWon'])
  for k in ['timeFactor','regionalFactor','roadFactor','environmentFactor','otherFactor']:v*=D(c[k])
  self.assertEqual(v,c['valueWon'])
 def test_all_preserved_evidence_predates_exam_and_supports_historical_controls(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2021-10-30');self.assertLessEqual(e['decisionDate']if e.get('sourceType')=='court-decision'else e['observedEffectiveDate'],'2021-10-30')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  self.assertIn('폐지한다',self.text(14,'토지초과이득세법 폐지','폐지법률5586호'));self.assertIn('1998',self.q[14]['explanation']);self.assertIn('도시형생활주택',self.text(16,'주택법','57'));self.assertIn('금융위원회고시제2021-37호',self.text(18,'은행업감독규정','주택담보대출 리스크관리'));self.assertIn('감독원장이정하는',self.text(18,'은행업감독규정','주택담보대출 리스크관리'));self.assertIn('한국부동산원',self.text(39,'부동산 가격공시에 관한 법률','16'));self.assertIn('국토교통부장관에게',self.text(39,'부동산 가격공시에 관한 법률','7'))
 def test_multiple_answer_explanation_does_not_invent_official_reason(self):
  self.assertEqual(self.q[22]['answer'],[2,4]);self.assertIn('공식',self.q[22]['choiceNotes'][1]);self.assertIn('공식',self.q[22]['choiceNotes'][3]);self.assertIn('추정하지',self.q[22]['explanation'])
 def test_wrong_key_future_evidence_and_false_complete_are_rejected(self):
  for change in ['key','future','complete','transcription']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][21]['answer']=2
   if change=='future':r['questions'][17]['legalEvidence'][0]['observedEffectiveDate']='2021-10-31'
   if change=='complete':r['fullPaperReviewed']=False
   if change=='transcription':r['questions'][0]['transcriptionSelfChecked']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
 def case(self,n,number):
  e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==number);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_representation_implicit_consent_and_no_benefit_to_principal(self):
  self.assertIn('묵시적인승낙',self.case(42,'94다30690'));self.assertIn('대리권소멸후복대리인',self.case(42,'97다55317'));self.assertIn('확정적으로무효',self.case(43,'2017다213838'));self.assertIn('무권대리인乙',self.q[43]['explanation']);self.assertIn('총파산채권자',self.case(44,'2004다10299'))
 def test_regulatory_broker_limits_and_absolute_invalidity(self):
  self.assertIn('단속규정',self.case(45,'2016다259677'));self.assertIn('강행법규',self.case(45,'2005다32159'));self.assertIn('초과부분',self.q[45]['explanation']);self.assertIn('절대적으로무효',self.case(46,'96다29151'));self.assertIn('물권법정주의',self.case(51,'2016다264556'))
 def test_registration_assignment_provisional_registration_and_minor_shares(self):
  self.assertIn('양도제한의법리가적용되지',self.case(53,'2015다36167'));self.assertIn('혼동',self.case(54,'95다29888'));self.assertIn('소수지분권자',self.case(55,'2018다287522'));self.assertIn('2:1',self.q[55]['choiceNotes'][0]);self.assertIn('과반수가 아니다',self.q[55]['choiceNotes'][1]);self.assertEqual(len(self.q[51]['continuationBounds']),1)
 def test_exam_year_en_banc_grave_fees_and_presumed_independent_possession(self):
  c=self.case(59,'2017다228007');self.assertIn('청구한날부터의지료',c);e=next(e for e in self.q[59]['legalEvidence']if e.get('caseNumber')=='2017다228007');self.assertEqual(e['decisionDate'],'2021-04-29');self.assertEqual(self.q[59]['answer'],2);self.assertIn('주장',self.case(57,'95다28625'));self.assertIn('소가 제기된 때',self.q[58]['explanation']);self.assertIn('소가제기된때로부터',self.text(58,'민법','197'))
 def test_mortgage_prior_attachment_and_contract_remedies(self):
  self.assertIn('이미제3자가압류',self.case(63,'2010다46756'));self.assertIn('스스로',self.q[63]['explanation']);self.assertIn('우선상환',self.text(62,'민법','367'));self.assertIn('의사를표시한때에생긴다',self.text(66,'민법','539'));self.assertIn('소급하지',self.q[66]['explanation']);self.assertIn('제548조제2항',self.case(67,'95다16011'));self.assertIn('매수인',self.text(70,'민법','574'))
 def test_housing_renewal_uses_december_effective_version_and_transition(self):
  t=self.text(76,'주택임대차보호법','6');self.assertIn('6개월전부터2개월전',t);self.assertIn('최초로체결되거나갱신된임대차',t);self.assertIn('1회에한하여',t);self.assertIn('동의없이',t);self.assertIn('익일부터',self.case(75,'99다59306'))
 def test_all_answer_77_and_high_value_commercial_lease_threshold(self):
  q=self.q[77];self.assertEqual(q['answer'],[1,2,3,4,5]);self.assertIn('추정하지',q['explanation']);self.assertTrue(all('공식' in note for note in q['choiceNotes']));c=q['numericCheck'];self.assertEqual(c['depositWon']+c['monthlyRentWon']*c['conversionMultiplier'],c['convertedDepositWon']);self.assertGreater(c['convertedDepositWon'],c['seoulThresholdWon']);self.assertIn('서울특별시:9억원',self.text(77,'상가건물 임대차보호법 시행령','2'));self.assertIn('제10조의9',self.text(77,'상가건물 임대차보호법','2'));self.assertNotIn('제4조',self.text(77,'상가건물 임대차보호법','2').split('③')[1]);self.assertIn('6개월까지',self.text(77,'상가건물 임대차보호법','10-9'))
 def test_title_trust_timing_and_condominium_successive_liability(self):
  self.assertIn('매매계약을체결할당시',self.case(79,'2017다257715'));self.assertIn('적법한 원인',self.q[79]['explanation']);self.assertIn('집합건축물대장',self.case(80,'2010다71578'));self.assertIn('중첩적으로인수',self.case(80,'2006다50420'))
if __name__=='__main__':unittest.main()
