import calendar,datetime,importlib.util,re,unicodedata,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2024CivilTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2024-stage1-a-review.json');self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def evidence(self,n,case):
  return next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==case)
 def test_original_forty_prompts_two_hundred_options_and_column_continuations(self):
  self.assertEqual(list(self.q),list(range(41,81)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[44,72,78]);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile'])
  for q in self.q.values():
   text='\n'.join(doc[x['page']-1].get_text(clip=m.fitz.Rect(x['bounds']),sort=True)for x in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_preserved_pre_exam_statutes_and_cases(self):
  seen=set()
  for q in self.q.values():
   self.assertTrue(q['legalBasisSelfChecked']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2024-10-26');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2024-10-26');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertTrue((ROOT/e['textFile']).is_file());seen.add(e['sha256'])
  self.assertGreater(len(seen),100)
  for n,k,date in [(75,'2023다258672','2024-01-11'),(79,'2023다307024','2024-06-27'),(80,'2023다257600','2023-11-09'),(78,'2010다89814','2013-02-28')]:self.assertEqual(self.evidence(n,k)['decisionDate'],date)
 def test_all_answer_official_decision_does_not_assert_every_statement_is_correct(self):
  key=m.common.read(self.r['keyFile']);self.assertEqual(key['answers'][66],[1,2,3,4,5]);q=self.q[67];self.assertEqual(q['answer'],key['answers'][66]);self.assertFalse(q['officialDecisionCheck']['officialReasonProvided']);self.assertFalse(q['officialDecisionCheck']['inferDecisionReason']);self.assertIn('추정하지 않는다',q['explanation']);self.assertEqual(len(q['choiceNotes']),5)
  _,rows=m.paper_rows(self.r);self.assertEqual(next(q for q in rows if q['number']==67)['acceptedAnswers'],[0,1,2,3,4])
 def test_independent_mortgage_distribution_respects_one_year_delay_and_junior_priority(self):
  d=self.q[63]['numericCheck'];principal=Decimal(d['principalWon']);interest=principal*Decimal(d['annualRate']);secured=principal+interest+interest;remaining=Decimal(d['proceedsWon'])-secured;junior=min(remaining,Decimal(d['juniorClaimWon']));unsecured_available=max(remaining-junior,0)
  self.assertEqual(secured,110000000);self.assertEqual(junior,190000000);self.assertEqual(unsecured_available,0);self.assertEqual(secured,d['securedDividendWon']);self.assertEqual(self.q[63]['answer'],2)
 def test_receipt_calendar_months_and_tenant_commercial_refusal_before_expiry(self):
  d=self.q[75]['dateCheck'];start=datetime.date.fromisoformat(d['noticeReceived']);month=start.month+d['monthsAfterReceipt'];end=start.replace(month=month,day=min(start.day,calendar.monthrange(start.year,month)[1]));self.assertEqual(end.isoformat(),'2024-04-30');self.assertEqual(end.isoformat(),d['terminationDate']);self.assertNotEqual(end,start+datetime.timedelta(days=90))
  d=self.q[79]['dateCheck'];self.assertEqual((datetime.date.fromisoformat(d['originalExpiry'])-datetime.date.fromisoformat(d['noticeReceived'])).days,13);self.assertEqual(d['terminationDate'],d['originalExpiry']);self.assertEqual(self.q[79]['answer'],2)
 def test_primary_holdings_and_complete_eighty_question_paper(self):
  transfer=(ROOT/self.evidence(74,'2016다218874')['textFile']).read_text();self.assertIn('당연히 공제',transfer);self.assertIn('별도의 채권양도',transfer)
  fixture=(ROOT/self.evidence(61,'2007마98')['textFile']).read_text();self.assertIn('토지의 부합물',fixture)
  for n,k,term in [(61,'2010마1059','일반채권자와 동일한 순위'),(66,'2012다29601','선시공'),(75,'2023다258672','개시되기 전에'),(78,'2010다89814','다시 취득'),(79,'2023다307024','1개월 전부터'),(80,'2023다257600','종전 임대차계약에서 정한 차임')]:self.assertIn(term,(ROOT/self.evidence(n,k)['textFile']).read_text())
  _,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[])
  for q in rows:self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
