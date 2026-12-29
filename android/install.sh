#!/bin/bash
# 앱에 넣을 것만 모은다. 사용법: android/install.sh <놓을 폴더>   (먼저 android/build.sh 를 세 ABI 모두)
# libc++_shared.so 는 넣지 않는다 — 앱의 NDK 것이 들어간다
set -e
cd "$(dirname "$0")/.."; D=${1:?놓을 폴더}
rm -rf "$D/lib" "$D/include"
for a in arm64-v8a armeabi-v7a x86_64; do
  mkdir -p "$D/lib/$a"
  for l in mpv avcodec avdevice avfilter avformat avutil swresample swscale; do cp out/android/$a/lib$l.so "$D/lib/$a/"; done
done
mkdir -p "$D/include"; cp -R build/arm64-v8a/prefix/include/mpv "$D/include/"
du -sh "$D"
