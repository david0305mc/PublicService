"""2021 first-subject source fidelity, independent calculations and historical controls."""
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
 def test_official_keys_partial_coverage_and_distinct_multiple_answer(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[4,3,4,3,5,4,4,1,2,3,1,4,2,3,5,2,4,3,1,3,1,[2,4],5,5,3,5,1,2,2,3,4,2,5,1,2,1,5,4,5,3]);self.assertEqual(self.k['answers'][76],[1,2,3,4,5]);self.assertEqual(self.r['pendingOriginalNumbers'],list(range(41,81)));self.assertFalse(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed']);self.assertEqual(self.r['examDate'],'2021-10-30');self.assertEqual(self.r['answerPublished'],'2022-02-03')
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-32-stage1-A-');self.assertEqual(len(rows),40);self.assertEqual(rows[21]['acceptedAnswers'],[1,3])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-realty');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'partial-review-pending');self.assertFalse(q['verification']['expertReviewed'])
 def test_original_prose_and_all_two_hundred_options(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s.replace('','x').replace('','y')));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,7)))
  for q in self.r['questions']:
   t=doc[q['page']-1].get_text(clip=m.fitz.Rect(q['bounds']),sort=True);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number'])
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
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2021-10-30');self.assertLessEqual(e['observedEffectiveDate'],'2021-10-30')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  self.assertIn('폐지한다',self.text(14,'토지초과이득세법 폐지','폐지법률5586호'));self.assertIn('1998',self.q[14]['explanation']);self.assertIn('도시형생활주택',self.text(16,'주택법','57'));self.assertIn('금융위원회고시제2021-37호',self.text(18,'은행업감독규정','주택담보대출 리스크관리'));self.assertIn('감독원장이정하는',self.text(18,'은행업감독규정','주택담보대출 리스크관리'));self.assertIn('한국부동산원',self.text(39,'부동산 가격공시에 관한 법률','16'));self.assertIn('국토교통부장관에게',self.text(39,'부동산 가격공시에 관한 법률','7'))
 def test_multiple_answer_explanation_does_not_invent_official_reason(self):
  self.assertEqual(self.q[22]['answer'],[2,4]);self.assertIn('공식',self.q[22]['choiceNotes'][1]);self.assertIn('공식',self.q[22]['choiceNotes'][3]);self.assertIn('추정하지',self.q[22]['explanation'])
 def test_wrong_key_future_evidence_and_false_complete_are_rejected(self):
  for change in ['key','future','complete','transcription']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][21]['answer']=2
   if change=='future':r['questions'][17]['legalEvidence'][0]['observedEffectiveDate']='2021-10-31'
   if change=='complete':r['fullPaperReviewed']=True
   if change=='transcription':r['questions'][0]['transcriptionSelfChecked']=False
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
