"""Locate numbered regions in Korean grade-seven exam PDFs.

Coordinates are page-relative pixels at 144 dpi until export. The phone PDF
reader uses a fixed 1456 x 2064 grid, including for the older A4 papers.
"""
import json
import re
from pathlib import Path

import fitz
from PIL import Image

from mobile_seven_history import compact

SCAN_MARKS = json.loads(Path(__file__).with_name('seven-scan-layout.json').read_text())


def ink(page):
    px = page.get_pixmap(matrix=fitz.Matrix(2, 2), colorspace=fitz.csGRAY)
    gray = Image.frombytes('L', (px.width, px.height), px.samples)
    return gray.point(lambda v: 255 if v < 212 else 0, '1').convert('L')


def in_grid(page, box):
    left, top, right, bottom = box
    sx, sy = 728 / page.rect.width, 1032 / page.rect.height
    return [page.number + 1, max(0, round(left*sx)), max(0, round(top*sy)),
            min(1456, round(right*sx)), min(2064, round(bottom*sy))]


def whitespace(im, left, right, before, after, target):
    """Cut only between printed rows. Do not cut tall equations at a baseline."""
    before = max(0, before)
    strip = im.crop((left, before, right, after))
    rows = strip.getprojection()[1]
    gaps = re.finditer(b'\x00+', bytes(rows))
    cuts = [(before + m.start(), before + m.end()) for m in gaps]
    if not cuts and before > 32:
        # A tall fraction above the first baseline can occupy all 15 pt.
        rows = im.crop((left, before-32, right, after)).getprojection()[1]
        cuts = [(before-32+m.start(), before-32+m.end())
                for m in re.finditer(b'\x00{2,}', bytes(rows))]
    if not cuts:
        raise ValueError(f'no gutter {left} {before} {after}')
    a, b = min(cuts, key=lambda pair: max(pair[0]-target, target-pair[1], 0)
               - min(6, pair[1]-pair[0]))
    return min(b-1, max(a, target)) if b-a < 4 else min(b-2, max(a+2, target))


def scans(doc, checksum, frame=ink):
    # Reviewed number positions relative to the printed header (181 px).
    # The scans have small rotations and different character widths each year.
    marks = SCAN_MARKS[checksum]
    assert len(marks) == len(doc)*2
    items, notice = [], []
    for page in doc:
        im = frame(page)
        for col, (left, right) in enumerate(((127, 724), (734, 1338))):
            ys = marks[page.number*2+col]
            if not ys:
                continue
            cuts = []
            for y in ys:
                top = 181+y
                cut = whitespace(im, left+19, right-22, top-43, top-2, top-12)
                cuts.append(cut)
            if not items and ys[0] > 60:
                notice.append(in_grid(page, (left, 178, right, cuts[0])))
            for a, b in zip(cuts, cuts[1:]+[1932]):
                items.append(in_grid(page, (left, a, right, b)))
    assert len(items) == 20
    return items, notice


def read_columns(page):
    modern = page.rect.width > 650
    columns = [[], []]
    for block in page.get_text('dict', flags=0)['blocks']:
        for line in block['lines']:
            for span in line['spans']:
                x, y = span['origin']
                col = int(x >= page.rect.width/2)
                if y > 40:
                    columns[col].append((x - col*(354.1 if modern else 289.3),
                                         y, span['text']))
    return columns


def markers(spans, modern):
    result = []
    for x, y, text in sorted(spans, key=lambda s: (s[1], s[0])):
        if x > (29 if modern else 19) or not text.strip():
            continue
        if result and abs(result[-1][0] - y) < 1:
            continue
        line = compact(''.join(s for _, v, s in sorted(spans) if abs(y-v) < 2))
        match = re.match(r'^(?:문)?(\d{1,2})[.]', line)
        if match:
            result.append((y, int(match[1])))
        elif line.startswith(('※', '[')):
            group = re.findall(r'\d+', line)[:2]
            if not group and line.startswith('※밑줄친부분에공통으로들어갈말로알맞은것'):
                group = ['5', '6']  # 2020 Spanish: range is printed on the next line.
            if len(group) != 2:
                raise ValueError(line[:40])
            result.append((y, tuple(map(int, group))))
    return result


def regions(doc, count, frame=ink):
    areas = {}
    spans_by_column = {}
    active = None
    order = []
    for page in doc:
        modern = page.rect.width > 650
        im = frame(page)
        for col, spans in enumerate(read_columns(page)):
            left, right = ((23, 722), (734, 1436))[col] if modern else ((18, 589), (601, 1174))[col]
            column = page.number*2 + col
            spans_by_column[column] = spans
            events = markers(spans, modern)
            first = 96 if modern else 84
            if column == 0 and events and events[0][0] > 96:
                first = 188 if modern else 176
                if events[0][0] > 126:
                    active = 'notice'
            top = first
            for y, key in events:
                baseline = round(2*y)
                cut = whitespace(im, left, right, baseline-(49 if modern else 40),
                                 baseline-(15 if modern else 13),
                                 baseline-(28 if modern else 24))
                if active is not None and cut > top+5:
                    record(areas, active, column, im, left, top, right, cut)
                if isinstance(key, int):
                    order.append(key)
                active, top = key, cut
            if active is not None:
                record(areas, active, column, im, left, top, right, im.height-15)
    if order != list(range(1, count+1)):
        raise ValueError(order)
    return areas, spans_by_column


def record(areas, key, column, im, left, top, right, bottom):
    clip = im.crop((left, top, right, bottom))
    rect = clip.getbbox()
    if rect is None or rect[3]-rect[1] < 5:
        return
    rect = (left, max(top, top+rect[1]-6), right, min(bottom, top+rect[3]+6))
    areas.setdefault(key, []).append((column, rect))
