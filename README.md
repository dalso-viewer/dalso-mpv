# dalso-mpv

DalSo 앱에 들어가는 [mpv](https://mpv.io) · [FFmpeg](https://ffmpeg.org) 라이브러리의 빌드 스크립트와 수정 패치입니다.

## 빌드

Android NDK 28.2.13676358 과 Xcode 가 필요합니다.

```sh
./fetch.sh                    # 소스 받기
android/build.sh arm64-v8a    # armeabi-v7a, x86_64
ios/build.sh device           # simulator
```

결과물은 `out/` 에 생깁니다. 버전은 `versions.sh`, 수정한 내용은 `patches/` 에 있습니다.

## 라이선스

이 저장소와 iOS 빌드는 LGPL-2.1-or-later, Android 빌드는 LGPL-3.0-or-later 입니다. GPL 구성 요소는 쓰지 않습니다.
`patches/mpv-ios/0100~0103` 은 [MPVKit](https://github.com/streamyfin/MPVKit) 에서 가져왔습니다.
