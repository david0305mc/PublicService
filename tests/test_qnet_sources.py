import io,json,sys,tempfile,unittest,zipfile
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'scripts'))
from qnet_sources import official,listing,attachments,collect,validate,analyze

class QnetIntakeTest(unittest.TestCase):
 def row(self):return dict(programId='realtor',year=2026,session=37,role='question',articleId='123',sourceUrl='https://www.q-net.or.kr/cst003.do?artlSeq=123')
 def page(self,mark='공공누리 1유형 출처표시'):
  return mark+"<button onclick=\"fileDown('bbs/Q004/Q004_123', '문제.zip', '123');\">download</button>"
 def zip(self,name='문제.hwp',data=bytes.fromhex('d0cf11e0a1b11ae1')):
  out=io.BytesIO()
  with zipfile.ZipFile(out,'w')as z:z.writestr(name,data)
  return out.getvalue()
 def test_only_exact_official_endpoint_allowed(self):
  for u in ['http://www.q-net.or.kr/cst003.do','https://www.q-net.or.kr.evil.test/cst003.do','https://evil@www.q-net.or.kr/cst003.do','https://www.q-net.or.kr/other']:
   with self.assertRaises(ValueError):official(u)
  self.assertTrue(official(self.row()['sourceUrl']))
 def test_final_key_listing_does_not_accept_provisional_answers(self):
  row=lambda title:"<tr><a onclick=\"goNext('123', '1', 'Y')\">"+title+"</a><span class=\"date\">2026.12.02</span></tr>"
  text=row('2026년 제37회 공인중개사 가답안')+row('2026년 제37회 공인중개사 최종정답')
  rows=listing(text,'final-answer',2017,2026)
  self.assertEqual(len(rows),1);self.assertEqual(rows[0]['session'],37);self.assertEqual(rows[0]['published'],'2026-12-02')
 def test_notice_specific_permission_and_observed_attachment_required(self):
  self.assertEqual(len(attachments(self.page(),self.row())),1)
  with self.assertRaises(ValueError):attachments(self.page('공공누리 4유형'),self.row())
  with self.assertRaises(ValueError):attachments(self.page().replace('bbs/Q004/Q004_123','../../secret'),self.row())
 def test_archive_path_traversal_and_html_error_rejected(self):
  with self.assertRaises(ValueError):validate(self.zip('../outside.hwp'),'.zip')
  with self.assertRaises(ValueError):validate(b'<html>Access denied</html>','.zip')
 def test_resume_checks_original_without_network_and_refuses_tampering(self):
  with tempfile.TemporaryDirectory()as tmp:
   root=Path(tmp);row=self.row();attachment=attachments(self.page(),row)[0];data=self.zip()
   first=collect(row,attachment,root=root,request=lambda _:data)
   self.assertEqual(len(first['documents']),1)
   def fail(_):raise AssertionError('Downloaded twice')
   second=collect(row,attachment,first,root,fail)
   self.assertEqual(first,second)
   (root/first['path']).write_bytes(b'changed')
   with self.assertRaises(ValueError):collect(row,attachment,first,root,fail)
 def test_offline_analysis_keeps_text_candidates_outside_service(self):
  import fitz
  with tempfile.TemporaryDirectory()as tmp:
   root=Path(tmp);doc=fitz.open();p=doc.new_page();p.insert_text((30,40),'1. A source question');data=doc.tobytes();doc.close()
   row=self.row();attachment=dict(attachments(self.page(),row)[0],filename='original.pdf')
   record=collect(row,attachment,root=root,request=lambda _:data)
   summary=analyze(dict(entries=[record]),root)
   self.assertEqual(summary['publishedQuestions'],0);self.assertEqual(summary['documents'],1)
   self.assertFalse(summary['entries'][0]['finalKeysVerified'])
   self.assertEqual(summary['entries'][0]['sparseTextPages'],[1])
   (root/record['path']).write_bytes(b'bad')
   with self.assertRaises(ValueError):analyze(dict(entries=[record]),root)

if __name__=='__main__':unittest.main()
