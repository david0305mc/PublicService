"""Local, resumable official-source intake. Never publishes unreviewed questions."""
import argparse
import hashlib
import io
import json
import re
import shutil
import sys
import time
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parent.parent
OFFICIAL_HOSTS = {'gongmuwon.gosi.kr', 'www.gosi.kr', 'gosi.kr', 'local.gosi.go.kr', 'www.data.go.kr', 'www.law.go.kr'}
MAX_BYTES = 200 * 1024 * 1024


def digest(data):
    return hashlib.sha256(data).hexdigest()


def local(value):
    path = (ROOT / value).resolve()
    if ROOT not in path.parents:
        raise ValueError('프로젝트 내부 상대경로만 허용합니다: ' + str(value))
    if Path(value).is_absolute() or '..' in Path(value).parts:
        raise ValueError('상대경로만 사용하세요: ' + str(value))
    return path


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(path.suffix + '.tmp')
    temp.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    temp.replace(path)


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8'))


def official_url(url):
    parsed = urllib.parse.urlsplit(url)
    if parsed.scheme != 'https' or parsed.hostname not in OFFICIAL_HOSTS or parsed.username or parsed.password or parsed.port not in (None, 443):
        raise ValueError('허용된 공식 HTTPS 출처가 아닙니다: ' + url)
    return url


class OfficialRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        official_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def download(manifest):
    """Explicit reviewed attachment URLs only; no scraping/login/captcha bypass."""
    entries = read_json(local(manifest))['files']
    opener = urllib.request.build_opener(OfficialRedirect())
    for entry in entries:
        if not entry.get('termsCheckedAt') or not entry.get('termsNote'):
            raise ValueError('이용 조건 확인 기록이 필요합니다.')
        for field in ('url', 'noticeUrl', 'termsUrl'):
            official_url(entry[field])
        expected = entry['sha256']
        if not re.fullmatch(r'[0-9a-f]{64}', expected):
            raise ValueError('다운로드 원본의 예상 SHA-256이 필요합니다.')
        name = entry['filename']
        if not re.fullmatch(r'[a-z0-9_-]+\.(pdf|zip)', name):
            raise ValueError('PDF 또는 ZIP 파일명을 사용하세요.')
        dest = local('data/originals/downloads/' + name)
        dest.parent.mkdir(parents=True, exist_ok=True)
        if dest.exists():
            if digest(dest.read_bytes()) != expected:
                raise ValueError('기존 원본이 manifest와 다릅니다. 덮어쓰지 않습니다: ' + name)
            print('skip:', name)
            continue
        partial = dest.with_suffix(dest.suffix + '.part')
        with opener.open(entry['url'], timeout=45) as response, partial.open('wb') as output:
            official_url(response.url)
            size = 0
            while True:
                block = response.read(1024 * 1024)
                if not block:
                    break
                size += len(block)
                if size > MAX_BYTES:
                    raise ValueError('200MB 제한 초과')
                output.write(block)
        data = partial.read_bytes()
        if digest(data) != expected or not (data.startswith(b'%PDF-') if name.endswith('.pdf') else zipfile.is_zipfile(partial)):
            raise ValueError('다운로드 형식 또는 해시 불일치: ' + name)
        partial.replace(dest)
        write_json(dest.with_suffix(dest.suffix + '.source.json'), entry)
        print('saved:', dest.relative_to(ROOT))


def unzip(source, include_hwpx=False):
    source_path = local(source)
    fingerprint = digest(source_path.read_bytes())
    dest = local('data/originals/archives/' + fingerprint)
    with zipfile.ZipFile(source_path) as archive:
        members = archive.infolist()
        if len(members) > 1000 or sum(item.file_size for item in members) > MAX_BYTES * 5:
            raise ValueError('압축 해제 크기 제한 초과')
        # Never use extractall; only allowed document bytes, stored by content hash.
        index = []
        for item in members:
            name = PurePosixPath(item.filename.replace('\\', '/'))
            if name.is_absolute() or '..' in name.parts:
                raise ValueError('안전하지 않은 ZIP 경로')
            suffix = name.suffix.lower()
            if item.is_dir() or suffix not in ({'.pdf', '.hwpx', '.hwp'} if include_hwpx else {'.pdf'}):
                continue
            data = archive.read(item)
            if not (data.startswith(b'%PDF-') if suffix == '.pdf' else data.startswith(bytes.fromhex('d0cf11e0a1b11ae1')) if suffix=='.hwp' else zipfile.is_zipfile(io.BytesIO(data))):
                raise ValueError('원본 형식 오류: ' + item.filename)
            key = digest(data)
            output = dest / (key + suffix)
            output.parent.mkdir(parents=True, exist_ok=True)
            if not output.exists():
                output.write_bytes(data)
            try:
                display_name = item.filename if item.flag_bits & 0x800 else item.filename.encode('cp437').decode('cp949')
            except UnicodeError:
                display_name = item.filename
            index.append({'archiveMember': item.filename, 'displayName': display_name, 'path': output.relative_to(ROOT).as_posix(), 'sha256': key})
        write_json(dest / 'index.json', index)
        print('archive documents:', len(index))


def ingest(folder):
    """Recursively intake user PDFs by bytes; retain originals and source names."""
    entries = []
    directory = local(folder)
    if not directory.is_dir():
        raise ValueError('입력 폴더가 없습니다: ' + folder)
    for source in sorted(path for path in directory.rglob('*') if path.is_file() and path.suffix.lower() in ('.pdf', '.hwpx', '.hwp') and not path.is_symlink()):
        data = source.read_bytes()
        suffix = source.suffix.lower()
        if not (data.startswith(b'%PDF-') if suffix == '.pdf' else data.startswith(bytes.fromhex('d0cf11e0a1b11ae1')) if suffix=='.hwp' else zipfile.is_zipfile(io.BytesIO(data))):
            raise ValueError('원본 형식 오류: ' + str(source))
        key = digest(data)
        dest = local('data/originals/imported/' + key + suffix)
        dest.parent.mkdir(parents=True, exist_ok=True)
        if not dest.exists():
            shutil.copyfile(source, dest)
        entries.append({'input': source.relative_to(ROOT).as_posix(), 'path': dest.relative_to(ROOT).as_posix(), 'sha256': key, 'status': 'source-review-required'})
    index_path = local('data/staging/intake.json')
    previous = read_json(index_path) if index_path.exists() else []
    merged = {entry['input']: entry for entry in previous}
    merged.update({entry['input']: entry for entry in entries})
    write_json(index_path, list(merged.values()))
    print('intake documents:', len(entries))
    return entries


def extract(source):
    if local(source).suffix.lower()=='.hwp':
        try:from .hwp import extract_hwp
        except ImportError:from hwp import extract_hwp
        return extract_hwp(local(source),ROOT)
    if local(source).suffix.lower() == '.hwpx':
        try:
            from .hwpx import extract_hwpx
        except ImportError:
            from hwpx import extract_hwpx
        return extract_hwpx(local(source), ROOT)
    import fitz
    source_path = local(source)
    fingerprint = digest(source_path.read_bytes())
    dest = local('data/staging/' + fingerprint)
    output = dest / 'pages.json'
    if output.exists():
        print('skip extracted:', fingerprint)
        return
    with fitz.open(source_path) as doc:
        pages = []
        for index, page in enumerate(doc):
            text = page.get_text(sort=True)
            pages.append({'page': index + 1, 'width': page.rect.width, 'height': page.rect.height,
                          'text': text, 'blocks': page.get_text('blocks'),
                          'embeddedImages': len(page.get_images()), 'vectorPaths': len(page.get_drawings()),
                          'status': 'layout-review-required'})
    write_json(output, {'sourceFile': source, 'sourceSha256': fingerprint, 'status': 'unreviewed', 'pages': pages})
    print('extracted pages:', len(pages))


def crop(manifest):
    """Exact original PDF region; reviewer controls bounds and insertion position."""
    import fitz
    from PIL import Image, ImageChops
    config = read_json(local(manifest))
    registry = read_json(local('data/assets.json'))
    for item in config['images']:
        source = local(item['sourceFile'])
        raw = source.read_bytes()
        if digest(raw) != item['sourceSha256']:
            raise ValueError('크롭 원본 해시 불일치')
        if not item.get('alt') or not item.get('questionId') or item.get('target') not in ('prompt', 'option') or not isinstance(item.get('afterParagraph'), int) or item['afterParagraph'] < 0:
            raise ValueError('삽입 위치 및 대체 텍스트 누락')
        if item['target'] == 'option' and item.get('optionIndex') not in (0, 1, 2, 3):
            raise ValueError('보기 위치 오류')
        if not item.get('reviewedBy') or not item.get('reviewedAt'):
            raise ValueError('원본 영역 검수자·검수일이 필요합니다.')
        dpi = item.get('dpi', 160)
        if not 100 <= dpi <= 300:
            raise ValueError('DPI 범위: 100~300')
        with fitz.open(source) as doc:
            page = doc[item['page'] - 1] if isinstance(item['page'], int) and 1 <= item['page'] <= len(doc) else None
            if page is None:
                raise ValueError('쪽 번호 오류')
            rect = fitz.Rect(item['crop'])
            if rect.is_empty or rect.is_infinite or not page.rect.contains(rect):
                raise ValueError('크롭 영역이 원본 페이지를 벗어납니다.')
            pix = page.get_pixmap(matrix=fitz.Matrix(dpi / 72, dpi / 72), clip=rect, alpha=False)
        image = Image.frombytes('RGB', [pix.width, pix.height], pix.samples)
        # Only remove exactly white borders; never threshold away faint lines.
        if item.get('trim', True):
            box = ImageChops.difference(image, Image.new('RGB', image.size, 'white')).getbbox()
            if box:
                x0, y0, x1, y1 = box
                image = image.crop((max(0, x0-8), max(0, y0-8), min(image.width, x1+8), min(image.height, y1+8)))
        stream = io.BytesIO()
        photo = item.get('kind') == 'photo'
        quality = item.get('quality', 82)
        if photo and not 75 <= quality <= 85:
            raise ValueError('사진 품질 범위: 75~85')
        image.save(stream, format='WEBP', lossless=not photo, quality=quality, method=6)
        result = stream.getvalue()
        sha = digest(result)
        group = item['group']
        if not re.fullmatch(r'(national|local)/20\d{2}/[a-z0-9-]+', group):
            raise ValueError('이미지 분류 경로 오류')
        existing = next((entry for entry in registry['images'] if entry['sha256'] == sha), None)
        path = existing['path'] if existing else 'images/' + group + '/' + sha + '.webp'
        dest = local('public/' + path)
        dest.parent.mkdir(parents=True, exist_ok=True)
        if not dest.exists():
            dest.write_bytes(result)
        if not existing:
            registry['images'].append({'path': path, 'sha256': sha, 'bytes': len(result), 'width': image.width, 'height': image.height,
                                       **{key: item[key] for key in ('sourceFile', 'sourceSha256', 'page', 'crop', 'reviewedBy', 'reviewedAt')}})
        # A sidecar records exact placement, pending human question-bank review.
        placement = {key: item[key] for key in ('questionId', 'target', 'afterParagraph', 'alt', 'sourceFile', 'sourceSha256', 'page', 'crop', 'reviewedBy', 'reviewedAt')}
        if 'optionIndex' in item:
            placement['optionIndex'] = item['optionIndex']
        placement['path'] = path
        write_json(local('data/staging/placements/' + digest(json.dumps(item, sort_keys=True).encode()) + '.json'), placement)
        print(path, len(result), 'bytes', '(100KB 초과: 가독성 검토)' if len(result) > 102400 else '')
    write_json(local('data/assets.json'), registry)


def initialize():
    for folder in ('data/inbox', 'data/originals', 'data/staging', 'public/images', 'backups'):
        local(folder).mkdir(parents=True, exist_ok=True)


def process_inbox():
    initialize()
    for entry in ingest('data/inbox'):
        extract(entry['path'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    commands.add_parser('init')
    commands.add_parser('process-inbox')
    watch = commands.add_parser('watch')
    watch.add_argument('--interval', type=int, default=10)
    for name, argument in [('download', 'manifest'), ('unzip', 'source'), ('unpack', 'source'), ('ingest', 'folder'), ('extract', 'source'), ('crop', 'manifest')]:
        command = commands.add_parser(name)
        command.add_argument(argument)
    args = parser.parse_args()
    if args.command == 'init':
        initialize()
    elif args.command == 'process-inbox':
        process_inbox()
    elif args.command == 'watch':
        if not 2 <= args.interval <= 60:
            raise ValueError('감시 간격은 2~60초입니다.')
        try:
            while True:
                try:
                    process_inbox()
                except Exception as error:
                    print('재시도 대기:', error, file=sys.stderr)
                time.sleep(args.interval)
        except KeyboardInterrupt:
            print('감시 종료 (원본 보존)')
    else:
        argument = args.manifest if args.command in ('download', 'crop') else args.folder if args.command == 'ingest' else args.source
        {'download': download, 'unzip': unzip, 'unpack': lambda source: unzip(source, include_hwpx=True), 'ingest': ingest, 'extract': extract, 'crop': crop}[args.command](argument)


if __name__ == '__main__':
    try:
        main()
    except Exception as error:
        print('중단:', error, file=sys.stderr)
        sys.exit(1)
