# In-app Android updates

The public release repository is compiled into Nexthub as
`NEXTHUB_GITHUB_REPOSITORY` (`owner/repository`). Users do not configure the
repository in Settings. Settings → Updates & backup → App updates has a
Check for updates button; Nexthub also checks in the background at startup,
at most once every six hours, and shows the release sheet/card when a newer
version is available.

## Publishing a release

1. Build a newer Android APK. Increase both `versionName` and `versionCode`
   (the number after `+` in `pubspec.yaml`) from the installed build.
2. Create a **published** GitHub Release with an increasing numeric tag such as
   `v1.2.1`; prereleases are also checked.
3. Attach the universal APK, or architecture-specific APKs whose names end in
   `-arm64-v8a.apk`, `-armeabi-v7a.apk`, `-x86_64.apk`, or `-x86.apk`.
4. Build with `--dart-define=NEXTHUB_GITHUB_REPOSITORY=OWNER/REPOSITORY` set to
   the public GitHub repository. Users choose Check for updates; the newest
   compatible APK is downloaded with progress, checked against GitHub's
   SHA-256 asset digest when provided, then handed to Android's installer.
   Android requires the user to allow Nexthub to install updates and confirm
   the update.

The APK must be signed with the same signing certificate as the installed app;
otherwise Android rejects it as a different app. Keep the release keystore
backed up outside the repository and never upload it or its passwords to the
public repository.
