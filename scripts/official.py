"""Read public official question catalogs without authentication or access bypass."""
import argparse
import json
import time
from datetime import date
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BASE = 'https://gongmuwon.gosi.kr'
SUBJECTS = {'civil-mechanics': '940', 'civil-design': '926'}
EXAMS = {'national': '08'}


class OfficialRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, response, code, message, headers, newurl):
        parsed = urllib.parse.urlsplit(newurl)
        if parsed.scheme != 'https' or parsed.hostname != 'gongmuwon.gosi.kr' or parsed.username or parsed.password:
            raise ValueError('공식 HTTPS 호스트 외 리디렉션')
        return super().redirect_request(request, response, code, message, headers, newurl)


def project_path(value):
    path = (ROOT / value).resolve()
    if Path(value).is_absolute() or '..' in Path(value).parts or ROOT not in path.parents:
        raise ValueError('프로젝트 내부 상대경로를 사용하세요.')
    return path


def official_notice(post):
    return BASE + '/oprut/EvmArPrblmCransGdDtl.do?' + urllib.parse.urlencode({'bbsId': 'BBSMSTR_000000000138', 'pstId': post}) if post else None


def request_json(endpoint, fields):
    # Endpoints and parameters are the same public catalog forms used by the site.
    if endpoint not in ('EvmArChcPrblmCransSbjctInqSbjctTblLst.do', 'GetAtchFileLst.do'):
        raise ValueError('지원하지 않는 공식 카탈로그 경로')
    request = urllib.request.Request(BASE + '/oprut/' + endpoint, urllib.parse.urlencode(fields).encode())
    with urllib.request.build_opener(OfficialRedirect()).open(request, timeout=40) as response:
        if urllib.parse.urlsplit(response.url).hostname != 'gongmuwon.gosi.kr':
            raise ValueError('공식 호스트 외 리디렉션')
        data = response.read(16 * 1024 * 1024 + 1)
    if len(data) > 16 * 1024 * 1024:
        raise ValueError('응답 크기 제한 초과')
    return json.loads(data.decode('utf-8'))


def catalog_entry(row, subject, exam):
    return {'examType': exam, 'year': int(row['enfcYr']), 'subjectId': subject, 'subjectName': row['sbjctNm'],
            'booklet': row['bktpNm'], 'planCode': row['planCd'], 'testCode': row['testCd'],
            'questionSourceUrl': official_notice(row.get('pransRlsPstId')), 'finalAnswerSourceUrl': official_notice(row.get('cfmtnAnswRlsPstId')),
            'pdfAttachmentId': row.get('pdfPstFileId'), 'hangulAttachmentId': row.get('kornPstFileId'),
            'status': 'catalog-only', 'questionCount': None, 'finalAnswersVerified': False}


def discover(exam, first_year, last_year, subjects, output, fetch=request_json):
    if first_year > last_year or first_year < 2000 or last_year > 2100:
        raise ValueError('연도 범위를 확인하세요.')
    entries = []
    for subject in subjects:
        page = 1
        while True:
            data = fetch('EvmArChcPrblmCransSbjctInqSbjctTblLst.do', {'testCd': EXAMS[exam], 'sbjctCd': SUBJECTS[subject], 'testCycl': '1', 'hdn_curr_page': page})
            rows = data['list']
            for row in rows:
                if first_year <= int(row['enfcYr']) <= last_year:
                    entries.append(catalog_entry(row, subject, exam))
            if not rows or page >= min(int(data['pageNavi']['totalPageCount']), 20) or min(int(row['enfcYr']) for row in rows) < first_year:
                break
            page += 1
            time.sleep(1)
    # Booklets are separate source records; shared subjects are never duplicated by track.
    result = {'version': 1, 'checkedAt': date.today().isoformat(), 'examType': exam, 'firstYear': first_year, 'lastYear': last_year,
              'endpoint': BASE + '/oprut/EvmArChcPrblmCransSbjctInqSbjctLst.do', 'entries': entries,
              'notes': ['공식 카탈로그만 조회. 원본 다운로드 및 최종정답 검수 완료를 의미하지 않음', 'HTTP 오류·인증·CAPTCHA는 우회하지 않음']}
    destination = project_path(output)
    destination.parent.mkdir(parents=True, exist_ok=True)
    temp = destination.with_suffix('.json.tmp')
    temp.write_text(json.dumps(result, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    temp.replace(destination)
    print('Official catalog:', len(entries), 'records ->', output)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exam', choices=EXAMS, default='national')
    parser.add_argument('--from-year', type=int, default=2013)
    parser.add_argument('--to-year', type=int, default=2026)
    parser.add_argument('--subjects', nargs='+', choices=SUBJECTS, default=list(SUBJECTS))
    parser.add_argument('--output', default='data/pipeline/civil-official-index.json')
    args = parser.parse_args()
    discover(args.exam, args.from_year, args.to_year, args.subjects, args.output)


if __name__ == '__main__':
    main()
