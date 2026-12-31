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
  self.assertEqual(len(self.k['answers']),80);self.assertEqual(self.k['answers'][51],[1,2,3,4,5]);self.assertEqual(self.r['pendingOriginalNumbers'],[])
  self.assertTrue(self.r['fullPaperReviewed']);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-29-stage2-session1-A-');self.assertEqual(len(rows),80)
  for q in rows:
   self.assertEqual(q['subjectId'],'realtor-broker'if q['number']<=40 else'realtor-public-law');self.assertEqual(q['year'],2018);self.assertEqual(q['subjectNumber'],q['number']if q['number']<=40 else q['number']-40);self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_all_eighty_prompts_and_four_hundred_choices_match_original_regions(self):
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
  self.assertIn('1천분의4',self.q[25]['choiceNotes'][4]);self.assertIn('면책',self.q[20]['choiceNotes'][3]);self.assertIn('업무정지가 1회',self.q[38]['choiceNotes'][3]);self.assertEqual(self.q[34]['answer'],1)
 def test_pre_exam_cases_support_graves_direct_trades_and_farmland(self):
  for n,number,date,needle in [(15,'2013다17292','2017-01-19','존립 근거'),(22,'2016다261175','2017-07-11','우선변제권'),(28,'2005다32197','2005-10-07','횡령'),(30,'2016다259677','2017-02-03','단속규정'),(32,'2005다32159','2007-12-20','초과'),(40,'2014두36518','2018-07-11','매각허가요건')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==number);self.assertEqual(e['decisionDate'],date);self.assertIn(needle,(ROOT/e['rawFile']).with_suffix('.txt').read_text())
  self.assertIn('수목',self.q[2]['choiceNotes'][3]);self.assertEqual(self.q[2]['answer'],4)
 def test_wrong_key_overclaimed_paper_missing_or_future_evidence_are_rejected(self):
  for change in ['key','booklet','complete','pending','evidence','future-law','future-case']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][0]['answer']=2
   if change=='booklet':r['booklet']='B'
   if change=='complete':r['fullPaperReviewed']=False
   if change=='pending':r['pendingOriginalNumbers']=[41]
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   if change=='future-law':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2018-10-28'
   if change=='future-case':next(e for e in r['questions'][14]['legalEvidence']if e.get('sourceType')=='court-decision')['decisionDate']='2018-10-28'
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
 def test_public_law_ids_units_and_final_key_alternatives(self):
  _,rows=m.paper_rows(self.r);public=rows[40:];self.assertEqual([q['number']for q in public],list(range(41,81)));self.assertEqual([q['subjectNumber']for q in public],list(range(1,41)))
  self.assertEqual([q['unit']for q in public],['국토계획법']*12+['도시개발법']*6+['도시정비법']*6+['주택법']*7+['건축법']*7+['농지법']*2)
  self.assertEqual(public[0]['id'],'realtor-29-stage2-session1-A-41');self.assertEqual(public[-1]['id'],'realtor-29-stage2-session1-A-80');self.assertEqual(public[11]['acceptedAnswers'],[0,1,2,3,4]);self.assertEqual(self.q[61]['continuationBounds'][0]['page'],10)
 def test_question52_explains_expired_authority_and_preserves_all_five_answers(self):
  q=self.q[52];self.assertEqual(q['answer'],[1,2,3,4,5]);self.assertIn('모두 정답',q['explanation']);e=next(e for e in q['legalEvidence']if e['article']=='법률 제12974호 부칙 제3조');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();start=text.index('부 칙 <법률 제12974호');end=text.index('부 칙 <법률 제13383호',start);text=text[start:end]
  self.assertIn('제29조제2항제5호는 2017년 12월 31일까지 효력',text);self.assertIn('2018년 1월 1일부터',text);self.assertIn('결정권자(시장ㆍ군수는 제외한다)',text);self.assertEqual(e['observedEffectiveDate'],'2018-08-14')
  r=copy.deepcopy(self.r);r['questions'][51]['answer']=2
  with self.assertRaises(ValueError):m.validate(r,self.k)
 def test_zoning_annex_pdfs_are_linked_to_the_historical_decree(self):
  evidence=[e for e in self.q[47]['legalEvidence']if e.get('sourceType')=='official-form-pdf'];self.assertEqual(len(evidence),5)
  for e in evidence:
   m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/');self.assertEqual(e['visuallyInspectedPages'],[1]);self.assertIn(e['sourceUrl'].split('flSeq=')[1].split('&')[0],(ROOT/e['selectionFile']).read_text());self.assertLessEqual(e['formRevisionDate'],self.r['examDate'])
  permitted=next(e for e in evidence if '[별표 3]'in e['article']);text=m.fitz.open(ROOT/permitted['rawFile'])[0].get_text();self.assertIn('공동주택',text);self.assertEqual(self.q[47]['answer'],5)
  rural=next(e for e in self.q[50]['legalEvidence']if e.get('sourceType')=='official-form-pdf');text=m.fitz.open(ROOT/rural['rawFile'])[0].get_text();self.assertIn('방송통신시설',text)
 def test_2018_building_thresholds_and_sanction_order_are_distinct(self):
  e=next(e for e in self.q[73]['legalEvidence']if e['article']=='32');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('목구조 건축물의 경우에는 500제곱미터',text);self.assertEqual(self.q[73]['answer'],4)
  e=next(e for e in self.q[78]['legalEvidence']if e['article']=='61-3');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('세대수가 500세대 이상인 아파트',text);self.assertEqual(self.q[78]['answer'],5)
  e=next(e for e in self.q[77]['legalEvidence']if e['article']=='115-3');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();start=text.index('제115조의3(이행강제금의 탄력적 운영)');text=text[start:text.index('②',start)];rates={k:int(v)for k,v in re.findall(r'(건폐율을 초과하여|용적률을 초과하여|허가를 받지 아니하고|신고를 하지 아니하고) 건축한 경우: 100분의 (\d+)',text)};labels={'용적률을 초과하여':'ㄱ','건폐율을 초과하여':'ㄴ','신고를 하지 아니하고':'ㄷ','허가를 받지 아니하고':'ㄹ'};self.assertEqual([labels[k]for k in sorted(rates,key=rates.get,reverse=True)],['ㄹ','ㄱ','ㄴ','ㄷ']);self.assertEqual(self.q[77]['answer'],4)
 def test_redevelopment_and_land_readjustment_use_2018_articles(self):
  e=next(e for e in self.q[60]['legalEvidence']if e['article']=='40');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('제1항제2호ㆍ제3호ㆍ제4호ㆍ제8호ㆍ제13호 또는 제16호',text);self.assertIn('조합원 3분의 2 이상의 찬성',text)
  e=next(e for e in self.q[57]['legalEvidence']if e['article']=='27-2');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('최초 환지계획인가 시를 기준',text);self.assertIn('변경할 수 없으며',text);self.assertEqual(self.q[57]['answer'],5)
  self.assertEqual(self.q[64]['answer'],3);self.assertIn('오피스텔',self.q[64]['choiceNotes'][2]);self.assertEqual(self.q[71]['answer'],3);self.assertIn('취소할 수',self.q[71]['choiceNotes'][2])
 def test_farmland_injury_duration_and_permit_exceptions_are_not_reversed(self):
  e=next(e for e in self.q[79]['legalEvidence']if e['article']=='8');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('부상으로 3월 이상의 치료',text);self.assertEqual(self.q[79]['answer'],5)
  e=next(e for e in self.q[80]['legalEvidence']if e['article']=='32');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('동일 필지 안에서 위치를 변경하는 경우',text);self.assertIn('제34조제1항 후단',text);self.assertEqual(self.q[80]['answer'],1)
 def test_land_readjustment_registry_notice_covers_items_one_to_six_not_plan_decisions(self):
  q=self.q[56];e=next(e for e in q['legalEvidence']if e['law']=='도시개발법 시행령'and e['article']=='40');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('제1호부터 제6호까지의 사항과 토지조서를 관할 등기소에 통보',text);self.assertIn('7호',q['choiceNotes'][1]);self.assertNotIn('환지방식 구역을 등기소 통보ㆍ제출 대상에서 제외',q['choiceNotes'][1])
  e=next(e for e in self.q[80]['legalEvidence']if e['law']=='농지법 시행규칙');text=(ROOT/e['rawFile']).with_suffix('.txt').read_text();self.assertIn('농작물의 피해를 방지하기 위하여 설치한 계단ㆍ흙막이ㆍ방풍림',text)
if __name__=='__main__':unittest.main()
