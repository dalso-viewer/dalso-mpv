#!/bin/bash
# 원본 소스를 한 파일로 묶는다 → out/sources-<태그>.tar.xz. 배포한 버전마다 GitHub Release 에 같이 올린다(LGPL).
# 사용법: ./sources.sh <태그>   (먼저 ./fetch.sh)
set -e; cd "$(dirname "$0")"; T=${1:?태그}; W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; mkdir -p out
for d in src/*/; do
  n=$(basename $d); mkdir $W/$n
  if [ -d $d/.git ]; then
    git -C $d archive HEAD | tar x -C $W/$n
    git -C $d submodule foreach -q --recursive 'git archive --prefix="$displaypath/" HEAD | tar x -C '"$W/$n"
  else cp -R $d. $W/$n; fi
done
tar cJf out/sources-$T.tar.xz -C $W .; ls -lh out/sources-$T.tar.xz
