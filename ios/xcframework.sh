#!/bin/bash
# 두 빌드를 묶는다. 사용법: ios/xcframework.sh [놓을 폴더]   (먼저 ios/build.sh device 와 simulator)
set -e
cd "$(dirname "$0")/.."; O=$PWD/out/ios; D=${1:-$O}
mkdir -p "$D"; rm -rf "$D/Mpv.xcframework"
xcodebuild -create-xcframework \
  -framework $O/device/Mpv.framework -debug-symbols $O/device/dSYM/Mpv.framework.dSYM \
  -framework $O/simulator/Mpv.framework -debug-symbols $O/simulator/dSYM/Mpv.framework.dSYM \
  -output "$D/Mpv.xcframework"
