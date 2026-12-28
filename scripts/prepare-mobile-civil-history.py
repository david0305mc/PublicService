"""App-only civil history import; never writes shared authoring or web files."""
import argparse
import copy
import hashlib
import io
import json
import re
from pathlib import Path
from xml.etree import ElementTree as ET

import fitz
from PIL import Image
from hwp import extract_hwp
from hwp_math import convert, plain

ROOT = Path(__file__).resolve().parent.parent
REVIEW = 'mobile/content/reviews/civil-national-2021-mechanics.json'


def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf8'))


def sha(data):
    return hashlib.sha256(data).hexdigest()


def build():
    review = read(REVIEW)
    for file, digest in [('sourceFile', 'sourceSha256'), ('companionPdf', 'companionSha256'), ('answerFile', 'answerSha256')]:
        assert sha((ROOT / review[file]).read_bytes()) == review[digest], file
    with fitz.open(ROOT / review['answerFile']) as pdf:
        lines = pdf[review['answerPage'] - 1].get_text(sort=True).splitlines()
        line, = [s for s in lines if re.search(re.escape(review['subjectName']) + r'\s+나\s+', s)]
        assert list(map(int, re.split(r'\s+나\s+', line)[1].split())) == review['answers']
    staged = extract_hwp(ROOT / review['sourceFile'], ROOT)
    assert staged['questionCount'] == 20
    assert staged['issues'] == ['option-boundary-review-required:15']
    assert len(staged['nativeObjects']) == 1
    title = ET.fromstring(staged['nativeObjects'][0]['sourceXml'])
    assert ''.join(n.text or '' for n in title.iter('Text')).strip() == review['subjectName']
    assert not any(list(title.iter(tag)) for tag in ('PictureInfo', 'EqEdit', 'TableControl'))
    styles = {}
    for xml in staged['charStylesXml']:
        node = ET.fromstring(xml)
        names = {c.tag.rsplit('}', 1)[-1] for c in node}
        underline = next((c for c in node if c.tag.rsplit('}', 1)[-1] == 'underline'), None)
        styles[node.get('id')] = dict(sup='supscript' in names, sub='subscript' in names,
                                     bold='bold' in names, underline=underline is not None and underline.get('type') != 'NONE')
    assets, figures = [], {}
    images = {a['sourceMember']: a for a in staged['imageCandidates']}
    pending = {p['number'] for p in review['pending']}
    assert len(review['answers']) == 20 and all(a in [1, 2, 3, 4] for a in review['answers'])
    assert {s['number'] for s in review['solutions']} == set(range(1, 21)) - pending
    assert all(p['officialAnswer'] == review['answers'][p['number'] - 1] for p in review['pending'])

    def image_asset(member, crop=None):
        image = images[member]
        data = (ROOT / image['optimizedFile']).read_bytes()
        assert sha(data) == image['sha256']
        with Image.open(io.BytesIO(data)) as original:
            original_bytes = (ROOT / image['originalFile']).read_bytes()
            assert sha(original_bytes) == image['sourceMemberSha256']
            with Image.open(io.BytesIO(original_bytes)) as embedded:
                expected = embedded.crop(image['cropPixels']).convert('RGB')
                assert expected.size == original.size
                assert expected.tobytes() == original.convert('RGB').tobytes()
            if crop:
                cut = original.crop(crop)
                output = io.BytesIO()
                cut.save(output, format='WEBP', lossless=True, quality=100, method=6)
                data = output.getvalue()
                with Image.open(io.BytesIO(data)) as check:
                    assert check.convert('RGB').tobytes() == cut.convert('RGB').tobytes()
            else:
                cut = original
            width, height = cut.size
        digest = sha(data)
        relative = 'images/national/2021/mechanics/' + digest + '.webp'
        destination = ROOT / 'mobile/content' / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        if not any(a['path'] == relative for a in assets):
            assets.append(dict(path=relative, sha256=digest, bytes=len(data), width=width, height=height,
                               sourceFile=review['sourceFile'], sourceSha256=review['sourceSha256'],
                               sourceMember=member, sourceMemberSha256=image['sourceMemberSha256'],
                               optimizedSourceSha256=image['sha256'], sourceCropPixels=image['cropPixels'],
                               reviewedCrop=crop, lossless=True, resized=False, reviewedAt=review['checkedAt']))
        return relative

    records = []
    for source in copy.deepcopy(staged['questions']):
        number = source['number']
        if number in pending:
            continue
        solution, = [s for s in review['solutions'] if s['number'] == number]
        media = []
        if number == 15:
            member = review['figure15']['sourceMember']
            paths = [image_asset(member, crop) for crop in review['figure15']['regions']]
            figures[member] = paths[0]
            source['options'] = [dict(number=i, blocks=[[dict(type='image', sourceMember=member, path=path)]]) for i, path in enumerate(paths[1:], 1)]

        def blocks(raw, target, option=None):
            result = copy.deepcopy(raw)
            for index, paragraph in enumerate(result):
                for token in paragraph:
                    if token['type'] == 'text':
                        style = styles[token.pop('charStyle')]
                        token.update({k: token.get(k, False) or v for k, v in style.items()})
                    elif token['type'] == 'equation':
                        token['math'] = convert(token['sourceScript'])
                        token['label'] = plain(token['math'])
                    elif token['type'] == 'image':
                        member = token['sourceMember']
                        if 'path' not in token:
                            if member not in figures:
                                figures[member] = image_asset(member)
                            token['path'] = figures[member]
                        token['alt'] = f'2021 국가직 응용역학 {number}번 ' + ('원본 도면' if option is None else f'선지 {option + 1} 원본 도면')
                        media.append(dict(path=token['path'], alt=token['alt'], target=target, optionIndex=option, afterParagraph=index))
                    else:
                        raise ValueError('Unreviewed source token')
                    token.pop('status', None)
            prefix = []
            for token in result[0]:
                if token['type'] != 'text':
                    break
                prefix.append(token)
            value = ''.join(t['text'] for t in prefix)
            match = re.match(r'^\s*' + (r'(?:문\s*)?' + str(number) + r'\.' if option is None else '[①②③④]') + r'\s*', value)
            if match:
                remaining = match.end()
                for token in prefix:
                    count = min(remaining, len(token['text']))
                    token['text'] = token['text'][count:]
                    remaining -= count
            return result

        assert [o['number'] for o in source['options']] == [1, 2, 3, 4]
        prompt_blocks = blocks(source['promptBlocks'], 'prompt')
        option_blocks = [blocks(o['blocks'], 'option', i) for i, o in enumerate(source['options'])]

        def text(raw):
            return '\n\n'.join(''.join(t.get('label', '[' + t['alt'] + ']' if t['type'] == 'image' else t.get('text', '')) for t in b).strip() for b in raw)

        prompt, options = text(prompt_blocks), [text(o) for o in option_blocks]
        answer = review['answers'][number - 1]
        solution = dict(solution, answer=answer, authorship='공:부 자체 작성', reviewStatus='self-checked',
                        symbols='기호와 길이·힘·응력의 단위는 원문 및 풀이의 표기를 따른다.', memory=solution['formula'],
                        mistake='그림의 지점 조건과 치수, 요구한 물리량 및 단위를 함께 확인한다.',
                        expertReviewed=False, currentStandardReviewed=False, steps=[solution['summary']], references=[])
        records.append(dict(id=f'official-2021-national-mechanics-{number:02}', subjectId='mechanics', kind='official',
                            unit=solution['unit'], prompt=prompt, options=options, content=dict(prompt=prompt_blocks, options=option_blocks), media=media,
                            text=prompt + '\n' + '\n'.join(m + o for m, o in zip('①②③④', options)), answer=answer - 1,
                            explanation=solution['summary'], choiceNotes=solution['choiceNotes'], solution=solution,
                            explanationSource='공:부 자체 해설 · 출제 당시 기준 · 전문 감수 전', source='인사혁신처',
                            year=2021, number=number, booklet='나', examDate=review['examDate'], examType='national',
                            examName='국가직 9급', examId='national-9-2021', answerPublished=review['answerPublished'],
                            sourceUrl=review['sourceUrl'], answerSourceUrl=review['answerSourceUrl'],
                            sourceSha256=review['sourceSha256'], answerSha256=review['answerSha256'],
                            original=dict(file=review['sourceFile'], sha256=review['sourceSha256'], format='hwp'),
                            verification=dict(officialAnswersVerified=True, transcriptionSelfChecked=True, fullPageVisualSelfChecked=True,
                                              answer='official-final-key-matched', figures='lossless-source-pixels-matched', equations='supported-subset-converted',
                                              explanation='self-checked', paperReviewStatus='partial-review-pending',
                                              publishedQuestionCount=19, originalQuestionCount=20, pendingOriginalNumbers=sorted(pending),
                                              expertReviewed=False, currentStandardReviewed=False, checkedAt=review['checkedAt']), publishReady=True))
    return records, assets


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    records, assets = build()
    for path, field, incoming, prefix in [('mobile/content/questions.json', 'questions', records, 'official-2021-national-mechanics-'),
                                          ('mobile/content/assets.json', 'images', assets, 'images/national/2021/mechanics/')]:
        document = read(path)
        key = 'id' if field == 'questions' else 'path'
        prior = [r for r in document[field] if r[key].startswith(prefix)]
        if args.check:
            assert prior == incoming, 'Regeneration needed: ' + path
        else:
            assert not prior or prior == incoming, 'Existing records may not be overwritten silently'
            document[field] = [r for r in document[field] if not r[key].startswith(prefix)] + incoming
            (ROOT / path).write_text(json.dumps(document, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
    print('App-only 2021 national mechanics:', len(records), 'questions,', len(assets), 'images; #7 pending')


if __name__ == '__main__':
    main()
