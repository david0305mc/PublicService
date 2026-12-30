"""Audit the Korean KOROAD bank. Emit only question coordinates and key data."""
import argparse
import hashlib
import json
import re
from pathlib import Path

import fitz

ROOT = Path(__file__).resolve().parents[1]
PDF = 'data/originals/driving/2026-11-30/ko.pdf'
DIGEST = '1bfb6ce0c96539645833a2a426c23e10508da28eef8c071d62524b7c5c13ec0e'
OUTPUT = ROOT / 'mobile/content/reviews/driving-ko-20261130.json'
KEY = re.compile(r'정답\s*[：:]\s*([1-5](?:[ \t]*[,.][ \t]*[1-5])?)[ \t]*$', re.M)
TWO = re.compile(r'(2|두)\s*(가지|개는|대는)')


def extract(pages):
    rows = []
    for page, text in enumerate(pages, 1):
        start = 0
        keys = list(KEY.finditer(text))
        if not keys or len(keys) != len(re.findall(r'정답\s*[：:]', text)):
            raise ValueError(f'page {page}: invalid key count')
        for key in keys:
            num = len(rows) + 1
            prefix = text[start:key.start()]
            start = key.end()
            # Restrict the search to the interval between successive keys.
            # Explanations also contain numbered lists of legal requirements.
            parts = re.split(rf'(?m)^[ \t]*{num}\.(?!\d)', prefix)
            if len(parts) != 2 or (key is keys[0] and parts[0].strip()):
                raise ValueError(f'page {page}: expected question {num}')
            body = parts[1]
            if num in (39, 466):
                body = body.replace('ⓛ', '①')
            markers = ''.join(re.findall('[①②③④⑤]', body))
            count = 5 if 681 <= num <= 865 else 4
            if markers != '①②③④⑤'[:count]:
                raise ValueError(f'{num}: option sequence {markers}')
            raw = key[1]
            if '.' in raw and num != 389:
                raise ValueError(f'{num}: unexpected separator')
            answer = ''.join(re.findall('[1-5]', raw))
            if answer != ''.join(sorted(set(answer))) or int(answer[-1]) > count:
                raise ValueError(f'{num}: answer range/order')
            two = TWO.search(body.split('①')[0]) is not None
            if num == 738:
                if two or answer != '24':
                    raise ValueError('recheck question 738')
                mode = 'hold'
            elif two == (len(answer) == 2):
                mode = 'both' if two else 'one'
            else:
                raise ValueError(f'{num}: number of requested choices differs from key')
            rows.append([num, page, count, answer, mode])
    return rows


def build():
    source = ROOT / PDF
    if hashlib.sha256(source.read_bytes()).hexdigest() != DIGEST:
        raise ValueError('unexpected KOROAD edition')
    with fitz.open(source) as doc:
        rows = extract(page.get_text() for page in doc)
        if len(doc) != 382 or len(rows) != 1136:
            raise ValueError('unexpected bank size')
    return dict(
        agency='한국도로교통공단', language='ko', effectiveDate='2026-11-30',
        scope='1·2종보통, 대형·특수', checked='2026-12-30',
        sourceUrl='https://www.safedriving.or.kr/subExamBoard/selectSubExamBoardKor.do?bbscttSn=1955&menuCode=MN-PO-1151',
        downloadUrl='https://www.koroad.or.kr/file/FileDown.do?atchFileId=FID00143753&fileSn=0',
        path=PDF, sha256=DIGEST, answerSource='same-pdf', pages=382,
        booklet=None, graded=False, redistributionConfirmed=False, expertReviewed=False,
        catalogUrl='https://www.data.go.kr/data/15054986/fileData.do',
        catalogTarget='https://www.safedriving.or.kr/notice/rerBankList.do?menuCode=MN-PO-1151',
        textTerms='이용허락범위 제한 없음',
        published='2026-11-09',
        notes=[
            '시행일 기준 문제은행이다. 실제 시험의 출제 순서나 개별 회차 정답표가 아니다.',
            '정답 숫자는 1부터 센다. both는 두 번호를 모두 선택해야 하며 대체 정답으로 해석하지 않는다.',
            '39·466의 첫 선지 기호는 원본에서 ⓛ이다. 389의 정답 구분점은 두 가지를 고르는 지시와 대조했다.',
            '738은 요구 개수가 명시되지 않았으나 정답란에는 2와 4가 함께 있어 채점 해석을 보류한다.',
            '966~1000은 공단 영상 대조가 추가로 필요하다. 이미지·영상은 문자형 자료와 별도로 취급한다.',
            '공공데이터포털 15054986은 한국어 게시판에 연계된 자동 갱신 PDF다. 공개 범위 중 문자형 문제·보기·정답만 사용한다.',
            '이 파일 자체는 비채점 대조표이며 전체 자료의 일괄 재배포를 승인하지 않는다. 앱 수록 번호는 별도 검토 자료에서 지정한다.',
        ],
        columns=['number', 'pdfPage', 'optionCount', 'answerDigits', 'mode'],
        rows=rows,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--write', action='store_true')
    args = parser.parse_args()
    data = build()
    rows = data.pop('rows')
    header = json.dumps(data, indent=2, ensure_ascii=False)[:-2]
    body = ',\n'.join('    ' + json.dumps(row) for row in rows)
    result = header + ',\n  "rows": [\n' + body + '\n  ]\n}\n'
    if args.write:
        OUTPUT.write_text(result, encoding='utf-8')
    elif OUTPUT.read_text(encoding='utf-8') != result:
        raise SystemExit('KOROAD audit mismatch')
    print('KOROAD ko', len(rows), {m: sum(row[-1] == m for row in rows)
                                    for m in ('one', 'both', 'hold')})


if __name__ == '__main__':
    main()
