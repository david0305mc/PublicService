import importlib.util,re,unicodedata,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2024TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2024-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,article=None):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and(article is None or e.get('article')==article));return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_independent_original_forty_prompts_two_hundred_options_and_continuations(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s));self.assertEqual(len(doc),6);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,7)));self.assertEqual([n for n,q in self.q.items()if q.get('continuationBounds')],[12,27,33,38])
  for q in self.q.values():
   t='\n'.join(doc[x['page']-1].get_text(clip=m.fitz.Rect(x['bounds']),sort=True)for x in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_exact_official_final_keys_complete_fifty_minute_paper_and_pending_broker(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),40);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertEqual(self.k['answerPage'],2);self.assertEqual(self.k['answers'],[3,3,1,5,2,4,1,4,5,2,5,5,2,5,1,4,3,5,2,3,3,4,1,2,4,5,3,5,2,3,1,1,1,3,2,3,3,4,2,4])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
  b=m.common.read('mobile/content/reviews/2024-stage2-session1-a-review.json');self.assertEqual(b['pendingOriginalNumbers'],[33]);self.assertFalse(b['pendingQuestions'][0]['publishReady']);self.assertEqual(b['pendingQuestions'][0]['answer'],5)
 def test_historical_evidence_raw_and_selection_hashes_are_preserved(self):
  seen=set()
  for q in self.q.values():
   self.assertEqual(len(q['choiceNotes']),5);self.assertTrue(q['legalBasisSelfChecked'])
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2024-10-26');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2024-10-26');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');seen.add(e['sha256'])
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  self.assertGreater(len(seen),80)
 def test_cadastral_rounding_digit_and_registration_documents_are_distinct(self):
  ce='공간정보의 구축 및 관리 등에 관한 법률 시행령';cs='공간정보의 구축 및 관리 등에 관한 법률 시행규칙';t=self.text(5,ce,'19');self.assertIn('끝자리의다음숫자가작은것부터',t);self.assertIn('끝자리의다음숫자가큰것부터',t);self.assertIn('6개월이내',self.text(12,ce,'76'));self.assertIn('20일이상',self.text(12,ce,'71'));self.assertIn('청산금조서',self.text(12,cs,'92'));self.assertIn('부호및부호도',self.text(10,cs,'71'));self.assertIn('신규등록은제외',self.text(1,'공간정보의 구축 및 관리 등에 관한 법률','89'))
 def test_registration_exception_rules_and_primary_case(self):
  t=self.text(17,'진정명의 회복을 등기원인으로 하는 소유권이전등기절차에 관한 예규');self.assertIn('등기원인일자를기재할필요는없',t);self.assertIn('토지거래허가증',t);self.assertIn('제출을요하지아니',t);self.assertIn('임차권이전등기나임차물전대등기를할수없',self.text(20,'임차권등기에 관한 업무처리지침'));self.assertIn('직권으로소유권보존등기',self.text(20,'임차권등기에 관한 업무처리지침'));self.assertIn('승소한등기의무자가단독',self.text(15,'부동산등기법','50'));self.assertIn('5개이상',self.text(21,'부동산등기법','78'));self.assertIn('추정이되는것도아니라',self.text(24,'대법원 1979. 5. 22. 선고 79다239 판결'))
 def test_tax_limitation_amount_boundaries_and_individual_broker_fee_exception(self):
  period=lambda amount,threshold:10 if amount>=threshold else 5
  for threshold in [500000000,50000000]:self.assertEqual(period(threshold-1,threshold),5);self.assertEqual(period(threshold,threshold),10)
  self.assertIn('5억원이상의국세:10년',self.text(26,'국세기본법','27'));self.assertIn('5천만원이상인경우:10년',self.text(26,'지방세기본법','39'));t=self.text(29,'지방세법 시행령','18');self.assertIn('법인이아닌자가취득한경우',t);self.assertIn('제1호,제2호또는제7호',t);self.assertIn('중개보수',t);self.assertIn('과세기준일현재의시가',self.text(34,'지방세법 시행령','115'));self.assertIn('15일이내',self.text(35,'지방세법','120'))
 def test_independent_loss_offset_and_earliest_sale_basic_deduction_with_native_table(self):
  d=self.q[40]['numericCheck'];land=Decimal(d['landBGainWon'])*(1-Decimal(d['longTermDeductionRate']))-d['landALossWon'];building=d['buildingGainWon']-d['basicDeductionWon'];self.assertEqual((building,land),(12500000,3500000));self.assertEqual((d['buildingTaxableBaseWon'],d['landBTaxableBaseWon']),(building,land));self.assertIn('같은세율을적용받는',self.text(40,'소득세법 시행령','167-2'));self.assertIn('먼저양도한자산',self.text(40,'소득세법','103'));table=[t for p in self.q[40]['content']['prompt']for t in p if t['type']=='table'];self.assertEqual(len(table),1);self.assertEqual(table[0]['rows'][1],['양도차익(차손)','15,000,000원','(20,000,000원)','25,000,000원']);self.assertEqual(self.q[40]['answer'],4)
