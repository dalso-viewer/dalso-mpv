#!/bin/bash
# 사용법: ios/build.sh <device|simulator> [단계...]   결과: out/ios/<종류>/Mpv.framework (동적)
# 라이선스: GPL · version3 를 쓰지 않는다(LGPL v2.1+). HTTPS 는 Secure Transport.
set -e -o pipefail
cd "$(dirname "$0")/.."; ROOT=$PWD; . ./versions.sh
KIND=${1:-device}; shift || true; J=${J:-$(sysctl -n hw.ncpu)}; MIN=${v_ios_min:-15.1}
case $KIND in
  device) SDKN=iphoneos; T=arm64-apple-ios$MIN; PLAT=iPhoneOS; SUB=ios;;
  simulator) SDKN=iphonesimulator; T=arm64-apple-ios$MIN-simulator; PLAT=iPhoneSimulator; SUB=ios-simulator;;
  *) echo "모르는 종류: $KIND"; exit 1;;
esac
SYS=$(xcrun --sdk $SDKN --show-sdk-path); CC=$(xcrun -f clang)
export PATH=$ROOT/.tools/bin:$PATH
P=$ROOT/build/ios-$KIND/prefix; W=$ROOT/build/ios-$KIND/work; S=$ROOT/build/ios-$KIND/src; O=$ROOT/out/ios/$KIND
mkdir -p $P/lib/pkgconfig $W $S $O
export PKG_CONFIG_LIBDIR=$P/lib/pkgconfig; unset PKG_CONFIG_PATH CFLAGS LDFLAGS SDKROOT
F="-target $T -isysroot $SYS"
q() { for a in "$@"; do printf "'%s'," "$a"; done; }
cat > $W/cross.txt <<X
[built-in options]
buildtype = 'release'
default_library = 'static'
wrap_mode = 'nodownload'
prefix = '$P'
libdir = 'lib'
c_args = [$(q $F)]
cpp_args = [$(q $F)]
objc_args = [$(q $F)]
c_link_args = [$(q $F)]
cpp_link_args = [$(q $F)]
objc_link_args = [$(q $F)]
[binaries]
c = '$CC'
cpp = '$CC++'
objc = '$CC'
ar = '$(xcrun -f ar)'
strip = '$(xcrun -f strip)'
pkg-config = 'pkg-config'
[host_machine]
system = 'darwin'
subsystem = '$SUB'
kernel = 'xnu'
cpu_family = 'aarch64'
cpu = 'arm64'
endian = 'little'
X
# 플랫폼마다 패치가 달라 소스는 복사해서 쓴다
src() { rm -rf $S/$1; mkdir -p $S/$1; git -C src/$1 archive HEAD | tar x -C $S/$1; local p; for d in $2; do for p in $ROOT/patches/$d/*.patch; do [ -e "$p" ] && (cd $S/$1; patch -s -p1 < $p); done; done; }
m() { local n=$1 s=$2; shift 2; rm -rf $W/$n; meson setup $W/$n $s --cross-file $W/cross.txt "$@"; ninja -C $W/$n -j$J install; }
b_dav1d() { m dav1d src/dav1d -Denable_tests=false -Denable_tools=false; }
b_freetype() { m freetype src/freetype -Dharfbuzz=disabled -Dpng=disabled -Dbzip2=disabled -Dbrotli=disabled -Dzlib=internal; }
b_fribidi() { m fribidi src/fribidi -Dtests=false -Ddocs=false -Dbin=false; }
b_harfbuzz() { m harfbuzz src/harfbuzz -Dtests=disabled -Ddocs=disabled -Dutilities=disabled -Dglib=disabled -Dicu=disabled -Dfreetype=disabled -Dcoretext=disabled -D{raster,vector,gpu,subset}=disabled; }
b_libunibreak() { rm -rf $W/libunibreak; mkdir $W/libunibreak; cd $W/libunibreak; CC="$CC" CFLAGS="-O2 $F" $ROOT/src/libunibreak/configure --host=aarch64-apple-darwin --prefix=$P --enable-static --disable-shared; make -j$J install; cd $ROOT; }
b_libass() { m libass src/libass -Dfontconfig=disabled -Dcoretext=enabled -Dlibunibreak=enabled -Dtest=disabled; }
b_libplacebo() { m libplacebo src/libplacebo -Dvulkan=disabled -Dopengl=disabled -Ddemos=false; sed -i.bak '/^Libs:/ s|$| -lc++|' $P/lib/pkgconfig/libplacebo.pc; }
b_ffmpeg() { src ffmpeg ffmpeg; rm -rf $W/ffmpeg; mkdir $W/ffmpeg
  printf 'Name: libxml-2.0\nDescription: SDK\nVersion: 2.9.13\nLibs: -lxml2\nCflags: -I%s/usr/include/libxml2\n' $SYS > $P/lib/pkgconfig/libxml-2.0.pc
  cd $W/ffmpeg; $S/ffmpeg/configure --prefix=$P --target-os=darwin --enable-cross-compile --arch=arm64 --cc="$CC" --extra-cflags="$F -I$P/include" --extra-ldflags="$F -L$P/lib" \
    --pkg-config=pkg-config --pkg-config-flags=--static --enable-{securetransport,videotoolbox,libdav1d,libxml2,pic} --disable-{audiotoolbox,appkit,avfoundation,coreimage,metal,vulkan,doc,programs,debug,shared} \
    --enable-static --disable-{muxers,encoders,devices,filters} --enable-filter=bwdif
  make -j$J install; cd $ROOT; }
b_mpv() { src mpv "mpv mpv-ios"; m mpv $S/mpv -Dlibmpv=true -Dcplayer=false -Dgpl=false -D{lua,javascript,libcurl,cocoa,coreaudio,avfoundation,swift-build,vulkan,gl,ios-gl,videotoolbox-gl,videotoolbox-pl,manpage-build}=disabled -D{iconv,audiounit,vo-avfoundation}=enabled; }
b_out() { local X=$O/Mpv.framework; rm -rf $X; mkdir -p $X/Headers $X/Modules
  cp $P/include/mpv/client.h $P/include/mpv/stream_cb.h $X/Headers/
  sed -i.bak 's|#include "client.h"|#include <Mpv/client.h>|' $X/Headers/stream_cb.h; rm $X/Headers/*.bak
  printf 'framework module Mpv {\n  header "client.h"\n  header "stream_cb.h"\n  export *\n}\n' > $X/Modules/module.modulemap
  local libs=$(pkg-config --static --libs mpv | tr ' ' '\n' | grep -vE '^-lmpv$' | awk '$0=="-framework"{f=1;next} f{print "-framework " $0; f=0; next} {print}' | awk '!s[$0]++' | tr '\n' ' ')
  $CC++ -dynamiclib $F -o $X/Mpv -install_name @rpath/Mpv.framework/Mpv -Wl,-force_load,$P/lib/libmpv.a $libs -framework UIKit -framework CoreImage -framework Metal -framework QuartzCore -framework CoreGraphics -framework CoreText -Wl,-dead_strip -Wl,-exported_symbol,_mpv_* -compatibility_version 1 -current_version 1
  mkdir -p $O/dSYM; dsymutil $X/Mpv -o $O/dSYM/Mpv.framework.dSYM 2>/dev/null || true; strip -x $X/Mpv
  cat > $X/Info.plist <<L
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Mpv</string><key>CFBundleIdentifier</key><string>com.dalso.Mpv</string>
<key>CFBundleName</key><string>Mpv</string><key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>0.42.0</string><key>CFBundleVersion</key><string>1</string>
<key>CFBundleSupportedPlatforms</key><array><string>$PLAT</string></array><key>MinimumOSVersion</key><string>$MIN</string>
</dict></plist>
L
  ls -l $X | awk '{print $5,$9}'; nm -gU $X/Mpv | wc -l; otool -L $X/Mpv | tail -n +2; }
[ $# = 0 ] && set -- dav1d freetype fribidi harfbuzz libunibreak libplacebo libass ffmpeg mpv out
for s in "$@"; do t=$SECONDS; if b_$s > $W/$s.log 2>&1; then echo "ok $s $((SECONDS-t))s"; [ $s = out ] && cat $W/out.log; else echo "실패 $s"; tail -25 $W/$s.log; exit 1; fi; done; exit 0
