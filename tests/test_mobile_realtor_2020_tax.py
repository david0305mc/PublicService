"""2020 last-session source fidelity, all-answer grading and historical tax limits."""
import copy,importlib.util,re,unicodedata,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('tax2020',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2020TaxTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2020-stage2-session2-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def evidence(self,n,law,a):return next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==a)
 def text(self,n,law,a):
  e=self.evidence(n,law,a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_official_forty_final_keys_and_honest_complete_flags(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'],[2,5,2,3,3,1,5,3,4,4,1,1,4,4,1,4,5,2,3,1,3,5,2,3,4,1,3,5,[1,2,3,4,5],2,1,3,4,2,2,5,5,4,4,5]);self.assertEqual(self.r['examDate'],'2020-10-31');self.assertEqual(self.r['answerPublished'],'2020-12-02');self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertFalse(self.r['professionalReviewComplete']);self.assertFalse(self.r['currentLawFullyReviewed'])
  prefix,rows=m.paper_rows(self.r);self.assertEqual(prefix,'realtor-31-stage2-session2-A-');self.assertEqual(len(rows),40);self.assertEqual(rows[28]['acceptedAnswers'],[0,1,2,3,4])
  for q in rows:self.assertEqual(q['answerPage'],3);self.assertEqual(q['subjectId'],'realtor-disclosure-tax');self.assertEqual(q['booklet'],'A');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed')
 def test_every_prompt_and_two_hundred_choices_match_original_pdf(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,7)))
  for q in self.r['questions']:
   regs=[dict(page=q['page'],bounds=q['bounds'])]+q.get('continuationBounds',[]);text='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regs);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertEqual([q['number']for q in self.r['questions']if q.get('continuationBounds')],[18,32,38])
 def test_preserved_receipts_have_no_post_exam_article_amendments(self):
  for q in self.r['questions']:
   self.assertEqual(len(q['choiceNotes']),5);self.assertTrue(q['references']);self.assertTrue(q['legalEvidence'])
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2020-10-31');self.assertLessEqual(e['observedEffectiveDate'],'2020-10-31')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('textFile')and not e.get('sourceType'):
     for line in (ROOT/e['textFile']).read_text().splitlines():
      if '개정'not in line and'신설'not in line:continue
      for y,mo,d in re.findall(r'(20\d{2})\.\s*(\d{1,2})\.\s*(\d{1,2})',line):self.assertLessEqual(f'{y}-{int(mo):02}-{int(d):02}','2020-10-31')
 def test_cadastral_authority_deadline_recovery_and_red_mark(self):
  self.assertIn('시·도지사또는대도시시장의승인',self.text(1,'공간정보의 구축 및 관리 등에 관한 법률','69'));self.assertIn('15일',self.text(9,'공간정보의 구축 및 관리 등에 관한 법률 시행령','83'));self.assertIn('붉은색',self.text(10,'공간정보의 구축 및 관리 등에 관한 법률 시행규칙','94'));self.assertIn('청산금의납부및지급이완료',self.text(11,'공간정보의 구축 및 관리 등에 관한 법률 시행령','78'));self.assertNotIn('개별공시지가',self.text(5,'공간정보의 구축 및 관리 등에 관한 법률 시행규칙','72'))
 def test_registration_party_and_preservation_exceptions(self):
  self.assertIn('피대위자',self.text(13,'부동산등기규칙','53'));self.assertIn('소유권보존등기',self.text(20,'부동산등기법','47'));self.assertIn('기록하지아니한다',self.text(17,'부동산등기법','64'));self.assertIn('집행정지',self.text(21,'부동산등기법','104'));self.assertIn('효력이없다',self.text(21,'부동산등기법','104'));self.assertIn('부동산의소재지',self.text(22,'부동산등기법','90'));self.assertIn('채권의최고액',self.text(23,'부동산등기법','75'));self.assertIn('합유인뜻',self.text(24,'부동산등기법','84'))
 def test_2020_trust_taxpayer_and_resource_tax_are_not_future_consolidated_text(self):
  self.assertIn('그수탁자',self.text(26,'지방세법','107'));self.assertIn('특정부동산',self.text(33,'지방세법','142'));self.assertIn('오물처리시설',self.text(33,'지방세법','146'));self.assertIn('1만분의2.3',self.text(33,'지방세법','146'));self.assertIn('부과하지아니한다',self.text(33,'지방세법','145'));self.assertIn('2020년',self.q[33]['choiceNotes'][1])
 def test_all_answer_relief_recomputed_separately_from_official_acceptance(self):
  c=self.q[29]['numericCheck'];relief=Decimal(c['taxWon'])*(Decimal(c['exemptGainWon'])-c['deductionFromExemptGainWon'])/c['taxBaseWon']*Decimal(c['reliefRate']);self.assertEqual(relief,1875000);self.assertEqual(relief,c['recomputedReliefWon']);self.assertNotIn(int(relief),[int(re.sub(r'\D','',a))for a in self.q[29]['options']]);self.assertTrue(c['officialAllChoicesAccepted']);self.assertFalse(c['decisionReasonInOfficialKey']);self.assertIn('추정하지',self.q[29]['explanation']);self.assertIn('먼저공제',self.text(29,'소득세법','103'))
  images=[e for n in [29,34]for e in self.q[n]['legalEvidence']if e.get('sourceType')=='official-article-image'];self.assertEqual(len(images),3)
  for e in images:self.assertTrue(e['visuallyInspected']);self.assertIn('flSeq='+e['article'],(ROOT/e['selectionFile']).read_text())
 def test_2020_rates_thresholds_and_instalments(self):
  self.assertIn('100분의60',self.text(25,'지방세법 시행령','109'));self.assertIn('해당연도에만',self.text(25,'지방세법','111'));self.assertIn('9월16일부터9월30일',self.text(27,'지방세법','115'));self.assertIn('250만원을초과하는금액',self.text(27,'지방세법 시행령','116'));self.assertIn('9억원을초과',self.text(34,'소득세법 시행령','156'));self.assertIn('실지거래가액',self.text(34,'소득세법 시행령','156'));self.assertIn('채권금액의1천분의2',self.text(35,'지방세법','28'));self.assertIn('100분의90을넘는',self.text(36,'지방세법','10'))
 def test_reporting_exceptions_and_post_cap_holding_tax_credit(self):
  self.assertIn('수시부과세액이있을때에는이를공제',self.text(30,'소득세법','106'));self.assertIn('상한을적용받은세액',self.text(39,'종합부동산세법','14'));self.assertIn('다음달10일까지',self.text(40,'지방세법 시행령','50'));self.assertIn('지목변경',self.text(40,'지방세법 시행령','37'));self.assertIn('가산세를부과하지아니한다',self.text(40,'지방세법','30'))
 def test_wrong_key_future_and_overclaimed_review_are_rejected(self):
  for change in ['key','booklet','pending','complete','future','evidence']:
   r=copy.deepcopy(self.r)
   if change=='key':r['questions'][28]['answer']=1
   if change=='booklet':r['booklet']='B'
   if change=='pending':r['pendingOriginalNumbers']=[29]
   if change=='complete':r['fullPaperReviewed']=False
   if change=='future':r['questions'][32]['legalEvidence'][0]['observedEffectiveDate']='2021-01-01'
   if change=='evidence':r['questions'][0]['legalEvidence']=[]
   with self.subTest(change=change),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
