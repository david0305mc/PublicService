# 검사 대상 파일의 지문. 새 파일도 포함하고 Git 스테이징은 건드리지 않는다.
# 사용: fingerprint.sh        현재 작업 폴더
#       fingerprint.sh REV    커밋
set -eu
cd "$(git rev-parse --show-toplevel)"
if [ $# = 1 ]; then tree=$1; else
  dir=$(mktemp -d); export GIT_INDEX_FILE=$dir/index
  git read-tree HEAD; git add -A -- mobile scripts tests package.json
  tree=$(git write-tree); rm -f "$dir/index"; rmdir "$dir"; unset GIT_INDEX_FILE
fi
git ls-tree -r "$tree" -- mobile scripts tests package.json | grep -v '\.md$' | shasum | cut -c1-40
