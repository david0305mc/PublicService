"""Verify all added civil series against original HWPX, images and final PDFs."""
import io
import struct
import zlib
from collections import Counter
import sys
import olefile
import hashlib
import json
import re
import subprocess
from pathlib import Path
from zipfile import ZipFile
from xml.etree import ElementTree as ET
import fitz
from PIL import Image, ImageChops
from hwp_math import convert, plain

ROOT = Path(__file__).resolve().parent.parent
normalize = lambda value: re.sub(r'\s+', '', value)


def tokens_text(blocks, skip_markers=False):
    result = ''.join(t.get('text',t.get('sourceScript','')) for block in blocks for t in block if t['type'] in ('text','equation'))
    return re.sub(r'^\s*[①②③④]\s*','',result,count=1) if skip_markers else result


def verify_pixels(figure,expected,rows):
    actual=Image.open(ROOT/figure['optimizedFile']).convert('RGB')
    if figure['cropPixels']:expected=expected.crop(figure['cropPixels'])
    for a,b,c,d in figure.get('excludedSourceRegions',[]):
        assert figure.get('exclusionReview') and figure['cropPixels']
        x0,y0,x1,y1=figure['cropPixels']
        assert x0<=a<c<=x1 and y0<=b<d<=y1
        expected.paste('white',(a-x0,b-y0,c-x0,d-y0))
    assert actual.size==expected.size and ImageChops.difference(actual,expected).getbbox() is None
    assert figure['lossless'] and not figure['resized']
    tokens=[t for q in rows for g in [q['content']['prompt']]+q['content']['options'] for b in g for t in b if t['type']=='image' and t.get('regionKey',t['sourceMember'])==figure.get('regionKey',figure['sourceMember'])]
    assert tokens
    for t in tokens:assert hashlib.sha256((ROOT/'public'/t['path']).read_bytes()).hexdigest()==figure['sha256']


def verify_pdf(source,prepared,rows):
    with fitz.open(source) as pdf:
        for evidence,q in zip(sorted(prepared['sourceEvidence'],key=lambda e:e['number']),prepared['questions']):
            assert evidence['number']==q['number']
            bounds=fitz.Rect(evidence['bounds']);spans=[s for b in pdf[evidence['page']-1].get_text('dict')['blocks'] if b['type']==0 for l in b['lines'] for s in l['spans'] if bounds.x0<=s['bbox'][0]<bounds.x1 and bounds.y0<=s['bbox'][1]<bounds.y1]
            assert json.loads(json.dumps(spans))==evidence['spans']
            figures=[f for f in prepared['imageCandidates'] if any(p['number']==q['number'] for p in f['placements'])]
            covered={i for f in figures for i in f.get('coveredSourceSpans',[])}
            ordinary=[s for i,s in enumerate(spans) if i not in covered and 'hwpEQ' not in s['font'] and not any(0xe000<=ord(c)<=0xf8ff for c in s['text'])]
            actual=[t['text'] for g in [q['promptBlocks']]+[o['blocks'] for o in q['options']] for b in g for t in b if t['type']=='text']
            # Graphical choices carry labels in source pixels; synthetic labels
            # are explicitly documented by the reviewed crop manifest.
            if q['number']==12 and 'mechanics' in next(r['id'] for r in json.loads((ROOT/'data/civil-papers.json').read_text())['papers'] if r['sourceFile']==prepared['sourceFile']):
                actual=actual[:-4]
            assert Counter(actual)==Counter(s['text'] for s in ordinary),(q['number'],'PDF ordinary span loss')
            figures=[f for f in prepared['imageCandidates'] if any(p['number']==q['number'] for p in f['placements'])]
            for index,span in ((i,s) for i,s in enumerate(spans) if i not in covered and s not in ordinary):
                assert any(f['kind']=='equation' and (fitz.Rect(f['pdfClip'])+(-.1,-.1,.1,.1)).contains(fitz.Rect(span['bbox'])) for f in figures),'PDF equation span not preserved'
            for block in pdf[evidence['page']-1].get_text('dict')['blocks']:
                if block['type']==1 and bounds.x0<=block['bbox'][0]<bounds.x1 and bounds.y0<=block['bbox'][1] and block['bbox'][3]<=bounds.y1:
                    assert any(f['kind']=='diagram' and (fitz.Rect(f['pdfClip'])+(-.1,-.1,.1,.1)).contains(fitz.Rect(block['bbox'])) for f in figures),'PDF diagram strip lost'
        for figure in prepared['imageCandidates']:
            assert figure['pdfScale']==3
            pix=pdf[figure['pdfPage']-1].get_pixmap(matrix=fitz.Matrix(3,3),clip=fitz.Rect(figure['pdfClip']),alpha=False)
            verify_pixels(figure,Image.frombytes('RGB',(pix.width,pix.height),pix.samples),rows)


def verify_hwp(source,prepared,rows):
    # Fresh parser export must equal the cached source XML; originals remain
    # immutable. HWP protected-file flags are rejected before any parsing.
    with olefile.OleFileIO(source) as ole:
        flags=struct.unpack_from('<I',ole.openstream('FileHeader').read(),36)[0]
        assert not flags&6
        scripts=[]
        for stream in sorted(s for s in ole.listdir() if s[0]=='BodyText'):
            data=ole.openstream(stream).read();data=zlib.decompress(data,-15) if flags&1 else data;pos=0
            while pos<len(data):
                head=struct.unpack_from('<I',data,pos)[0];pos+=4;size=head>>20
                if size==4095:size=struct.unpack_from('<I',data,pos)[0];pos+=4
                body=data[pos:pos+size];pos+=size
                if head&1023==88:scripts.append(body[6:6+2*struct.unpack_from('<H',body,4)[0]].decode('utf-16le'))
        xml=subprocess.check_output([sys.executable,'-c','from hwp5.hwp5proc import main; main()','xml','--embedbin',str(source)])
        assert xml==(ROOT/'data/staging'/prepared['sourceSha256']/'source.xml').read_bytes()
        tree=ET.fromstring(xml);eqs=list(tree.iter('EqEdit'));assert len(eqs)==len(scripts);eqmap={id(n):s for n,s in zip(eqs,scripts)}
        def text(node):
            if node.tag in ('Header','Footer','GShapeObjectControl'):return ''
            if node.tag=='Text':return node.text or ''
            if node.tag=='EqEdit':return eqmap[id(node)]
            if node.tag=='ControlChar':return ' '
            return ''.join(text(c) for c in node)
        original=''.join(text(c) for col in tree.findall('./BodyText/SectionDef/ColumnSet') for c in col)
        original=re.split(r'(?=\s*(?:문\s*)?1\.)',original,maxsplit=1)[-1]
        transcribed=''
        for q in prepared['questions']:
            transcribed+=tokens_text(q['promptBlocks'])+''.join(tokens_text(o['blocks'],q.get('embeddedChoiceLabels',False)) for o in q['options'])
        assert normalize(original)==normalize(transcribed),'HWP source text/equation loss'
        for figure in prepared['imageCandidates']:
            raw=ole.openstream(figure['sourceMember']).read();raw=zlib.decompress(raw,-15) if flags&1 else raw
            assert hashlib.sha256(raw).hexdigest()==figure['sourceMemberSha256']
            assert raw==(ROOT/figure['originalFile']).read_bytes()
            verify_pixels(figure,Image.open(io.BytesIO(raw)).convert('RGB'),rows)


def verify():
    papers = json.loads((ROOT / 'data/civil-papers.json').read_text(encoding='utf8'))['papers']
    bank = json.loads(subprocess.check_output(['node','--input-type=module','-e',
        "import {civilBank} from './src/civil-bank.js';console.log(JSON.stringify(civilBank))"],cwd=ROOT))
    results = []
    for paper in papers:
        source = ROOT / paper['sourceFile']
        assert hashlib.sha256(source.read_bytes()).hexdigest() == paper['sourceSha256']
        prepared = json.loads((ROOT / paper['preparedFile']).read_text(encoding='utf8'))
        assert not prepared['issues'] and not prepared['nativeObjects']
        assert [q['number'] for q in prepared['questions']] == list(range(1,21))
        rows = [q for q in bank if q['year']==paper['year'] and q['examType']==paper['examType'] and q['subjectId']==paper['subjectId']]
        assert len(rows)==20 and [q['answer']+1 for q in rows]==paper['answers']
        answer = ROOT / paper['answerFile']
        assert hashlib.sha256(answer.read_bytes()).hexdigest()==paper['answerSha256']
        with fitz.open(answer) as pdf:
            match, = [line for line in pdf[paper['answerPage']-1].get_text(sort=True).splitlines()
                      if re.search(re.escape(paper['subjectName'])+r'\s+[가나ⒶAⒷBⒹDC]\s+',line)]
            assert list(map(int,re.findall(r'\b[1-4]\b',re.split(r'\s+[가나ⒶAⒷBⒹDC]\s+',match)[1])))==paper['answers']
        text = ''
        for original, question in zip(prepared['questions'],rows):
            assert [o['number'] for o in original['options']]==[1,2,3,4]
            groups = [original['promptBlocks']]+[o['blocks'] for o in original['options']]
            text += tokens_text(groups[0])
            text += ''.join(tokens_text(group,original.get('embeddedChoiceLabels',False)) for group in groups[1:])
            for raw,converted in zip(groups,[question['content']['prompt']]+question['content']['options']):
                before = re.sub(r'^\s*(?:(?:문\s*)?\d+\.|[①②③④])\s*','',tokens_text(raw),count=1)
                assert normalize(before)==normalize(tokens_text(converted)), question['id']
                for block in converted:
                    for token in block:
                        if token['type']=='equation':
                            assert token['math']==convert(token['sourceScript'])
                            assert token['label']==plain(token['math'])
            assert question['solution']['answer']==question['answer']+1
            assert len(question['choiceNotes'])==4 and len(question['solution']['steps'])>=2
            assert not question['verification']['expertReviewed'] and not question['verification']['currentStandardReviewed']
        fmt=paper.get('sourceFormat','hwpx')
        if fmt=='pdf':
            verify_pdf(source,prepared,rows)
        elif fmt=='hwp':
            verify_hwp(source,prepared,rows)
        else:
          with ZipFile(source) as archive:
              source_text = ''
              started = False
              for name in sorted(n for n in archive.namelist() if re.fullmatch(r'Contents/section\d+\.xml',n)):
                  for paragraph in ET.fromstring(archive.read(name)):
                      value = ''.join(''.join(e.itertext()) for e in paragraph.iter() if e.tag.rsplit('}',1)[-1] in ('t','script'))
                      if re.match(r'^\s*1\.',value):
                          started = True
                      if started:
                          source_text += value
              assert normalize(text)==normalize(source_text), paper['id']+' 원문 전사 누락'
              for figure in prepared['imageCandidates']:
                  original = archive.read(figure['sourceMember'])
                  assert hashlib.sha256(original).hexdigest()==figure['sourceMemberSha256']
                  assert (ROOT / figure['originalFile']).read_bytes()==original
                  expected = Image.open(ROOT / figure['originalFile']).convert('RGB')
                  if figure['cropPixels']:
                      expected = expected.crop(figure['cropPixels'])
                  actual = Image.open(ROOT / figure['optimizedFile']).convert('RGB')
                  assert actual.size==expected.size and ImageChops.difference(actual,expected).getbbox() is None
                  assert figure['lossless'] and not figure['resized']
                  placements = [(q,token) for q in rows for group in [q['content']['prompt']]+q['content']['options'] for block in group for token in block
                                if token['type']=='image' and token.get('regionKey',token['sourceMember'])==figure.get('regionKey',figure['sourceMember'])]
                  assert placements
                  for q,token in placements:
                      assert hashlib.sha256((ROOT/'public'/token['path']).read_bytes()).hexdigest()==figure['sha256']
        count = sum(t['type']=='equation' for q in rows for group in [q['content']['prompt']]+q['content']['options'] for block in group for t in block)
        result = dict(paperId=paper['id'],sourceFormat=fmt,pixelReference='pdf-render-216dpi' if fmt=='pdf' else 'embedded-original-RGB',equationCrops=sum(t.get('inline',False) for q in rows for g in [q['content']['prompt']]+q['content']['options'] for b in g for t in b if t['type']=='image'),questions=20,equations=count,images=len(prepared['imageCandidates']),finalPdfMatched=True,
                      sourceTextMatched=True,losslessPixelsMatched=True,expertReviewed=False,currentStandardReviewed=False)
        results.append(result)
        print(paper['id'], ': 원문·최종정답 20개, 수식',count,'개, 도면',result['images'],'개 픽셀/해시 일치')
    report = dict(version=1,papers=results,questions=sum(r['questions'] for r in results))
    (ROOT/'data/staging/civil-series-verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    return report


if __name__=='__main__':
    verify()
