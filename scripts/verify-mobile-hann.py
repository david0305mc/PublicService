"""Check local-only HanNeungGeom PDFs against the signed-off answer sheets and crops."""
import argparse
import hashlib
import json
import re
from pathlib import Path

import fitz
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
CONTENT = ROOT / 'mobile/content'
SOURCES = ROOT / 'data/originals'
SCALE = (1456, 2064)


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def check(value, *where):
    if not value:
        raise ValueError(where)


def audit(row, sheets):
    n, level = row['round'], row['level']
    token = 'basic' if level == '기본' else 'advanced'
    key = f'hann-{token}-{n}'
    post = row['paperUrl'].rsplit('/', 1)[1]
    if n == 55:
        sheet = sheets[row['paperUrl']]
        check(row['level']=='기본' and row['paperUrl']=='https://www.historyexam.go.kr/practice/exams/basic/55', key)
        check(row['examDate']==sheet['examDate'] and row['notice']==sheet['keyUrl'] and
              row['booklet'] is None and row['answerPublished'] is None, key)
        check(row['answers']==sheet['subjects']['기본'] and row['points']==sheet['points'], key)
        check(row['answerSha256']==sheet['answerSha256'] and row['sha256']==sheet['paperSha256'], key)
        check(row['commentary']=='paper-notes/55.json', key)
        images = row['images']
        check(len(images)==len(set(i[0] for i in images))==50 and sum(i[1] for i in images)==row['bytes'], key)
        check(hashlib.sha256(''.join(i[0]+'\n' for i in images).encode()).hexdigest()==row['sha256'], key)
        check(sum(map(int,row['points']))==100, key)
        notes = read(CONTENT / row['commentary'])['items']
        check(len(notes)==50 and all(item['number']==j and len(item['notes'])==4 and item['summary']
                                    for j,item in enumerate(notes,1)), key)
        return key
    check(re.fullmatch(r'https://www.historyexam.go.kr/web/qbank/res/\d+', row['paperUrl']), key)
    check(re.fullmatch(r'https://www.historyexam.go.kr/api/site/files/[a-zA-Z0-9_-]+\?download=1',
                       row['download']), key)
    if n >= 77:
        ledger = read(CONTENT / 'reviews' / (key + '-source.json'))
        check(ledger['finalAnswerConfirmed'] and ledger['sourceUrl'] == row['paperUrl'], key)
        check(ledger['questionUrl'] == row['download'] and ledger['finalAnswerNotice'] == row['notice'], key)
        check(ledger['questionSha256'] == row['sha256'], key)
        check(ledger['rows'] == [[i, int(a), int(p)] for i, (a, p) in
                                  enumerate(zip(row['answers'], row['points']), 1)], key)
        expected = 'guidebooks/hann' + ('basic' if level == '기본' else '') + str(n) + '.json'
    else:
        ledger = sheets[row['paperUrl']]
        check(ledger['subjects'][level] == row['answers'] and ledger['points'] == row['points'], key)
        check(ledger['paperSha256'] == row['sha256'] and ledger.get('reviewUrl') == row['notice'], key)
        expected = f'paper-notes/{post}.json'
    check(row['commentary'] == expected, key)
    for field in ('examDate', 'booklet', 'answerSha256', 'answerPublished'):
        check(ledger.get(field) == row[field], key, field)
    items = read(CONTENT / expected)['items']
    check(len(items) == len(row['boxes']) == len(row['answers']) == len(row['points']) == 50, key)
    check(sum(map(int, row['points'])) == 100, key)
    count = 4 if token == 'basic' else 5
    for i, (item, box, answer) in enumerate(zip(items, row['boxes'], row['answers']), 1):
        page, left, top, right, bottom = box
        check(item['number'] == i and len(item['notes']) == count, key, i)
        check(item['summary'].strip() and all(note.strip() for note in item['notes']), key, i)
        check(len(set(item['notes'])) == count, key, i)
        check((answer == '*') == (key == 'hann-advanced-63' and i == 42), key, i)
        check(answer == '*' or 1 <= int(answer) <= count, key, i)
        if n >= 77:
            check(item['summary'].startswith(f"문제지 {page}쪽 · {row['points'][i-1]}점\n"), key, i)
            check(str(item['answer']) == answer, key, i)
        else:
            check(item['page'] == page, key, i)
        check(1 <= page <= 12 and 0 <= left < right <= SCALE[0]
              and 0 <= top < bottom <= SCALE[1], key, i)
        check(right - left > 600 and bottom - top > 150, key, i)
    return key


def verify_source(row, source, pixels):
    key = row['round'], row['level']
    if row['round'] == 55:
        folder = source/'ps5-q55-3'
        check(hashlib.sha256((source/'ps5-a55-3').read_bytes()).hexdigest()==row['answerSha256'], key)
        bundle = hashlib.sha256()
        for j,entry in enumerate(row['images'],1):
            path = folder/f'{j:02}.jpg'
            data = path.read_bytes()
            with Image.open(path) as image:
                check([hashlib.sha256(data).hexdigest(),len(data),*image.size]==entry,key,j)
                if pixels:
                    image.load()
            bundle.update(data)
        check(bundle.hexdigest()==row['bundleHash'], key)
        return
    if row['round'] >= 77:
        name = ('basic-' if row['level'] == '기본' else '') + str(row['round'])
        folder = SOURCES / 'hann' / name
        paper, answers = folder / 'questions.pdf', folder / 'answers.pdf'
    else:
        post = row['paperUrl'].rsplit('/', 1)[1]
        paper, answers = (source / f'ps5-{post}-{i}.pdf' for i in range(2))
        detail = read(source / f'ps5-d{post}')
        check(row['download'] == 'https://www.historyexam.go.kr' + detail['files'][0]['url'], key)
        check(f"제{row['round']}회" in detail['title'] and row['level'] in detail['title'], key)
    check(paper.stat().st_size == row['bytes'], key)
    for file, field in [(paper, 'sha256'), (answers, 'answerSha256')]:
        check(hashlib.sha256(file.read_bytes()).hexdigest() == row[field], key, field)
    with fitz.open(answers) as doc:
        text = doc[0].get_text().translate(str.maketrans('①②③④⑤', '12345'))
    cells = ['1'] + text.split('배점\n1\n', 1)[1].splitlines()
    triples = sorted((int(cells[i]), cells[i+1], cells[i+2]) for i in range(0, 150, 3))
    for i, (num, answer, points) in enumerate(triples):
        expected = row['answers'][i]
        check(num == i + 1 and answer == ('없음' if expected == '*' else expected)
              and points == row['points'][i], key, num, answer, points)
    with fitz.open(paper) as doc:
        check(len(doc) == 12, key)
        if not pixels:
            return
        for page, pdf in enumerate(doc, 1):
            check(not pdf.rotation and pdf.cropbox == pdf.mediabox, key, page, 'page geometry')
            mat = fitz.Matrix(SCALE[0]/pdf.rect.width, SCALE[1]/pdf.rect.height)
            pix = pdf.get_pixmap(matrix=mat, colorspace=fitz.csGRAY)
            ink = Image.frombytes('L', (pix.width, pix.height), pix.samples).resize(SCALE)
            boxes = [r for r in row['boxes'] if r[0] == page]
            boxes.extend(set(tuple(r) for r in row['shared'].values() if r[0] == page))
            for _, x, y, end, bottom in boxes:
                # Each printed label is dark. Every clip must start and end in
                # whitespace and leave the other column out of the rectangle.
                check(ink.crop((x+7, y+9, x+50, y+42)).getextrema()[0] < 130, key, page, y)
                for edge in (y, bottom-1):
                    check(ink.crop((x, edge, end, edge+1)).getextrema()[0] > 130, key, page, edge)
                check(all(b[1] != x or b[2] == y or b[4] <= y or b[2] >= bottom
                          for b in boxes), key, page, y, 'overlap')


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--source', type=Path, default=SOURCES/'exam-sheets')
    cli.add_argument('--pixels', action='store_true')
    args = cli.parse_args()
    past = {s['paperUrl']: s for s in read(CONTENT / 'past-sheets.json')}
    for row in read(CONTENT / 'hann-papers.json'):
        label = audit(row, past)
        verify_source(row, args.source, args.pixels)
        print(label, '50 keys, 100 points,', '50 images' if 'images' in row else '12 pages', flush=True)
