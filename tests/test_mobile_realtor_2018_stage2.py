"""2018 stage-two originals, final-key alternatives and dated legal evidence."""
import copy,importlib.util,json,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('broker2018',ROOT/'scripts/prepare-mobile-realtor-history.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2018Stage2Tests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2018-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def test_final_key_preserves_booklet_and_pending_all_answer_decision(self):
  m.validate(self.r,self.k)
  self.assertEqual(self.r['examDate'],'2018-10-27');self.assertEqual(self.r['booklet'],'A');self.assertEqual(self.r['answerPage'],2)
  self.assertEqual(self.k['answers'][:40],[1,4,3,5,4,2,5,2,4,1,5,5,2,5,3,1,3,5,3,4,3,4,5,3,5,2,1,1,2,4,2,5,2,1,4,3,4,4,3,1])
  self.assertEqual(len(self.k['answers']),80);self.assertEqual(self.k['answers'][51],[1,2,3,4,5]);self.assertEqual(self.r['pendingOriginalNumbers'],list(range(41,81)))
  self.assertFalse(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-29-stage2-session1-A-');self.assertEqual(len(rows),40)
  for q in rows:
   self.assertEqual(q['subjectId'],'realtor-broker');self.assertEqual(q['year'],2018);self.assertEqual(q['subjectNumber'],q['number']);self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'partial-review-pending');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_forty_prompts_and_two_hundred_choices_match_original_regions(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—]','',unicodedata.normalize('NFKC',s))
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number'])
   self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertEqual(self.q[10]['continuationBounds'][0]['page'],2);self.assertEqual(self.q[40]['page'],7)
  self.assertIn('농지자격취득증명서',self.q[40]['options'][0]);self.assertIn('임차인의 동의',self.q[19]['options'][2]);self.assertIn('임대인',self.q[19]['choiceNotes'][2])
 def test_every_law_case_and_form_receipt_is_preserved_and_predates_exam(self):
  for q in self.r['questions']:
   self.assertTrue(q['legalEvidence']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],self.r['examDate']);self.assertLessEqual(e['decisionDate']if e.get('sourceType')=='court-decision'else e['observedEffectiveDate'],self.r['examDate'])
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
 def test_historical_forms_use_the_actual_pdf_and_selected_revision(self):
  for n,title,pages in [(6,'별지 제1호서식',[1,2]),(24,'별지 제20호의2서식',[1,2,3]),(25,'별표3',[1])]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('sourceType')=='official-form-pdf');self.assertIn(title,e['law']);self.assertEqual(e['visuallyInspectedPages'],pages)
   self.assertIn(e['sourceUrl'].split('flSeq=')[1].split('&')[0],(ROOT/e['selectionFile']).read_text())
   doc=m.fitz.open(ROOT/e['rawFile']);text='\n'.join(doc[p-1].get_text(sort=True)for p in pages)
   if n==6:self.assertIn('일방이',text);self.assertIn('신고서를 제출',text);self.assertEqual(e['formRevisionDate'],'2017-09-26')
   if n==24:self.assertIn('내진설계',text);self.assertIn('실제권리관계',re.sub(r'\s','',text));self.assertNotIn('단독경보형감지기',text);self.assertNotIn('환경조건',text)
   if n==25:self.assertRegex(text,r'1천분의\s*4');self.assertIn('임대차',text)
 def test_sanctions_education_and_compensation_keep_2018_limits(self):
  for n,a,needles in [(26,'28',['12시간 이상 16시간 이하','28시간 이상 32시간 이하']),(34,'25',['2분의 1','6월을 초과할 수 없다']),(39,'51',['시ㆍ도지사','제2항제5호의2'])]:
   e=next(e for e in self.q[n]['legalEvidence']if e['article']==a);text=(ROOT/e['rawFile']).with_suffix('.txt').read_text()
   for needle in needles:self.assertIn(needle,text)
  self.assertIn('1천분의4',self.q[25]['choiceNotes'][4]);self.assertIn('면책',self.q[20]['choiceNotes'][3]);self.assertIn('업무정지가1회',self.q[38]['choiceNotes'][3]);self.assertEqual(self.q[34]['answer'],1)
 def test_pre_exam_cases_support_graves_direct_trades_and_farmland(self):
  for n,number,date,needle in [(15,'2013다17292','2017-01-19','존립 근거'),(22,'2016다261175','2017-07-11','우선변제권'),(28,'2005다32197','2005-10-07','횡령'),(30,'2016다259677','2017-02-03','단속규정'),(32,'2005다32159','2007-12-20','초과'),(40,'2014두36518','2018-07-11','매각허가요건')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==number);self.assertEqual(e['decisionDate'],date);self.assertIn(needle,(ROOT/e['rawFile']).with_suffix('.txt').read_text())
  self.assertIn('수목',self.q[2]['choiceNotes'][3]);self.assertEqual(self.q[2]['answer'],4)
 def test_wrong_key_overclaimed_paper_missing_or_future_evidence_are_rejected(self):
  for change in ['key','booklet','complete','pending','evidence','future-law','future-case']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][0]['answer']=2
   if change=='booklet':r['booklet']='B'
   if change=='complete':r['fullPaperReviewed']=True
   if change=='pending':r['pendingOriginalNumbers']=[]
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   if change=='future-law':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2018-10-28'
   if change=='future-case':next(e for e in r['questions'][14]['legalEvidence']if e.get('sourceType')=='court-decision')['decisionDate']='2018-10-28'
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
