# Building Nexthub

This repository contains the Android phone/tablet app. Shared models, services, player code, and screens live in `packages/nexthub_core`. The Android TV companion is maintained separately and also uses that shared package.

## Prerequisites

- Flutter SDK compatible with the Dart SDK constraint in `pubspec.yaml`
- Android SDK and Android Studio
- JDK 17

## Run or build

```sh
flutter pub get
flutter run
```

Create an Android APK after configuring release identity and signing. Supply the permanent package ID and keystore values through your shell's environment or CI secret store; do not put them in Gradle files or commit the keystore.

```sh
./tools/build_release.ps1
```

The script reads `VERSION+BUILD_NUMBER` from `pubspec.yaml`. It requires `NEXTHUB_APPLICATION_ID`, `NEXTHUB_KEYSTORE_PATH`, `NEXTHUB_KEYSTORE_PASSWORD`, `NEXTHUB_KEY_ALIAS`, `NEXTHUB_KEY_PASSWORD`, and `NEXTHUB_GITHUB_REPOSITORY` from the environment. It compiles the fixed public update repository into the app; no repository setting is shown to users. The output goes to `release/Nexthub-VERSION.apk` with its SHA-256 printed for the GitHub release notes.

TMDB and OMDb keys can be entered by users in Settings. If you intentionally configure the optional MoviesAPI direct source for a private build, provide its credential through the `MOVIESAPI_KEY` Dart define; never commit the value.

## Release prerequisites

- Set a permanent Android application ID in `NEXTHUB_APPLICATION_ID` before publishing.
- Configure and back up the private release keystore outside the repository.
- Increment the version and build number in `pubspec.yaml` for each release.
- Release builds stop with a clear error if the application ID or release signing values are missing.

For device installation, verify the target with `adb devices -l` before installing the newly built APK.

## Publish from GitHub

After the source has been pushed, add this repository variable and Actions secrets once:

- Variable `NEXTHUB_APPLICATION_ID`: the permanent Android application ID.
- Secrets `NEXTHUB_KEYSTORE_BASE64`, `NEXTHUB_KEYSTORE_PASSWORD`, `NEXTHUB_KEY_ALIAS`, and `NEXTHUB_KEY_PASSWORD`: the private release signing key and its credentials.

Create a GitHub Release draft whose tag matches the version in `pubspec.yaml` (for example, `v1.2.0`) and publish it. The workflow builds a signed universal APK, computes its SHA-256 checksum, and attaches both files to that release. The signing key is read only from GitHub Actions secrets; do not commit it or upload it as a release asset.
