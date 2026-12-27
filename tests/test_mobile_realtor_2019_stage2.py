"""2019 broker originals, historical legal receipts, forms and auction arithmetic."""
import copy,importlib.util,json,re,unicodedata,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('broker2019',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2019Stage2Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2019-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def evidence_text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article);return (ROOT/e['rawFile']).with_suffix('.txt').read_text()
 def test_final_key_and_complete_paper_publish_both_subjects(self):
  m.validate(self.r,self.k);self.assertEqual(self.r['examDate'],'2019-10-26');self.assertEqual(self.r['booklet'],'A');self.assertEqual(self.r['answerPage'],2)
  self.assertEqual(self.k['answers'],[3,1,4,5,4,3,2,4,5,2,4,1,5,3,2,4,1,3,3,5,4,1,5,2,4,1,3,2,5,3,1,2,4,5,1,3,2,4,2,5,3,4,3,2,5,5,3,5,4,1,3,1,3,1,5,5,1,2,1,2,4,4,4,5,1,2,4,2,2,1,4,2,2,1,4,5,5,3,3,3]);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-30-stage2-session1-A-');self.assertEqual(len(rows),80)
  for q in rows:
   self.assertEqual(q['subjectId'],'realtor-broker'if q['number']<=40 else'realtor-public-law');self.assertEqual(q['subjectNumber'],q['number']if q['number']<=40 else q['number']-40);self.assertEqual(q['year'],2019);self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_eighty_prompts_four_hundred_choices_and_column_continuations_match_pdf(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s));self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)))
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);head,tail=text.rsplit('①',1);parts=[head,*re.split('[②③④⑤]',tail)];self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertEqual(self.q[25]['continuationBounds'][0]['page'],4);self.assertEqual(self.q[37]['continuationBounds'][0]['page'],6);self.assertEqual(self.q[40]['page'],6);self.assertEqual(self.q[80]['page'],12);
  for n,page in [(43,7),(58,9),(65,10)]:self.assertEqual(self.q[n]['continuationBounds'][0]['page'],page)
  self.assertIn('관리처분계약',self.q[39]['options'][4]);self.assertIn('관리처분계획',self.q[39]['choiceNotes'][4]);self.assertIn('성명․주소',self.q[32]['options'][1])
 def test_every_receipt_is_preserved_and_available_at_exam_date(self):
  for q in self.r['questions']:
   self.assertTrue(q['legalEvidence']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2019-10-26');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2019-10-26')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('textFile')and e.get('sourceType')!='court-decision':
     for line in (ROOT/e['textFile']).read_text().splitlines():
      if '개정'not in line and'신설'not in line:continue
      for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2019-10-26')
 def test_historical_forms_preserve_closure_date_and_acquisition_only_fields(self):
  for n,pages in [(15,[1]),(19,[2]),(26,[2,3]),(40,[1,2])]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('sourceType')=='official-form-pdf');self.assertEqual(e['visuallyInspectedPages'],pages);seq=e['sourceUrl'].split('flSeq=')[1].split('&')[0];self.assertIn(seq,(ROOT/e['selectionFile']).read_text());doc=m.fitz.open(ROOT/e['rawFile']);text='\n'.join(doc[p-1].get_text(sort=True)for p in pages);norm=re.sub(r'\s','',text)
   if n==15:self.assertIn('폐업일',norm);self.assertIn('휴업기간',norm);self.assertNotIn('폐업기간',norm);self.assertEqual(e['formRevisionDate'],'2014-07-29')
   if n==19:
    acquisition=norm.rsplit('Ⅱ.권리취득용',1)[1];self.assertIn('희망지역',acquisition);self.assertIn('취득희망가격',acquisition);self.assertNotIn('소유자및등기명의인',acquisition)
   if n==26:self.assertIn('400만원',norm);self.assertIn('20만원',norm);self.assertIn('30만원',norm)
   if n==40:self.assertIn('계약의조건및참고사항',norm);self.assertIn('계약조건이나기한',norm);self.assertEqual(e['formRevisionDate'],'2017-09-26')
 def test_auction_deposit_and_exclusive_next_bid_threshold_are_recomputed(self):
  c=self.q[33]['numericCheck'];deposit=Decimal(c['minimumSalePriceWon'])*Decimal(str(c['depositRate']));self.assertEqual(deposit,10000000);self.assertEqual(deposit,c['depositWon']);self.assertEqual(c['highestBidWon']-deposit,c['nextBidExclusiveLowerBoundWon']);self.assertEqual(c['nextBidExclusiveLowerBoundWon'],140000000);self.assertIn('초과',self.q[33]['explanation'])
  amounts=self.q[26]['numericCheck']['fineAmountsWon'];self.assertEqual(amounts,[4000000,200000,300000,300000,200000]);self.assertEqual(amounts.index(max(amounts))+1,self.q[26]['answer']);self.assertIn('최저매각가격의 10분의 1',self.evidence_text(33,'민사집행규칙','63'))
 def test_2019_deadlines_sanctions_and_designated_purchaser_scope(self):
  self.assertIn('10일 이내',self.evidence_text(10,'공인중개사법 시행규칙','8'));self.assertIn('60일 이내',self.evidence_text(40,'부동산 거래신고 등에 관한 법률','3'));self.assertIn('3개월 이내',self.evidence_text(23,'공인중개사법 시행령','35'));self.assertIn('300만원 이상',self.evidence_text(2,'공인중개사법','10'));self.assertEqual(self.q[2]['answer'],1)
  self.assertIn('제1호부터 제10호까지',self.evidence_text(28,'부동산 거래신고 등에 관한 법률 시행령','13'));self.assertIn('한국은행',self.evidence_text(28,'부동산 거래신고 등에 관한 법률 시행령','11'));self.assertIn('5일 이내',self.evidence_text(24,'공인중개사법 시행령','29'));self.assertEqual(self.q[28]['answer'],2);self.assertIn('100분의 7',self.evidence_text(30,'부동산 거래신고 등에 관한 법률 시행령','16'))
 def test_primary_cases_keep_unregistered_requests_trust_and_historical_grave_rules(self):
  expected={1:'2013도3246',31:'87다카2404',35:'94다37912',36:'2014도6992',37:'2013다27831',40:'80다3195'}
  for n,case in expected.items():
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==case);text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn(case,text);self.assertLessEqual(e['decisionDate'],'2019-10-26')
  e=next(e for e in self.q[35]['legalEvidence']if e.get('caseNumber')=='94다37912');self.assertEqual(e['decisionDate'],'1995-02-28');self.assertIn('2019년 당시',self.q[35]['choiceNotes'][3]);self.assertIn('현행 사건',self.q[35]['choiceNotes'][3]);self.assertIn('횡령죄 불성립',self.q[36]['explanation'])
 def test_tenant_priority_uses_next_day_midnight_and_both_mortgage_dates(self):
  c=self.q[37]['priorityCheck'];from datetime import datetime
  self.assertEqual(c['order'],['丙','乙','丁']);self.assertLess(datetime.fromisoformat(c['mortgageBAt']),datetime.fromisoformat(c['tenantPriorityFrom']));self.assertLess(datetime.fromisoformat(c['tenantPriorityFrom']),datetime.fromisoformat(c['mortgageDAt']));self.assertEqual(c['tenantPriorityFrom'],'2019-06-04T00:00:00');self.assertEqual(self.q[37]['answer'],2);self.assertIn('별도의 배당요구가 필요하지 않다',self.q[37]['choiceNotes'][4])
 def test_wrong_key_overclaimed_coverage_and_future_evidence_are_rejected(self):
  for change in ['key','booklet','complete','pending','evidence','future-law','future-case']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][0]['answer']=2
   if change=='booklet':r['booklet']='B'
   if change=='complete':r['fullPaperReviewed']=False
   if change=='pending':r['pendingOriginalNumbers']=[41]
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   if change=='future-law':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2019-10-27'
   if change=='future-case':next(e for e in r['questions'][0]['legalEvidence']if e.get('sourceType')=='court-decision')['decisionDate']='2019-10-27'
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
