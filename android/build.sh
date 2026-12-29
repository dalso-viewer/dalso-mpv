#!/bin/bash
# 사용법: android/build.sh <arm64-v8a|armeabi-v7a|x86_64> [단계...]   결과: out/android/<abi>/*.so
# 라이선스: --enable-gpl 을 쓰지 않는다. mbedTLS(Apache-2.0) 때문에 FFmpeg 는 LGPL v3.
set -e -o pipefail
cd "$(dirname "$0")/.."; ROOT=$PWD; . ./versions.sh
ABI=${1:-arm64-v8a}; shift || true
J=${J:-$(sysctl -n hw.ncpu 2>/dev/null || nproc)}
case $ABI in
  arm64-v8a)   T=aarch64-linux-android; CCT=$T; FF="--arch=aarch64 --cpu=armv8-a"; FAM=aarch64;;
  armeabi-v7a) T=arm-linux-androideabi; CCT=armv7a-linux-androideabi; FF="--arch=arm --cpu=armv7-a"; FAM=arm;;
  x86_64)      T=x86_64-linux-android; CCT=$T; FF="--arch=x86_64 --disable-x86asm"; FAM=x86_64;;
  *) echo "모르는 ABI: $ABI"; exit 1;;
esac
SDK=${ANDROID_HOME:-$HOME/Library/Android/sdk}; NDK=$SDK/ndk/$v_ndk
TC=$(echo $NDK/toolchains/llvm/prebuilt/*)
export PATH=$ROOT/.tools/bin:$TC/bin:$PATH
P=$ROOT/build/$ABI/prefix; W=$ROOT/build/$ABI/work; O=$ROOT/out/android/$ABI
mkdir -p $P/lib/pkgconfig $W $O
CC=$CCT$v_android_api-clang; CXX=$CC++
LD="-Wl,-z,max-page-size=16384 -Wl,--icf=safe"
export PKG_CONFIG_LIBDIR=$P/lib/pkgconfig PKG_CONFIG_SYSROOT_DIR=; unset PKG_CONFIG_PATH CFLAGS CXXFLAGS LDFLAGS
cat > $W/cross.txt <<X
[built-in options]
buildtype = 'release'
default_library = 'static'
wrap_mode = 'nodownload'
prefix = '$P'
libdir = 'lib'
c_link_args = [$(for a in $LD; do printf "'%s'," "$a"; done)]
cpp_link_args = [$(for a in $LD; do printf "'%s'," "$a"; done)]
[binaries]
c = '$CC'
cpp = '$CXX'
ar = 'llvm-ar'
nm = 'llvm-nm'
strip = 'llvm-strip'
pkg-config = 'pkg-config'
[host_machine]
system = 'android'
cpu_family = '$FAM'
cpu = '$FAM'
endian = 'little'
X
m() { local n=$1; shift; rm -rf $W/$n; meson setup $W/$n $ROOT/src/$n --cross-file $W/cross.txt "$@"; ninja -C $W/$n -j$J install; }
patches() { local n=$1 p; git -C src/$n checkout -q -- .; git -C src/$n clean -fdq; for p in $ROOT/patches/$n/*.patch; do [ -e "$p" ] && git -C src/$n apply "$p"; done; true; }

b_mbedtls() { rm -rf $W/mbedtls; cp -R src/mbedtls $W/mbedtls; cd $W/mbedtls
  # Android 에서 /dev/random 은 오래된 커널에서 멈출 수 있다
  python3 scripts/config.py set MBEDTLS_PLATFORM_DEV_RANDOM '"/dev/urandom"'
  make -j$J CC=$CC AR=llvm-ar RANLIB=llvm-ranlib CFLAGS="-O2 -fPIC" lib; make DESTDIR=$P install_lib 2>/dev/null || { cp library/*.a $P/lib/; mkdir -p $P/include; cp -R include/mbedtls include/psa $P/include/; }; cd $ROOT; }
b_dav1d() { m dav1d -Denable_tests=false -Denable_tools=false $([ $ABI = x86_64 ] && echo -Denable_asm=false); }
b_freetype() { m freetype -Dharfbuzz=disabled -Dpng=disabled -Dbzip2=disabled -Dbrotli=disabled -Dzlib=internal; }
b_fribidi() { m fribidi -Dtests=false -Ddocs=false -Dbin=false; }
b_harfbuzz() { m harfbuzz -Dtests=disabled -Ddocs=disabled -Dutilities=disabled -Dglib=disabled -Dicu=disabled -Dfreetype=disabled -D{raster,vector,gpu,subset}=disabled; }
b_libxml2() { m libxml2 -Dminimum=true -D{push,reader,sax1,iso8859x,pattern}=enabled; }
b_libunibreak() { rm -rf $W/libunibreak; mkdir $W/libunibreak; cd $W/libunibreak; CC=$CC AR=llvm-ar RANLIB=llvm-ranlib $ROOT/src/libunibreak/configure --host=$T --prefix=$P --with-pic --enable-static --disable-shared; make -j$J install; cd $ROOT; }
b_fontconfig() { m fontconfig -D{tests,doc,tools,nls}=disabled -Dxml-backend=libxml2; }
b_libass() { m libass -Dfontconfig=enabled -Dlibunibreak=enabled -Dtest=disabled $([ $ABI = x86_64 ] && echo -Dasm=disabled); }
b_libplacebo() { m libplacebo -Dvulkan=disabled -Ddemos=false; sed -i.bak '/^Libs:/ s|$| -lc++|' $P/lib/pkgconfig/libplacebo.pc; }
b_ffmpeg() { patches ffmpeg; rm -rf $W/ffmpeg; mkdir $W/ffmpeg; cd $W/ffmpeg
  $ROOT/src/ffmpeg/configure --prefix=$P --target-os=android --enable-cross-compile --cc=$CC --cxx=$CXX --nm=llvm-nm --ar=llvm-ar --ranlib=llvm-ranlib --strip=llvm-strip $FF \
    --pkg-config=pkg-config --pkg-config-flags=--static --extra-cflags="-I$P/include" --extra-ldflags="-L$P/lib $LD" \
    --enable-{version3,jni,mediacodec,mbedtls,libdav1d,libxml2} --disable-{vulkan,v4l2-m2m,doc,programs,debug} \
    --disable-static --enable-shared --disable-{muxers,encoders,devices,filters} --enable-filter=bwdif
  make -j$J install; cd $ROOT; }
b_mpv() { patches mpv; m mpv --default-library shared -Dlibmpv=true -Dcplayer=false -Dgpl=false -D{lua,iconv,manpage-build}=disabled; }
b_out() { cp $P/lib/{libmpv,libavcodec,libavformat,libavutil,libavfilter,libavdevice,libswscale,libswresample}.so $O/ 2>/dev/null || cp $P/lib/{libmpv,libavcodec,libavformat,libavutil,libavfilter,libswscale,libswresample}.so $O/
  cp $TC/sysroot/usr/lib/$T/libc++_shared.so $O/; mkdir -p out/android/unstripped/$ABI; cp $O/*.so out/android/unstripped/$ABI/; llvm-strip --strip-unneeded $O/*.so; ls -l $O | awk '{print $5,$9}'; }
[ $# = 0 ] && set -- mbedtls dav1d freetype fribidi harfbuzz libxml2 libunibreak libplacebo fontconfig libass ffmpeg mpv out
for s in "$@"; do t=$SECONDS; if b_$s > $W/$s.log 2>&1; then echo "ok $s $((SECONDS-t))s"; [ $s = out ] && cat $W/out.log; else echo "실패 $s"; tail -25 $W/$s.log; exit 1; fi; done; exit 0
