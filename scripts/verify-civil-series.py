"""Verify all added civil series against original HWPX, images and final PDFs."""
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
                      if re.search(re.escape(paper['subjectName'])+r'\s+[나ⒷB]\s+',line)]
            assert list(map(int,re.findall(r'\b[1-4]\b',re.split(r'\s+[나ⒷB]\s+',match)[1])))==paper['answers']
        text = ''
        for original, question in zip(prepared['questions'],rows):
            assert [o['number'] for o in original['options']]==[1,2,3,4]
            groups = [original['promptBlocks']]+[o['blocks'] for o in original['options']]
            text += tokens_text(groups[0])
            text += ''.join(tokens_text(group,original.get('embeddedChoiceLabels',False)) for group in groups[1:])
            for raw,converted in zip(groups,[question['content']['prompt']]+question['content']['options']):
                before = re.sub(r'^\s*(?:\d+\.|[①②③④])\s*','',tokens_text(raw),count=1)
                assert normalize(before)==normalize(tokens_text(converted)), question['id']
                for block in converted:
                    for token in block:
                        if token['type']=='equation':
                            assert token['math']==convert(token['sourceScript'])
                            assert token['label']==plain(token['math'])
            assert question['solution']['answer']==question['answer']+1
            assert len(question['choiceNotes'])==4 and len(question['solution']['steps'])>=2
            assert not question['verification']['expertReviewed'] and not question['verification']['currentStandardReviewed']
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
        result = dict(paperId=paper['id'],questions=20,equations=count,images=len(prepared['imageCandidates']),finalPdfMatched=True,
                      sourceTextMatched=True,losslessPixelsMatched=True,expertReviewed=False,currentStandardReviewed=False)
        results.append(result)
        print(paper['id'], ': 원문·최종정답 20개, 수식',count,'개, 도면',result['images'],'개 픽셀/해시 일치')
    report = dict(version=1,papers=results,questions=sum(r['questions'] for r in results))
    (ROOT/'data/staging/civil-series-verification.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    return report


if __name__=='__main__':
    verify()
