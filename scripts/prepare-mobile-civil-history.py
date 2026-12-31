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
DESIGN_REVIEW = 'mobile/content/reviews/civil-national-2021-design.json'

LOCAL_MECHANICS = 'mobile/content/reviews/civil-local-2021-mechanics.json'
LOCAL_DESIGN = 'mobile/content/reviews/civil-local-2021-design.json'
REVIEWS_2020 = [f'mobile/content/reviews/civil-{exam}-2020-{paper}.json'
                for exam in ('national', 'local') for paper in ('mechanics', 'design')]
REVIEWS_2019 = [path.replace("2020", "2019") for path in REVIEWS_2020]
REVIEWS_2018 = [path.replace("2020", "2018") for path in REVIEWS_2020]
REVIEWS_2017 = [path.replace("2020", "2017") for path in REVIEWS_2020]
REVIEWS = [REVIEW, DESIGN_REVIEW, LOCAL_MECHANICS, LOCAL_DESIGN, *REVIEWS_2020, *REVIEWS_2019, *REVIEWS_2018, *REVIEWS_2017]


def read(path):
    return json.loads((ROOT / path).read_text(encoding='utf8'))


def sha(data):
    return hashlib.sha256(data).hexdigest()


def render_regions(review, drawings, file_key, hash_key):
    pdf_file, pdf_hash = review[file_key], review[hash_key]
    exam, year, subject = review['examType'], review['year'], review['subjectId']
    figures, assets = {}, []
    with fitz.open(ROOT / pdf_file) as pdf:
        for page_no in sorted({d['page'] for d in drawings}):
            scale = review['pdfRenderScale']
            pix = pdf[page_no - 1].get_pixmap(matrix=fitz.Matrix(scale, scale))
            page = Image.frombytes('RGB', (pix.width, pix.height), pix.samples)
            for drawing in (d for d in drawings if d['page'] == page_no):
                x, y, right, bottom = drawing['pixels']
                assert 0 <= x < right <= page.width and 0 <= y < bottom <= page.height
                cut = page.crop(drawing['pixels'])
                if 'continuation' in drawing:
                    # Keep both columns at native scale in reading order.
                    x2, y2, r2, b2 = drawing['continuation']
                    after = page
                    if 'continuationPage' in drawing:
                        # A shared heading can be printed at the end of the preceding page.
                        pix = pdf[drawing['continuationPage'] - 1].get_pixmap(matrix=fitz.Matrix(scale, scale))
                        after = Image.frombytes('RGB', (pix.width, pix.height), pix.samples)
                    assert 0 <= x2 < r2 <= after.width and 0 <= y2 < b2 <= after.height
                    tail = after.crop(drawing['continuation'])
                    joined = Image.new('RGB', (max(cut.width, tail.width), cut.height + tail.height), 'white')
                    joined.paste(cut)
                    joined.paste(tail, (0, cut.height))
                    cut = joined
                raw = sha(cut.tobytes())
                assert raw == drawing['pixelSha256']
                output = io.BytesIO()
                # Full questions with typeset text need less encoder search than vector diagrams.
                method = 2 if review.get('format') == 'pdf' else 6
                cut.save(output, format='WEBP', lossless=True, quality=100, method=method)
                data = output.getvalue()
                with Image.open(io.BytesIO(data)) as check:
                    assert check.size == cut.size and check.convert('RGB').tobytes() == cut.tobytes()
                relative = f'images/{exam}/{year}/{subject}/{sha(data)}.webp'
                destination = ROOT / 'mobile/content' / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                # Concurrent bank readers must never see a truncated reviewed image.
                if destination.exists():
                    if destination.read_bytes() != data:
                        raise ValueError(f'기존 검토 이미지 불일치: {relative}')
                else:
                    destination.write_bytes(data)
                figures[drawing.get('nativeXmlSha256', drawing['number'])] = relative
                assets.append(dict(path=relative, sha256=sha(data), bytes=len(data), width=cut.width,
                                   height=cut.height, sourceFile=pdf_file,
                                   sourceSha256=pdf_hash, page=page_no, renderScale=scale,
                                   sourceCropPixels=drawing['pixels'], pixelSha256=raw,
                                   lossless=True, resized=False, reviewedAt=review['checkedAt']))
                if 'continuation' in drawing:
                    assets[-1]['continuationCropPixels'] = drawing['continuation']
                if 'continuationPage' in drawing:
                    assets[-1]['continuationPage'] = drawing['continuationPage']

    return figures, assets


def make_record(review, name, number, solution, prompt, options, prompt_blocks, option_blocks, media, pending):
    exam, year, subject = review['examType'], review['year'], review['subjectId']
    booklet = review['booklet']
    answer = review['answers'][number - 1]
    solution = dict(solution, answer=answer, authorship='공:부 자체 작성', reviewStatus='self-checked',
                    symbols=solution.get('symbols', '기호와 길이·힘·응력의 단위는 원문 및 풀이의 표기를 따른다.'), memory=solution.get('memory', solution['formula']),
                    mistake=solution.get('mistake', '그림의 지점 조건과 치수, 요구한 물리량 및 단위를 함께 확인한다.'),
                    expertReviewed=False, currentStandardReviewed=False, steps=solution.get('steps', [solution['summary']]), references=solution.get('references', []))
    row = dict(id=f'official-{year}-{exam}-{subject}-{number:02}', subjectId=subject, kind='official',
               unit=solution['unit'], prompt=prompt, options=options, content=dict(prompt=prompt_blocks, options=option_blocks), media=media,
               text=prompt + '\n' + '\n'.join(m + o for m, o in zip('①②③④', options)), answer=answer - 1 if answer is not None else None,
               explanation=solution['summary'], choiceNotes=solution['choiceNotes'], solution=solution,
               explanationSource='공:부 자체 해설 · 출제 당시 기준 · 전문 감수 전', source='인사혁신처',
               year=year, number=number, booklet=booklet, examDate=review['examDate'], examType=exam,
               examName=f'{name} 9급', examId=f'{exam}-9-{year}', answerPublished=review['answerPublished'],
               sourceUrl=review['sourceUrl'], answerSourceUrl=review['answerSourceUrl'],
               sourceSha256=review['sourceSha256'], answerSha256=review['answerSha256'],
               original=dict(file=review['sourceFile'], sha256=review['sourceSha256'], format=review.get('format', 'hwp')),
               verification=dict(officialAnswersVerified=True, transcriptionSelfChecked=True, fullPageVisualSelfChecked=True,
                                 answer='official-final-key-matched', figures='lossless-source-pixels-matched', equations='supported-subset-converted',
                                 explanation='self-checked', paperReviewStatus='partial-review-pending' if pending else 'complete-self-reviewed',
                                 publishedQuestionCount=20-len(pending), originalQuestionCount=20, pendingOriginalNumbers=sorted(pending),
                                 expertReviewed=False, currentStandardReviewed=False, checkedAt=solution.get('checkedAt', review['checkedAt'])), publishReady=True)
    if answer is None:
        row['voided'] = True
    return row


def build_pdf_paper(review, name):
    # The official 2017 and 2018 PDFs preserve the complete typeset questions and choices.
    assert review['format'] == 'pdf'
    pending = {item['number'] for item in review['pending']}
    assert all(item['officialAnswer'] == review['answers'][item['number']-1] for item in review['pending'])
    included = [n for n in range(1, 21) if n not in pending]
    items = review['solutions']
    assert [s['number'] for s in items] == included
    assert [r['number'] for r in review['regions']] == included
    figures, assets = render_regions(review, review['regions'], 'sourceFile', 'sourceSha256')
    rows = []
    for item in items:
        solution = item.copy()
        n = solution['number']
        prompt, options = solution.pop('indexPrompt'), solution.pop('indexOptions')
        assert prompt and len(options) == len(solution['choiceNotes']) == 4
        assert all(options) and all(solution['choiceNotes'])
        alt = f"{review['year']} {name} {review['subjectName']} {n}번 문제와 선지 원본"
        token = dict(type='image', path=figures[n], alt=alt)
        media = [dict(path=figures[n], alt=alt, target='prompt', optionIndex=None, afterParagraph=0)]
        option_blocks = [[[dict(type='text', text=o)]] for o in options]
        row = make_record(review, name, n, solution, prompt, options, [[token]], option_blocks, media, pending)
        row['original']['includesChoices'] = True
        row['verification']['equations'] = 'preserved-in-original-pdf-crop'
        rows.append(row)
    return rows, assets


def build(review_path=REVIEW):
    review = read(review_path)
    subject = review['subjectId']
    exam = review['examType']
    name = {'national': '국가직', 'local': '지방직'}[exam]
    booklet = review['booklet']
    year = review['year']
    assert booklet == {2017: {'national': '나', 'local': 'B'}, 2018: {'national': '가', 'local': 'B'}, 2019: {'national': '나', 'local': 'A'}, 2021: {'national': '나', 'local': 'A'}, 2020: {'national': '가', 'local': 'B'}}[year][exam]
    assert review['examDate'].startswith(f'{year}-')
    for standard in review.get('standardClauseChecks', []):
        response = (ROOT / standard['responseFile']).read_bytes()
        assert sha(response) == standard['responseSha256']
        info = (ROOT / standard['revisionInfoFile']).read_bytes()
        assert sha(info) == standard['revisionInfoSha256']
        editions = json.loads(info)['result']['docInfo']
        edition, = [r for r in editions if r['rvsn_ymd'] == standard['revisionDate']]
        assert str(edition['doc_yr']) == standard['documentYear']
        assert edition['doc_info_seq'] == standard['officialDocInfoSeq']
        assert standard['revisionDate'] <= review['examDate']
        contents = {r['doc_cont_seq'] for r in json.loads(response)['result']['document']}
        assert set(standard['contentSeqs']) <= contents
    files = [('sourceFile', 'sourceSha256'), ('answerFile', 'answerSha256')]
    if year not in (2017, 2018):
        files.append(('companionPdf', 'companionSha256'))
    for file, digest in files:
        assert sha((ROOT / review[file]).read_bytes()) == review[digest], file
    with fitz.open(ROOT / review['answerFile']) as pdf:
        page = pdf[review['answerPage'] - 1]
        if year in (2018, 2019) or booklet == 'B':
            first, second = {'가': ('가', '다'), '나': ('나', '라'), 'A': ('Ⓐ', 'Ⓒ'), 'B': ('B', 'D')}[booklet]
            # The subject spans two rows. Only the first booklet is published.
            words = page.get_text('words')
            label, = [w for w in words if w[4] == review['subjectName']]
            upper, = [w for w in words if w[4] == first and 0 < label[1] - w[1] < 12]
            lower, = [w for w in words if w[4] == second and 0 < w[1] - label[1] < 12]
            assert abs(upper[0] - lower[0]) < 2
            answers = [w[4] for w in sorted(words) if w[0] > upper[2] and abs(w[1] - upper[1]) < 3]
        else:
            lines = page.get_text(sort=True).splitlines()
            marker = 'Ⓐ' if booklet == 'A' else booklet
            pattern = re.escape(review['subjectName']) + r'\s+' + marker + r'\s+'
            answers, = [re.split(pattern, line)[1].split() for line in lines if re.search(pattern, line)]
        if year == 2018 and exam == 'local' and subject == 'civil':
            # The final key splits 정답 없음 vertically in a single cell.
            cell = [w for w in words if w[0] > upper[2] and upper[1] - 4 < w[1] < label[1]]
            top, = [w for w in cell if w[4] == '정답']
            bottom, = [w for w in cell if w[4] == '없음']
            assert abs(top[0] - bottom[0]) < 1 and top[1] < bottom[1]
            assert answers[7] == '정답'
            answers[7] = None
        assert len(answers) == 20
        assert [int(a) if a is not None else None for a in answers] == review['answers']
    if year in (2017, 2018):
        return build_pdf_paper(review, name)
    staged = extract_hwp(ROOT / review['sourceFile'], ROOT)
    assert staged['questionCount'] == 20
    assert staged['issues'] == review.get('stagingIssues', ['option-boundary-review-required:15'])
    drawings = review.get('pdfDrawings', [])
    assert len(staged['nativeObjects']) == 1 + len(drawings)
    for obj, drawing in zip(staged['nativeObjects'][1:], drawings):
        assert sha(obj['sourceXml'].encode()) == drawing['nativeXmlSha256']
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

    def image_asset(member, crop=None, checked_at=None):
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
                # Full questions with typeset text need less encoder search than vector diagrams.
                method = 2 if review.get('format') == 'pdf' else 6
                cut.save(output, format='WEBP', lossless=True, quality=100, method=method)
                data = output.getvalue()
                with Image.open(io.BytesIO(data)) as check:
                    assert check.convert('RGB').tobytes() == cut.convert('RGB').tobytes()
            else:
                cut = original
            width, height = cut.size
        digest = sha(data)
        relative = f'images/{exam}/{year}/{subject}/' + digest + '.webp'
        destination = ROOT / 'mobile/content' / relative
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(data)
        if not any(a['path'] == relative for a in assets):
            assets.append(dict(path=relative, sha256=digest, bytes=len(data), width=width, height=height,
                               sourceFile=review['sourceFile'], sourceSha256=review['sourceSha256'],
                               sourceMember=member, sourceMemberSha256=image['sourceMemberSha256'],
                               optimizedSourceSha256=image['sha256'], sourceCropPixels=image['cropPixels'],
                               reviewedCrop=crop, lossless=True, resized=False, reviewedAt=checked_at or review['checkedAt']))
        return relative

    # HWP vector groups have no embedded image. Render the matching official
    # PDF at the reviewed scale and verify each encoded crop pixel for pixel.
    if drawings:
        figures, assets = render_regions(review, drawings, 'companionPdf', 'companionSha256')

    records = []
    for source in copy.deepcopy(staged['questions']):
        number = source['number']
        if number in pending:
            continue
        solution, = [s for s in review['solutions'] if s['number'] == number]
        media = []
        for drawing in (d for d in drawings if d['number'] == number):
            option = drawing.get('option')
            target = source['promptBlocks'] if option is None else source['options'][option-1]['blocks']
            member = drawing['nativeXmlSha256']
            token = dict(type='image', sourceMember=member, path=figures[member])
            if option is None:
                target.insert(drawing['paragraph'], [token])
            else:
                assert ''.join(t['text'] for b in target for t in b).strip() == '①②③④'[option-1]
                target[0].append(token)
        figure = review.get(f'figure{number}')
        if figure:
            member = figure['sourceMember']
            assert not source['options']
            assert [t['sourceMember'] for b in source['promptBlocks'] for t in b if t['type'] == 'image'] == [member]
            paths = [image_asset(member, crop) for crop in figure['regions']]
            figures[member] = paths[0]
            source['options'] = [dict(number=i, blocks=[[dict(type='image', sourceMember=member, path=path)]]) for i, path in enumerate(paths[1:], 1)]
        # The HWP flattens some stacked fractions to adjacent inline tokens.
        for fraction in review.get('inlineFractions', []):
            if fraction['number'] != number:
                continue
            option = fraction.get('option')
            blocks_in = source['promptBlocks'] if option is None else source['options'][option-1]['blocks']
            paragraph = blocks_in[fraction['paragraph']]
            start = fraction['offset']
            end = start + len(fraction['tokens'])
            assert paragraph[start:end] == fraction['tokens']
            if 'conversionScript' in fraction:
                replacement = dict(type='equation', sourceScript=fraction['tokens'][-1]['sourceScript'],
                                   syntaxRepair=fraction['review'])
                replacement['math'] = convert(fraction['conversionScript'])
                replacement['label'] = plain(replacement['math'])
            else:
                replacement = dict(type='text', text=fraction['display'], charStyle=fraction['tokens'][0]['charStyle'])
            paragraph[start:end] = [replacement]
        table = next((t for t in review.get('tables', []) if t['number'] == number), None)
        if table:
            original = source['promptBlocks'][table['paragraph']]
            assert all(t['type'] == 'text' for t in original)
            assert sha(''.join(t['text'] for t in original).encode('utf8')) == table['sourceTextSha256']
            source['promptBlocks'][table['paragraph']] = [dict(type='table', caption=table['caption'], rows=table['rows'])]

        def blocks(raw, target, option=None):
            result = copy.deepcopy(raw)
            for index, paragraph in enumerate(result):
                for token in paragraph:
                    if token['type'] == 'text':
                        style = styles[token.pop('charStyle')]
                        token.update({k: token.get(k, False) or v for k, v in style.items()})
                    elif token['type'] == 'equation' and 'syntaxRepair' in token:
                        assert token['label'] == plain(token['math'])
                    elif token['type'] == 'equation':
                        normalization = next((r for r in review.get('equationNormalizations', []) if r['sourceScript'] == token['sourceScript'] and r['number'] == number), None)
                        token['math'] = copy.deepcopy(normalization['math']) if normalization and 'math' in normalization else convert(normalization['conversionScript'] if normalization else token['sourceScript'])
                        token['label'] = plain(token['math'])
                        if normalization:
                            token['syntaxRepair'] = normalization['review']
                    elif token['type'] == 'image':
                        member = token['sourceMember']
                        if 'path' not in token:
                            if member not in figures:
                                figures[member] = image_asset(member, checked_at=solution.get("checkedAt"))
                            token['path'] = figures[member]
                        label = '응용역학' if subject == 'mechanics' else review['subjectName']
                        token['alt'] = f'{year} {name} {label} {number}번 ' + ('원본 도면' if option is None else f'선지 {option + 1} 원본 도면')
                        media.append(dict(path=token['path'], alt=token['alt'], target=target, optionIndex=option, afterParagraph=index))
                    elif token['type'] == 'table':
                        pass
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
            def token_text(t):
                if t['type'] == 'table':
                    return t['caption'] + '\n' + '\n'.join(' | '.join(row) for row in t['rows'])
                return t.get('label', '[' + t['alt'] + ']' if t['type'] == 'image' else t.get('text', ''))
            return '\n\n'.join(''.join(token_text(t) for t in b).strip() for b in raw)

        prompt, options = text(prompt_blocks), [text(o) for o in option_blocks]
        records.append(make_record(review, name, number, solution, prompt, options, prompt_blocks, option_blocks, media, pending))
    return records, assets


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--review', choices=REVIEWS)
    args = parser.parse_args()
    reviews = [args.review] if args.review else REVIEWS
    built = [build(path) for path in reviews]
    records = [q for rows, _ in built for q in rows]
    assets = [a for _, images in built for a in images]
    subjects = [(r['year'], r['examType'], r['subjectId']) for r in map(read, reviews)]
    for path, field, incoming, prefixes in [('mobile/content/questions.json', 'questions', records, tuple(f'official-{year}-{exam}-{s}-' for year, exam, s in subjects)),
                                            ('mobile/content/assets.json', 'images', assets, tuple(f'images/{exam}/{year}/{s}/' for year, exam, s in subjects))]:
        document = read(path)
        key = 'id' if field == 'questions' else 'path'
        prior = [r for r in document[field] if r[key].startswith(prefixes)]
        if args.check:
            assert prior == incoming, 'Regeneration needed: ' + path
        else:
            by_key = {r[key]: r for r in incoming}
            assert all(by_key.get(r[key]) == r for r in prior), 'Existing records may not be overwritten silently'
            document[field] = [r for r in document[field] if not r[key].startswith(prefixes)] + incoming
            (ROOT / path).write_text(json.dumps(document, ensure_ascii=False, indent=2) + '\n', encoding='utf8')
    print('App-only civil history:', len(records), 'questions,', len(assets), 'images; pending preserved in reviews')


if __name__ == '__main__':
    main()
