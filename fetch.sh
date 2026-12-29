#!/bin/bash
# 소스를 받아 src.lock 의 커밋과 대조한다. 처음이면 src.lock 을 만든다.
set -e; cd "$(dirname "$0")"; . ./versions.sh; mkdir -p src
while read -r n u t r; do
  [ -z "$n" ] && continue
  [ -d src/$n ] || git -c advice.detachedHead=false clone -q --depth 1 --branch "$t" ${r:+--recurse-submodules --shallow-submodules} "$u" src/$n &
done <<< "$REPOS"; wait
while read -r n u t r; do
  [ -z "$n" ] && continue
  h=$(git -C src/$n rev-parse HEAD)
  l=$(grep "^$n " src.lock 2>/dev/null | cut -d' ' -f3 || true)
  if [ -z "$l" ]; then echo "$n $t $h" >> src.lock; elif [ "$l" != "$h" ]; then echo "커밋 불일치: $n $h (기대 $l)"; exit 1; fi
done <<< "$REPOS"
if [ ! -d src/libunibreak ]; then
  curl -sfL -o src/ub.tgz "https://github.com/adah1972/libunibreak/releases/download/libunibreak_${v_libunibreak//./_}/libunibreak-$v_libunibreak.tar.gz"
  echo "$sha_libunibreak  src/ub.tgz" | shasum -a 256 -c -
  mkdir src/libunibreak; tar xzf src/ub.tgz -C src/libunibreak --strip-components=1
fi
[ -x .tools/bin/meson ] || { python3 -m venv .tools; .tools/bin/pip -q install meson==1.13.1 ninja==1.13.2 pkgconf jinja2 packaging; }
