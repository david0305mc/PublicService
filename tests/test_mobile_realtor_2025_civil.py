# coding: utf-8
import importlib.util,re,json,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
sp=importlib.util.spec_from_file_location('history',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(sp);sp.loader.exec_module(m)
class Realtor2025CivilTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2025-stage1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,case=None,law=None,article=None):
  e=next(e for e in self.q[n]['legalEvidence']if (case and case in e.get('caseNumber',''))or(law and e['law']==law and e['article']==article));return re.sub(r'\s','',(ROOT/e['textFile']).read_text())
 def test_complete_eighty_reconcile_original_key_and_review_flags(self):
  m.validate(self.r,self.k);_,rows=m.paper_rows(self.r);self.assertEqual(len(rows),80);self.assertTrue(self.r['fullPaperReviewed']);self.assertEqual(self.r['pendingOriginalNumbers'],[]);self.assertEqual(self.r['visuallyInspectedPages'],list(range(1,13)));self.assertEqual(self.k['answers'][40:],[2,3,1,5,3,1,2,3,4,3,4,2,1,5,4,4,3,1,2,5,4,4,2,5,1,3,5,4,1,4,5,3,2,2,5,2,3,5,1,2])
  for q in rows:
   self.assertEqual(q['verification']['paperReviewStatus'],'complete-self-reviewed');self.assertFalse(q['verification']['expertReviewed']);self.assertFalse(q['verification']['currentStandardReviewed']);self.assertEqual(len(q['choiceNotes']),5)
 def test_scanned_text_party_roles_and_choice_combinations_are_corrected(self):
  doc=m.fitz.open(ROOT/self.r['sourceFile'])
  for n in range(41,81):
   q=self.q[n];m.common.source_regions(doc,q);self.assertEqual(len(q['options']),5);self.assertEqual(q['transcriptionMethod'],'local-ocr-with-complete-visual-correction');self.assertRegex(q['ocrCandidateSha256'],r'^[a-f0-9]{64}$')
  self.assertIn('무권대리인 乙이 甲',self.q[43]['prompt']);self.assertIn('제548조',self.q[68]['options'][2]);self.assertIn('甲의 동의',self.q[58]['options'][1]);self.assertEqual(self.q[72]['options'],['ㄱ','ㄷ','ㄱ, ㄴ','ㄴ, ㄷ','ㄱ, ㄴ, ㄷ']);self.assertIn('2025.2.15.',self.q[75]['prompt'])
 def test_civil_law_and_case_evidence_hashes_and_exam_cutoff(self):
  for n in range(41,81):
   for e in self.q[n]['legalEvidence']:
    self.assertEqual(e['asOf'],'2025-10-25');self.assertLessEqual(e.get('decisionDate',e.get('observedEffectiveDate')),'2025-10-25');m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/')
 def test_prescription_substitute_claim_and_partial_lien_extinction(self):
  t=self.text(55,case='94다43825');self.assertIn('그이행불능전에',t);self.assertIn('등기청구권을행사',t);self.assertIn('위반행위가있었던필지의토지에대하여만',self.text(64,case='2018다301350'));self.assertIn('물권법정주의',self.text(52,case='2022다273018'));self.assertIn('등기',self.text(54,case='96다16896'))
 def test_renewal_arrival_and_mixed_debt_security_procedural_costs(self):
  self.assertIn('갱신요구가도달한때',self.text(75,case='2023다258672'));self.assertIn('차용금반환채무의전부또는일부만이남게된경우',self.text(77,case='2003다29968'));self.assertIn('본등기를마치기위해지출한절차비용과취득세등은스스로부담',self.text(77,case='2017다266177'));self.assertIn('특별한제한은없다',self.text(69,case='2016다42077'));self.assertIn('인도한날',self.text(76,law='집합건물의 소유 및 관리에 관한 법률',article='9-2'))
 def test_title_trust_reacquisition_and_busan_threshold(self):
  self.assertIn('여전히물권적청구권',self.text(79,case='2010다89814'));self.assertIn('침해부당이득반환',self.text(79,case='2012다97864'));self.assertIn('상속인과의관계에서도여전히유효',self.text(78,case='2011다99498'));self.assertEqual(600000000+1000000*100,700000000);self.assertGreater(700000000,690000000);self.assertIn('6억9천만원',self.text(80,law='상가건물 임대차보호법 시행령',article='2'));self.assertEqual(self.q[80]['answer'],2)
