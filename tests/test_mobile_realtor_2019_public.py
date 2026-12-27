"""Historical public-law thresholds and source annexes, independent of app rendering."""
import copy,importlib.util,json,re,unittest
from decimal import Decimal
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('public2019',ROOT/'scripts/prepare-mobile-realtor-history.py');m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
class Realtor2019PublicTests(unittest.TestCase):
 def setUp(self):
  self.r=m.common.read('mobile/content/reviews/2019-stage2-session1-a-review.json');self.k=m.common.read(self.r['keyFile']);self.q={q['number']:q for q in self.r['questions']}
 def text(self,n,law,article):
  e=next(e for e in self.q[n]['legalEvidence']if e['law']==law and e['article']==article);return re.sub(r'\s','',(ROOT/e['rawFile']).with_suffix('.txt').read_text())
 def test_public_keys_subject_numbers_and_continuations(self):
  expected=[3,4,3,2,5,5,3,5,4,1,3,1,3,1,5,5,1,2,1,2,4,4,4,5,1,2,4,2,2,1,4,2,2,1,4,5,5,3,3,3]
  self.assertEqual([self.q[n]['answer']for n in range(41,81)],expected);self.assertEqual(self.k['answers'][40:],expected)
  rows=m.paper_rows(self.r)[1][40:];self.assertEqual([q['subjectNumber']for q in rows],list(range(1,41)));self.assertTrue(all(q['subjectId']=='realtor-public-law'for q in rows))
  self.assertEqual([q['number']for q in self.r['questions'][40:]if q.get('continuationBounds')],[43,58,65]);self.assertIn('①～③',self.q[69]['prompt']);self.assertIn('⑥ <생략>',self.q[69]['prompt']);self.assertEqual(len(self.q[69]['options']),5)
 def test_official_annex_pdf_is_linked_from_dated_selection_and_preserved(self):
  expected={49:('2019-03-19',[1,2]),51:('2017-09-19',[1,2]),65:('2019-10-22',[1,2]),75:('2019-10-22',[4,6,7])}
  for n,(revision,pages)in expected.items():
   e=next(e for e in self.q[n]['legalEvidence']if e.get('sourceType')=='official-annex-pdf');self.assertEqual(e['annexRevisionDate'],revision);self.assertEqual(e['visuallyInspectedPages'],pages);self.assertEqual(e['asOf'],'2019-10-26');self.assertLessEqual(e['observedEffectiveDate'],e['asOf']);m.common.preserved(e['rawFile'],e['sha256'],'data/staging/law-review/');m.common.preserved(e['selectionFile'],e['selectionSha256'],'data/staging/law-review/');self.assertIn(e['sourceUrl'].split('flSeq=')[1].split('&')[0],(ROOT/e['selectionFile']).read_text());self.assertGreaterEqual(len(m.fitz.open(ROOT/e['rawFile'])),max(pages))
  e=next(e for e in self.q[49]['legalEvidence']if e.get('sourceType')=='official-annex-pdf');s=re.sub(r'\s','',''.join(p.get_text()for p in m.fitz.open(ROOT/e['rawFile'])));self.assertIn('3천제곱미터',s);self.assertIn('액화가스',s);self.assertIn('격리병원',s);self.assertEqual(self.q[49]['answer'],4)
 def test_far_and_inducement_coefficient_largest_choices_are_recomputed(self):
  ratios=[100,300,500,350,400];coefs=list(map(Decimal,['0.7','0.7','1.9','1.6','1.3']))
  self.assertEqual(self.q[47]['numericCheck']['maximumFloorAreaRatiosPercent'],ratios);self.assertEqual(ratios.index(max(ratios))+1,self.q[47]['answer']);self.assertEqual(list(map(Decimal,self.q[51]['numericCheck']['infrastructureInducementCoefficients'])),coefs);self.assertEqual(coefs.index(max(coefs))+1,self.q[51]['answer']);self.assertIn('500퍼센트',self.text(47,'국토의 계획 및 이용에 관한 법률 시행령','85'))
 def test_exam_week_amendment_keeps_one_tenth_and_seven_days(self):
  e=next(e for e in self.q[63]['legalEvidence']if e['article']=='44');self.assertEqual(e['observedEffectiveDate'],'2019-10-24');s=self.text(63,'도시 및 주거환경정비법','44');self.assertIn('10분의1',s);self.assertIn('7일전까지',s);self.assertEqual(self.q[63]['options'][3],'ㄱ: 10, ㄴ: 7');self.assertEqual(self.q[63]['answer'],4)
 def test_next_day_cancellation_individual_notice_and_dormitory_distinctions(self):
  self.assertIn('다음날',self.text(59,'도시 및 주거환경정비법','26'));self.assertIn('다음 날',self.q[59]['choiceNotes'][1]);self.assertIn('분양대상자별분담금의추산액',self.text(61,'도시 및 주거환경정비법','72'));self.assertNotIn('분담금',self.text(61,'도시 및 주거환경정비법 시행령','59'));self.assertEqual(self.q[61]['answer'],4)
  self.assertIn('기숙사',self.text(65,'주택법 시행령','4'));self.assertNotIn('기숙사',self.text(65,'주택법 시행령','3'));self.assertIn('준주택',self.q[65]['choiceNotes'][2]);self.assertIn('8미터',self.text(65,'주택법','2'));self.assertEqual(self.q[65]['answer'],1)
 def test_construction_and_reporting_thresholds_do_not_use_advertising_tower_rule(self):
  self.assertIn('600세대',self.text(68,'주택법 시행령','28'));self.assertEqual(self.q[68]['answer'],2);s=self.text(74,'건축법','13');self.assertIn('1천제곱미터',s);self.assertIn('1퍼센트',s)
  c=self.q[77]['numericCheck'];values=[8,4,8,40,4];limits=[6,2,6,30,6];self.assertEqual(c['values'],values);self.assertEqual(c['reportingThresholdsExclusive'],limits);reported=[v>lim for v,lim in zip(values,limits)];self.assertEqual(c['reported'],reported);self.assertEqual(reported,[True,True,True,True,False]);self.assertEqual(reported.index(False)+1,self.q[77]['answer']);s=self.text(77,'건축법 시행령','118');self.assertIn('높이6미터를넘는장식탑',s);self.assertIn('높이4미터를넘는광고탑',s)
 def test_farm_landscaping_exclusion_and_twenty_eight_day_delegation(self):
  self.assertIn('조경목적으로식재한것을제외',self.text(79,'농지법 시행령','2'));self.assertEqual(self.q[79]['answer'],3);c=self.q[80]['numericCheck'];days=c['directWorkWeeks']*c['daysPerWeek'];self.assertEqual(days,28);self.assertEqual(c['directWorkDays'],days);self.assertLess(days,c['minimumDirectWorkDays']);self.assertIn('30일이상',self.text(80,'농지법 시행령','8'));s=self.text(80,'농지법','9');self.assertIn('3개월이상국외여행',s);self.assertIn('선거에따른공직취임',s);self.assertEqual(self.q[80]['answer'],3)
 def test_future_legal_annex_and_unchecked_transcription_are_rejected(self):
  for field in ['future-annex','transcription','choice-analysis']:
   r=copy.deepcopy(self.r);q=r['questions'][48]
   if field=='future-annex':next(e for e in q['legalEvidence']if e.get('sourceType')=='official-annex-pdf')['observedEffectiveDate']='2019-10-27'
   if field=='transcription':q['transcriptionSelfChecked']=False
   if field=='choice-analysis':q['choiceAnalysisSelfChecked']=False
   with self.subTest(field=field),self.assertRaises(ValueError):m.validate(r,self.k)
if __name__=='__main__':unittest.main()
