import copy,hashlib,io,json,sys,tempfile,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'scripts'))
import fitz
from realtor_content import build

class RealtorPublicationTest(unittest.TestCase):
 def write(self,root,path,obj):
  file=root/path;file.parent.mkdir(parents=True,exist_ok=True);file.write_text(json.dumps(obj),encoding='utf8')
 def fixture(self,root):
  doc=fitz.open();page=doc.new_page(width=300,height=300);page.insert_text((30,40),'Original formula x = 2');raw=doc.tobytes();doc.close();digest=hashlib.sha256(raw).hexdigest();path='data/originals/qnet/'+digest[:2]+'/'+digest+'.pdf';file=root/path;file.parent.mkdir(parents=True);file.write_bytes(raw)
  meta=dict(id='realtor-2026-stage1',year=2026,round=37,examDate='2026-10-31',sourceFile=path,sourceSha256=digest,answerFile=path,answerSha256=digest,answerPage=1,answers=[1]*80,keyFile='data/realtor/key.json',reviewFiles=['data/realtor/review.json'],publishedOriginalNumbers=[1],sourceUrl='https://www.q-net.or.kr/cst003.do',answerSourceUrl='https://www.q-net.or.kr/cst003.do',answerPublished='2026-12-02')
  review=dict(sourceSha256=digest,fullPageVisualSelfChecked=True,checkedAt='2026-12-26',pendingQuestions=list(range(2,81)),questions=[dict(number=i,page=1,bounds=[20,20,280,280],prompt='Original prompt',options=['a','b','c','d','e'],answer=1,unit='Unit',explanation='Own explanation',choiceNotes=['A','B','C','D','E'],publishReady=i==1)for i in range(1,81)])
  review['questions'][0]['figs']=[dict(page=1,bounds=[25,25,180,45],target='option',optionIndex=4,afterParagraph=0)]
  self.write(root,'data/assets.json',dict(images=[]));self.write(root,'data/realtor/papers.json',dict(papers=[meta]));self.write(root,meta['keyFile'],dict(sourceSha256=digest,visualSelfChecked=True,answers=meta['answers']));self.write(root,meta['reviewFiles'][0],review);(root/'src').mkdir();return meta,review
 def test_explicit_subset_and_source_only_lossless_image_reproduce(self):
  with tempfile.TemporaryDirectory()as tmp:
   root=Path(tmp);meta,review=self.fixture(root);out=build(root);self.assertEqual(out['publishedQuestions'],1);self.assertEqual(out['images'],1);self.assertEqual(len(out['pending']),79);self.assertEqual(build(root,check=True),out)
   source=(root/'src/realtor-bank.js').read_text();self.assertIn('realtor-37-stage1-01',source);self.assertNotIn('realtor-37-stage1-02',source)
   asset=json.loads((root/'data/assets.json').read_text())['images'][0];self.assertEqual(asset['encoding'],'lossless');self.assertEqual(asset['placements'][0]['optionIndex'],4)
   (root/'public'/asset['path']).write_bytes(b'changed')
   with self.assertRaises(ValueError):build(root,check=True)
 def test_pending_tamper_key_and_outside_bounds_never_publish(self):
  for kind in ['pending','key','hash','bounds','source','duplicate']:
   with self.subTest(kind=kind),tempfile.TemporaryDirectory()as tmp:
    root=Path(tmp);meta,review=self.fixture(root)
    if kind=='pending':meta['publishedOriginalNumbers']=[2]
    elif kind=='key':meta['answers'][0]=2
    elif kind=='hash':meta['sourceSha256']='0'*64
    elif kind=='bounds':review['questions'][0]['bounds']=[0,0,301,300]
    elif kind=='source':review['sourceSha256']='0'*64
    elif kind=='duplicate':review['questions'][1]['number']=1
    self.write(root,'data/realtor/papers.json',dict(papers=[meta]));self.write(root,meta['reviewFiles'][0],review)
    with self.assertRaises((ValueError,AssertionError)):build(root)

 def test_mobile_outputs_and_new_images_never_rewrite_web(self):
  with tempfile.TemporaryDirectory()as tmp:
   root=Path(tmp);meta,review=self.fixture(root);build(root)
   frozen={p:p.read_bytes()for p in root.rglob('*')if p.is_file()}
   appmeta=copy.deepcopy(meta);appmeta['reviewFiles']=['mobile/content/reviews/civil.json']
   self.write(root,'mobile/content/realtor-papers.json',dict(papers=[appmeta]));self.write(root,appmeta['reviewFiles'][0],review)
   out=build(root,mobile=True);self.assertEqual(out['publishedQuestions'],1);self.assertEqual(build(root,check=True,mobile=True),out)
   for p,data in frozen.items():self.assertEqual(p.read_bytes(),data)
   self.assertTrue((root/'mobile/content/realtor-bank.json').exists())
   # A different reviewed crop belongs only to the app asset tree.
   review['questions'][0]['figs'][0]['bounds']=[25,25,190,45]
   self.write(root,appmeta['reviewFiles'][0],review);build(root,mobile=True)
   asset=json.loads((root/'mobile/content/realtor-assets.json').read_text())['images'][0]
   self.assertTrue((root/'mobile/content'/asset['path']).exists());self.assertFalse((root/'public'/asset['path']).exists())
   for p,data in frozen.items():self.assertEqual(p.read_bytes(),data)
   appmeta['publishedOriginalNumbers']=[2];self.write(root,'mobile/content/realtor-papers.json',dict(papers=[appmeta]))
   with self.assertRaises(ValueError):build(root,mobile=True)

if __name__=='__main__':unittest.main()
