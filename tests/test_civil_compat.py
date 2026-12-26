import unittest,sys,importlib.util,copy
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent.parent/'scripts'))
spec=importlib.util.spec_from_file_location('publish_civil',Path(__file__).resolve().parent.parent/'scripts/publish-civil.py');publisher=importlib.util.module_from_spec(spec);spec.loader.exec_module(publisher)
class CivilImportCompatibilityTest(unittest.TestCase):
 def test_restored_choice_markers_do_not_revise_existing_first_import(self):
  source={'questions':[{'number':16,'options':[{'number':1,'blocks':[[{'type':'text','text':'\t\t'},{'type':'text','text':'①'},{'type':'text','text':'\t'},{'type':'image','sourceMember':'figure'}]]}]}], 'imageCandidates':[{'placements':[{'number':16,'target':'option','optionIndex':0,'paragraphIndex':0,'tokenIndex':3},{'number':16,'target':'prompt','optionIndex':None,'paragraphIndex':1,'tokenIndex':1}]}]}
  publisher.canonicalize_first_import(source)
  self.assertEqual(source['questions'][0]['options'][0]['blocks'][0],[{'type':'text','text':''},{'type':'image','sourceMember':'figure'}])
  self.assertEqual([p['tokenIndex']for p in source['imageCandidates'][0]['placements']],[1,1])
  once=copy.deepcopy(source);publisher.canonicalize_first_import(source);self.assertEqual(once,source)

class ReviewedLayoutTest(unittest.TestCase):
 def prepare_module(self):
  spec=importlib.util.spec_from_file_location('prepare_series',Path(__file__).resolve().parent.parent/'scripts/prepare-civil-series.py');module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module
 def test_native_question_text_cannot_be_discarded_as_a_title(self):
  import hashlib
  module=self.prepare_module();xml='<GShapeObjectControl><Text>mechanics</Text></GShapeObjectControl>';digest=hashlib.sha256(xml.encode()).hexdigest()
  original={'nativeObjects':[{'sourceXml':xml}]};row={'subjectName':'mechanics','preambleDecorationSha256':[digest]}
  module.review_preamble_decoration(original,row);self.assertEqual(original['nativeObjects'],[]);self.assertEqual(original['ignoredPreambleNativeObjects'][0]['sha256'],digest)
  with self.assertRaises(AssertionError):module.review_preamble_decoration({'nativeObjects':[{'sourceXml':xml}]},dict(row,subjectName='different subject'))
  module.review_preamble_decoration(original:={'nativeObjects':[{'sourceXml':xml}]},{'subjectName':'mechanics'});self.assertEqual(len(original['nativeObjects']),1)
 def test_explicit_adjacent_choice_exclusion_preserves_other_source_pixels(self):
  from PIL import Image
  module=self.prepare_module();source=Image.new('RGB',(10,10),'black');region={'crop':[2,2,9,9],'excludeAdjacentContent':[[2,6,7,9]]};actual=module.crop_region(source,region)
  self.assertEqual(actual.getpixel((0,0)),(0,0,0));self.assertEqual(actual.getpixel((0,4)),(255,255,255));self.assertEqual(actual.getpixel((6,6)),(0,0,0));self.assertEqual(source.getpixel((2,6)),(0,0,0))
  with self.assertRaises(AssertionError):module.crop_region(source,dict(region,excludeAdjacentContent=[[0,0,10,10]]))
