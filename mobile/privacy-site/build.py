#!/usr/bin/env python3
"""Turn the public part of PRIVACY_POLICY_DRAFT.md into a standalone page.

Usage: python3 build.py OUTPUT.html
Reuses the header and style of the archived policy. Supports only the Markdown
used in the draft and stops when a placeholder is left.
"""
import html
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    return re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', text)


def render(markdown):
    out, lines, i = [], markdown.strip().split("\n"), 0
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
        elif match := re.match(r"(#{2,3}) (.+)", line):
            level = len(match[1])
            out.append(f"<h{level}>{inline(match[2])}</h{level}>")
            i += 1
        elif line.startswith("- "):
            items = []
            while i < len(lines) and lines[i].startswith("- "):
                items.append(f"<li>{inline(lines[i][2:])}</li>")
                i += 1
            out.append(f"<ul>{''.join(items)}</ul>")
        elif line.startswith("|"):
            rows = []
            while i < len(lines) and lines[i].startswith("|"):
                rows.append([cell.strip() for cell in lines[i].strip("|").split("|")])
                i += 1
            if len({len(row) for row in rows}) != 1 or set("".join(rows[1])) - set("- "):
                raise SystemExit(f"Unexpected table near: {line}")
            head = "".join(f"<th>{inline(c)}</th>" for c in rows[0])
            body = "".join("<tr>" + "".join(f"<td>{inline(c)}</td>" for c in row) + "</tr>" for row in rows[2:])
            out.append(f'<div class="table-wrap"><table><tr>{head}</tr>{body}</table></div>')
        else:
            out.append(f"<p>{inline(line)}</p>")
            i += 1
    return "\n".join(out)


def main():
    draft = (HERE.parent / "PRIVACY_POLICY_DRAFT.md").read_text(encoding="utf-8")
    public = draft[draft.index("## 요약"):draft.index("\n---\n\n## 삭제 요청 페이지")]
    if "[입력 필요" in public:
        raise SystemExit("Fill every [입력 필요] first.")
    date = re.search(r"^- 시행일: (\d{4}년 \d+월 \d+일)$", public, re.M)[1]
    old = (HERE / "privacy-20261229.html").read_text(encoding="utf-8")
    header, rest = old.split("</header>", 1)
    header = header.replace("Android 앱 · kr.smartgichul.app", "Android · app.david.smartstudy<br>기존 Android · kr.smartgichul.app")
    header = re.sub(r"시행일 \d{4}년 \d+월 \d+일", f"시행일 {date}", header)
    footer = rest[rest.rindex("<footer"):]
    Path(sys.argv[1]).write_text(f"{header}</header>{render(public)}\n{footer}", encoding="utf-8")


main()
