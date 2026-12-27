import importlib.util,re,unicodedata,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2023PublicTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2023-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']if q['number']>40}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e.get('article')==article);return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_complete_original_session_and_subject(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertTrue(self.r['fullPaperReviewed'])
  for q in rows[40:]:self.assertEqual(q['subjectId'],'realtor-public-law');self.assertEqual(q['verification']['subjectReviewStatus'],'complete-self-reviewed');self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed'])
 def test_forty_prompts_and_all_choices_match_pdf_including_three_continuations(self):
  self.assertEqual([q['number']for q in self.q.values()if q.get('continuationBounds')],[44,57,71]);doc=m.fitz.open(ROOT/self.r['sourceFile']);norm=lambda s:re.sub(r'\s','',unicodedata.normalize('NFKC',s))
  for q in self.q.values():
   text='\n'.join(doc[e['page']-1].get_text(clip=m.fitz.Rect(e['bounds']),sort=True)for e in [dict(page=q['page'],bounds=q['bounds']),*q.get('continuationBounds',[])]);parts=re.split('[①②③④⑤]',text);self.assertEqual(len(parts),6,q['number']);self.assertEqual(norm(re.sub(r'^\s*\d+\.','',parts[0])),norm(q['prompt']),q['number'])
   for i,(a,b)in enumerate(zip(parts[1:],q['options'])):self.assertEqual(norm(a),norm(b),(q['number'],i+1))
 def test_independent_ratios_and_official_formula(self):
  d=self.q[53]['numericCheck'];self.assertEqual((d['developedValue']-d['projectCost'])/d['previousValue']*100,d['ratioPercent']);self.assertEqual(d['ratioPercent'],150);e=self.q[53]['formulaEvidence'];m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');self.assertTrue(e['visuallySelfChecked']);d=self.q[77]['numericCheck'];self.assertEqual((d['aboveFloors']*d['floorArea']-d['aboveAccessoryParking'])/d['lotArea']*100,700)
 def test_exam_date_housing_rules_distinguish_bankruptcy_and_discretionary_rejection(self):
  t=self.text(65,'주택법 시행령','72-3');self.assertIn('마이너스1퍼센트',t);self.assertIn('3개월연속',t);self.assertIn('20퍼센트이상감소',t);t=self.text(66,'주택법','49');self.assertIn('파산',t);self.assertIn('시공을보증한자또는입주예정자',t);self.assertIn('허가신청서를제출하기전까지서면으로동의를철회',self.text(71,'주택법 시행령','75'))
 def test_same_use_exemption_preserves_karaoke_exception_and_annex_categories(self):
  t=self.text(74,'건축법 시행령','별표 1');self.assertIn('자동차영업소',t);self.assertIn('노래연습장',t);self.assertIn('1천제곱미터미만',t);self.assertIn('러목',self.text(74,'건축법 시행령','14'));self.assertEqual(self.q[74]['answer'],4);self.assertIn('9미터',self.text(75,'건축법 시행령','32'));self.assertIn('일부',self.text(80,'농지법','9'))
 def test_all_evidence_hashes_and_effective_dates(self):
  for q in self.q.values():
   for e in q['legalEvidence']:
    self.assertEqual(e['asOf'],'2023-10-28');self.assertLessEqual(e['observedEffectiveDate'],'2023-10-28');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
    if e.get('selectionFile'):m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/')
    if e.get('extractionFile'):m.common.preserved(e['extractionFile'],e['extractionSha256'],'data/staging/law-review/')
