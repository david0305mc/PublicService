"""Discover and preserve official national/local archives; never bypass limits.

Public endpoints and fields are the same ones exposed by data.go.kr's page.
The collector does not turn downloaded documents into approved questions.
"""
import argparse
import hashlib
import json
import re
import urllib.parse
import urllib.request
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HOST = 'https://www.data.go.kr'
CATALOGS = {'national':'15060915', 'local':'15060917'}
MAX_BYTES = 150 * 1024 * 1024


class OfficialRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, response, code, message, headers, newurl):
        target = urllib.parse.urlsplit(newurl)
        if target.scheme != 'https' or target.hostname != 'www.data.go.kr' or target.username or target.password:
            raise ValueError('공식 HTTPS 호스트 외 리디렉션')
        return super().redirect_request(request, response, code, message, headers, newurl)


def request(endpoint, fields=None, limit=8 * 1024 * 1024):
    req = urllib.request.Request(HOST + endpoint, urllib.parse.urlencode(fields).encode() if fields is not None else None)
    with urllib.request.build_opener(OfficialRedirect()).open(req, timeout=60) as response:
        data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError('공식 자료 응답 크기 제한 초과')
    return data


def discover(exam, fetch=request):
    pk = CATALOGS[exam]
    page = fetch('/data/' + pk + '/fileData.do').decode('utf8')
    match = re.search(r'id="publicDataDetailPk"[^>]*value="([^"]+)"', page)
    if not match:
        raise ValueError('공식 페이지 형식 변경: 상세 식별자 없음')
    current = match.group(1)
    schema = next((json.loads(value) for value in re.findall(r'<script[^>]*type="application/ld\+json"[^>]*>(.*?)</script>', page, re.S)
                   if 'Dataset' in value), None)
    if not schema or schema.get('license', {}).get('name') != '이용허락범위 제한 없음':
        raise ValueError('공식 이용 조건 수동 확인 필요')
    label = schema['alternateName']
    rows = [dict(examType=exam, year=int(re.search(r'_(\d{4})', label).group(1)),
                 detailId=current, history=1, label=label, catalogId=pk)]
    history = fetch('/tcs/dss/selectHistAndCsvData.do', {'publicDataPk':pk, 'publicDataDetailPk':current}).decode('utf8')
    for detail, serial, label in re.findall(r'data-public-pk="([^"]+)"\s+data-public-detail-sn="(\d+)"[^>]*>\s*([^<]+)', history):
        year = re.search(r'_(\d{4})', label)
        if year:
            rows.append(dict(examType=exam,year=int(year.group(1)),detailId=detail,history=int(serial),label=label.strip(),catalogId=pk))
    for row in rows:
        row.update(sourceUrl=HOST+'/data/'+pk+'/fileData.do',termsUrl=HOST+'/data/'+pk+'/fileData.do',
                   termsNote=schema['license']['name'],checkedAt=date.today().isoformat(),status='catalog-only')
    return rows


def download(row, fetch=request, root=ROOT):
    if row['examType'] not in CATALOGS or str(row['catalogId']) != CATALOGS[row['examType']] or not 2000 <= row['year'] <= 2100:
        raise ValueError('공식 시험/연도 식별자 오류')
    folder = root / 'data/originals/downloads'
    folder.mkdir(parents=True, exist_ok=True)
    filename = f'{row["examType"]}-{row["year"]}-data-portal.zip'
    target = folder / filename
    receipt = target.with_suffix('.receipt.json')
    if target.exists():
        if not receipt.exists():
            raise ValueError('기존 원본은 덮어쓰지 않음: 출처/해시 영수증을 먼저 확인하세요.')
        recorded = json.loads(receipt.read_text(encoding='utf8'))
        if recorded['detailId'] != row['detailId'] or hashlib.sha256(target.read_bytes()).hexdigest() != recorded['sha256']:
            raise ValueError('보관 원본의 출처/해시 불일치')
        print('재사용:', filename)
        return recorded
    metadata = json.loads(fetch('/tcs/dss/selectFileDataDownload.do', dict(publicDataPk=row['catalogId'],publicDataDetailPk=row['detailId'],
                                                                        fileDetailSn='1',publicDataTyCode='PR0051')))
    if metadata.get('status') is not True:
        raise ValueError('공식 첨부 조회 실패')
    attachment, serial = metadata['atchFileId'], metadata['fileDetailSn']
    if attachment is None and metadata.get('dataSetFileDetailInfo',{}).get('dataUrl'):
        raise ValueError('공식 외부 자료실에서 개별 첨부 확인 필요: '+metadata['dataSetFileDetailInfo']['dataUrl'])
    if not isinstance(attachment,str) or not re.fullmatch(r'FILE_\d+', attachment) or not re.fullmatch(r'\d+', str(serial)):
        raise ValueError('공식 첨부 식별자 형식 변경')
    allowed = json.loads(fetch('/cmm/cmm/check-limit.json', dict(atchFileId=attachment,fileDetailSn=serial)))
    if allowed.get('needCaptcha') is not False:
        raise ValueError('공식 사이트에서 CAPTCHA/접근 확인 필요: 자동 다운로드 중단')
    endpoint = '/cmm/cmm/fileDownload.do?' + urllib.parse.urlencode(dict(atchFileId=attachment,fileDetailSn=serial))
    data = fetch(endpoint, limit=MAX_BYTES)
    if not data.startswith(b'PK\x03\x04'):
        raise ValueError('ZIP 원본이 아님: 로그인/오류 응답을 보관하지 않음')
    temp = target.with_suffix('.zip.part')
    temp.write_bytes(data)
    temp.replace(target)
    result = dict(row, path=target.relative_to(root).as_posix(), url=HOST+endpoint,
                  sha256=hashlib.sha256(data).hexdigest(), bytes=len(data),
                  originalName=metadata['fileDataRegistVO']['orginlFileNm'],status='original-downloaded')
    receipt.write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print('보관:', filename, len(data), 'bytes')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--exam', choices=['national','local','all'],default='all')
    parser.add_argument('--from-year',type=int,default=2013)
    parser.add_argument('--to-year',type=int,default=date.today().year)
    parser.add_argument('--download',action='store_true')
    args = parser.parse_args()
    if not 2000 <= args.from_year <= args.to_year <= 2100:
        parser.error('연도 범위를 확인하세요.')
    rows = []
    for exam in CATALOGS if args.exam == 'all' else [args.exam]:
        rows.extend(discover(exam))
    selected = [row for row in rows if args.from_year <= row['year'] <= args.to_year]
    if args.download:
        selected = [download(row) for row in selected]
    output = ROOT / 'data/pipeline' / ('civil-portal-' + args.exam + '.json')
    output.write_text(json.dumps(dict(version=1,checkedAt=date.today().isoformat(),entries=selected,
        notes=['공식 포털 공개 목록만 조회. 수록/검수 완료와 다름. CAPTCHA/접근제한 우회 없음.',
               '포털 목록에 없는 연도는 공식 시험 공고 또는 사용자 원본 투입으로 별도 확보.']),ensure_ascii=False,indent=2)+'\n',encoding='utf8')
    print('공식 목록:',len(selected),'건 →',output.relative_to(ROOT))


if __name__ == '__main__':
    main()
