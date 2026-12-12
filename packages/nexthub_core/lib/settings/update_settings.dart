part of 'settings.dart';

enum AppUpdatePhase {
  idle,
  checking,
  available,
  downloading,
  needsPermission,
  installing,
  upToDate,
  error,
}

class AppUpdateRelease {
  const AppUpdateRelease({
    required this.version,
    required this.notes,
    required this.url,
    required this.assetName,
    required this.size,
    this.sha256,
    this.releasePageUrl = '',
  });

  final String version;
  final String notes;
  final String url;
  final String assetName;
  final int size;
  final String? sha256;
  final String releasePageUrl;

  Map<String, Object?> toJson() => {
    'version': version,
    'notes': notes,
    'url': url,
    'assetName': assetName,
    'size': size,
    'sha256': sha256,
    'releasePageUrl': releasePageUrl,
  };

  static AppUpdateRelease? fromJson(Object? value) {
    if (value is! Map) return null;
    final version = value['version'];
    final notes = value['notes'];
    final url = value['url'];
    final name = value['assetName'];
    final size = value['size'];
    if (version is! String ||
        notes is! String ||
        url is! String ||
        name is! String ||
        size is! num) {
      return null;
    }
    return AppUpdateRelease(
      version: version,
      notes: notes,
      url: url,
      assetName: name,
      size: size.toInt(),
      sha256: value['sha256'] is String ? value['sha256'] as String : null,
      releasePageUrl: value['releasePageUrl'] is String
          ? value['releasePageUrl'] as String
          : '',
    );
  }
}

class _UpdateDigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest value) => digest = value;

  @override
  void close() {}
}

/// GitHub Releases updater for Android APK builds. The public release
/// repository is compiled into the app so users only need to request a check.
class AppUpdateService extends ChangeNotifier with WidgetsBindingObserver {
  AppUpdateService._() {
    WidgetsBinding.instance.addObserver(this);
  }

  static final AppUpdateService instance = AppUpdateService._();
  static const _channel = MethodChannel('com.example.nexthub/app_updater');
  static const _githubRepository = String.fromEnvironment(
    'NEXTHUB_GITHUB_REPOSITORY',
  );
  static const _checkedAtKey = 'nexthub_update_checked_at';
  static const _checkedRepoKey = 'nexthub_update_checked_repo';
  static const _cachedReleaseKey = 'nexthub_update_release';
  static const _cachedErrorKey = 'nexthub_update_error';
  static const _cacheMaxAge = Duration(hours: 6);
  static final http.Client _http = http.Client();

  AppUpdatePhase phase = AppUpdatePhase.idle;
  AppUpdateRelease? release;
  String? error;
  String currentVersion = '—';
  String currentBuild = '';
  String currentPackageName = '';
  double progress = 0;
  String? _apkPath;
  bool _checking = false;
  bool _installing = false;

  bool get shouldShowHomeCard =>
      release != null &&
      (phase == AppUpdatePhase.available ||
          phase == AppUpdatePhase.downloading ||
          phase == AppUpdatePhase.needsPermission ||
          phase == AppUpdatePhase.installing);

  Future<void> loadCurrentVersion() async {
    if (!Platform.isAndroid) return;
    try {
      final info = await _channel.invokeMapMethod<String, Object?>(
        'getAppInfo',
      );
      if (info == null) return;
      currentVersion = info['versionName']?.toString() ?? currentVersion;
      currentBuild = info['versionCode']?.toString() ?? currentBuild;
      currentPackageName =
          info['packageName']?.toString() ?? currentPackageName;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> checkInBackground() async {
    if (!Platform.isAndroid || _checking || _installing) return;
    try {
      final repo = _normalizeRepo(_githubRepository);
      if (repo == null) return;
      final prefs = await SharedPreferences.getInstance();
      final info = await _channel.invokeMapMethod<String, Object?>(
        'getAppInfo',
      );
      if (info != null) {
        currentVersion = info['versionName']?.toString() ?? currentVersion;
        currentBuild = info['versionCode']?.toString() ?? currentBuild;
        currentPackageName =
            info['packageName']?.toString() ?? currentPackageName;
      }
      final lastCheck = prefs.getInt(_checkedAtKey) ?? 0;
      final cacheAge = DateTime.now().millisecondsSinceEpoch - lastCheck;
      if (lastCheck > 0 &&
          prefs.getString(_checkedRepoKey) == repo &&
          cacheAge >= 0 &&
          cacheAge < _cacheMaxAge.inMilliseconds) {
        final cachedText = prefs.getString(_cachedReleaseKey);
        if (cachedText != null) {
          final cached = AppUpdateRelease.fromJson(json.decode(cachedText));
          if (cached != null && _isNewer(cached.version, currentVersion)) {
            release = cached;
            phase = AppUpdatePhase.available;
            notifyListeners();
            return;
          }
        }
        await prefs.remove(_cachedReleaseKey);
        error = prefs.getString(_cachedErrorKey);
        phase = error == null ? AppUpdatePhase.upToDate : AppUpdatePhase.error;
        notifyListeners();
        return;
      }
      await _check(repo, silent: true);
    } catch (_) {
      // A background check should never interrupt startup. Settings can retry.
    }
  }

  Future<void> checkNow() async {
    final repo = _normalizeRepo(_githubRepository);
    if (repo == null) {
      phase = AppUpdatePhase.error;
      error = 'Update checks are not configured for this build.';
      release = null;
      notifyListeners();
      return;
    }
    await _check(repo);
  }

  Future<void> _check(String repo, {bool silent = false}) async {
    if (_checking || _installing) return;
    _checking = true;
    phase = AppUpdatePhase.checking;
    error = null;
    if (!silent) notifyListeners();
    try {
      if (!Platform.isAndroid) {
        throw StateError('In-app APK installation is available on Android.');
      }
      final info = await _channel.invokeMapMethod<String, Object?>(
        'getAppInfo',
      );
      if (info == null) throw StateError('Could not read this app version.');
      currentVersion = info['versionName']?.toString() ?? '—';
      currentBuild = info['versionCode']?.toString() ?? '';
      currentPackageName = info['packageName']?.toString() ?? '';
      final abis =
          (info['supportedAbis'] as List?)?.whereType<String>().toList() ??
          const [];

      final uri = Uri.https('api.github.com', '/repos/$repo/releases', const {
        'per_page': '20',
      });
      final response = await _http
          .get(
            uri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'Nexthub-Android-Updater',
            },
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        if (response.statusCode == 404) {
          throw StateError(
            'GitHub repository or published releases were not found.',
          );
        }
        if (response.statusCode == 403 || response.statusCode == 429) {
          throw StateError(
            'GitHub temporarily limited update checks. Try again later.',
          );
        }
        throw StateError(
          'GitHub update check failed (${response.statusCode}).',
        );
      }
      final decoded = json.decode(response.body);
      if (decoded is! List)
        throw const FormatException('Unexpected GitHub response.');

      AppUpdateRelease? newest;
      for (final value in decoded) {
        if (value is! Map || value['draft'] == true) continue;
        final tag = value['tag_name']?.toString() ?? '';
        final assets = value['assets'];
        if (tag.isEmpty || assets is! List) continue;
        final apk = _selectApk(assets, abis);
        if (apk == null) continue;
        newest = AppUpdateRelease(
          version: tag,
          notes: value['body']?.toString() ?? '',
          url: apk['browser_download_url']?.toString() ?? '',
          assetName: apk['name']?.toString() ?? 'Nexthub.apk',
          size: (apk['size'] as num?)?.toInt() ?? 0,
          sha256: _parseDigest(apk['digest']?.toString()),
          releasePageUrl: value['html_url']?.toString() ?? '',
        );
        break; // GitHub returns releases newest first; include prereleases.
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_checkedAtKey, DateTime.now().millisecondsSinceEpoch);
      await prefs.setString(_checkedRepoKey, repo);
      if (newest == null) {
        release = null;
        phase = AppUpdatePhase.error;
        error =
            'No compatible APK was attached to the published GitHub releases.';
        await prefs.remove(_cachedReleaseKey);
        await prefs.setString(_cachedErrorKey, error!);
      } else if (!_isNewer(newest.version, currentVersion)) {
        release = null;
        phase = AppUpdatePhase.upToDate;
        error = null;
        await prefs.remove(_cachedReleaseKey);
        await prefs.remove(_cachedErrorKey);
      } else {
        release = newest;
        phase = AppUpdatePhase.available;
        await prefs.setString(_cachedReleaseKey, json.encode(newest.toJson()));
        await prefs.remove(_cachedErrorKey);
      }
    } catch (e) {
      phase = AppUpdatePhase.error;
      error = e is PlatformException || e is MissingPluginException
          ? 'This Android build does not include the APK installer.'
          : e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  Future<void> downloadAndInstall() async {
    final selected = release;
    if (selected == null || _installing || _checking) return;
    _installing = true;
    phase = AppUpdatePhase.downloading;
    progress = 0;
    error = null;
    notifyListeners();
    File? partial;
    try {
      final directoryPath = await _channel.invokeMethod<String>(
        'getUpdateDirectory',
      );
      if (directoryPath == null || directoryPath.isEmpty) {
        throw StateError('Could not prepare the update download folder.');
      }
      final directory = Directory(directoryPath);
      await directory.create(recursive: true);
      final safeVersion = selected.version.replaceAll(
        RegExp(r'[^a-zA-Z0-9._-]'),
        '_',
      );
      final target = File(
        '${directory.path}${Platform.pathSeparator}Nexthub-$safeVersion.apk',
      );
      partial = File('${target.path}.part');
      await partial.parent.create(recursive: true);

      final request = http.Request('GET', Uri.parse(selected.url))
        ..headers['Accept'] = 'application/octet-stream'
        ..headers['User-Agent'] = 'Nexthub-Android-Updater';
      final response = await _http
          .send(request)
          .timeout(const Duration(seconds: 45));
      if (response.statusCode != 200) {
        throw StateError('APK download failed (${response.statusCode}).');
      }
      final expectedSize = selected.size > 0
          ? selected.size
          : response.contentLength;
      final hashSink = _UpdateDigestSink();
      final hash = sha256.startChunkedConversion(hashSink);
      var downloaded = 0;
      var shownPercent = -1;
      final sink = partial.openWrite();
      try {
        await for (final chunk in response.stream.timeout(
          const Duration(seconds: 30),
        )) {
          sink.add(chunk);
          hash.add(chunk);
          downloaded += chunk.length;
          final percent = expectedSize != null && expectedSize > 0
              ? (downloaded * 100 / expectedSize).clamp(0, 100).floor()
              : -1;
          if (percent != shownPercent) {
            shownPercent = percent;
            progress = expectedSize != null && expectedSize > 0
                ? (downloaded / expectedSize).clamp(0, 1).toDouble()
                : 0;
            notifyListeners();
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      hash.close();
      if (expectedSize != null &&
          expectedSize > 0 &&
          downloaded != expectedSize) {
        throw StateError('The APK download was incomplete. Try again.');
      }
      final expectedHash = selected.sha256;
      if (expectedHash != null &&
          hashSink.digest.toString().toLowerCase() !=
              expectedHash.toLowerCase()) {
        throw StateError(
          'The APK checksum does not match GitHub. The file was discarded.',
        );
      }
      if (await target.exists()) await target.delete();
      await partial.rename(target.path);
      _apkPath = target.path;
      final apkInfo = await _channel.invokeMapMethod<String, Object?>(
        'inspectApk',
        {'path': target.path},
      );
      final installedPackage = apkInfo?['packageName']?.toString();
      final apkVersion = apkInfo?['versionName']?.toString() ?? '';
      final apkBuild = (apkInfo?['versionCode'] as num?)?.toInt() ?? 0;
      final installedBuild = int.tryParse(currentBuild) ?? 0;
      if (apkInfo == null ||
          installedPackage != currentPackageName ||
          apkBuild <= installedBuild ||
          !_isNewer(apkVersion, currentVersion) ||
          !_sameVersion(selected.version, apkVersion)) {
        throw StateError(
          'This APK is not a newer Nexthub build for this release. Increase both app version and build number before publishing.',
        );
      }
      final canInstall =
          await _channel.invokeMethod<bool>('canInstallApps') ?? false;
      if (!canInstall) {
        phase = AppUpdatePhase.needsPermission;
        _installing = false;
        await _channel.invokeMethod<void>('openInstallSettings');
        notifyListeners();
        return;
      }
      await _openInstaller(target.path);
    } catch (e) {
      if (partial != null && await partial.exists()) await partial.delete();
      phase = AppUpdatePhase.error;
      error = e.toString().replaceFirst('Bad state: ', '');
      _installing = false;
      notifyListeners();
    }
  }

  Future<void> resumeAfterPermission() async {
    if (phase != AppUpdatePhase.needsPermission ||
        _apkPath == null ||
        _installing)
      return;
    try {
      final allowed =
          await _channel.invokeMethod<bool>('canInstallApps') ?? false;
      if (!allowed) return;
      _installing = true;
      await _openInstaller(_apkPath!);
    } catch (e) {
      phase = AppUpdatePhase.error;
      error = e.toString();
      _installing = false;
      notifyListeners();
    }
  }

  Future<void> openInstallPermissionSettings() async {
    await _channel.invokeMethod<void>('openInstallSettings');
  }

  Future<void> _openInstaller(String path) async {
    await _channel.invokeMethod<void>('installApk', {'path': path});
    phase = AppUpdatePhase.installing;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    if (phase == AppUpdatePhase.needsPermission) {
      unawaited(resumeAfterPermission());
    } else if (phase == AppUpdatePhase.installing) {
      unawaited(_handleInstallerReturn());
    }
  }

  Future<void> _handleInstallerReturn() async {
    try {
      final info = await _channel.invokeMapMethod<String, Object?>(
        'getAppInfo',
      );
      final installed = info?['versionName']?.toString();
      _installing = false;
      if (installed != null && _isNewer(installed, currentVersion)) {
        currentVersion = installed;
        currentBuild = info?['versionCode']?.toString() ?? currentBuild;
        release = null;
        phase = AppUpdatePhase.upToDate;
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove(_cachedReleaseKey);
      } else {
        phase = release == null
            ? AppUpdatePhase.idle
            : AppUpdatePhase.available;
      }
      notifyListeners();
    } catch (_) {
      _installing = false;
      phase = release == null ? AppUpdatePhase.idle : AppUpdatePhase.available;
      notifyListeners();
    }
  }

  static Map? _selectApk(List assets, List<String> abis) {
    final apks = assets.whereType<Map>().where((asset) {
      final name = asset['name']?.toString().toLowerCase() ?? '';
      final url = Uri.tryParse(asset['browser_download_url']?.toString() ?? '');
      return name.endsWith('.apk') && url?.scheme == 'https';
    }).toList();
    for (final abi in abis) {
      for (final asset in apks) {
        final name = asset['name']?.toString().toLowerCase() ?? '';
        if (name.endsWith('-${abi.toLowerCase()}.apk')) return asset;
      }
    }
    return apks.cast<Map?>().firstWhere((asset) {
      final name = asset?['name']?.toString().toLowerCase() ?? '';
      return !RegExp(r'-(armeabi-v7a|arm64-v8a|x86|x86_64)\.apk$')
          .hasMatch(name);
    }, orElse: () => null);
  }

  static String? _parseDigest(String? value) {
    if (value == null || !value.toLowerCase().startsWith('sha256:'))
      return null;
    final digest = value.substring(7).trim();
    return RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(digest) ? digest : null;
  }

  static String? _normalizeRepo(String raw) {
    var value = raw.trim();
    value = value.replaceFirst(RegExp(r'^https?://github\.com/'), '');
    value = value.replaceFirst(RegExp(r'/$'), '');
    value = value.replaceFirst(RegExp(r'\.git/?$'), '');
    if (!RegExp(r'^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$').hasMatch(value))
      return null;
    return value;
  }

  static bool _isNewer(String candidate, String current) {
    final a = _versionParts(candidate);
    final b = _versionParts(current);
    if (a == null || b == null) return candidate != current;
    final count = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < count; i++) {
      final x = i < a.length ? a[i] : 0;
      final y = i < b.length ? b[i] : 0;
      if (x != y) return x > y;
    }
    return false;
  }

  static bool _sameVersion(String first, String second) {
    final a = _versionParts(first);
    final b = _versionParts(second);
    if (a == null || b == null) return first == second;
    final count = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < count; i++) {
      if ((i < a.length ? a[i] : 0) != (i < b.length ? b[i] : 0)) {
        return false;
      }
    }
    return true;
  }

  static List<int>? _versionParts(String input) {
    final match = RegExp(r'\d+(?:\.\d+){1,3}').firstMatch(input);
    if (match == null) return null;
    return match.group(0)!.split('.').map((part) => int.parse(part)).toList();
  }
}

class AppUpdatesSettings extends StatefulWidget {
  const AppUpdatesSettings({super.key});

  @override
  State<AppUpdatesSettings> createState() => _AppUpdatesSettingsState();
}

class _AppUpdatesSettingsState extends State<AppUpdatesSettings> {
  final _service = AppUpdateService.instance;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onUpdateChanged);
    unawaited(_service.loadCurrentVersion());
    _loaded = true;
  }

  void _onUpdateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _service.removeListener(_onUpdateChanged);
    super.dispose();
  }

  Future<void> _check() async {
    await _service.checkNow();
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 720),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .035),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                HarborIcon(HarborIcons.arrow_upward_rounded, color: cyanColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Nexthub $currentVersionLabel',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              service.currentBuild.isEmpty
                  ? 'Current version: ${service.currentVersion}'
                  : 'Current version: ${service.currentVersion} (${service.currentBuild})',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .52),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Check Nexthub for the latest release.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .5),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            _UpdateStatusPanel(service: service),
            const SizedBox(height: 14),
            if (service.phase == AppUpdatePhase.available &&
                service.release != null)
              FilledButton.icon(
                onPressed: _loaded ? service.downloadAndInstall : null,
                icon: const HarborIcon(
                  HarborIcons.download_rounded,
                  color: Colors.black,
                ),
                label: Text('Download ${service.release!.version} and install'),
                style: FilledButton.styleFrom(backgroundColor: cyanColor),
              )
            else if (service.phase == AppUpdatePhase.needsPermission)
              FilledButton.icon(
                onPressed: () =>
                    unawaited(service.openInstallPermissionSettings()),
                icon: const HarborIcon(
                  HarborIcons.settings_rounded,
                  color: Colors.black,
                ),
                label: const Text('Allow Nexthub to install updates'),
                style: FilledButton.styleFrom(backgroundColor: cyanColor),
              )
            else if (service.phase == AppUpdatePhase.error)
              FilledButton.icon(
                onPressed: _loaded ? _check : null,
                icon: const HarborIcon(
                  HarborIcons.refresh_rounded,
                  color: Colors.black,
                ),
                label: const Text('Check again'),
                style: FilledButton.styleFrom(backgroundColor: cyanColor),
              )
            else
              FilledButton.icon(
                onPressed:
                    _loaded &&
                        service.phase != AppUpdatePhase.checking &&
                        service.phase != AppUpdatePhase.downloading &&
                        service.phase != AppUpdatePhase.installing
                    ? _check
                    : null,
                icon: service.phase == AppUpdatePhase.checking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const HarborIcon(
                        HarborIcons.refresh_rounded,
                        color: Colors.black,
                      ),
                label: const Text('Check for updates'),
                style: FilledButton.styleFrom(backgroundColor: cyanColor),
              ),
            const SizedBox(height: 10),
            Text(
              'The APK must be signed with the same signing key as the installed version. Android will ask you to confirm installation.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: .38),
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get currentVersionLabel =>
      serviceVersionLabel(_service.currentVersion, _service.currentBuild);
}

String serviceVersionLabel(String version, String build) =>
    build.isEmpty ? version : '$version · $build';

class _UpdateStatusPanel extends StatelessWidget {
  const _UpdateStatusPanel({required this.service});

  final AppUpdateService service;

  @override
  Widget build(BuildContext context) {
    final phase = service.phase;
    if (phase == AppUpdatePhase.idle) {
      return Text(
        'Press Check for updates to look for a newer Nexthub release.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .5),
          fontSize: 12,
        ),
      );
    }
    if (phase == AppUpdatePhase.downloading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Downloading update · ${(service.progress * 100).round()}%'),
          const SizedBox(height: 7),
          LinearProgressIndicator(value: service.progress),
        ],
      );
    }
    if (phase == AppUpdatePhase.available && service.release != null) {
      return _releaseTile(service.release!);
    }
    final message = switch (phase) {
      AppUpdatePhase.checking => 'Checking GitHub releases…',
      AppUpdatePhase.needsPermission => 'The APK is downloaded. Allow installation in Android settings to continue.',
      AppUpdatePhase.installing =>
        'Android installer opened. Confirm the update there.',
      AppUpdatePhase.upToDate =>
        'You have the latest Nexthub version.',
      AppUpdatePhase.error => service.error ?? 'Could not check for updates.',
      _ => '',
    };
    return Text(
      message,
      style: TextStyle(
        color: phase == AppUpdatePhase.error
            ? Colors.orangeAccent.withValues(alpha: .9)
            : Colors.white.withValues(alpha: .64),
        fontSize: 12,
      ),
    );
  }
}

Widget _releaseTile(AppUpdateRelease release) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      'Version ${release.version} is available',
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
    const SizedBox(height: 4),
    Text(
      '${release.assetName} · ${_formatUpdateSize(release.size)}',
      style: TextStyle(
        color: Colors.white.withValues(alpha: .52),
        fontSize: 11,
      ),
    ),
    if (release.notes.trim().isNotEmpty) ...[
      const SizedBox(height: 9),
      Text(
        release.notes.trim(),
        maxLines: 5,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Colors.white.withValues(alpha: .7),
          fontSize: 12,
          height: 1.35,
        ),
      ),
    ],
  ],
);

/// Opens the GitHub release notes in the same frosted sheet used by the
/// source picker. Phones use the bottom sheet; tablet/TV use its centered
/// wide-screen presentation.
Future<void> showAppUpdateReleaseSheet(
  BuildContext context, {
  required AppUpdateRelease release,
}) async {
  final sheetContext = nestedAppNavKey.currentContext ?? context;
  if (tabletTvLayoutIsActive(sheetContext)) {
    await showDialog<void>(
      context: sheetContext,
      barrierColor: Colors.black54,
      useSafeArea: true,
      builder: (_) => _AppUpdateReleaseSheet(release: release),
    );
    return;
  }
  await showModalBottomSheet<void>(
    context: sheetContext,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _AppUpdateReleaseSheet(release: release, asSheet: true),
  );
}

class _AppUpdateReleaseSheet extends StatelessWidget {
  const _AppUpdateReleaseSheet({required this.release, this.asSheet = false});

  final AppUpdateRelease release;
  final bool asSheet;

  @override
  Widget build(BuildContext context) {
    final service = AppUpdateService.instance;
    final size = MediaQuery.sizeOf(context);
    final bottomClearance = asSheet
        ? harborBottomInset(context) + 8
        : MediaQuery.paddingOf(context).bottom + 16;
    final radius = asSheet ? 28.0 : 24.0;
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.vertical(
          top: asSheet ? Radius.circular(radius) : Radius.zero,
          bottom: asSheet ? Radius.zero : Radius.circular(radius),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 48,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(
          top: asSheet ? Radius.circular(radius) : Radius.circular(radius),
          bottom: asSheet ? Radius.zero : Radius.circular(radius),
        ),
        child: AdaptiveBackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(
              maxHeight: size.height * .88,
              maxWidth: asSheet ? double.infinity : 680,
            ),
            decoration: BoxDecoration(
              color: heldMenuFill.withValues(alpha: .60),
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(radius),
                bottom: asSheet ? Radius.zero : Radius.circular(radius),
              ),
              border: Border.all(color: heldMenuRim, width: .5),
            ),
            padding: EdgeInsets.only(bottom: bottomClearance),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (asSheet)
                  Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 5),
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white30,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: cyanColor.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(
                          child: HarborIcon(
                            HarborIcons.arrow_upward_rounded,
                            color: cyanColor,
                            size: 19,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Nexthub ${release.version}',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Update available · ${release.assetName} · ${_formatUpdateSize(release.size)}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: .54),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: HarborIcon(
                          HarborIcons.close_rounded,
                          color: Colors.white.withValues(alpha: .6),
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  height: .5,
                  color: heldMenuRim.withValues(alpha: .24),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'What’s new',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (release.releasePageUrl.isNotEmpty)
                              ExtLinkText(
                                'View on GitHub',
                                release.releasePageUrl,
                                fontSize: 11,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (release.notes.trim().isEmpty)
                          Text(
                            'No release notes were published for this update.',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .62),
                              fontSize: 13,
                            ),
                          )
                        else
                          _ReleaseNotesMarkdown(source: release.notes.trim()),
                        const SizedBox(height: 20),
                        AnimatedBuilder(
                          animation: service,
                          builder: (context, _) =>
                              _UpdateSheetStatus(service: service),
                        ),
                      ],
                    ),
                  ),
                ),
                Container(
                  height: .5,
                  color: heldMenuRim.withValues(alpha: .24),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: AnimatedBuilder(
                    animation: service,
                    builder: (context, _) {
                      final canStart =
                          service.phase == AppUpdatePhase.available;
                      final downloading =
                          service.phase == AppUpdatePhase.downloading;
                      final needsPermission =
                          service.phase == AppUpdatePhase.needsPermission;
                      final installing =
                          service.phase == AppUpdatePhase.installing;
                      return Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: downloading || installing
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: Text(installing ? 'Installing…' : 'Later'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: canStart
                                  ? service.downloadAndInstall
                                  : needsPermission
                                  ? service.openInstallPermissionSettings
                                  : null,
                              icon: downloading
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.black,
                                      ),
                                    )
                                  : HarborIcon(
                                      needsPermission
                                          ? HarborIcons.settings_rounded
                                          : HarborIcons.download_rounded,
                                      color: Colors.black,
                                      size: 18,
                                    ),
                              label: Text(
                                downloading
                                    ? 'Downloading ${(service.progress * 100).round()}%'
                                    : needsPermission
                                    ? 'Allow installation'
                                    : installing
                                    ? 'Confirm installation'
                                    : 'Update now',
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: cyanColor,
                                foregroundColor: Colors.black,
                                disabledBackgroundColor: cyanColor.withValues(
                                  alpha: .45,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (asSheet) return surface;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: surface,
      ),
    );
  }
}

class _UpdateSheetStatus extends StatelessWidget {
  const _UpdateSheetStatus({required this.service});

  final AppUpdateService service;

  @override
  Widget build(BuildContext context) {
    final phase = service.phase;
    if (phase == AppUpdatePhase.downloading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Downloading update · ${(service.progress * 100).round()}%'),
          const SizedBox(height: 8),
          LinearProgressIndicator(value: service.progress),
        ],
      );
    }
    if (phase == AppUpdatePhase.needsPermission) {
      return Text(
        'The update is downloaded. Allow Nexthub to install apps, then return here to continue.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .7),
          fontSize: 12,
          height: 1.4,
        ),
      );
    }
    if (phase == AppUpdatePhase.installing) {
      return Text(
        'Android’s installer is open. Confirm the update there.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .7),
          fontSize: 12,
          height: 1.4,
        ),
      );
    }
    if (phase == AppUpdatePhase.error) {
      return Text(
        service.error ?? 'The update could not be installed.',
        style: TextStyle(
          color: Colors.orangeAccent.withValues(alpha: .95),
          fontSize: 12,
          height: 1.4,
        ),
      );
    }
    return Text(
      'Current version: ${service.currentVersion}',
      style: TextStyle(
        color: Colors.white.withValues(alpha: .48),
        fontSize: 11,
      ),
    );
  }
}

class _ReleaseNotesMarkdown extends StatelessWidget {
  const _ReleaseNotesMarkdown({required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final blocks = <Widget>[];
    var inCodeBlock = false;
    final codeLines = <String>[];
    for (final rawLine in source.replaceAll('\r\n', '\n').split('\n')) {
      final line = rawLine.trimRight();
      if (line.trimLeft().startsWith('```')) {
        if (inCodeBlock) {
          blocks.add(_codeBlock(codeLines.join('\n')));
          codeLines.clear();
        }
        inCodeBlock = !inCodeBlock;
        continue;
      }
      if (inCodeBlock) {
        codeLines.add(line);
        continue;
      }
      final content = line.trimLeft();
      if (content.isEmpty) {
        if (blocks.isNotEmpty && blocks.last is! SizedBox) {
          blocks.add(const SizedBox(height: 7));
        }
        continue;
      }
      if (RegExp(r'^[-*_]{3,}$').hasMatch(content)) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Container(
              height: .5,
              color: heldMenuRim.withValues(alpha: .24),
            ),
          ),
        );
        continue;
      }
      final heading = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(content);
      if (heading != null) {
        final level = heading.group(1)!.length;
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: _inlineMarkdown(
              heading.group(2)!,
              style: TextStyle(
                fontSize: level <= 2 ? 15 : 13,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.35,
              ),
            ),
          ),
        );
        continue;
      }
      final listItem = RegExp(r'^(?:[-*+]\s+|\d+[.)]\s+)(.*)$')
          .firstMatch(content);
      if (listItem != null) {
        blocks.add(
          Padding(
            padding: const EdgeInsets.only(left: 3, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 8),
                  child: Text(
                    '•',
                    style: TextStyle(color: appPaletteNotifier.value.accent),
                  ),
                ),
                Expanded(
                  child: _inlineMarkdown(listItem.group(1)!, style: _bodyStyle),
                ),
              ],
            ),
          ),
        );
        continue;
      }
      if (content.startsWith('>')) {
        blocks.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  color: appPaletteNotifier.value.accent.withValues(alpha: .7),
                  width: 2,
                ),
              ),
            ),
            child: _inlineMarkdown(
              content.substring(1).trimLeft(),
              style: _bodyStyle.copyWith(fontStyle: FontStyle.italic),
            ),
          ),
        );
        continue;
      }
      blocks.add(_inlineMarkdown(content, style: _bodyStyle));
    }
    if (codeLines.isNotEmpty) blocks.add(_codeBlock(codeLines.join('\n')));
    while (blocks.isNotEmpty && blocks.last is SizedBox) {
      blocks.removeLast();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: blocks,
    );
  }

  TextStyle get _bodyStyle => TextStyle(
    color: Colors.white.withValues(alpha: .76),
    fontSize: 13,
    height: 1.45,
  );

  Widget _codeBlock(String source) => Container(
    margin: const EdgeInsets.symmetric(vertical: 5),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: .2),
      borderRadius: BorderRadius.circular(10),
    ),
    child: SelectableText(
      source,
      style: TextStyle(
        color: Colors.white.withValues(alpha: .75),
        fontSize: 11,
        height: 1.4,
        fontFamily: 'monospace',
      ),
    ),
  );

  Widget _inlineMarkdown(String source, {required TextStyle style}) {
    final spans = <InlineSpan>[];
    final pattern = RegExp(
      r'(\*\*.+?\*\*|__.+?__|`[^`]+`|\*[^*]+\*|_[^_]+_|!?\[[^\]]+\]\([^)]+\))',
    );
    var cursor = 0;
    for (final match in pattern.allMatches(source)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: source.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      if (token.startsWith('**') || token.startsWith('__')) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );
      } else if (token.startsWith('`')) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: TextStyle(
              fontFamily: 'monospace',
              color: appPaletteNotifier.value.accent,
            ),
          ),
        );
      } else if (token.startsWith('[') || token.startsWith('![')) {
        final label = RegExp(r'^!?\[([^\]]+)\]').firstMatch(token)?.group(1);
        spans.add(
          TextSpan(
            text: label ?? token,
            style: TextStyle(
              color: appPaletteNotifier.value.accent,
              decoration: TextDecoration.underline,
            ),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < source.length)
      spans.add(TextSpan(text: source.substring(cursor)));
    return SelectableText.rich(TextSpan(style: style, children: spans));
  }
}

String _formatUpdateSize(int bytes) {
  if (bytes <= 0) return 'size unknown';
  if (bytes >= 1024 * 1024)
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

/// Harbor/Pierr-style release card on the home feed; only appears when a newer
/// APK is available or an update is being downloaded/installed.
class AppUpdateHomeCard extends StatelessWidget {
  const AppUpdateHomeCard({super.key});

  @override
  Widget build(BuildContext context) {
    final service = AppUpdateService.instance;
    return AnimatedBuilder(
      animation: service,
      builder: (context, _) {
        final release = service.release;
        if (release == null || !service.shouldShowHomeCard)
          return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: cyanColor.withValues(alpha: .09),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: cyanColor.withValues(alpha: .26)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    HarborIcon(
                      HarborIcons.arrow_upward_rounded,
                      color: cyanColor,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        service.phase == AppUpdatePhase.downloading
                            ? 'Downloading Nexthub ${release.version}'
                            : service.phase == AppUpdatePhase.installing
                            ? 'Confirm Nexthub update'
                            : 'Nexthub ${release.version} is ready',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (service.phase == AppUpdatePhase.available)
                      TextButton(
                        onPressed: () => showAppUpdateReleaseSheet(
                          context,
                          release: release,
                        ),
                        child: const Text('DETAILS'),
                      ),
                  ],
                ),
                if (service.phase == AppUpdatePhase.downloading) ...[
                  const SizedBox(height: 9),
                  LinearProgressIndicator(value: service.progress),
                  const SizedBox(height: 4),
                  Text('${(service.progress * 100).round()}%'),
                ] else if (service.phase == AppUpdatePhase.available &&
                    release.notes.trim().isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    release.notes.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .62),
                      fontSize: 11.5,
                    ),
                  ),
                ] else if (service.phase == AppUpdatePhase.needsPermission) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: service.openInstallPermissionSettings,
                    child: const Text('CONTINUE INSTALLATION'),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
