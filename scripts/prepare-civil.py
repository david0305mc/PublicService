"""Prepare both canonical local HWPX sources after the official archive is unpacked."""
import hashlib
import json
from pathlib import Path
from hwpx import extract_hwpx, write_json

ROOT = Path(__file__).resolve().parent.parent
manifest = json.loads((ROOT / 'data/imports/national-2026.json').read_text(encoding='utf-8'))
keys = json.loads((ROOT / 'data/civil-answer-keys.json').read_text(encoding='utf-8'))
for paper in manifest['civilStaging']:
    source = (ROOT / paper['sourceFile']).resolve()
    if ROOT not in source.parents:
        raise ValueError('프로젝트 외부 경로')
    if not source.is_file():
        raise FileNotFoundError('공식 원본이 없습니다. LOCAL_SETUP.md의 download 및 unpack 명령부터 실행하세요.')
    if hashlib.sha256(source.read_bytes()).hexdigest() != paper['sourceSha256']:
        raise ValueError('공식 원본 해시 불일치')
    result = extract_hwpx(source, ROOT)
    if result['questionCount'] != 20 or result['issues']:
        raise ValueError('문항/보기 경계 검토가 필요합니다.')
    for question in result['questions']:
        question['officialAnswer'] = keys['answers'][paper['subjectId']]['answers'][question['number'] - 1]
    result['officialAnswerStatus'] = 'final-key-verified'
    result['officialAnswerSource'] = 'data/civil-answer-keys.json'
    write_json(ROOT / paper['stagingFile'], result)
print('일반토목 40문항 공식정답 연결 완료. 수식·해설 검수 대기 상태 유지.')
