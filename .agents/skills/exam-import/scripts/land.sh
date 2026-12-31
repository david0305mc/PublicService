# 검사한 변경을 커밋하고 origin/main에 커밋 하나로 올린다. 강제 푸시는 하지 않는다.
# 사용: bash land.sh 메시지파일 경로...   (올릴 파일을 모두 적는다)
set -eu
K=$(cd "$(dirname "$0")/.." && pwd -P)
[ $# -ge 2 ] || { sed -n 2,3p "$0"; exit 1; }
message=$(cat "$1"); [ -n "$message" ]; shift
cd "$(git rev-parse --show-toplevel)"
py=$PWD/.venv/bin/python
stop() { echo "중단: $*"; exit 1; }

git diff --cached --quiet || stop "이미 스테이징된 변경이 있다"
git fetch -q origin
base=$(git rev-parse origin/main)
git merge-base --is-ancestor "$base" HEAD || stop "origin/main이 앞서 있다. 먼저 병합하고 다시 검사한다"
# 올리지 않은 다른 커밋이 새 커밋에 섞이지 않게 한다.
git diff --quiet "$base" HEAD || stop "HEAD에 올리지 않은 다른 변경이 있다"

git add -- "$@"
undo() { git reset -q; stop "$*"; }
git diff --cached --quiet && undo "올릴 변경이 없다"
git diff --cached --check || undo "공백 오류"
no='^(\.codex-attachments|\.deployment|dist|data/(originals|staging|inbox)|mobile/assets/bank|\.openai|src|public|backend|\.venv|\.claude/(worktrees|launch\.json))(/|$)|^data/expansion/sources\.json$|\.(apk|aab|jks|keystore|pem|p12)$|(^|/)\.env'
if git diff --cached --name-only | grep -E "$no"; then undo "올리면 안 되는 파일이다"; fi

now=$(bash "$K/scripts/fingerprint.sh")
if [ "$now" != "$(bash "$K/scripts/fingerprint.sh" "$base")" ]; then
  [ "$now" = "$(cat "$(git rev-parse --git-dir)/exam-import-checked" 2>/dev/null)" ] || undo "마지막 검사 뒤에 바뀌었다. check.sh를 다시 실행한다"
  tree=$(git write-tree)
  [ "$now" = "$(bash "$K/scripts/fingerprint.sh" "$tree")" ] || undo "검사한 파일 중 경로에 적지 않은 것이 있다: $(git status --short -- mobile scripts tests package.json | grep -v '^[AMDR]  ' | head -5)"
  for a in exam_coverage subject_gaps nine_audit; do "$py" scripts/mobile_$a.py --check >/dev/null || undo "$a 표를 다시 만든다"; done
  # 커밋될 파일만으로도 같은 앱 자료가 나오는지 본다.
  T=$(mktemp -d "${TMPDIR:-/tmp}/exam-clean.XXXXXX")
  git checkout-index --all --prefix="$T/"
  (cd "$T" && node scripts/export-mobile.mjs >/dev/null) || { rm -rf "$T"; undo "깨끗한 폴더에서 앱 자료를 만들지 못했다"; }
  same=1; for f in content/ledger.json content/history.json assets/bank/index.json; do cmp -s "$T/mobile/$f" "mobile/$f" || same=0; done
  rm -rf "$T"
  [ $same = 1 ] || undo "깨끗한 폴더의 앱 자료가 다르다"
fi

git commit -q -m "$message"
one=$(git commit-tree 'HEAD^{tree}' -p "$base" -m "$message")
git push -q origin "$one:refs/heads/main" || stop "푸시 실패. 로컬 커밋은 남아 있다"
git fetch -q origin
git merge -q --no-edit origin/main
[ "$(git rev-parse 'origin/main^{tree}')" = "$(git rev-parse 'HEAD^{tree}')" ] || stop "올린 내용과 로컬이 다르다"
echo "반영 완료 $(git log --oneline -1 origin/main)"
