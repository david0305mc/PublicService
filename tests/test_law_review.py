import importlib.util,tempfile,unittest
from pathlib import Path
spec=importlib.util.spec_from_file_location('law_review',Path(__file__).resolve().parent.parent/'scripts/law-review.py');module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
class LawReviewTests(unittest.TestCase):
 def data(self,date='2021. 4. 21.',article='제4조'):
  return f'<html><h1>소년법 [시행 {date}]</h1><p>{article}(보호)</p><script>not source text</script></html>'.encode()
 def test_future_effective_source_and_wrong_article_cannot_be_marked_retrieved(self):
  for data in [self.data('2026. 10. 2.'),self.data(article='제5조'),self.data(article='제4조의2'),b'<h1>error</h1>']:
   with self.assertRaises(ValueError):module.inspect_html(data,'소년법','4','2026-04-04')
 def test_valid_past_header_does_not_approve_answers(self):
  with tempfile.TemporaryDirectory()as temp:
   root=Path(temp);calls=[]
   def fetch(url):calls.append(url);return self.data(),url
   first=module.fetch_article('소년법','4','2026-04-04',root,fetch);second=module.fetch_article('소년법','4','2026-04-04',root,fetch)
   self.assertEqual(first,second);self.assertEqual(len(calls),1);self.assertFalse(first['versionSelectionVerified']);self.assertFalse(first['answerApproved']);self.assertFalse(first['currentStandardReviewed'])
   (root/first['rawFile']).write_bytes(b'changed')
   with self.assertRaises(ValueError):module.fetch_article('소년법','4','2026-04-04',root,fetch)
 def test_external_redirect_and_invalid_input_rejected(self):
  for article in ['0','4&mode=1','../4']:
   with self.assertRaises(ValueError):module.request_url('소년법',article,'2026-04-04')
  with tempfile.TemporaryDirectory()as temp:
   with self.assertRaises(ValueError):module.fetch_article('소년법','4','2026-04-04',Path(temp),lambda u:(self.data(),'https://example.org/'))
