"""Build reproducible learning records from preserved HWPX tokens and own notes.

Run prepare:civil / verify:civil first. Originals and staging are never deleted.
This command does not push Git or deploy a website.
"""
import copy
import hashlib
import json
import re
import shutil
from pathlib import Path
from xml.etree import ElementTree as ET
from hwp_math import convert, plain, SOURCE_REPAIRS

ROOT = Path(__file__).resolve().parent.parent


def read(name):
    return json.loads((ROOT / name).read_text(encoding='utf-8'))


def write(name, value):
    (ROOT / name).write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def canonicalize_first_import(staged):
    trimmed_choices=set()
    for row in staged['questions']:
        for option in row['options']:
            first=option['blocks'][0]
            if len(first)>=3 and first[0]['type']=='text' and not first[0]['text'].strip() and first[1]['type']=='text' and first[1]['text']in '①②③④':
                trimmed_choices.add((row['number'],option['number']-1))
                del first[:2]
                if first[0]['type']=='text':first[0]['text']=first[0]['text'].lstrip()
    for figure in staged['imageCandidates']:
        for placement in figure['placements']:
            if placement['target']=='option' and placement['paragraphIndex']==0 and (placement['number'],placement['optionIndex'])in trimmed_choices:placement['tokenIndex']-=2


def build():
    imported = read('data/imports/national-2026.json')
    keys = read('data/civil-answer-keys.json')
    assets = read('data/assets.json')
    records, new_assets = [], []
    papers = []
    for entry in imported['civilStaging']:
        subject = {'civil-mechanics':'mechanics','civil-design':'civil'}[entry['subjectId']]
        papers.append(dict(entry,subjectId=subject,year=2026,examType='national',booklet='가',
            answers=keys['answers'][entry['subjectId']]['answers'],answerPage=keys['answers'][entry['subjectId']]['page'],
            examDate=keys['examDate'],answerPublished=keys['answerPublished'],sourceUrl=imported['questionNoticeUrl'],
            answerSourceUrl=keys['sourceUrl'],explanationFile='data/civil-explanations.json',explanationKey=subject))
    papers.extend(read('data/civil-papers.json')['papers'])
    image_by_hash = {}
    equations = 0
    for paper in papers:
        subject = paper['subjectId']
        if paper.get('reviewFile'):
            reviewed = read(paper['reviewFile'])
            assert reviewed.get('publishReady') is True, 'Unresolved source/solution review: ' + paper['id']
            assert reviewed['answers'] == paper['answers'] and len(reviewed['questions']) == 20
        staged = read(paper.get('preparedFile',paper['stagingFile']))
        explanations = read(paper['explanationFile'])[paper['explanationKey']]
        assert not staged['issues'] and not staged['nativeObjects']
        assert staged['officialAnswerStatus'] == 'final-key-verified'
        # The first 2026 import historically omitted the choice marker spans.
        # Generic source intake now preserves them; keep the established token
        # boundaries/placement indices so a re-import cannot revise old records.
        if paper['year']==2026 and paper['examType']=='national' and 'id'not in paper:
            canonicalize_first_import(staged)
        assert hashlib.sha256((ROOT / paper['sourceFile']).read_bytes()).hexdigest() == paper['sourceSha256']
        styles = {}
        for xml in staged['charStylesXml']:
            element = ET.fromstring(xml)
            names = {child.tag.rsplit('}', 1)[-1] for child in element}
            underline = next((c for c in element if c.tag.rsplit('}',1)[-1]=='underline'), None)
            styles[element.get('id')] = dict(sup='supscript' in names, sub='subscript' in names, bold='bold' in names,
                underline=underline is not None and underline.get('type') != 'NONE')
        figures = {}
        for image in staged['imageCandidates']:
            relative = image_by_hash.get(image['sha256']) or f'images/{paper["examType"]}/{paper["year"]}/{subject}/{image["sha256"]}.webp'
            target = ROOT / 'public' / relative
            target.parent.mkdir(parents=True, exist_ok=True)
            assert hashlib.sha256((ROOT / image['optimizedFile']).read_bytes()).hexdigest() == image['sha256']
            shutil.copyfile(ROOT / image['optimizedFile'], target)
            figures[image.get('regionKey',image['sourceMember'])] = relative
            if image['sha256'] in image_by_hash:
                continue
            image_by_hash[image['sha256']] = relative
            new_assets.append(dict(path=relative, sha256=image['sha256'], bytes=image['bytes'],
                width=image['width'], height=image['height'], sourceFile=paper['sourceFile'],
                sourceSha256=paper['sourceSha256'], sourceMember=image['sourceMember'],
                sourceMemberSha256=image['sourceMemberSha256'], crop=image['cropPixels'],
                sourceType='pdf-source-crop' if paper.get('sourceFormat')=='pdf' else paper.get('sourceFormat','hwpx')+'-embedded-image', placements=image['placements'],
                reviewedBy='Codex · 원본 픽셀 대조 및 도면 확인', reviewedAt=paper.get('checkedAt','2026-12-25'),
                reviewScope='source-image-and-placement', lossless=True, resized=False,
                **({k:image[k] for k in ('excludedSourceRegions','exclusionReview')} if image.get('excludedSourceRegions') else {}),
                **({k:image[k] for k in ('pdfClip','pdfPage','pdfScale','kind')} if paper.get('sourceFormat')=='pdf' else {})))
        for source in staged['questions']:
            number = source['number']
            solution = explanations[number - 1]
            assert solution['number'] == number and len(solution['choiceNotes']) == 4
            assert solution['answer'] == paper['answers'][number - 1]
            media = []

            def blocks(raw, target, option=None):
                result = copy.deepcopy(raw)
                for index, block in enumerate(result):
                    for token in block:
                        if token['type'] == 'text':
                            source_style=styles[token.pop('charStyle')]
                            token.update({k:token.get(k,False) or v for k,v in source_style.items()})
                        elif token['type'] == 'equation':
                            token['math'] = convert(token['sourceScript'])
                            token['label'] = plain(token['math'])
                            token.pop('status', None)
                            if token['sourceScript'] in SOURCE_REPAIRS:
                                token['syntaxRepair'] = '원문에서 생략된 그룹의 닫는 괄호 보완: 수치/기호 변경 없음'
                        elif token['type'] == 'image':
                            path = figures[token.get('regionKey',token['sourceMember'])]
                            alt = f'{"응용역학개론" if subject == "mechanics" else "토목설계"} {number}번' + (f' {option + 1}번 보기 도면' if option is not None else ' 원본 도면')
                            if token.get('inline'):alt=alt.replace('원본 도면','원본 수식').replace('보기 도면','보기 원본 수식')
                            token.update(path=path, alt=alt)
                            token.pop('status', None)
                            media.append(dict(path=path, alt=alt, target=target, optionIndex=option, afterParagraph=index))
                        else:
                            raise ValueError('Unsupported source object')
                # Remove only the leading question/choice marker, retaining all
                # other source characters and style boundaries.
                # PDF may split "13" and "." into adjacent font spans.
                prefix=[]
                for token in result[0]:
                    if token['type']!='text':break
                    prefix.append(token)
                value=''.join(t['text'] for t in prefix)
                match=re.match(r'^\s*'+(r'(?:문\s*)?'+str(number)+r'\.' if option is None else '[①②③④]')+r'\s*',value)
                if match:
                    remaining=match.end()
                    for token in prefix:
                        remove=min(remaining,len(token['text']))
                        token['text']=token['text'][remove:];remaining-=remove
                return result

            prompt_blocks = blocks(source['promptBlocks'], 'prompt')
            option_blocks = [blocks(o['blocks'], 'option', i) for i, o in enumerate(source['options'])]

            def text(raw):
                def token_text(t):
                    if t['type'] == 'equation':
                        return t['label']
                    if t['type'] == 'image':
                        return '[' + t['alt'] + ']'
                    return ('^(' + t['text'] + ')' if t.get('sup') and t['text'].strip() else t['text'])
                return '\n\n'.join(''.join(token_text(t) for t in block).strip() for block in raw)

            prompt = text(prompt_blocks)
            options = [text(o) for o in option_blocks]
            q = dict(id=f'official-{paper["year"]}-{paper["examType"]}-{subject}-{number:02}', subjectId=subject,
                kind='official', unit=solution['unit'], prompt=prompt, options=options,
                content=dict(prompt=prompt_blocks, options=option_blocks), media=media,
                text=prompt + '\n' + '\n'.join(mark + value for mark, value in zip('①②③④', options)),
                answer=solution['answer'] - 1, explanation=solution['summary'],
                choiceNotes=solution['choiceNotes'], solution=solution,
                explanationSource='공:부 자체 해설 · 출제 당시 기준 · 전문 감수 전',
                source='인사혁신처', year=paper['year'], number=number, booklet=paper['booklet'],
                examDate=paper['examDate'], examType=paper['examType'], examName='국가직 9급' if paper['examType']=='national' else '지방직 9급',
                examId=f'{paper["examType"]}-9-{paper["year"]}', answerPublished=paper['answerPublished'],
                questionPdf=paper['sourceUrl'], sourceUrl=paper['sourceUrl'],
                answerPdf=f'/exams/{paper["examType"]}-{paper["year"]}-answers.pdf#page=' + str(paper['answerPage']),
                answerSourceUrl=paper['answerSourceUrl'],
                original=dict(file=paper['sourceFile'], sha256=paper['sourceSha256'], format=paper.get('sourceFormat','hwpx')),
                verification=dict(answer='official-final-key-matched', transcription='source-spans-and-crops-matched' if paper.get('sourceFormat')=='pdf' else 'source-token-matched',
                    figures='pdf-render-216dpi-pixels-matched' if paper.get('sourceFormat')=='pdf' else 'lossless-pixels-matched', equations='original-pdf-crops' if paper.get('sourceFormat')=='pdf' else 'supported-subset-converted',
                    explanation='self-checked', expertReviewed=False, currentStandardReviewed=False,
                    checkedAt=paper.get('checkedAt','2026-12-25')))
            if paper.get('transcriptionReviewScope'):
                q['verification']['transcriptionReviewScope'] = paper['transcriptionReviewScope']
                q['verification']['fullPageVisualSelfChecked'] = False
                q['verification']['explanationStatus'] = 'self-authored-draft'
            records.append(q)
            equations += sum(t['type']=='equation' for group in [prompt_blocks]+option_blocks for block in group for t in block)
    assert len(records) == 20 * len(papers)
    (ROOT / 'src/civil-bank.js').write_text('// Generated by npm run publish:civil; retain source provenance.\nexport const civilBank = ' + json.dumps(records, ensure_ascii=False, separators=(',', ':')) + ';\n', encoding='utf-8')
    prefixes = tuple(f'images/{p["examType"]}/{p["year"]}/{p["subjectId"]}/' for p in papers)
    existing = [entry for entry in assets['images'] if not entry['path'].startswith(prefixes)]
    combined={entry['path']:entry for entry in existing+new_assets}
    ordered=[combined.pop(entry['path'])for entry in assets['images']if entry['path']in combined]+list(combined.values())
    write('data/assets.json', dict(version=1, images=ordered))
    print('일반토목',len(records),'문항·수식',equations,'개·무손실 도면',len(new_assets),'개 생성. 전문 감수 상태는 별도.')


if __name__ == '__main__':
    build()
