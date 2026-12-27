"""2021 final session: source fidelity, tax amendment dates and cost selection."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal as D
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('tax2021',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2021TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2021-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_complete_forty_official_keys_with_honest_review_status(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'],[1,3,2,3,5,4,1,5,2,2,5,4,1,2,4,5,3,4,1,3,5,5,3,2,2,2,5,4,3,1,4,5,3,2,3,2,1,1,5,4]);self.assertEqual(self.r['answerPublished'],'2022-02-03');self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed']);prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-32-stage2-session2-A-');self.assertEqual(len(rows),40)
  for q in rows:self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['subjectNumber'],q['number']);self.assertEqual(q['answerPage'],3);self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_original_prompts_two_hundred_options_and_six_continuations(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,7)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[4,11,18,25,32,38])
  for q in self.q.values():
   regions=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];t='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_primary_receipts_and_amendments_are_available_by_exam_date(self):
  for q in self.q.values():
   self.assertEqual(len(q['choiceNotes']),5);self.assertTrue(q['references'])
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2021-10-30');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2021-10-30')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('sourceType'):continue
    for line in (ROOT/e['textFile']).read_text().splitlines():
     if '개정'not in line and'신설'not in line:continue
     for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2021-10-30')
 def test_boundary_scale_and_cadastral_measurement_exceptions(self):
  t=self.text(1,'공간정보의 구축 및 관리 등에 관한 법률 시행령','55');self.assertIn('최대만조위또는최대만수위',t);self.assertIn('그구조물등의하단부',t);self.assertIn('임야도:1/3000,1/6000',self.text(3,'공간정보의 구축 및 관리 등에 관한 법률 시행규칙','69'));self.assertIn('자목은제외',self.text(9,'공간정보의 구축 및 관리 등에 관한 법률','24'));self.assertIn('토지이동현황조사계획',self.text(7,'공간정보의 구축 및 관리 등에 관한 법률 시행규칙','59'))
 def test_cadastral_review_seven_day_notice_and_ninety_day_minister_route(self):
  t=self.text(6,'공간정보의 구축 및 관리 등에 관한 법률','29');self.assertIn('60일이내',t);self.assertIn('30일이내에서한번만연장',t);self.assertIn('90일이내에국토교통부장관을거쳐',t);self.assertIn('90일',self.q[6]['choiceNotes'][4]);self.assertIn('국토교통부장관',self.q[6]['choiceNotes'][4]);self.assertIn('7일이내',t);self.assertIn('5명이하',self.text(10,'공간정보의 구축 및 관리 등에 관한 법률 시행령','79'));self.assertIn('100장단위',self.text(12,'공간정보의 구축 및 관리 등에 관한 법률 시행규칙','66'))
 def test_pre_exam_court_rules_cases_and_registry_procedure(self):
  e=next(e for e in self.q[13]['legalEvidence']if e.get('sourceType')=='official-registration-rule');t=re.sub(r'\s','',(ROOT/e['textFile']).read_text());self.assertEqual(e['observedEffectiveDate'],'2017-07-18');self.assertIn('부합하지아니하더라도',t);self.assertIn('수리하여야한다',t)
  cases=[e for e in self.q[23]['legalEvidence']if e.get('sourceType')=='court-decision'];self.assertEqual({e['caseNumber']for e in cases},{'83다카597','2000다51285'});self.assertIn('유효를 주장',self.q[23]['explanation']);self.assertIn('부기등기로',self.text(19,'부동산등기규칙','135'));self.assertIn('1년마다',self.text(19,'부동산등기규칙','133'));self.assertIn('전유부분마다',self.text(20,'부동산등기규칙','12'));self.assertIn('가지번호',self.text(20,'부동산등기규칙','2'));self.assertIn('주등기',self.text(24,'부동산등기규칙','143'));self.assertIn('수탁자의변경',self.text(24,'부동산등기법','85-2'))
 def test_acquisition_additional_tax_time_and_mortgage_exceptions(self):
  self.assertIn('가산세는제외',self.text(25,'지방세법','20'));self.assertIn('중과대상이 된 날부터 60일',self.q[25]['explanation']);self.assertIn('그가액이증가한경우에는취득',self.text(27,'지방세법','7'));self.assertIn('등기ㆍ등록하지아니하고',self.text(27,'지방세법 시행령','20'))
 def test_unregistered_building_estimated_costs_are_not_fully_denied(self):
  t=self.text(26,'소득세법 시행령','163');self.assertIn('3／1000',t);self.assertIn('100분의70',self.text(26,'소득세법','104'));self.assertIn('0.3%',self.q[26]['explanation']);self.assertEqual(self.q[26]['answer'],2);self.assertIn('건축허가를받지아니하여등기가불가능',self.text(39,'소득세법 시행령','168'))
 def test_rate_table_boundaries_and_registration_tax_recomputed(self):
  c=self.q[28]['numericCheck'];rates=list(map(D,c['marginalRatesPercent']));self.assertEqual(rates.index(max(rates))+1,c['maximumChoice']);self.assertEqual(max(rates),D('.25'));self.assertIn('1천분의2.5',self.text(28,'지방세법','111'));c=self.q[31]['numericCheck'];self.assertEqual(D(c['jeonseWon'])*c['ratePermille']/1000,c['registrationTaxWon']);self.assertEqual(c['registrationTaxWon'],600000);self.assertIn('6억원이하',self.text(29,'지방세법','122'));self.assertIn('재산세과세기준일현재의시가',self.text(29,'지방세법 시행령','115'))
 def test_2021_holding_tax_new_deduction_joint_filing_and_no_in_kind_payment(self):
  self.assertIn('5억원',self.text(34,'종합부동산세법','8'));self.assertIn('2021.9.14',self.text(34,'종합부동산세법','8'));self.assertIn('100분의80',self.text(34,'종합부동산세법','9'));self.assertIn('신청하여야',self.text(34,'종합부동산세법','10-2'));self.assertIn('2021년:100분의95',self.text(33,'종합부동산세법 시행령','2-4'));self.assertIn('국가등록문화재',self.text(34,'종합부동산세법 시행령','4'));e=next(e for e in self.q[35]['legalEvidence']if e.get('sourceType')=='official-law-body');self.assertIn('제19조삭제<2016.3.2.>',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));self.assertIn('6개월이내',self.text(35,'종합부동산세법','20'))
 def test_official_formula_images_and_native_source_table(self):
  images=[e for q in self.q.values()for e in q['legalEvidence']if e.get('sourceType')=='official-article-image'];self.assertEqual(len(images),5)
  for e in images:self.assertTrue(e['visuallyInspected']);self.assertIn('flSeq='+e['article'],(ROOT/e['selectionFile']).read_text())
  table=next(t for t in self.q[36]['content']['prompt'][2]if t['type']=='table');self.assertEqual(table['rows'][1],['양도 당시','5억원','4억원','2021. 4. 30.']);self.assertEqual(table['rows'][2],['취득 당시','확인 불가능','2억원','2020. 3. 7.']);self.assertIn('재산세공정시장가액비율',re.sub(r'\s','',self.q[33]['explanation']))
 def test_converted_cost_vs_proven_expenses_selects_smaller_gain(self):
  c=self.q[36]['numericCheck'];converted=D(c['saleWon'])*c['acquisitionStandardWon']/c['saleStandardWon'];estimated=D(c['acquisitionStandardWon'])*D(c['estimatedCostRate']);self.assertEqual(converted,c['convertedAcquisitionWon']);self.assertEqual(estimated,c['estimatedCostsWon']);self.assertEqual(converted+estimated,c['convertedTotalWon']);chosen=max(converted+estimated,c['provenCapitalAndBrokerageWon']);self.assertEqual(chosen,c['chosenNecessaryExpensesWon']);self.assertEqual(c['saleWon']-chosen,c['capitalGainWon']);self.assertEqual(c['capitalGainWon'],240000000);self.assertIn('나목의금액을필요경비',self.text(36,'소득세법','97'))
 def test_foreign_asset_and_spouse_carryover_historical_limits(self):
  self.assertIn('공고가있은날의다음날',self.text(37,'소득세법 시행령','162'));self.assertIn('환차익을양도소득의범위에서제외',self.text(38,'소득세법','118-2'));self.assertIn('연250만원',self.text(38,'소득세법','118-7'));self.assertIn('장기보유특별공제액은공제하지아니한다',self.text(38,'소득세법','118-8'));t=self.text(40,'소득세법','97-2');self.assertIn('소급하여5년이내',t);self.assertIn('사망으로혼인관계가소멸된경우는제외',t);self.assertIn('소급하여2년이전',t)
 def test_wrong_key_future_evidence_false_completion_and_hash_are_rejected(self):
  for change in ['key','booklet','pending','complete','future','hash','evidence']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][35]['answer']=3
   if change=='booklet':r['booklet']='B'
   if change=='pending':r['pendingOriginalNumbers']=[36]
   if change=='complete':r['fullPaperReviewed']=False
   if change=='future':r['questions'][33]['legalEvidence'][0]['observedEffectiveDate']='2021-10-31'
   if change=='hash':r['questions'][32]['legalEvidence'][-1]['sha256']='0'*64
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
