# Nexthub

Nexthub is a Flutter app for discovering movies and series and playing media from local storage, connected Emby servers, and configured Stremio add-ons.

## Requirements

- Flutter SDK compatible with the Dart constraint in `pubspec.yaml`
- Android Studio or Android SDK with JDK 17 for Android builds

## Run locally

```sh
flutter pub get
flutter run
```

The shared app code lives in `packages/nexthub_core`. The Android TV companion is maintained in a separate repository and uses the same package.

## Metadata setup

TMDB and OMDb keys are optional and can be entered in Settings. A clean install can load the Home catalog, search, and basic title details without a TMDB key; TMDB-only discovery and enrichment become available after a key is added.

The optional MoviesAPI direct source reads its key from the `MOVIESAPI_KEY` Dart build define. Keep provider credentials out of source control and omit the define from public builds unless you are authorized to distribute that credential.

## Android release notes

The release workflow builds and signs the universal Android APK when a GitHub Release is published. It attaches the APK and its SHA-256 checksum to that release. Before publishing, configure the permanent Android application ID and private release-signing values listed in [`BUILDING.md`](BUILDING.md). Set the app version in `pubspec.yaml` for each release.

Third-party asset and native-library notices are listed in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).
