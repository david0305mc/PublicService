import importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2023BrokerTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2023-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_primary_answers_partial_exam_and_complete_broker_subject(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),40);self.assertEqual(self.r['pendingOriginalNumbers'],list(range(41,81)));self.assertFalse(self.r['fullPaperReviewed'])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-broker');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'partial-review-pending');self.assertFalse(q['verification']['expertReviewed'])
 def test_forty_original_prompts_and_all_options_match_independent_pdf(self):
  self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[4,11,25]);doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s))
  for q in self.q.values():
   text='\n'.join(doc[e['page']-1].get_text(clip=m.fitz.Rect(e['bounds']),sort=True)for e in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_guarantee_two_hundred_million_and_latest_fee_fine_annex(self):
  self.assertIn('2억원이상',self.text(15,'공인중개사법 시행령','24'));self.assertIn('30만원',self.text(19,'공인중개사법 시행령','별표 2'));self.assertEqual(self.q[20]['numericCheck']['maximumWon'],250000000*4//1000);self.assertFalse(self.q[20]['numericCheck']['includeSimultaneousLease']);self.assertIn('자격정지6월',self.text(22,'공인중개사법 시행규칙','별표3'));self.assertIn('자격정지3월',self.text(22,'공인중개사법 시행규칙','별표3'))
 def test_forms_preserve_corporate_conversion_and_owner_disclosed_rights(self):
  self.assertIn('법인으로한정',self.text(13,'부동산 거래신고 등에 관한 법률 시행규칙','별지 제1호서식'));self.assertIn('매도(임대)의뢰인이고지한사항',self.text(26,'공인중개사법 시행규칙','별지 제20호서식'));self.assertIn('환경조건',self.text(26,'공인중개사법 시행규칙','별지 제20호서식'))
 def test_original_deeming_provision_award_deadline_and_cemetery_width(self):
  t=self.text(29,'부동산 거래신고 등에 관한 법률','6-5');self.assertIn('전입신고',t);self.assertIn('임대차계약서가제출된경우로한정',t);self.assertIn('2개월이내',self.text(35,'부동산 거래신고 등에 관한 법률 시행령','19-3'));self.assertIn('최초로',self.text(35,'부동산 거래신고 등에 관한 법률 시행규칙','20-2'));self.assertIn('폭5미터이상의도로',self.text(30,'장사 등에 관한 법률 시행령','별표2'));self.assertIn('100제곱미터이하',self.text(30,'장사 등에 관한 법률 시행령','별표2'))
 def test_all_evidence_hashes_precede_exam_and_primary_case_covers_actual_debt(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2023-10-28');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2023-10-28');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  e=next(e for e in self.q[14]['legalEvidence']if e.get('sourceType')=='court-decision');self.assertIn('실제의피담보채무액까지',re.sub(r'\s','',(ROOT/e['textFile']).read_text()));self.assertEqual(self.q[14]['answer'],2)
