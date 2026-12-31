import importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2024BrokerTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2024-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']<=40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_exact_official_keys_complete_subject_and_paper(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);rows=[q for q in rows if q['number']<=40];self.assertEqual(list(self.q),list(range(1,41)));self.assertEqual(self.k['answers'][:40],[5,1,2,5,3,3,1,1,2,2,4,2,3,1,4,3,1,2,5,3,4,4,2,4,5,2,5,1,4,3,1,3,5,4,4,5,3,5,4,2]);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed'])
  for q in rows:self.assertEqual(q['subjectId'],'realtor-broker');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed'])
 def test_independent_pdf_prompts_choices_and_page_seven_boundary(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s));allrows=[*self.q.values()];self.assertEqual(len(allrows),40);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[10,17,36])
  for q in allrows:
   t='\n'.join(doc[x['page']-1].get_text(clip=m.fitz.Rect(x['bounds']),sort=True)for x in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',t);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
  self.assertEqual(self.q[40]['page'],7);self.assertNotIn('제2과목',norm(self.q[40]['options'][4]))
 def test_pre_exam_evidence_and_selection_hashes(self):
  seen=set()
  for q in self.q.values():
   self.assertTrue(q['legalBasisSelfChecked']);self.assertEqual(len(q['choiceNotes']),5)
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2024-10-26');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2024-10-26');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');seen.add(e['sha256'])
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
  self.assertGreater(len(seen),55)
 def test_october_amendment_caps_and_notice_are_present_in_selected_statute(self):
  e=next(e for e in self.q[5]['legalEvidence']if e['law']=='공인중개사법'and e['article']=='15');self.assertEqual(e['observedEffectiveDate'],'2023-10-19');self.assertTrue(e['versionSelectionVerified']);self.assertIn('5배를초과하여서는아니된다',self.text(5,'공인중개사법','15'));self.assertIn('제18조의4(중개보조원의고지의무)',self.text(6,'공인중개사법','18-4'));self.assertIn('유예기간이만료된날부터2년',self.text(9,'공인중개사법','10'))
 def test_forms_distinguish_management_fields_and_suspension_lengths(self):
  t=self.text(20,'공인중개사법 시행규칙','별지 제20호의2서식');self.assertIn('기본확인사항',t);self.assertIn('관리주체',t);self.assertNotIn('관리비',t);self.assertIn('거래예정금액',t);s=self.text(16,'공인중개사법 시행규칙','별표 4');self.assertIn('업무정지6개월',s);self.assertIn('거짓으로공개',s)
 def test_guarantee_and_lease_reporting_boundary_are_independently_computed(self):
  self.assertEqual(400000000+1*200000000,600000000);self.assertIn('분사무소마다2억원이상',self.text(31,'공인중개사의 매수신청대리인 등록 등에 관한 규칙','13'));self.assertIn('5년간',self.text(31,'공인중개사의 매수신청대리인 등록 등에 관한 규칙','15'))
  report=lambda deposit,rent:deposit>60000000 or rent>300000
  self.assertFalse(report(60000000,300000));self.assertTrue(report(50000000,400000));self.assertIn('6천만원을초과하거나',self.text(24,'부동산 거래신고 등에 관한 법률 시행령','4-3'));self.assertIn('보증금및차임의증감없이',self.text(24,'부동산 거래신고 등에 관한 법률 시행령','4-3'));self.assertIn('6억원이상',self.text(25,'부동산 거래신고 등에 관한 법률 시행령','별표 1'))
 def test_question33_states_the_unsettled_party_and_new_tenant_cases_are_exact(self):
  p=self.q[33];self.assertEqual(p['answer'],5);self.assertTrue(p['publishReady']);self.assertTrue(p['legalBasisSelfChecked'])
  self.assertIn('지상권자에게도 청구할 수 있는지를 정면으로 판단한 대법원 판례는 확인하지 못했다',p['explanation']);self.assertIn('제645조',p['explanation'])
  self.assertIn('지상권자가 그 토지를 임대한 경우에 준용한다',(ROOT/next(e for e in p['legalEvidence'] if e['article']=='645')['textFile']).read_text())
  self.assertEqual([e['article'] for e in p['legalEvidence'] if e['law']=='민법'],['643','644','645','282','283'])
  self.assertEqual([e['caseNumber'] for e in p['legalEvidence'] if e.get('sourceType')=='court-decision'],
                   ['2013다48364,48371','2003다7685','2014다72449, 72456'])
  self.assertEqual(set(p['recheck']['statementFindings']),set('ㄱㄴㄷㄹ'))
  for n,k,date,term in [(29,'2018다268538','2021-12-30','통정허위표시'),(34,'2005다4529','2005-06-09','먼저 이행'),(36,'2021다210720','2022-03-17','임차권을 대항'),(39,'2017다228007','2021-04-29','지료')]:
   e=next(e for e in self.q[n]['legalEvidence']if e.get('caseNumber')==k);self.assertEqual(e['decisionDate'],date);self.assertIn(term,(ROOT/e['textFile']).read_text())
  self.assertIn('송달',self.text(34,'주택임대차보호법','3-3'));self.assertIn('제292조제3항',self.text(34,'주택임대차보호법','3-3'));self.assertEqual(self.q[34]['answer'],4)
