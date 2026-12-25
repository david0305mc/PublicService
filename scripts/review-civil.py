"""Create a private, offline review sheet. Not part of the learning app/build."""
import base64
import html
import json
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent
escape = html.escape


def make_review():
    source = json.loads((ROOT / 'data/imports/national-2026.json').read_text(encoding='utf-8'))
    drafts = json.loads((ROOT / 'data/drafts/national-2026-civil-mechanics.explanations.json').read_text(encoding='utf-8'))
    draft_map = {question['number']: question for question in drafts['questions']}
    articles = []
    for paper in source['civilStaging']:
        staged = json.loads((ROOT / paper['stagingFile']).read_text(encoding='utf-8'))
        figure_map = {figure['sourceMember']: figure for figure in staged['imageCandidates']}
        styles = {}
        for raw in staged['charStylesXml']:
            style = ET.fromstring(raw)
            names = {element.tag.rsplit('}', 1)[-1] for element in style}
            styles[style.get('id')] = names

        def render(block):
            parts = []
            for item in block:
                if item['type'] == 'text':
                    text = escape(item['text'])
                    style = styles.get(item.get('charStyle'), set())
                    if 'supscript' in style:
                        text = '<sup>' + text + '</sup>'
                    if 'subscript' in style:
                        text = '<sub>' + text + '</sub>'
                    parts.append(text)
                elif item['type'] == 'equation':
                    parts.append('<code class="equation" title="원본 HWP 수식 스크립트 · 변환 검수 대기">' + escape(item['sourceScript']) + '</code>')
                elif item['type'] == 'image':
                    figure = figure_map[item['sourceMember']]
                    data = base64.b64encode((ROOT / figure['optimizedFile']).read_bytes()).decode('ascii')
                    parts.append('<img loading="lazy" src="data:image/webp;base64,' + data + '" alt="공식 원본 도면 ' + escape(item['imageId']) + '">')
                else:
                    parts.append('<strong class="pending">원본 객체 렌더링 검수 필요: ' + escape(item['objectType']) + '</strong>')
            return ''.join(parts)

        subject_name = '응용역학개론' if paper['subjectId'] == 'civil-mechanics' else '토목설계'
        articles.append('<h2>' + subject_name + ' · 가책형 · 20문항</h2>')
        for question in staged['questions']:
            prompt = ''.join('<p>' + render(block) + '</p>' for block in question['promptBlocks'])
            options = ''.join('<li>' + ''.join(render(block) for block in option['blocks']) + '</li>' for option in question['options'])
            explanation = ''
            if paper['subjectId'] == 'civil-mechanics' and question['number'] in draft_map:
                draft = draft_map[question['number']]
                explanation = '<details><summary>공:부 자체 풀이 초안 · 공식 정답 번호 일치 · 해설 검수 대기</summary><p>공식 정답과 일치하는 계산 결과: ' + str(draft['proposedAnswer']) + '번 (상세 해설 검수 대기)</p><p>' + escape(draft['formula']) + '</p><ol>' + ''.join('<li>' + escape(step) + '</li>' for step in draft['steps']) + '</ol><p>' + escape(draft['trap']) + '</p></details>'
            articles.append('<article><div class="pending">검수 대기 · 공식 정답 확인 / 웹 수식 미완료</div>' + prompt + '<ul class="options">' + options + '</ul>' + explanation + '</article>')
    body = '''<!doctype html><html lang="ko"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>공:부 일반토목 원본 검수</title>
<style>body{font:17px/1.8 system-ui,sans-serif;margin:0;background:#f5f7f5;color:#20362b}main{max-width:1000px;margin:auto;padding:24px}header,article{background:white;padding:26px;margin-bottom:20px;border:1px solid #d6dfd8;border-radius:14px}.pending{color:#754d12;font-weight:600;font-size:14px}.equation{background:#fff4ce;border:1px solid #d6bf79;padding:3px 6px;border-radius:4px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:.95em}img{display:block;max-width:100%;height:auto;background:white;margin:16px auto}p{white-space:pre-wrap}.options{list-style:none;padding:0}.options>li{padding:12px 0;border-top:1px solid #d6dfd8;white-space:pre-wrap}summary{cursor:pointer;font-weight:600}a{color:#176e51}code{font-family:monospace}h1{font-size:26px}@media(max-width:600px){main{padding:12px}header,article{padding:16px}}</style><main><header><h1>2026 국가직 9급 일반토목 · 원본 검수</h1><p class="pending">학습용 채점 화면이 아닙니다. 공식 최종정답 번호는 대조했으며 수식·해설 검수는 진행 중입니다.</p><p>공식 HWPX의 본문·보기·도면을 보존한 검수용 시트입니다. 노란 상자는 원본 HWP 수식 스크립트이며 아직 웹 수식으로 변환·검수하지 않았습니다. 도면은 원본 해상도를 유지한 무손실 WebP입니다.</p>'''
    body += '<a href="' + escape(source['questionNoticeUrl'], quote=True) + '">공식 문제 공개 공고</a> · <a href="' + escape(source['finalAnswerNoticeUrl'], quote=True) + '">공식 최종정답 공고</a> · <a href="' + escape(source['sourceUrl'], quote=True) + '">원본 배포·이용 조건</a></header>'
    body += ''.join(articles) + '</main></html>'
    output = ROOT / 'data/staging/civil-review.html'
    output.write_text(body, encoding='utf-8')
    print('Private offline review:', output.relative_to(ROOT), '(not included in server/build)')


if __name__ == '__main__':
    make_review()
