"""Extract official HWPX source into review-only question blocks and original figures.

HWP equations stay as source scripts. Native vector shapes are explicitly flagged;
this extractor never redraws them or claims an equation conversion was reviewed.
"""
import hashlib
import io
import json
import re
import zipfile
from pathlib import Path, PurePosixPath
from xml.etree import ElementTree as ET
from PIL import Image, ImageChops

VERSION = 1
PARTITION_VERSION = 2
MAX_UNPACKED = 200 * 1024 * 1024


def sha(data):
    return hashlib.sha256(data).hexdigest()


def tag(element):
    return element.tag.rsplit('}', 1)[-1]


def xml(data):
    if b'<!DOCTYPE' in data.replace(b'\x00', b'').upper() or b'<!ENTITY' in data.replace(b'\x00', b'').upper():
        raise ValueError('DTD/ENTITY가 있는 XML은 처리하지 않습니다.')
    return ET.fromstring(data)


def archive_members(archive):
    members = archive.infolist()
    if len(members) > 5000 or sum(entry.file_size for entry in members) > MAX_UNPACKED:
        raise ValueError('HWPX 압축 해제 용량 제한 초과')
    names = set()
    for entry in members:
        name = PurePosixPath(entry.filename.replace('\\', '/'))
        if name.is_absolute() or '..' in name.parts or ':' in name.parts[0] or name.as_posix() in names:
            raise ValueError('안전하지 않거나 중복된 HWPX 구성요소')
        names.add(name.as_posix())
    return names


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(path.suffix + '.tmp')
    temp.write_text(json.dumps(value, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    temp.replace(path)


def inline_text(node):
    result = node.text or ''
    for child in node:
        name = tag(child)
        result += {'tab': '\t', 'fwSpace': '\u2002', 'nbSpace': '\u00a0', 'lineBreak': '\n'}.get(name, inline_text(child))
        result += child.tail or ''
    return result


def tokens(node, images, char_style=None):
    name = tag(node)
    if name == 'run':
        char_style = node.get('charPrIDRef')
    if name == 't':
        text = inline_text(node)
        return [{'type': 'text', 'text': text, 'charStyle': char_style}] if text else []
    if name == 'equation':
        script = next((element.text or '' for element in node.iter() if tag(element) == 'script'), '')
        return [{'type': 'equation', 'sourceScript': script, 'status': 'conversion-review-required'}]
    if name == 'pic':
        image = next((element for element in node.iter() if tag(element) == 'img'), None)
        image_id = image.get('binaryItemIDRef') if image is not None else None
        return [{'type': 'image', 'imageId': image_id, 'sourceMember': images.get(image_id), 'status': 'image-review-required'}]
    if name in ('rect', 'line', 'ellipse', 'arc', 'polygon', 'curve', 'connectLine', 'container', 'tbl', 'ole'):
        return [{'type': 'sourceObject', 'objectType': name, 'sourceXml': ET.tostring(node, encoding='unicode'), 'status': 'native-object-rendering-required'}]
    if name in ('secPr', 'ctrl', 'linesegarray', 'masterPage', 'header', 'footer'):
        return []
    result = []
    for child in node:
        result.extend(tokens(child, images, char_style))
    return result


def plain(block):
    result = ''
    for item in block:
        if item['type'] == 'text':
            result += item['text']
        elif item['type'] == 'equation':
            result += '[수식: ' + item['sourceScript'] + ']'
        elif item['type'] == 'image':
            result += '[이미지: ' + str(item['imageId']) + ']'
        else:
            result += '[원본 객체: ' + item['objectType'] + ']'
    return result


def split_questions(blocks):
    preamble = []
    questions = []
    current = None
    target = None
    expanded = []
    for block in blocks:
        # Some official HWPX rows contain two choices on one line. Split only
        # choice-led paragraphs, keeping every text character and style token.
        if re.match(r'^\s*[①②③④]', plain(block)):
            piece = []
            for token in block:
                if token['type'] != 'text':
                    piece.append(token)
                    continue
                parts = re.split(r'([①②③④])', token['text'])
                for part in parts:
                    if not part:
                        continue
                    if part in '①②③④' and any(t['type'] != 'text' or t['text'].strip() for t in piece):
                        expanded.append(piece)
                        piece = []
                    piece.append({**token, 'text': part})
            if piece:
                expanded.append(piece)
        else:
            expanded.append(block)
    for block in expanded:
        text = plain(block).strip()
        if not text:
            continue
        number = re.match(r'^(?:문\s*)?(\d{1,2})\.\s*', text)
        option = re.match(r'^([①②③④])', text)
        if number:
            current = {'number': int(number.group(1)), 'promptBlocks': [], 'options': [], 'status': 'unreviewed', 'officialAnswer': None}
            questions.append(current)
            target = current['promptBlocks']
        elif option and current is not None:
            current['options'].append({'number': '①②③④'.index(option.group(1)) + 1, 'blocks': []})
            target = current['options'][-1]['blocks']
        if current is None:
            preamble.append(block)
        else:
            target.append(block)
    issues = []
    if [question['number'] for question in questions] != list(range(1, 21)):
        issues.append('question-boundary-review-required')
    for question in questions:
        if [option['number'] for option in question['options']] != [1, 2, 3, 4]:
            issues.append('option-boundary-review-required:' + str(question['number']))
    return preamble, questions, issues


def extract_hwpx(source, root):
    source, root = Path(source).resolve(), Path(root).resolve()
    if root not in source.parents:
        raise ValueError('프로젝트 외부 원본은 허용하지 않습니다.')
    source_bytes = source.read_bytes()
    fingerprint = sha(source_bytes)
    destination = root / 'data/staging' / fingerprint
    output = destination / 'questions.json'
    existing = None
    if output.exists():
        existing = json.loads(output.read_text(encoding='utf-8'))
        if existing.get('extractorVersion') == VERSION and existing.get('partitionVersion') == PARTITION_VERSION and all((root / image['optimizedFile']).is_file() and (root / image['originalFile']).is_file() for image in existing.get('imageCandidates', [])):
            current_source = source.relative_to(root).as_posix()
            if existing.get('sourceFile') != current_source:
                aliases = set(existing.get('sourceAliases', []))
                aliases.add(existing['sourceFile'])
                existing['sourceAliases'] = sorted(aliases)
                existing['sourceFile'] = current_source
                write_json(output, existing)
            print('skip HWPX:', source.name)
            return existing
    with zipfile.ZipFile(source) as archive:
        names = archive_members(archive)
        package = xml(archive.read('Contents/content.hpf'))
        image_map = {}
        for element in package.iter():
            if tag(element) != 'item' or not element.get('id') or not element.get('href'):
                continue
            href = element.get('href')
            image_map[element.get('id')] = href if href in names else 'Contents/' + href
        sections = sorted((name for name in names if re.fullmatch(r'Contents/section\d+\.xml', name)), key=lambda name: int(re.search(r'(\d+)\.xml', name).group(1)))
        blocks = []
        for section in sections:
            for element in xml(archive.read(section)):
                if tag(element) == 'p':
                    blocks.append(tokens(element, image_map))
        preamble, questions, issues = split_questions(blocks)
        references = {}
        equation_count = 0
        source_objects = []
        for question in questions:
            groups = [('prompt', None, question['promptBlocks'])] + [('option', option['number'] - 1, option['blocks']) for option in question['options']]
            for target, option_index, paragraphs in groups:
                for paragraph_index, block in enumerate(paragraphs):
                    for token_index, item in enumerate(block):
                        location = {'number': question['number'], 'target': target, 'optionIndex': option_index, 'paragraphIndex': paragraph_index, 'tokenIndex': token_index}
                        if item['type'] == 'image':
                            if not item['sourceMember'] or item['sourceMember'] not in names:
                                issues.append('missing-image:' + str(item['imageId']))
                            else:
                                references.setdefault(item['sourceMember'], []).append(location)
                        elif item['type'] == 'equation':
                            equation_count += 1
                        elif item['type'] == 'sourceObject':
                            source_objects.append({**location, 'objectType': item['objectType']})
        candidates = []
        for member, placements in references.items():
            raw = archive.read(member)
            member_sha = sha(raw)
            original_path = destination / 'images/original' / (member_sha + PurePosixPath(member).suffix.lower())
            original_path.parent.mkdir(parents=True, exist_ok=True)
            if not original_path.exists():
                original_path.write_bytes(raw)
            image = Image.open(io.BytesIO(raw)).convert('RGB')
            original_size = image.size
            box = ImageChops.difference(image, Image.new('RGB', image.size, 'white')).getbbox()
            if box:
                x0, y0, x1, y1 = box
                box = (max(0, x0 - 8), max(0, y0 - 8), min(image.width, x1 + 8), min(image.height, y1 + 8))
                image = image.crop(box)
            cached = next((entry for entry in (existing or {}).get('imageCandidates', [])
                           if entry['sourceMemberSha256']==member_sha and entry['cropPixels']==(list(box) if box else None)
                           and (root / entry['optimizedFile']).is_file()), None)
            data = (root / cached['optimizedFile']).read_bytes() if cached else None
            if data is None or sha(data) != cached['sha256']:
                encoded = io.BytesIO()
                image.save(encoded, format='WEBP', lossless=True, quality=100, method=6)
                data = encoded.getvalue()
            optimized = destination / 'images/optimized' / (sha(data) + '.webp')
            optimized.parent.mkdir(parents=True, exist_ok=True)
            if not optimized.exists():
                optimized.write_bytes(data)
            candidates.append({'sourceMember': member, 'sourceMemberSha256': member_sha, 'originalFile': original_path.relative_to(root).as_posix(),
                               'optimizedFile': optimized.relative_to(root).as_posix(), 'sha256': sha(data), 'bytes': len(data), 'width': image.width, 'height': image.height,
                               'originalSize': list(original_size), 'cropPixels': list(box) if box else None, 'resized': False, 'lossless': True,
                               'placements': placements, 'status': 'unreviewed'})
        header = xml(archive.read('Contents/header.xml'))
        styles = [ET.tostring(element, encoding='unicode') for element in header.iter() if tag(element) == 'charPr']
    result = {'extractorVersion': VERSION, 'partitionVersion': PARTITION_VERSION, 'sourceFile': source.relative_to(root).as_posix(), 'sourceSha256': fingerprint, 'status': 'unreviewed',
              'officialAnswerStatus': 'not-verified', 'questionCount': len(questions), 'issues': issues, 'equationCount': equation_count,
              'nativeObjects': source_objects, 'preamble': preamble, 'charStylesXml': styles, 'questions': questions, 'imageCandidates': candidates,
              'notes': ['원본 수식 스크립트 보존, 웹 수식 변환 미검수', '네이티브 도형/표는 sourceXml에 보존, 렌더링 미완료', '최종정답 원본 대조 전 서비스 등록 금지']}
    write_json(output, result)
    print('HWPX:', source.name, len(questions), 'questions,', len(candidates), 'figures,', equation_count, 'equations,', len(source_objects), 'native objects,', len(issues), 'boundary issues')
    return result
