"""Check local-only HanNeungGeom PDFs against the signed-off answer sheets and crops."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from urllib.parse import urlsplit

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
    check(row.get('reading') == f'hann-reading/{key}.json', key)
    for page, entries in row.get('appleRendering', {}).items():
        check(n!=55 and page in {str(i) for i in range(1,13)} and
              1<=len(entries)<=32, key, 'render hints', page)
        for entry in entries:
            check(len(entry) in (1,2) and all(type(v) is int for v in entry)
                  and 0<=entry[0]<row['bytes']-17 and
                  (len(entry)==1 or 150<=entry[1]<=4096 and sum(entry)+10<=row['bytes']),
                  key, 'render hints', page, entry)
    commentary = read(CONTENT / row['commentary'])
    sources = commentary.get('sources', {})
    used = set()
    for item in commentary['items']:
        refs = item.get('sources', [])
        check(isinstance(refs, list) and len(set(refs))==len(refs), key, item['number'], 'references')
        used.update(refs)
    check(set(sources)==used, key, 'source index')
    for name, ref in sources.items():
        url = urlsplit(ref['url'])
        check(ref['label'].strip() and url.scheme=='https' and url.path and
              url.netloc in {'encykorea.aks.ac.kr', 'theme.archives.go.kr', 'archives.go.kr',
                             'contents.history.go.kr', 'cjyu.cheongju.go.kr'},
              key, name, 'reference')
    text = read(CONTENT / row['reading'])
    check(len(row['transcript']) == 50, key, 'transcript length')
    check(len(text) == 50, key, 'length')
    for j, record in enumerate(text, 1):
        if 'images' in row:
            width, height = row['images'][j-1][2:]
        else:
            _, left, top, right, bottom = row['boxes'][j-1]
            width, height = right-left, bottom-top
        y, z, kind, stem, *choices = record
        check(all(type(v) is int for v in (y,z,kind)) and kind in range(6), key, j, 'layout')
        check(z-y > 24 or str(j) in row.get('shared', {}), key, j, 'missing material')
        check(0 < y < z <= height, key, j, y, z)
        # In the classroom cartoons the four answers are part of the scene.
        # Keep the scene intact and show each speech bubble again at reading size.
        dialogue = level=='기본' and (n,j) in {
            (79,16),(77,8),(71,18),(69,6),(64,25),(63,13),(60,20),(58,16),(57,13)}
        check(len(choices)==(4 if level=='기본' else 5) and
              (z==height)==dialogue, key, j, 'option count')
        if isinstance(stem, dict):
            check(set(stem)=={'stem','passage'},key,j,'unexpected layout')
            passage,stem=stem['passage'],stem['stem']
            check(len(passage)>=2,key,j,'empty passage')
            prev=y
            for line in passage:
                a,t,b,u,*gaps=line
                check(all(type(x) is int for x in line) and
                      0<=a<b<=width and prev<=t<u<=z and u-t>8 and
                      [a,*gaps,b]==sorted(set([a,*gaps,b])),key,j,'passage',line)
                prev=u
        tiles = bool(choices and choices[0] and type(choices[0][0]) is int)
        words = row['transcript'][j-1]
        check(len(words) == (1 if tiles else 1 + len(choices)) and
              all(isinstance(w, str) and w and w == w.strip() for w in words) and
              words[0].endswith('?') and len(set(words)) == len(words),
              key, j, 'transcript')
        previous = None
        boxes = []
        for ix, block in enumerate([stem, *choices]):
            check(block, key, j, ix)
            if ix and dialogue:
                check(not tiles and 2<=len(block)<=4, key,j,ix,'speech')
                previous = None
                a,t,b,u=min(i[0] for i in block),block[0][1],max(i[2] for i in block),block[-1][3]
                for idx,(l,top,r,bot) in enumerate(boxes):
                    # Each row is read left-to-right, then top-to-bottom.
                    check((b<=width and a>=r and t<bot and u>top) if idx//2==(ix-1)//2
                          else t>=bot, key,j,ix,'speech order')
                boxes.append((a,t,b,u))
            if ix and tiles:
                check(len(block)==4 and all(type(x) is int for x in block),key,j,ix,'tile')
                for l,t,r,b in boxes:
                    check(block[0]>=r or block[2]<=l or block[1]>=b or block[3]<=t,
                          key,j,ix,'overlapping choices')
                boxes.append(block)
                block = [block]
            for line in block:
                x1, y1, x2, y2, *gaps = line
                check(all(type(v) is int for v in line) and
                      0 <= x1 < x2 <= width and 0 <= y1 < y2 <= height and y2-y1>8,
                      key, j, ix, 'line', line)
                check((y2<=y if ix==0 else y1>=(y if dialogue else z)), key, j, ix, 'bounds')
                check([x1, *gaps, x2] == sorted(set([x1, *gaps, x2])), key, j, ix, 'wrapping')
                if previous:
                    check(y1>=previous[3] or
                          ((tiles and y2>previous[1] or abs(y1-previous[1])<=2) and x1>=previous[2]), key, j, ix, 'order')
                previous = line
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
        notes = commentary['items']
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
    items = commentary['items']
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


def verify_layout(ink, layout, key, number):
    start, end, _, *blocks = layout
    for y in (start,end-1):
        check(ink.crop((0,y,ink.width,y+1)).getextrema()[0]>130, key, number, 'material cut', y)
    if isinstance(blocks[0],dict):
        heading=blocks[0]
        blocks[0]=heading['stem']
        blocks.append(heading['passage'])
    for index, block in enumerate(blocks):
        if type(block[0]) is int:
            block = [block]
        for left, top, right, bottom, *gaps in block:
            line = ink.crop((left,top,right,bottom))
            check(line.getextrema()[0]<130,key,number,index,'empty line')
            for x in (left, *gaps, right-1):
                check(ink.crop((x,top,x+1,bottom)).getextrema()[0]>130,
                      key,number,index,'vertical cut',x)
            for y in (top,bottom-1):
                check(ink.crop((left,y,right,y+1)).getextrema()[0]>130,
                      key,number,index,'horizontal cut',y)


def check_apple_rendering(doc, paper, row):
    """Constrain in-memory iOS render hints to the exact archived PDF objects."""
    hints = row.get('appleRendering')
    if not hints:
        return
    data = paper.read_bytes()
    for number, entries in hints.items():
        page = doc[int(number)-1]
        images = set()
        for ref, _, w, h, bits, space, _, _, codec, *_ in page.get_images():
            if (bits, space, codec) != (8, 'Indexed', 'JPXDecode'):
                continue
            raw = doc.xref_stream_raw(ref)
            start = data.index(raw)
            length = raw.index(b'jp2c') - 4
            header = raw.index(b'ihdr') + 4
            check(raw[4:8]==b'jP  ' and b'pclr' in raw[:length] and
                  raw[header:header+8]==h.to_bytes(4,'big')+w.to_bytes(4,'big') and
                  raw[header+8:header+14]==bytes([0,1,7,7,1,0]), paper, number, ref)
            images.add((start, length))
        masks = set()
        for ref, *_ in page.get_xobjects():
            states = doc.xref_get_key(ref, 'Resources/ExtGState')[1]
            for state in re.findall(r'(\d+) 0 R', states):
                obj = doc.xref_get_key(int(state), 'SMask')[1]
                if not obj.endswith(' 0 R'):
                    continue
                mask = int(obj.split()[0])
                if doc.xref_get_key(mask, 'S')[1] != '/Luminosity':
                    continue
                bc = doc.xref_get_key(mask,'BC')[1]
                if bc.endswith(' 0 R'):
                    tag = ('\r'+bc.split()[0]+' 0 obj\r').encode()
                    pos = data.find(tag+b'[1.0 1.0 1.0 1.0]')
                    if pos >= 0:
                        masks.add((pos+len(tag),))
        for entry in entries:
            check(tuple(entry) in images | masks, paper, number, entry)


def verify_source(row, source, pixels):
    key = row['round'], row['level']
    if row['round'] == 55:
        folder = source/'ps5-q55-3'
        check(hashlib.sha256((source/'ps5-a55-3').read_bytes()).hexdigest()==row['answerSha256'], key)
        bundle = hashlib.sha256()
        reading = read(CONTENT / row['reading'])
        for j,entry in enumerate(row['images'],1):
            path = folder/f'{j:02}.jpg'
            data = path.read_bytes()
            with Image.open(path) as image:
                check([hashlib.sha256(data).hexdigest(),len(data),*image.size]==entry,key,j)
                if pixels:
                    verify_layout(image.convert('L'),reading[j-1],key,j)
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
    reading = read(CONTENT / row['reading'])
    with fitz.open(paper) as doc:
        check(len(doc) == 12, key)
        check_apple_rendering(doc, paper, row)
        if not pixels:
            return
        for page, pdf in enumerate(doc, 1):
            check(not pdf.rotation and pdf.cropbox == pdf.mediabox, key, page, 'page geometry')
            mat = fitz.Matrix(SCALE[0]/pdf.rect.width, SCALE[1]/pdf.rect.height)
            pix = pdf.get_pixmap(matrix=mat, colorspace=fitz.csGRAY)
            ink = Image.frombytes('L', (pix.width, pix.height), pix.samples).resize(SCALE)
            for j, item in enumerate(reading, 1):
                p, x, y, end, bottom = row['boxes'][j - 1]
                if p == page:
                    verify_layout(ink.crop((x,y,end,bottom)),item,key,j)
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
