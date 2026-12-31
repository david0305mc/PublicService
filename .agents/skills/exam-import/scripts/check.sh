# 앱 전체 검사. 서로 관계없는 검사는 함께 돌린다(8코어에서 약 3분).
# 사용: bash check.sh [--rebuild]
#   --rebuild  9급 시험지 전체를 원본에서 다시 만들어 저장본과 비교한다.
#              8코어에서 전체 약 9분. 공통 추출·생성 스크립트를 고쳤으면 반드시 켠다.
set -u
K=$(cd "$(dirname "$0")/.." && pwd -P)
cd "$(git rev-parse --show-toplevel)" || exit 1
rebuild=0; [ "${1:-}" = --rebuild ] && rebuild=1
py=$PWD/.venv/bin/python; [ -x "$py" ] || { echo "가상환경 .venv가 없다"; exit 1; }
main=$(dirname "$(git rev-parse --path-format=absolute --git-common-dir)")
[ -d .deployment/flutter-sdk ] || export FLUTTER_ROOT="${FLUTTER_ROOT:-$main/.deployment/flutter-sdk}"
D=$(mktemp -d "${TMPDIR:-/tmp}/exam-check.XXXXXX"); mkdir "$D/py"; export py D
echo "로그: $D"
before=$(bash "$K/scripts/fingerprint.sh") || exit 1

part() { n=$1; shift; "$@" > "$D/$n.log" 2>&1; echo $? > "$D/$n.rc"; }

( part content npm run -s mobile:content:check
  part web npm run -s mobile:web:check
  part images npm run -s mobile:images:check
  for a in exam_coverage subject_gaps nine_audit; do part $a "$py" scripts/mobile_$a.py --check; done ) &
( node --test --test-reporter=tap tests/*.test.mjs > "$D/node.txt" 2>&1; echo $? > "$D/node.status" ) &
part flutter npm run -s mobile:test &

# test_mobile_nine_history는 여섯 묶음으로 나눈다. test_rebuild는 --rebuild의 조각 실행이 대신한다.
"$py" - > "$D/units" <<'P'
import glob, os, sys, unittest
sys.path.insert(0, '.')
for f in sorted(glob.glob('tests/test_*.py')):
    name = 'tests.' + os.path.basename(f)[:-3]
    if not name.endswith('nine_history'):
        print(name)
        continue
    ids = [t.id() for s in unittest.defaultTestLoader.loadTestsFromName(name) for t in s]
    ids = [i for i in ids if not i.endswith('.test_rebuild')]
    for i in range(6):
        print(*ids[i::6])
P
[ $? = 0 ] && [ -s "$D/units" ] || { echo "Python 테스트 목록을 만들지 못했다"; wait; exit 1; }
total=$(grep -c . "$D/units"); export units=$D/units
seq "$total" | xargs -P 4 -n1 bash -c '
  "$py" -m unittest $(sed -n "$1p" "$units") > "$D/py/$1.log" 2>&1; echo $? > "$D/py/$1.rc"' _ &
wait

if [ $rebuild = 1 ]; then
  for i in 0 1 2 3 4 5; do part rebuild$i "$py" "$K/scripts/rebuild.py" $i 6 & done; wait
fi

bad=0
for f in "$D"/*.rc; do
  n=$(basename "$f" .rc)
  if [ "$(cat "$f")" != 0 ]; then bad=1; echo "실패 $n"; tail -15 "$D/$n.log"; fi
done
{ grep -E '^not ok ' "$D/node.txt" | sed -E 's/^not ok [0-9]+ - /node /'
  cat "$D"/py/*.log | grep -E '^(ERROR|FAIL): ' | sed -E 's/^(ERROR|FAIL): /python /'
} | sort -u > "$D/failed"
grep -v '^#' "$K/known-failures.txt" | sort -u > "$D/known"
new=$(comm -23 "$D/failed" "$D/known"); gone=$(comm -13 "$D/failed" "$D/known")
[ -z "$new" ] || { bad=1; echo "새 실패:"; echo "$new"; }
[ -z "$gone" ] || { echo "이제 통과하는 항목(known-failures.txt에서 지울 수 있음):"; echo "$gone"; }
# 결과를 읽지 못한 채 통과로 처리하지 않는다.
grep -q '^# pass [1-9]' "$D/node.txt" || { bad=1; echo "Node 결과 없음"; tail -15 "$D/node.txt"; }
if [ "$(cat "$D/node.status")" != 0 ] && ! grep -q '^not ok ' "$D/node.txt"; then bad=1; echo "Node 비정상 종료"; fi
grep -q 'All tests passed!' "$D/flutter.log" || { bad=1; echo "Flutter 완료 표시 없음"; }
for i in $(seq "$total"); do
  rc=$(cat "$D/py/$i.rc" 2>/dev/null || echo 없음)
  if [ "$rc" != 0 ] && ! grep -qE '^(ERROR|FAIL): ' "$D/py/$i.log" 2>/dev/null; then
    bad=1; echo "Python 묶음 $i 비정상 종료"; tail -5 "$D/py/$i.log"; fi
done

grep -hE '문항 ·|해시 일치|^App images' "$D"/{content,web,images}.log
grep -E '^# (pass|fail) ' "$D/node.txt"
tr '\r' '\n' < "$D/flutter.log" | grep . | tail -1 | grep -oE '\+[0-9]+.*' | sed 's/^/Flutter /'
echo "Python $(cat "$D"/py/*.log | awk '/^Ran /{s+=$2} END{print s+0}')개, 묶음 $total개, 알려진 실패 $(comm -12 "$D/failed" "$D/known" | grep -c .)개"
if [ $rebuild = 1 ]; then grep -h '^RESULT' "$D"/rebuild*.log; else echo "원본 재생성 비교는 실행하지 않음(--rebuild)"; fi
if [ "$before" != "$(bash "$K/scripts/fingerprint.sh")" ]; then bad=1; echo "검사하는 동안 파일이 바뀌었다. 다시 검사한다."; fi
[ $bad = 0 ] || { echo "검사 실패"; exit 1; }
echo "$before" > "$(git rev-parse --git-dir)/exam-import-checked"
echo "검사 통과"
