"""Repartition verified HWPX paragraphs and apply explicit source-image crops."""
import copy
import hashlib
import io
import json
import re
from pathlib import Path
import fitz
from PIL import Image
from hwpx import extract_hwpx, split_questions, write_json
from hwp import extract_hwp
from pdf_civil import extract_pdf
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent


def crop_region(image, region):
    x0,y0,x1,y1 = region['crop']
    assert 0 <= x0 < x1 <= image.width and 0 <= y0 < y1 <= image.height
    cut = image.crop(region['crop'])
    # Only explicitly inspected adjacent-choice content may be excluded. The
    # actual question diagram and every choice retain their original pixels.
    for a,b,c,d in region.get('excludeAdjacentContent', []):
        assert x0 <= a < c <= x1 and y0 <= b < d <= y1
        cut.paste('white', (a-x0,b-y0,c-x0,d-y0))
    return cut


def review_preamble_decoration(result, paper):
    approved = paper.get('preambleDecorationSha256', [])
    if not approved:
        result['ignoredPreambleNativeObjects'] = []
        return
    kept, ignored = [], []
    for entry in result.get('nativeObjects', []):
        digest = hashlib.sha256(entry['sourceXml'].encode('utf8')).hexdigest()
        if digest not in approved:
            kept.append(entry)
            continue
        node = ET.fromstring(entry['sourceXml'])
        title = ''.join(n.text or '' for n in node.iter('Text')).strip()
        assert title == paper['subjectName'], 'Unreviewed native text'
        assert not any(list(node.iter(tag)) for tag in ('PictureInfo','EqEdit','TableControl')), 'Not a title decoration'
        ignored.append(dict(entry, sha256=digest, review='source-exact-subject-title-decoration'))
    assert {e['sha256'] for e in ignored} == set(approved), 'Missing reviewed title decoration'
    result.update(nativeObjects=kept, ignoredPreambleNativeObjects=ignored)


def prepare(paper):
    source = ROOT / paper['sourceFile']
    assert hashlib.sha256(source.read_bytes()).hexdigest() == paper['sourceSha256']
    fmt=paper.get('sourceFormat','hwpx')
    raw = extract_hwp(source,ROOT) if fmt=='hwp' else extract_pdf(source,ROOT,paper.get('pdfOverrides')) if fmt=='pdf' else extract_hwpx(source,ROOT)
    # Keep cached lossless images: changing paragraph partitioning needs no
    # image recompression. The source tokens remain in their original order.
    blocks = [block for q in raw['questions'] for group in [q['promptBlocks']] + [o['blocks'] for o in q['options']] for block in group]
    if fmt=='pdf':questions,issues=copy.deepcopy(raw['questions']),list(raw['issues'])
    else:_, questions, issues = split_questions(blocks)
    result = copy.deepcopy(raw)
    result.update(questions=questions, issues=issues)
    review_preamble_decoration(result, paper)
    # This reviewed HWPX object is a single-cell box of four text items.
    # Preserve its paragraphs as text rather than publishing a table bitmap.
    if paper['id']=='local-2024-civil':
        for block in questions[19]['promptBlocks']:
            for token in list(block):
                if token['type']=='sourceObject' and token['objectType']=='tbl':
                    node=ET.fromstring(token['sourceXml'])
                    texts=[''.join(e.itertext()) for e in node.iter() if e.tag.rsplit('}',1)[-1]=='t']
                    block[block.index(token)]=dict(type='text',text='\n'.join(texts),charStyle='14',sourceXml=token['sourceXml'])
                    result['nativeObjects']=[]
    previous_file = ROOT / paper['preparedFile']
    previous = json.loads(previous_file.read_text(encoding='utf8')) if previous_file.exists() else {}
    crops = json.loads((ROOT / 'data/civil-crops.json').read_text(encoding='utf8'))['images']
    for spec in (entry for entry in crops if entry['paperId'] == paper['id']):
        q = questions[spec['question'] - 1]
        q['embeddedChoiceLabels'] = True
        original, = [f for f in result['imageCandidates'] if f['sourceMember'] == spec['sourceMember']]
        assert original['sourceMemberSha256'] == spec['sourceMemberSha256']
        image = Image.open(ROOT / original['originalFile']).convert('RGB')
        result['imageCandidates'].remove(original)
        assert not q['options']
        q['promptBlocks'] = [block for block in q['promptBlocks'] if not any(t['type']=='image' and t['sourceMember']==spec['sourceMember'] for t in block)]
        for region in spec['regions']:
            x0,y0,x1,y1 = region['crop']
            assert 0 <= x0 < x1 <= image.width and 0 <= y0 < y1 <= image.height
            if region.get('excludeAdjacentContent'):
                assert spec.get('adjacentContentReview'), 'Explicit source-boundary review required'
            cut = crop_region(image, region)
            key = spec['sourceMember'] + '#' + region['id']
            cached = next((f for f in previous.get('imageCandidates',[]) if f.get('regionKey')==key
                           and f['cropPixels']==region['crop'] and f.get('excludedSourceRegions',[])==region.get('excludeAdjacentContent',[]) and f['sourceMemberSha256']==spec['sourceMemberSha256']
                           and (ROOT / f['optimizedFile']).is_file()),None)
            data = (ROOT / cached['optimizedFile']).read_bytes() if cached else None
            if data is None or hashlib.sha256(data).hexdigest()!=cached['sha256']:
                encoded = io.BytesIO()
                cut.save(encoded,format='WEBP',lossless=True,quality=100,method=6)
                data = encoded.getvalue()
            digest = hashlib.sha256(data).hexdigest()
            output = ROOT / Path(paper['stagingFile']).parent / 'images/optimized' / (digest+'.webp')
            if not output.exists():
                output.write_bytes(data)
            token = dict(type='image',imageId=key,sourceMember=spec['sourceMember'],regionKey=key)
            if region['target'] == 'prompt':
                q['promptBlocks'].append([token])
            else:
                number = region['optionIndex']+1
                q['options'].append(dict(number=number,blocks=[[dict(type='text',text='①②③④'[number-1],charStyle='13'),token]]))
            result['imageCandidates'].append(dict(original,regionKey=key,optimizedFile=output.relative_to(ROOT).as_posix(),sha256=digest,
                bytes=len(data),width=cut.width,height=cut.height,cropPixels=region['crop'],manualCrop=True,
                **(dict(excludedSourceRegions=region['excludeAdjacentContent'],exclusionReview=spec['adjacentContentReview']) if region.get('excludeAdjacentContent') else {})))
        result['issues'] = [issue for issue in result['issues'] if issue != 'option-boundary-review-required:'+str(spec['question'])]
    final = ROOT / paper['answerFile']
    assert hashlib.sha256(final.read_bytes()).hexdigest() == paper['answerSha256']
    with fitz.open(final) as doc:
        text = doc[paper['answerPage']-1].get_text(sort=True)
        line, = [line for line in text.splitlines() if re.search(re.escape(paper['subjectName'])+r'\s+[가나ⒶAⒷBⒹDC]\s+',line)]
        values = list(map(int,re.findall(r'\b[1-4]\b',re.split(r'\s+[가나ⒶAⒷBⒹDC]\s+',line)[1])))
        assert values == paper['answers']
    for q in result['questions']:
        assert [o['number'] for o in q['options']] == [1,2,3,4]
        q['officialAnswer'] = paper['answers'][q['number']-1]
    for figure in result['imageCandidates']:
        placements = []
        for q in result['questions']:
            for target, option, group in [('prompt',None,q['promptBlocks'])]+[('option',o['number']-1,o['blocks']) for o in q['options']]:
                for paragraph, block in enumerate(group):
                    for index, token in enumerate(block):
                        if token['type']=='image' and token.get('regionKey',token['sourceMember']) == figure.get('regionKey',figure['sourceMember']):
                            placements.append(dict(number=q['number'],target=target,optionIndex=option,paragraphIndex=paragraph,tokenIndex=index))
        assert placements
        figure['placements'] = placements
    assert not result['issues'] and len(result['questions']) == 20
    result.update(officialAnswerStatus='final-key-verified',officialAnswerSource='data/civil-papers.json')
    write_json(ROOT / paper['preparedFile'],result)
    print(paper['id'], '20문항 경계·공식정답 확인,',len(result['imageCandidates']),'도면')


if __name__ == '__main__':
    for row in json.loads((ROOT / 'data/civil-papers.json').read_text(encoding='utf8'))['papers']:
        prepare(row)
