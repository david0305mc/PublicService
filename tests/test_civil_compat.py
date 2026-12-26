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
