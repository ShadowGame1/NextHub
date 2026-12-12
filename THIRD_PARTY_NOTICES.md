# Third-party notices

## Stremio native stream server

`android/app/src/main/jniLibs/arm64-v8a/libstream_server.so` is the bundled Android arm64 stream-server library. Its upstream source is `stremio-native/stream-server`, pinned to commit [`368666eb09f9c4849a7df7f2a6a8b26171f24cfb`](https://github.com/stremio-native/stream-server/tree/368666eb09f9c4849a7df7f2a6a8b26171f24cfb), under the MIT License. The local source checkout is not included in this repository. The license text is included in the app at `android/app/src/main/assets/third-party/stream-server-MIT.txt`.

The library was extracted from the Stremio Mobile `v1.2.4` arm64 release APK after verifying its published SHA-256 checksum.

## Android C++ runtime

`android/app/src/main/jniLibs/arm64-v8a/libc++_shared.so` is the Android NDK C++ shared runtime, version `28.2.13676358`. Its notices are included at `android/app/src/main/assets/third-party/android-ndk-NOTICE.txt`.

## Harbor rating marks

`assets/harbor/ratings/imdb.png` and `assets/harbor/ratings/rottentomatoes.png` are copied from Harbor's `src/assets/service-logos` directory. Harbor is distributed under the MIT License; the notice is included in `assets/harbor/licenses/Harbor.txt`. Source: <https://github.com/Harborofficial/Harbor>.

## Lucide popcorn mark

`assets/harbor/ratings/popcorn.svg` is the Lucide `popcorn` icon, distributed under the ISC License. The license text is included in `assets/harbor/licenses/ISC.txt`. Source: <https://github.com/lucide-icons/lucide>.
