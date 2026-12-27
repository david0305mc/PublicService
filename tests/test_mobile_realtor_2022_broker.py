# coding: utf-8
"""2022 broker originals and an unresolved original/final-key conflict."""
import copy,importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('broker2022',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2022BrokerTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2022-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,a):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==a);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_final_keys_and_missing_four_are_not_silently_repaired(self):
  m.validate(self.r,self.k);self.assertEqual(self.k['answers'][:40],[4,1,5,4,3,5,2,5,3,4,1,2,4,5,2,2,4,4,3,2,1,2,3,5,2,4,5,2,4,3,3,3,1,5,1,1,4,4,5,3]);self.assertEqual(len(self.q),39);self.assertNotIn(4,self.q);self.assertIn(4,self.r['pendingOriginalNumbers']);self.assertFalse(self.r['fullPaperReviewed']);d=self.r['pendingDetails']['4'];self.assertTrue(d['publicationBlocked']);self.assertEqual(d['officialAcceptedChoices'],[4]);self.assertIn('2개월',d['original']['options'][0]);self.assertEqual(d['original']['answer'],4)
  e=d['legalEvidence'][0];self.assertIn('1개월이내',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));e=d['legalEvidence'][1];self.assertIn('양도또는대여하여서는아니된다',re.sub(r'\s','',(ROOT/e['textFile']).read_text()))
 def test_source_prompts_195_choices_and_three_continuations(self):
  norm=lambda s:re.sub(r'[\s,ㆍ·․/\-–—「」]','',unicodedata.normalize('NFKC',s));doc=m.fitz.open(ROOT/self.r['sourceFile']);self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[17,24,30])
  for q in self.q.values():
   regions=[dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])];t='\n'.join(doc[a['page']-1].get_text(clip=m.fitz.Rect(a['bounds']),sort=True)for a in regions);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_primary_hashes_dates_and_full_form_inspection(self):
  for q in self.q.values():
   self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertEqual(e['asOf'],'2022-10-29');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2022-10-29')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('sourceType')in ['official-form','official-annex']:self.assertEqual(e['visuallyInspectedPages'],list(range(1,len(m.fitz.open(ROOT/e['rawFile']))+1)))
 def test_new_2022_permit_thresholds_are_not_old_2021_thresholds(self):
  t=self.text(22,'부동산 거래신고 등에 관한 법률 시행령','9');self.assertIn('2022.2.28',t)
  for x in ['주거지역:60제곱미터','상업지역:150제곱미터','공업지역:150제곱미터','녹지지역:200제곱미터']:self.assertIn(x,t)
  self.assertEqual(self.q[22]['answer'],2);self.assertIn('5일',self.q[26]['explanation'])
 def test_auction_broker_fee_case_is_pre_exam_primary(self):
  e=next(e for e in self.q[10]['legalEvidence']if e.get('caseNumber')=='2017다243723');self.assertEqual(e['decisionDate'],'2021-07-29');t=re.sub(r'\s','',(ROOT/e['textFile']).read_text());self.assertIn('공매',t);self.assertIn('한도를초과할수는없다',t);self.assertIn('ㄴ·ㄷ',self.q[10]['explanation'])
 def test_forms_and_nonresidential_officetel_rates_remain_distinct(self):
  self.assertIn('희망지역',self.text(37,'공인중개사법 시행규칙','별지 제14호서식'));self.assertIn('50퍼센트',self.text(34,'공인중개사법 시행규칙','별지 제15호서식'));self.assertIn('1천분의5',self.text(38,'공인중개사법 시행규칙','별표2'));self.assertIn('부가가치세를포함',self.text(39,'부동산 거래신고 등에 관한 법률 시행규칙','별지 제1호서식'));self.assertIn('임대차의경우에는제외',self.text(33,'공인중개사법 시행규칙','별지 제20호서식'))
 def test_penalty_succession_and_insurance_percent_are_not_reversed(self):
  self.assertIn('100분의10이상',self.text(16,'공인중개사법 시행령','34'));self.assertIn('처분일부터1년간',self.text(18,'공인중개사법','40'));self.assertIn('3개월이내',self.text(25,'부동산 거래신고 등에 관한 법률 시행령','16'));self.assertIn('100분의10',self.text(25,'부동산 거래신고 등에 관한 법률 시행령','16'))
 def test_grave_transfer_type_uses_2021_case(self):
  e=next(e for e in self.q[40]['legalEvidence']if e.get('caseNumber')=='2017다271834,271841');self.assertEqual(e['decisionDate'],'2021-09-16');self.assertIn('성립일부터',self.q[40]['explanation']);self.assertIn('시효취득형',self.q[40]['explanation'])
 def test_false_completion_key_and_future_evidence_rejected(self):
  for change in ['complete','key','future','hash']:
   r=copy.deepcopy(self.r)
   if change=='complete':r['fullPaperReviewed']=True
   if change=='key':r['questions'][0]['answer']=1
   if change=='future':r['questions'][0]['legalEvidence'][0]['observedEffectiveDate']='2022-10-30'
   if change=='hash':r['questions'][0]['legalEvidence'][0]['sha256']='0'*64
   with self.subTest(change=change),self.assertRaises(ValueError):m.paper_rows(r)if change=='hash'else m.validate(r,self.k)
if __name__=='__main__':unittest.main()
