part of 'addons.dart';

/// App-styled floating toast: dark pill with a violet accent chip, matching
/// the Harbor-style UI instead of the default full-width SnackBar.
void showAppToast(
  BuildContext context,
  String message, {
  bool error = false,
  String? actionLabel,
  VoidCallback? onAction,
}) {
  // A new toast replaces the current one instantly (no queueing behind the
  // old message), so rapid taps always reflect the latest action.
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: (error ? pinkColor : violetColor).withValues(alpha: .16),
              shape: BoxShape.circle,
            ),
            child: HarborIcon(
              error
                  ? HarborIcons.error_outline_rounded
                  : HarborIcons.check_rounded,
              size: 14,
              color: error ? pinkColor : violetColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
                onAction();
              },
              child: Text(
                actionLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: cyanColor,
                ),
              ),
            ),
          ],
        ],
      ),
      behavior: SnackBarBehavior.floating,
      backgroundColor: surfaceColor,
      elevation: 10,
      duration: const Duration(seconds: 7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: .08)),
      ),
      margin: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.paddingOf(context).bottom + 90,
      ),
    ),
  );
}

class EmbyServerConfig {
  const EmbyServerConfig({
    required this.name,
    required this.url,
    this.username = '',
    this.userId = '',
    this.serverId = '',
    this.accessToken = '',
    // Harbor MediaServerConnection: fan this playback out to this server?
    this.writeProgress = true,
    this.fanOut = true,
    this.preferredQuality = 'original',
  });
  final String name;
  final String url;
  final String username;
  final String userId;
  final String serverId;
  final String accessToken;

  /// Harbor MediaServerConnection flags for progress fan-out.
  final bool writeProgress;
  final bool fanOut;

  /// Harbor preferredQuality: 'original' or a MEDIA_SERVER_QUALITIES id.
  final String preferredQuality;

  bool get isConnected => userId.isNotEmpty && accessToken.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'name': name,
    'url': url,
    'username': username,
    'userId': userId,
    'serverId': serverId,
    'accessToken': accessToken,
    'writeProgress': writeProgress,
    'fanOut': fanOut,
    'preferredQuality': preferredQuality,
  };
  factory EmbyServerConfig.fromJson(Map<String, dynamic> json) =>
      EmbyServerConfig(
        name: json['name'] as String? ?? 'Emby server',
        url: json['url'] as String? ?? '',
        username: json['username'] as String? ?? '',
        userId: json['userId'] as String? ?? '',
        serverId: json['serverId'] as String? ?? '',
        accessToken: json['accessToken'] as String? ?? '',
        writeProgress: json['writeProgress'] as bool? ?? true,
        fanOut: json['fanOut'] as bool? ?? true,
        preferredQuality: json['preferredQuality'] as String? ?? 'original',
      );
}

class MediaSourceSettings {
  static final MediaSourceSettings _instance = MediaSourceSettings._();
  factory MediaSourceSettings() => _instance;
  MediaSourceSettings._();

  static const defaultStremioAddons = <String>[
    'https://torrentio.strem.fun/manifest.json',
    'https://opensubtitles-v3.strem.io/manifest.json',
  ];

  final List<EmbyServerConfig> servers = [];
  final List<String> stremioAddons = [];
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    servers
      ..clear()
      ..addAll(
        (prefs.getStringList('local_emby_servers') ?? []).map(
          (value) => EmbyServerConfig.fromJson(
            json.decode(value) as Map<String, dynamic>,
          ),
        ),
      );
    final savedAddons = prefs.getStringList('stremio_addon_urls');
    final shouldSeedDefaults =
        !(prefs.getBool('stremio_addon_defaults_seeded') ?? false);
    final initialAddons = List<String>.from(savedAddons ?? const <String>[]);
    if (shouldSeedDefaults) {
      for (final addon in defaultStremioAddons) {
        if (!initialAddons.contains(addon)) initialAddons.add(addon);
      }
    }
    stremioAddons
      ..clear()
      ..addAll(initialAddons);
    if (shouldSeedDefaults) {
      await prefs.setBool('stremio_addon_defaults_seeded', true);
      await prefs.setStringList('stremio_addon_urls', stremioAddons);
    }
    _loaded = true;
  }

  Future<void> saveServers() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'local_emby_servers',
      servers.map((server) => json.encode(server.toJson())).toList(),
    );
  }

  Future<void> saveAddons() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('stremio_addon_urls', stremioAddons);
  }
}

class ProfileSourcesPage extends StatelessWidget {
  const ProfileSourcesPage({super.key});

  @override
  Widget build(BuildContext context) => const HarborSettingsPage();
}

class TorrentCacheCard extends StatefulWidget {
  const TorrentCacheCard();

  @override
  State<TorrentCacheCard> createState() => _TorrentCacheCardState();
}

class _TorrentCacheCardState extends State<TorrentCacheCard> {
  int _cacheBytes = 0;
  bool _loading = true;
  bool _clearing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshCacheSize());
  }

  Future<void> _refreshCacheSize() async {
    if (!Platform.isAndroid) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final bytes = await torrentServerChannel.invokeMethod<int>(
        'getTorrentCacheSize',
      );
      if (!mounted) return;
      setState(() {
        _cacheBytes = bytes ?? 0;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _clearCache() async {
    if (_clearing || _cacheBytes == 0 || !Platform.isAndroid) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surfaceColor,
        title: const Text('Clear torrent cache?'),
        content: Text(
          'Remove ${_formatSize(_cacheBytes)} of cached torrent data from this device? Active torrent playback will stop. Your local library and saved add-ons will stay as they are.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: violetColor),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear cache'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _clearing = true;
      _error = null;
    });
    try {
      final clearedBytes = await torrentServerChannel.invokeMethod<int>(
        'clearTorrentCache',
      );
      if (!mounted) return;
      final sizeToReport = clearedBytes ?? _cacheBytes;
      setState(() => _cacheBytes = 0);
      showAppToast(
        context,
        'Cleared ${_formatSize(sizeToReport)} of torrent cache.',
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
      showAppToast(
        context,
        'Could not clear torrent cache: $error',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _clearing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .045),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .08)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              height: 44,
              width: 44,
              decoration: BoxDecoration(
                color: violetColor.withValues(alpha: .13),
                borderRadius: BorderRadius.circular(14),
              ),
              child: HarborIcon(
                HarborIcons.storage_rounded,
                color: violetColor,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Torrent cache',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _loading
                        ? 'Checking device storage…'
                        : Platform.isAndroid
                        ? '${_formatSize(_cacheBytes)} stored on this device'
                        : 'Available on Android devices',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                ],
              ),
            ),
            if (_loading || _clearing)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: violetColor,
                ),
              )
            else
              IconButton(
                tooltip: 'Refresh cache size',
                onPressed: _refreshCacheSize,
                icon: const HarborIcon(
                  HarborIcons.refresh_rounded,
                  color: Colors.white60,
                ),
              ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 11),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed:
                _loading || _clearing || _cacheBytes == 0 || !Platform.isAndroid
                ? null
                : _clearCache,
            icon: const HarborIcon(HarborIcons.delete_sweep_outlined),
            label: const Text('Clear torrent cache'),
          ),
        ),
      ],
    ),
  );
}

Future<void> openEmbyLibraryEntry(
  BuildContext context, {
  NavigatorState? navigator,
}) async {
  final connected = MediaSourceSettings().servers
      .where((server) => server.isConnected)
      .toList(growable: false);
  final Widget page = connected.length == 1
      ? EmbyLibraryPage(server: connected.single)
      : LocalServerPage(
          selectServer: connected.length > 1,
          returnToLibrary: true,
        );
  await (navigator ?? Navigator.of(context)).push(createSmoothRoute(page));
}

class LocalServerPage extends StatefulWidget {
  const LocalServerPage({
    super.key,
    this.selectServer = false,
    // Harbor's post-connect destination: land in the library's Media servers
    // tab instead of the old EmbyLibraryPage.
    this.returnToLibrary = false,
  });
  final bool selectServer;
  final bool returnToLibrary;

  @override
  State<LocalServerPage> createState() => _LocalServerPageState();
}

class _LocalServerPageState extends State<LocalServerPage> {
  final Set<String> _syncingKeys = {};
  final Map<String, int> _syncedAt = {};

  String keyOf(EmbyServerConfig server) => MediaServerHealthStore.keyOf(server);

  @override
  void initState() {
    super.initState();
    _loadSyncedAt();
  }

  Future<void> _loadSyncedAt() async {
    final all = MediaSourceSettings().servers;
    final map = <String, int>{};
    for (final server in all) {
      map[keyOf(server)] = await embyIndexSyncedAt(keyOf(server));
    }
    if (!mounted) return;
    setState(() => _syncedAt.addAll(map));
  }

  Future<void> _addServer() async {
    await Navigator.of(context).push(
      createSmoothRoute(
        EmbyServerFormPage(returnToLibrary: widget.returnToLibrary),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Harbor's Edit action: opens the connection editor, never the old
  /// server UI page.
  Future<void> _editServer(EmbyServerConfig server) async {
    await Navigator.of(context).push(
      createSmoothRoute(
        EmbyServerFormPage(
          initialServer: server,
          returnToLibrary: widget.returnToLibrary,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  /// Picker mode only: choosing a server opens its library.
  Future<void> _openServer(EmbyServerConfig server) async {
    if (!server.isConnected) return;
    await Navigator.of(context)
        .push(createSmoothRoute(EmbyLibraryPage(server: server)));
    if (mounted) setState(() {});
  }

  Future<void> _syncNow(EmbyServerConfig server) async {
    setState(() => _syncingKeys.add(keyOf(server)));
    try {
      final count = await synchronizeEmbyServer(server);
      if (mounted) {
        setState(() {
          _syncedAt[keyOf(server)] = DateTime.now().millisecondsSinceEpoch;
        });
        showAppToast(context, 'Synced $count titles.');
      }
    } catch (error) {
      MediaServerHealthStore().markInactive(keyOf(server));
      if (mounted) {
        showAppToast(context, 'Sync failed: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _syncingKeys.remove(keyOf(server)));
    }
  }

  Future<void> _removeServer(EmbyServerConfig server) async {
    // Harbor's HomeServerRemoveDialog, at its copy.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: .08)),
        ),
        contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: Text(
          'Remove ${server.name}?',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Its indexed titles leave the library on this device. Playback '
          'history and progress on the server itself are untouched.',
          style: TextStyle(
            fontSize: 13,
            color: Colors.white.withValues(alpha: .70),
            height: 1.45,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(foregroundColor: Colors.redAccent),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await removeEmbyIndexConnection(keyOf(server));
    MediaSourceSettings().servers.removeWhere(
      (entry) => keyOf(entry) == keyOf(server),
    );
    await MediaSourceSettings().saveServers();
    if (mounted) setState(() {});
  }

  Future<void> _toggleEnabled(EmbyServerConfig server) async {
    final settings = MediaSourceSettings();
    final index = settings.servers.indexOf(server);
    if (index < 0) return;
    // Harbor's Disable/Enable: a disabled server reads as Not active and
    // stops probing and fan-out.
    settings.servers[index] = EmbyServerConfig(
      name: server.name,
      url: server.url,
      username: server.username,
      userId: server.isConnected ? server.userId : '',
      serverId: server.serverId,
      accessToken: server.isConnected ? server.accessToken : '',
      writeProgress: server.writeProgress,
      fanOut: server.fanOut,
      preferredQuality: server.preferredQuality,
    );
    await settings.saveServers();
    MediaServerHealthStore().probeAll();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final allServers = MediaSourceSettings().servers;
    final servers = widget.selectServer
        ? allServers.where((server) => server.isConnected).toList()
        : allServers;
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: Text(widget.selectServer ? 'Choose a server' : 'Home servers'),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        actions: [
          IconButton(
            tooltip: 'Add server',
            onPressed: _addServer,
            icon: const HarborIcon(HarborIcons.add_rounded),
          ),
        ],
      ),
      body: servers.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HarborIcon(
                      HarborIcons.dns_rounded,
                      size: 46,
                      color: pinkColor,
                    ),
                    const SizedBox(height: 12),
                    const Text('No Emby servers added yet.'),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _addServer,
                      icon: const HarborIcon(HarborIcons.add_rounded),
                      label: const Text('Add Emby server'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: tabletTvContentPadding(
                context,
                EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  tabletTvLayoutIsActive(context) ? 200 : 128,
                ),
                wideBottom: 24,
              ),
              itemCount: servers.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final server = servers[index];
                final health = MediaServerHealthStore().statusOf(server);
                final statusLabel = health == MediaServerHealthStatus.active
                    ? 'Active'
                    : health == MediaServerHealthStatus.inactive
                    ? 'Not active'
                    : 'Checking…';
                final statusColor = health == MediaServerHealthStatus.active
                    ? const Color(0xFF4ADE80)
                    : health == MediaServerHealthStatus.checking
                    ? Colors.white38
                    : Colors.white24;
                final connected = server.isConnected;
                final syncing = _syncingKeys.contains(keyOf(server));
                final syncedAt = _syncedAt[keyOf(server)] ?? 0;
                final syncedLabel = syncedAt <= 0
                    ? 'Never synced'
                    : 'Last synced ' +
                          _relativeTimeLabel(
                            DateTime.fromMillisecondsSinceEpoch(syncedAt),
                          );
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .04),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .08),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          HarborIcon(
                            HarborIcons.dns_rounded,
                            size: 18,
                            color: pinkColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              server.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          // Harbor's status dot + label.
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: .70),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        server.url,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: .50),
                        ),
                      ),
                      Text(
                        connected
                            ? 'Connected as ' + server.username
                            : 'Sign in to connect',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: .45),
                        ),
                      ),
                      Text(
                        syncedLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white.withValues(alpha: .35),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (widget.selectServer)
                        // Picker mode: tapping chooses this server.
                        Row(
                          children: [
                            Expanded(
                              child: BouncyButton(
                                scaleFactor: .97,
                                onTap: () {
                                  if (connected) _openServer(server);
                                },
                                child: Container(
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: connected
                                        ? cyanColor
                                        : Colors.white.withValues(alpha: .08),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    connected ? 'Use server' : 'Offline',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: connected
                                          ? Colors.black
                                          : Colors.white54,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        // Harbor's action set: Sync now / Edit / Disable /
                        // Remove.
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _ServerPanelButton(
                              label: syncing ? 'Syncing…' : 'Sync now',
                              icon: syncing
                                  ? HarborIcons.hourglass_top_rounded
                                  : HarborIcons.refresh_rounded,
                              busy: syncing,
                              enabled: connected && !syncing,
                              onTap: () => _syncNow(server),
                            ),
                            _ServerPanelButton(
                              label: 'Edit',
                              icon: HarborIcons.edit_outlined,
                              onTap: () => _editServer(server),
                            ),
                            _ServerPanelButton(
                              label: connected ? 'Disable' : 'Enable',
                              icon: connected
                                  ? HarborIcons.pause_circle_outline_rounded
                                  : HarborIcons.play_circle_outline_rounded,
                              onTap: () => _toggleEnabled(server),
                            ),
                            _ServerPanelButton(
                              label: 'Remove',
                              icon: HarborIcons.delete_outline_rounded,
                              danger: true,
                              onTap: () => _removeServer(server),
                            ),
                          ],
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Harbor's lastSyncedAt "5 minutes ago" style label.
String _relativeTimeLabel(DateTime time) {
  final diff = DateTime.now().difference(time);
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) {
    return diff.inMinutes == 1
        ? '1 minute ago'
        : '${diff.inMinutes} minutes ago';
  }
  if (diff.inHours < 24) {
    return diff.inHours == 1 ? '1 hour ago' : '${diff.inHours} hours ago';
  }
  final days = diff.inDays;
  if (days == 1) return 'yesterday';
  if (days < 30) return '$days days ago';
  return '${time.month}/${time.day}/${time.year}';
}

// Harbor MEDIA_SERVER_QUALITIES, at its ids, labels and caps.
const List<({String id, String label})> mediaServerQualities = [
  (id: 'original', label: 'Original'),
  (id: '4k-40', label: '4K · 40 Mbps'),
  (id: '1080p-20', label: '1080p · 20 Mbps'),
  (id: '1080p-12', label: '1080p · 12 Mbps'),
  (id: '720p-4', label: '720p · 4 Mbps'),
  (id: '480p-2', label: '480p · 2 Mbps'),
  (id: '360p-0.7', label: '360p · 0.7 Mbps'),
];

Widget _qualityDropdown(
  BuildContext context, {
  required String value,
  required ValueChanged<String?> onChanged,
}) {
  return Builder(
    builder: (pillContext) => BouncyButton(
      scaleFactor: .97,
      onTap: () {
        unawaited(
          showHeldContextMenu<String>(
            pillContext,
            belowAnchor: true,
            items: [
              for (final quality in mediaServerQualities)
                SpringMenuItem(
                  quality.id,
                  quality.label,
                  quality.id == value
                      ? HarborIcons.check_rounded
                      : HarborIcons.high_quality_outlined,
                  accent: quality.id == value,
                ),
            ],
          ).then((selected) {
            if (selected != null) onChanged(selected);
          }),
        );
      },
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          children: [
            HarborIcon(
              HarborIcons.high_quality_rounded,
              size: 18,
              color: violetColor,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                mediaServerQualities
                    .firstWhere(
                      (q) => q.id == value,
                      orElse: () => mediaServerQualities.first,
                    )
                    .label,
                style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
            ),
            HarborIcon(
              HarborIcons.keyboard_arrow_down_rounded,
              size: 16,
              color: Colors.white.withValues(alpha: .5),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ServerPanelButton extends StatelessWidget {
  const _ServerPanelButton({
    required this.label,
    required this.icon,
    required this.onTap,
    this.danger = false,
    this.busy = false,
    this.enabled = true,
  });

  final String label;
  final String icon;
  final VoidCallback onTap;
  final bool danger;
  final bool busy;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? Colors.redAccent.withValues(alpha: enabled ? .9 : .35)
        : Colors.white.withValues(alpha: enabled ? .85 : .35);
    return BouncyButton(
      scaleFactor: .95,
      onTap: enabled || busy ? onTap : () {},
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: enabled ? .06 : .02),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: Colors.white.withValues(alpha: enabled ? .12 : .05),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              HarborIcon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EmbyServerFormPage extends StatefulWidget {
  const EmbyServerFormPage({
    super.key,
    this.initialServer,
    this.returnToLibrary = false,
  });
  final EmbyServerConfig? initialServer;

  /// Harbor's post-connect destination: land in the library's Media servers
  /// tab instead of the old EmbyLibraryPage.
  final bool returnToLibrary;
  @override
  State<EmbyServerFormPage> createState() => _EmbyServerFormPageState();
}

class _EmbyServerFormPageState extends State<EmbyServerFormPage> {
  final _name = TextEditingController(text: 'Emby');
  final _url = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _connecting = false;
  // Big Picture: the fields never open the system IME (a TV remote cannot
  // drive it) — OK on a field opens Harbor's keyboard sheet against that
  // field's controller instead.
  // Harbor's ConnectionEditor inline error note.
  String _error = '';
  // Harbor's per-connection settings, editable in the editor.
  bool _writeProgress = true;
  bool _fanOut = true;
  String _preferredQuality = 'original';

  @override
  void initState() {
    super.initState();
    final server = widget.initialServer;
    if (server != null) {
      _name.text = server.name;
      _url.text = server.url;
      _username.text = server.username;
      _writeProgress = server.writeProgress;
      _fanOut = server.fanOut;
      _preferredQuality = server.preferredQuality;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _connectServer() async {
    var url = _url.text.trim().replaceAll(RegExp(r'/+$'), '');
    if (url.isEmpty) return;
    if (!url.startsWith(RegExp(r'https?://'))) url = 'http://$url';
    final name = _name.text.trim().isEmpty ? 'Emby' : _name.text.trim();
    final username = _username.text.trim();
    if (username.isEmpty) {
      showAppToast(context, 'Enter your Emby username.', error: true);
      return;
    }
    setState(() {
      _connecting = true;
      _error = '';
    });
    try {
      // Harbor's discovery: try the typed address across its candidate
      // origins (scheme + default port) so a moved server is re-found.
      EmbyServerConfig connected;
      final existing = widget.initialServer;
      if (existing != null && _password.text.isEmpty) {
        // Re-saving without new credentials: find where the server now
        // answers and keep the stored token.
        final origin = await discoverExistingEmbyOrigin(existing, url);
        connected = EmbyServerConfig(
          name: name,
          url: origin,
          username: existing.username,
          userId: existing.userId,
          serverId: existing.serverId,
          accessToken: existing.accessToken,
          writeProgress: _writeProgress,
          fanOut: _fanOut,
          preferredQuality: _preferredQuality,
        );
      } else {
        final authenticated = await discoverAndAuthenticateEmby(
          address: url,
          username: username,
          password: _password.text,
          name: name,
        );
        connected = EmbyServerConfig(
          name: authenticated.name,
          url: authenticated.url,
          username: authenticated.username,
          userId: authenticated.userId,
          serverId: authenticated.serverId,
          accessToken: authenticated.accessToken,
          writeProgress: _writeProgress,
          fanOut: _fanOut,
          preferredQuality: _preferredQuality,
        );
      }
      final settings = MediaSourceSettings();
      settings.servers.removeWhere(
        (server) =>
            server.url == url ||
            (existing != null &&
                (server.serverId == existing.serverId ||
                    server.url == existing.url)),
      );
      settings.servers.add(connected);
      await settings.saveServers();
      // Harbor's "Save and sync"/"Connect and sync": index the server's
      // library right after it connects so the picker can match titles.
      unawaited(ensureEmbyIndexFresh(only: connected, maxAge: Duration.zero));
      if (!mounted) return;
      _password.clear();
      showAppToast(context, 'Connected to ${connected.name}.');
      if (widget.returnToLibrary) {
        // Harbor: the fresh server lands in the library's Media servers tab.
        libraryTabRequestNotifier.value = 'media-servers';
        Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
      await Navigator.of(
        context,
      ).pushReplacement(createSmoothRoute(EmbyLibraryPage(server: connected)));
    } catch (error) {
      if (!mounted) return;
      // Harbor shows the failure inline under the fields.
      setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Harbor's ConnectionEditor: "Connect home server" / "Edit home server",
    // with Cancel + Connect and sync / Save and sync actions, and only the
    // address + display name shown when editing.
    final existing = widget.initialServer != null;
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        title: Text(existing ? 'Edit home server' : 'Connect home server'),
        actions: [
          TextButton(
            onPressed: _connecting ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton.icon(
              onPressed: _connecting || _url.text.trim().isEmpty
                  ? null
                  : _connectServer,
              icon: _connecting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const HarborIcon(HarborIcons.login_rounded, size: 16),
              label: Text(
                _connecting
                    ? 'Connecting…'
                    : existing
                    ? 'Save and sync'
                    : 'Connect and sync',
              ),
              style: FilledButton.styleFrom(backgroundColor: pinkColor),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          ListView(
          padding: tabletTvContentPadding(
            context,
            EdgeInsets.fromLTRB(
              18,
              9,
              18,
              tabletTvLayoutIsActive(context) ? 200 : 128,
            ),
            wideBottom: 18,
          ),
          children: [
            Text(
              // Harbor's ConnectionEditor sub-copy.
              "Harbor tries HTTP, HTTPS, reverse proxies, and the provider's "
              'default port. Credentials are stored separately.',
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: Colors.white.withValues(alpha: .45),
              ),
            ),
            const SizedBox(height: 14),
            sourceField(
              _url,
              'Server address',
              HarborIcons.link_rounded,
              keyboardType: TextInputType.url,
              hint: 'emby.local:8096',onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            sourceField(
              _name,
              'Display name',
              HarborIcons.label_outline_rounded,
              hint: 'Emby',
            ),
            if (!existing) ...[
              const SizedBox(height: 12),
              sourceField(
                _username,
                'Username',
                HarborIcons.person_outline_rounded,
                hint: 'Server username',
              ),
              const SizedBox(height: 12),
              BpTypedField(
                controller: _password,
                obscureText: true,
                enabled: !_connecting,
                decoration: InputDecoration(
                  labelText: 'Password',
                  hintText: 'Server password',
                  prefixIcon: HarborIcon(
                    HarborIcons.lock_outline_rounded,
                    color: violetColor,
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: .045),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (existing) ...[
              // Harbor's per-connection settings, editable alongside.
              _serverFlagToggle(
                label: 'Sync playback progress',
                value: _writeProgress,
                onChanged: (value) => setState(() => _writeProgress = value),
              ),
              const SizedBox(height: 8),
              _serverFlagToggle(
                label: 'Include in source picker',
                value: _fanOut,
                onChanged: (value) => setState(() => _fanOut = value),
              ),
              const SizedBox(height: 8),
              _qualityDropdown(
                context,
                value: _preferredQuality,
                onChanged: (value) {
                  if (value != null) setState(() => _preferredQuality = value);
                },
              ),
              const SizedBox(height: 14),
            ],
            if (_error.isNotEmpty) ...[
              // Harbor's RowNote inline error under the fields.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error,
                  style: const TextStyle(fontSize: 12, color: Colors.redAccent),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Your credentials stay on this device. Removing a server never '
              'touches playback history on the server itself.',
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                color: Colors.white.withValues(alpha: .38),
              ),
          ),
          ],
          ),
        ],
      ),
    );
  }
}

class StremioAddonsPage extends StatefulWidget {
  const StremioAddonsPage({super.key});
  @override
  State<StremioAddonsPage> createState() => _StremioAddonsPageState();
}

class _StremioAddonsPageState extends State<StremioAddonsPage> {
  final _url = TextEditingController();
  bool _addingAddon = false;
  bool _syncingAccount = false;
  bool _pushingAccount = false;

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  /// Harbor synced-addons-card: pull the account's addon collection into the
  /// app, so the real Stremio setup shows up here too.
  Future<void> _pullFromAccount() async {
    if (_syncingAccount) return;
    setState(() => _syncingAccount = true);
    try {
      final addons = await StremioAccountService.instance.userAddons();
      var added = 0;
      final list = MediaSourceSettings().stremioAddons;
      for (final addon in addons) {
        final transportUrl = addon['transportUrl']?.toString();
        if (transportUrl == null || transportUrl.isEmpty) continue;
        if (list.contains(transportUrl)) continue;
        // The manifest must actually load before it joins the list.
        try {
          await StremioAddonClient.loadManifest(transportUrl);
        } catch (_) {
          continue;
        }
        list.add(transportUrl);
        added++;
      }
      await MediaSourceSettings().saveAddons();
      if (mounted) {
        setState(() {});
        showAppToast(
          context,
          addons.isEmpty
              ? 'No Stremio account add-ons found.'
              : 'Pulled $added add-on${added == 1 ? '' : 's'} from Stremio.',
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Sync failed. $error', error: true);
      }
    }
    if (mounted) setState(() => _syncingAccount = false);
  }

  /// Harbor move-to-account: push the app's add-ons into the account's
  /// collection, merging with what is already there.
  Future<void> _pushToAccount() async {
    if (_pushingAccount) return;
    setState(() => _pushingAccount = true);
    try {
      final existing = await StremioAccountService.instance.userAddons();
      final merged = [...existing];
      final known = {
        for (final a in existing)
          if (a['transportUrl'] != null) a['transportUrl'].toString(),
      };
      final manifestNodes = <Map<String, dynamic>>{};
      for (final url in MediaSourceSettings().stremioAddons) {
        if (known.contains(url)) continue;
        final manifest = await StremioAddonClient.loadManifest(url);
        final node = StremioAddonClient.lastRawManifest;
        manifestNodes.add({
          'transportUrl': url,
          'transportName': manifest.name,
          'manifest': node,
          'flags': {'official': false, 'protected': false},
        });
      }
      if (manifestNodes.isEmpty) {
        if (mounted)
          showAppToast(context, 'Everything is already on the account.');
        return;
      }
      merged.addAll(manifestNodes);
      final ok = await StremioAccountService.instance.setUserAddons(merged);
      if (mounted) {
        showAppToast(
          context,
          ok
              ? 'Pushed ${manifestNodes.length} add-on${manifestNodes.length == 1 ? '' : 's'} to Stremio.'
              : 'Stremio refused the write.',
          error: !ok,
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Push failed. $error', error: true);
      }
    }
    if (mounted) setState(() => _pushingAccount = false);
  }

  Future<void> _addAddon() async {
    final url = _url.text.trim();
    if (_addingAddon) return;
    setState(() => _addingAddon = true);
    try {
      final manifest = await StremioAddonClient.loadManifest(url);
      final manifestUrl = manifest.manifestUrl.toString();
      final addons = MediaSourceSettings().stremioAddons;
      if (!addons.contains(manifestUrl)) addons.add(manifestUrl);
      await MediaSourceSettings().saveAddons();
      if (!mounted) return;
      _url.clear();
      setState(() {});
      showAppToast(context, '${manifest.name} added');
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, 'Could not add this add-on: $error', error: true);
    } finally {
      if (mounted) setState(() => _addingAddon = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: backgroundColor,
    appBar: AppBar(
      title: const Text('Stremio add-ons'),
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
    ),
    body: ListView(
      padding: tabletTvContentPadding(
        context,
        EdgeInsets.fromLTRB(
          18,
          18,
          18,
          tabletTvLayoutIsActive(context) ? 200 : 18,
        ),
        wideBottom: 18,
      ),
      children: [
        ValueListenableBuilder<bool>(
          valueListenable: directSourcesEnabledNotifier,
          builder: (context, enabled, _) => _sourceSwitchRow(
            title: 'Direct stream servers',
            subtitle: 'No-torrent servers (7movies style) that resolve a plain HLS/MP4 stream per title. They run after add-on rows load.',
            value: enabled,
            onChanged: (value) => unawaited(setDirectSourcesEnabled(value)),
          ),
        ),
        const SizedBox(height: 14),
        sourceField(
          _url,
          'Paste add-on URL or manifest URL',
          HarborIcons.link_rounded,
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _addingAddon ? null : _addAddon,
          icon: _addingAddon
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const HarborIcon(HarborIcons.add_rounded),
          label: Text(_addingAddon ? 'Checking add-on…' : 'Add add-on'),
          style: FilledButton.styleFrom(backgroundColor: violetColor),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _syncingAccount ? null : _pullFromAccount,
                icon: _syncingAccount
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const HarborIcon(HarborIcons.swap_horiz_rounded),
                label: Text(_syncingAccount ? 'Pulling…' : 'Pull from Stremio'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: .08),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _pushingAccount ? null : _pushToAccount,
                icon: _pushingAccount
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const HarborIcon(HarborIcons.upload_rounded),
                label: Text(_pushingAccount ? 'Pushing…' : 'Push to Stremio'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: .08),
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Signed in to a Stremio account? Pull its add-on collection here, or push these add-ons up so real Stremio gets them too.',
          style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
        ),
        const SizedBox(height: 8),
        const Text(
          'SAVED ADD-ONS',
          style: TextStyle(
            color: Colors.white54,
            letterSpacing: 1.4,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        if (MediaSourceSettings().stremioAddons.isEmpty)
          const Text(
            'Paste an add-on address above to save it.',
            style: TextStyle(color: Colors.white54),
          )
        else
          ...MediaSourceSettings().stremioAddons.map(
            (url) => _savedRow(
              icon: HarborIcons.extension_rounded,
              title: Uri.tryParse(url)?.host ?? 'Stremio add-on',
              subtitle: url,
              color: violetColor,
              onRemove: () async {
                MediaSourceSettings().stremioAddons.remove(url);
                await MediaSourceSettings().saveAddons();
                if (mounted) setState(() {});
              },
            ),
          ),
        const SizedBox(height: 12),
        const Text(
          'Each add-on manifest is checked before saving. Play on a movie, series, or episode to see its available local and add-on sources.',
          style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.4),
        ),
      ],
    ),
  );
}

class _ManualVideoFormValue {
  const _ManualVideoFormValue({
    required this.title,
    required this.isSeries,
    this.seasonNumber,
    this.episodeNumber,
  });

  final String title;
  final bool isSeries;
  final int? seasonNumber;
  final int? episodeNumber;
}

class _FixMatchResult {
  const _FixMatchResult({
    required this.item,
    this.seasonNumber,
    this.episodeNumber,
    this.imdbId,
  });

  final MediaItem item;
  final int? seasonNumber;
  final int? episodeNumber;
  final String? imdbId;
}

/// One card per local title: unmatched files surface with their own title
/// (plus NFO art), versions collapse on the normalized title. Shared with the
/// My Library "Local" tab.
List<(LocalVideoEntry, MediaItem)> buildLocalCatalogItems(
  LocalLibraryManager manager,
) {
  final unique = <String, (LocalVideoEntry, MediaItem)>{};
  final titleKeys = <String, String>{};
  int scorePair((LocalVideoEntry, MediaItem) pair) {
    final (entry, item) = pair;
    var score = 0;
    if (item.id > 0) score += 4;
    if (!entry.needsReview) score += 2;
    if (item.poster.isNotEmpty) score += 1;
    if (entry.metadataId != null) score += 1;
    return score;
  }

  for (final entry in manager.entries) {
    // Every library entry must surface, matched or not — unmatched files
    // appear with their own title (plus any NFO art) and join the
    // needs-review flow, exactly like Harbor's unidentified cards.
    final item =
        manager.itemFor(entry) ??
        MediaItem(
          id: 0,
          title: entry.title,
          meta: entry.isSeries ? 'SERIES • LOCAL' : 'MOVIE • LOCAL',
          poster: entry.nfoPoster ?? '',
          backdrop: entry.nfoBackdrop ?? '',
          isSeries: entry.isSeries,
          overview: entry.nfoPlot ?? 'Saved on this device.',
        );
    // Unify versions: the same movie/series reached through its folder name,
    // its file name, or a TMDB match must collapse into one card. The title
    // is the identity; the most confident entry becomes its face.
    final normalizedTitle = normalizeMediaTitle(item.title);
    final key = titleKeys.putIfAbsent(
      normalizedTitle,
      () => '${item.isSeries ? 'series' : 'movie'}:title:$normalizedTitle',
    );
    final candidate = (entry, item);
    final existing = unique[key];
    if (existing == null || scorePair(candidate) > scorePair(existing)) {
      unique[key] = candidate;
    }
  }
  return unique.values.toList();
}

class LocalLibraryPage extends StatefulWidget {
  const LocalLibraryPage({super.key});
  @override
  State<LocalLibraryPage> createState() => LocalLibraryPageState();
}

class LocalLibraryPageState extends State<LocalLibraryPage> {
  bool _scanning = false;
  bool _matching = true;
  int _filter = 0;
  int _reviewDismissedCount = 0;
  List<(LocalVideoEntry, MediaItem)> _catalogItems = [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadDismissedCount());
    unawaited(_loadCatalog());
  }

  /// Harbor localReviewDismissedCount: dismissing the banner hides the titles
  /// known at the time; a later scan that finds more brings it back.
  Future<void> _loadDismissedCount() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _reviewDismissedCount = prefs.getInt('local_review_dismissed_count') ?? 0;
    });
  }

  Future<void> _dismissReviewBanner(int count) async {
    setState(() => _reviewDismissedCount = count);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('local_review_dismissed_count', count);
  }

  Future<void> _loadCatalog() async {
    final manager = LocalLibraryManager();
    try {
      await manager.load();
      manager.mergeCompletedDownloads();
      if (manager.entries.isEmpty && !_scanning) {
        // First visit: bring in the device videos right away instead of
        // showing an empty grid until the user finds the scan button.
        unawaited(_scan());
        return;
      }
      await manager.hydrateNfoSidecars();
      if (mounted) {
        setState(() {
          _catalogItems = _buildCatalogItems(manager);
          _matching = manager.needsCatalogEnrichment;
        });
      }
      if (manager.needsCatalogEnrichment) {
        await manager.enrichWithCatalog();
      }
      if (!mounted) return;
      setState(() {
        _catalogItems = _buildCatalogItems(manager);
        _matching = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _matching = false);
      showAppToast(context, 'Could not load local titles: $error', error: true);
    }
  }

  List<(LocalVideoEntry, MediaItem)> _buildCatalogItems(
    LocalLibraryManager manager,
  ) => buildLocalCatalogItems(manager);

  Future<void> _scan() async {
    setState(() => _scanning = true);
    try {
      final added = await LocalLibraryManager().scanDevice();
      // ignore: avoid_print
      print('[LocalScan] page scan done, added=$added');
      unawaited(
        LocalLibraryManager().writeScanDebug('page scan done added=$added'),
      );
      final manager = LocalLibraryManager();
      setState(() {
        _catalogItems = _buildCatalogItems(manager);
        _matching = manager.needsCatalogEnrichment;
      });
      if (manager.needsCatalogEnrichment) await manager.enrichWithCatalog();
      if (!mounted) return;
      setState(() => _catalogItems = _buildCatalogItems(LocalLibraryManager()));
      showAppToast(
        context,
        added == 0 ? 'Library is up to date' : 'Added $added videos',
      );
    } on PlatformException catch (error) {
      if (!mounted) return;
      final message = error.code == 'permission_denied'
          ? 'Allow video access to scan files on this device.'
          : 'Could not scan device videos: ${error.message ?? error.code}';
      showAppToast(context, message, error: true);
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not scan: $error', error: true);
      }
    } finally {
      if (mounted) {
        LocalLibraryManager().scanProgress.value = null;
        setState(() {
          _scanning = false;
          _matching = false;
        });
      }
    }
  }

  Future<void> _addManually() async {
    if (_scanning) return;
    final manager = LocalLibraryManager();
    try {
      await manager.load();
      final selection = await manager.pickVideoForLibrary();
      if (selection == null || !mounted) return;
      final fileName = selection['fileName'] as String? ?? 'Video';
      final location = selection['location'] as String? ?? '';
      final parsed = parseLocalVideoName(fileName, location: location);
      final episodeCode = RegExp(
        r'(?:s(\d{1,2})[ ._-]*e(\d{1,3})|(?:^|[^a-z0-9])(\d{1,2})x(\d{1,3}))',
        caseSensitive: false,
      ).firstMatch(fileName);
      final seasonController = TextEditingController(
        text:
            (episodeCode == null
                    ? seasonFromLocation(location)
                    : int.tryParse(
                        episodeCode.group(1) ?? episodeCode.group(3) ?? '',
                      ))
                ?.toString() ??
            '1',
      );
      final episodeController = TextEditingController(
        text:
            int.tryParse(episodeCode?.group(2) ?? episodeCode?.group(4) ?? '')
                ?.toString() ??
            '',
      );
      final titleController = TextEditingController(text: parsed.$1);
      try {
        final form = await _showManualVideoForm(
          fileName: fileName,
          titleController: titleController,
          seasonController: seasonController,
          episodeController: episodeController,
          initiallySeries: parsed.$2,
        );
        if (form == null || !mounted) return;
        await manager.addManualVideo(
          selection,
          title: form.title,
          isSeries: form.isSeries,
          seasonNumber: form.seasonNumber,
          episodeNumber: form.episodeNumber,
        );
        setState(() {
          _catalogItems = _buildCatalogItems(manager);
          _matching = manager.needsCatalogEnrichment;
        });
        if (manager.needsCatalogEnrichment) await manager.enrichWithCatalog();
        if (!mounted) return;
        setState(() {
          _catalogItems = _buildCatalogItems(manager);
          _matching = false;
        });
        showAppToast(context, 'Added video to local library');
      } finally {
        titleController.dispose();
        seasonController.dispose();
        episodeController.dispose();
      }
    } on PlatformException catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        'Could not add video: ${error.message ?? error.code}',
        error: true,
      );
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, 'Could not add video: $error', error: true);
    }
  }

  Future<_ManualVideoFormValue?> _showManualVideoForm({
    required String fileName,
    required TextEditingController titleController,
    required TextEditingController seasonController,
    required TextEditingController episodeController,
    required bool initiallySeries,
  }) {
    var isSeries = initiallySeries;
    String? errorMessage;
    return showDialog<_ManualVideoFormValue>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: const Color(0xFF211E31),
          title: const Text('Add video manually'),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Movie'),
                        selected: !isSeries,
                        onSelected: (_) => setDialogState(() {
                          isSeries = false;
                          errorMessage = null;
                        }),
                      ),
                      ChoiceChip(
                        label: const Text('Series episode'),
                        selected: isSeries,
                        onSelected: (_) => setDialogState(() {
                          isSeries = true;
                          errorMessage = null;
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  BpTypedField(
                    controller: titleController,
                    decoration: InputDecoration(
                      labelText: isSeries ? 'Series title' : 'Movie title',
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: .05),
                    ),
                  ),
                  if (isSeries) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: BpTypedField(
                            controller: seasonController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Season',
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: .05),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: BpTypedField(
                            controller: episodeController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'Episode',
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: .05),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMessage!,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final title = titleController.text.trim();
                final season = int.tryParse(seasonController.text.trim());
                final episode = int.tryParse(episodeController.text.trim());
                if (title.length < 2) {
                  setDialogState(() => errorMessage = 'Enter a title.');
                  return;
                }
                if (isSeries && (season == null || episode == null)) {
                  setDialogState(
                    () => errorMessage = 'Enter the season and episode number.',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(
                  _ManualVideoFormValue(
                    title: title,
                    isSeries: isSeries,
                    seasonNumber: isSeries ? season : null,
                    episodeNumber: isSeries ? episode : null,
                  ),
                );
              },
              child: const Text('Add to library'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReviewQueue(
    List<(LocalVideoEntry, MediaItem)> reviewItems,
  ) async {
    for (final (entry, item) in reviewItems) {
      if (!mounted) return;
      await _fixMatch(entry, item);
    }
  }

  Future<void> _fixMatch(LocalVideoEntry entry, MediaItem currentItem) async {
    try {
      final selection = await showDialog<_FixMatchResult>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: .72),
        builder: (dialogContext) => _HarborIdentifyModal(
          entry: entry,
          initiallySeries: currentItem.isSeries,
        ),
      );
      if (selection == null || !mounted) return;
      await LocalLibraryManager().fixMatch(
        entry,
        selection.item,
        seasonNumber: selection.seasonNumber,
        episodeNumber: selection.episodeNumber,
        imdbId: selection.imdbId,
      );
      if (!mounted) return;
      setState(() {
        _catalogItems = _buildCatalogItems(LocalLibraryManager());
      });
      showAppToast(context, 'Match updated');
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, 'Could not update match: $error', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviewItems = _catalogItems
        .where((pair) => pair.$1.needsReview)
        .toList();
    final reviewCount = reviewItems.length;
    final countLabel = _catalogItems.length == 1
        ? '1 movie or series on this device'
        : '${_catalogItems.length} movies and series on this device';
    final visible = _catalogItems.where((pair) {
      if (_filter == 1) return !pair.$2.isSeries;
      if (_filter == 2) return pair.$2.isSeries;
      return true;
    }).toList();
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text(
          'Local library',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        backgroundColor: const Color(0xFF19172A),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        flexibleSpace: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color(0xFF33254F),
                const Color(0xFF1B2638),
                const Color(0xFF10121F),
              ],
            ),
          ),
        ),
        actions: [
          if (_scanning)
            ValueListenableBuilder<double?>(
              valueListenable: LocalLibraryManager().scanProgress,
              builder: (context, progress, _) => Center(
                child: Text(
                  '${((progress ?? 0) * 100).round()}%',
                  style: TextStyle(
                    color: cyanColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          IconButton(
            onPressed: _scanning ? null : _addManually,
            tooltip: 'Add video manually',
            icon: const HarborIcon(HarborIcons.add_rounded),
          ),
          IconButton(
            onPressed: _scanning ? null : _scan,
            tooltip: 'Scan device',
            icon: _scanning
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const HarborIcon(HarborIcons.refresh_rounded),
          ),
        ],
      ),
      body: Stack(
        children: [
          Positioned(
            top: -100,
            right: -100,
            child: GlowOrb(color: violetColor, size: 300),
          ),
          Positioned(
            bottom: 30,
            left: -130,
            child: GlowOrb(color: cyanColor, size: 300),
          ),
          Column(
            children: [
              if (reviewCount > _reviewDismissedCount)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Material(
                    color: const Color(0xFF241A08),
                    borderRadius: BorderRadius.circular(16),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () => _openReviewQueue(reviewItems),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: const Color(0xFFFFB52E)
                                .withValues(alpha: .55),
                          ),
                        ),
                        child: Row(
                          children: [
                            const HarborIcon(
                              HarborIcons.warning_amber_rounded,
                              color: Color(0xFFFFB52E),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '$reviewCount ${reviewCount == 1 ? 'title needs' : 'titles need'} review — help us identify ${reviewCount == 1 ? 'it' : 'them'}.',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => _openReviewQueue(reviewItems),
                              child: const Text('Review'),
                            ),
                            BouncyButton(
                              onTap: () =>
                                  unawaited(_dismissReviewBanner(reviewCount)),
                              child: const HarborIcon(
                                HarborIcons.close_rounded,
                                size: 15,
                                color: Colors.white38,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
                child: Row(
                  children: [
                    HarborIcon(
                      HarborIcons.video_library_rounded,
                      color: cyanColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _matching ? 'Finding posters and titles…' : countLabel,
                        style: const TextStyle(
                          color: Colors.white60,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    _filterChip('All', 0),
                    const SizedBox(width: 8),
                    _filterChip('Movies', 1),
                    const SizedBox(width: 8),
                    _filterChip('Series', 2),
                    const SizedBox(width: 8),
                    _filterChip('Servers', 3),
                  ],
                ),
              ),
              Expanded(
                child: _filter == 3
                    ? _serversView()
                    : _localCatalogGrid(visible),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, int value) => ChoiceChip(
    label: Text(label),
    selected: _filter == value,
    onSelected: (_) => setState(() => _filter = value),
    selectedColor: violetColor.withValues(alpha: .45),
    backgroundColor: Colors.white.withValues(alpha: .05),
    side: BorderSide(color: Colors.white.withValues(alpha: .08)),
  );

  Widget _emptyLibrary() => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HarborIcon(
            HarborIcons.video_library_outlined,
            size: 54,
            color: violetColor,
          ),
          const SizedBox(height: 14),
          const Text(
            'No local videos yet',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          const Text(
            'Scan this device to find its movies and episodes.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _scanning ? null : _scan,
                icon: const HarborIcon(HarborIcons.search_rounded),
                label: Text(_scanning ? 'Scanning…' : 'Scan device'),
              ),
              OutlinedButton.icon(
                onPressed: _scanning ? null : _addManually,
                icon: const HarborIcon(HarborIcons.add_rounded),
                label: const Text('Add manually'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _localCatalogGrid(List<(LocalVideoEntry, MediaItem)> items) {
    if (items.isEmpty) {
      if (_matching) return const Center(child: CircularProgressIndicator());
      return _emptyLibrary();
    }
    return GridView.builder(
      padding: tabletTvContentPadding(
        context,
        EdgeInsets.fromLTRB(
          16,
          10,
          16,
          tabletTvLayoutIsActive(context) ? 200 : 140,
        ),
        wideBottom: 16,
      ),
      gridDelegate: responsivePosterGridDelegate(
        context,
        phoneCrossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 14,
        childAspectRatio: .52,
      ),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final (entry, item) = items[index];
        return BouncyButton(
          onTap: () async {
            if (item.id == 0) {
              await Navigator.of(context, rootNavigator: true).push(
                createInstantPlayerRoute(
                  PlayerPage(
                    item: item,
                    mediaUrl: entry.location,
                    watchKey: 'local:${entry.location}',
                    watchSourceType: 'local',
                    watchFileName: entry.fileName,
                    subtitleType: item.isSeries ? 'series' : 'movie',
                    subtitleVideoId: entry.metadataSource == 'imdb'
                        ? entry.metadataId
                        : null,
                    subtitleFileName: entry.fileName,
                    subtitleFileSize: entry.sizeBytes,
                  ),
                ),
              );
              return;
            }
            await Navigator.push(
              context,
              createSmoothRoute(
                item.isSeries
                    ? SeriesDetailsPage(series: item)
                    : MovieDetailsPage(movie: item),
              ),
            );
          },
          onLongPress: item.isSeries
              ? () => unawaited(
                  showSeriesAvailabilityDialog(
                    context,
                    title: item.title,
                    loadEpisodes: () async {
                      final manager = LocalLibraryManager();
                      final localEpisodes = manager.entries
                          .where(
                            (candidate) =>
                                candidate.isSeries &&
                                normalizeMediaTitle(
                                      seriesFolderName(candidate.location) ??
                                          candidate.title,
                                    ) ==
                                    normalizeMediaTitle(item.title),
                          )
                          .toList(growable: false);
                      final result = <SeriesAvailabilityEpisode>[];
                      for (final episodeEntry in localEpisodes) {
                        final season =
                            episodeEntry.manualSeasonNumber ??
                            seasonFromLocation(episodeEntry.location) ??
                            1;
                        final code = RegExp(
                          r'(?:s(\d{1,2})[ ._-]*e(\d{1,3})|(\d{1,2})x(\d{1,3}))',
                          caseSensitive: false,
                        ).firstMatch(episodeEntry.fileName);
                        final episode =
                            episodeEntry.manualEpisodeNumber ??
                            int.tryParse(
                              code?.group(2) ?? code?.group(4) ?? '',
                            ) ??
                            0;
                        if (episode <= 0) continue;
                        result.add(
                          SeriesAvailabilityEpisode(
                            season: season,
                            episode: episode,
                            title: episodeEntry.fileName,
                            source: 'This device',
                            played: (WatchProgressManager().entries.value.any(
                              (watch) =>
                                  watch.seasonNumber == season &&
                                  watch.episodeNumber == episode &&
                                  normalizeMediaTitle(
                                        watch.seriesTitle ?? watch.item.title,
                                      ) ==
                                      normalizeMediaTitle(item.title),
                            )),
                          ),
                        );
                      }
                      return result;
                    },
                  ),
                )
              : () => unawaited(showMediaContextMenu(context, item)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: item.poster.isEmpty
                          ? ColoredBox(color: raisedColor)
                          : CachedNetworkImage(
                              imageUrl: item.poster,
                              fit: BoxFit.cover,
                              memCacheWidth: 360,
                              memCacheHeight: 540,
                              errorWidget: (_, __, ___) =>
                                  ColoredBox(color: raisedColor),
                            ),
                    ),
                    if (item.rating.isNotEmpty && item.rating != 'N/A')
                      Positioned(
                        left: 7,
                        top: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5C518),
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: const [
                              BoxShadow(
                                color: Colors.black45,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const HarborIcon(
                                HarborIcons.star_rounded,
                                size: 10,
                                color: Colors.black,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                item.rating,
                                style: TextStyle(
                                  color: Colors.black,
                                  fontSize: 8.5 * tabletTvMediaScale(context),
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    Positioned(
                      top: 7,
                      right: 7,
                      child: Material(
                        color: const Color(0xD9101018),
                        shape: const CircleBorder(),
                        child: IconButton(
                          onPressed: () => _fixMatch(entry, item),
                          tooltip: 'Fix match',
                          icon: const HarborIcon(
                            HarborIcons.edit_rounded,
                            size: 15,
                          ),
                          color: Colors.white,
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 32,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11 * tabletTvMediaScale(context),
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (entry.needsReview)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Row(
                    children: [
                      const HarborIcon(
                        HarborIcons.warning_amber_rounded,
                        size: 11,
                        color: Colors.orangeAccent,
                      ),
                      const SizedBox(width: 4),
                      const Text(
                        'NEEDS REVIEW',
                        style: TextStyle(
                          fontSize: 8,
                          color: Colors.orangeAccent,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              Text(
                entry.isSeries ? 'SERIES • LOCAL' : 'MOVIE • LOCAL',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 8 * tabletTvMediaScale(context),
                  color: Colors.white54,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _serversView() {
    final servers = MediaSourceSettings().servers;
    if (servers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(HarborIcons.dns_rounded, size: 48, color: pinkColor),
            const SizedBox(height: 12),
            const Text('No local servers saved'),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () =>
                  Navigator.of(context)
                      .push(createSmoothRoute(const EmbyServerFormPage())),
              icon: const HarborIcon(HarborIcons.add_rounded),
              label: const Text('Add Emby server'),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: tabletTvContentPadding(
        context,
        EdgeInsets.fromLTRB(
          16,
          16,
          16,
          tabletTvLayoutIsActive(context) ? 200 : 16,
        ),
      ),
      itemCount: servers.length + 1,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        if (index == 0) {
          return Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context)
                    .push(createSmoothRoute(const EmbyServerFormPage()));
                if (mounted) setState(() {});
              },
              icon: const HarborIcon(HarborIcons.add_rounded),
              label: const Text('Add Emby server'),
            ),
          );
        }
        final server = servers[index - 1];
        return _savedRow(
          icon: HarborIcons.dns_rounded,
          title: server.name,
          subtitle: server.isConnected
              ? '${server.url}\nConnected • ${server.username}'
              : '${server.url}\nSign in to connect',
          color: pinkColor,
          onTap: () async {
            await Navigator.of(context).push(
              createSmoothRoute(
                server.isConnected
                    ? EmbyLibraryPage(server: server)
                    : EmbyServerFormPage(initialServer: server),
              ),
            );
            if (mounted) setState(() {});
          },
          onRemove: () async {
            MediaSourceSettings().servers.remove(server);
            await MediaSourceSettings().saveServers();
            if (mounted) setState(() {});
          },
        );
      },
    );
  }

  Widget _videoRow(LocalVideoEntry entry) => Container(
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .045),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: Colors.white.withValues(alpha: .07)),
    ),
    child: ListTile(
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        createInstantPlayerRoute(
          PlayerPage(
            item: MediaItem(
              id: 0,
              title: entry.title,
              meta: entry.isSeries ? 'SERIES • LOCAL' : 'MOVIE • LOCAL',
              poster: '',
              backdrop: '',
              isSeries: entry.isSeries,
            ),
            mediaUrl: entry.location,
            watchKey: 'local:${entry.location}',
            watchSourceType: 'local',
            watchFileName: entry.fileName,
            subtitleType: entry.isSeries ? 'series' : 'movie',
            subtitleVideoId: entry.metadataSource == 'imdb'
                ? entry.metadataId
                : null,
            subtitleFileName: entry.fileName,
            subtitleFileSize: entry.sizeBytes,
          ),
        ),
      ),
      leading: Container(
        height: 46,
        width: 46,
        decoration: BoxDecoration(
          color: violetColor.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(14),
        ),
        child: HarborIcon(
          entry.isSeries ? HarborIcons.tv_rounded : HarborIcons.movie_rounded,
          color: violetColor,
        ),
      ),
      title: Text(
        entry.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        '${entry.isSeries ? 'Series' : 'Movie'}  •  ${_videoFileSize(entry.sizeBytes)}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white54, fontSize: 11),
      ),
      trailing: IconButton(
        onPressed: () async {
          await LocalLibraryManager().remove(entry);
          if (mounted) setState(() {});
        },
        icon: const HarborIcon(
          HarborIcons.remove_circle_outline_rounded,
          color: Colors.white54,
        ),
      ),
    ),
  );
}

/// Sheet-driven text field (Harbor keyboard; the system IME never opens
/// in Big Picture).
Widget sourceField(
  TextEditingController controller,
  String label,
  String icon, {
  TextInputType keyboardType = TextInputType.text,
  String? hint,
    ValueChanged<String>? onChanged,
}) => BpTypedField(
  controller: controller,
  keyboardType: keyboardType,
  onChanged: onChanged,
  decoration: InputDecoration(
    labelText: label,
    hintText: hint,
    prefixIcon: HarborIcon(icon, color: violetColor),
    filled: true,
    fillColor: Colors.white.withValues(alpha: .045),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    ),
  ),
);

/// Direct-servers switch row (7movies-style no-torrent sources).
Widget _sourceSwitchRow({
  required String title,
  required String subtitle,
  required bool value,
  required ValueChanged<bool> onChanged,
}) => Container(
  decoration: BoxDecoration(
    color: Colors.white.withValues(alpha: .04),
    borderRadius: BorderRadius.circular(16),
  ),
  child: ListTile(
    onTap: () => onChanged(!value),
    leading: HarborIcon(HarborIcons.video_library_outlined, color: violetColor),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      subtitle,
      maxLines: 3,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white54, fontSize: 11.5),
    ),
    trailing: Switch(
      value: value,
      onChanged: onChanged,
      activeColor: violetColor,
    ),
  ),
);

/// Harbor per-connection flag toggle (writeProgress / fanOut).
Widget _serverFlagToggle({
  required String label,
  required bool value,
  required ValueChanged<bool> onChanged,
}) => InkWell(
  onTap: () => onChanged(!value),
  borderRadius: BorderRadius.circular(8),
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 22,
          width: 38,
          child: Switch(
            value: value,
            onChanged: onChanged,
            activeColor: pinkColor,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 8, color: Colors.white38)),
      ],
    ),
  ),
);

Widget _savedRow({
  required String icon,
  required String title,
  required String subtitle,
  required Color color,
  VoidCallback? onTap,
  required VoidCallback onRemove,
  Widget? trailing,
}) => Container(
  margin: const EdgeInsets.only(bottom: 8),
  decoration: BoxDecoration(
    color: Colors.white.withValues(alpha: .04),
    borderRadius: BorderRadius.circular(16),
  ),
  child: ListTile(
    onTap: onTap,
    leading: HarborIcon(icon, color: color),
    title: Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
    subtitle: Text(
      subtitle,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white54, fontSize: 10),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (trailing != null) trailing!,
        IconButton(
          onPressed: onRemove,
          icon: const HarborIcon(
            HarborIcons.delete_outline_rounded,
            color: Colors.white54,
          ),
        ),
      ],
    ),
  ),
);

String _videoFileSize(int bytes) {
  if (bytes >= 1024 * 1024 * 1024)
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  if (bytes >= 1024 * 1024)
    return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
  return '${(bytes / 1024).toStringAsFixed(0)} KB';
}

/// Harbor identify-modal: "What is this title?" — debounced TMDB search with
/// poster results; picking a candidate applies the full TMDB identity.
class _HarborIdentifyModal extends StatefulWidget {
  const _HarborIdentifyModal({
    required this.entry,
    required this.initiallySeries,
  });

  final LocalVideoEntry entry;
  final bool initiallySeries;

  @override
  State<_HarborIdentifyModal> createState() => _HarborIdentifyModalState();
}

class _IdentifyCandidate {
  const _IdentifyCandidate({
    required this.tmdbId,
    required this.title,
    required this.year,
    required this.poster,
    required this.overview,
    required this.raw,
  });

  final int tmdbId;
  final String title;
  final String? year;
  final String poster;
  final String overview;
  final Map<String, dynamic> raw;
}

class _HarborIdentifyModalState extends State<_HarborIdentifyModal> {
  late bool _isSeries =
      widget.initiallySeries ||
      RegExp(
        r'(?:s\d{1,2}[ ._-]*e\d{1,3}|\d{1,2}x\d{1,3}|season[ \s._-]*\d)',
        caseSensitive: false,
      ).hasMatch(widget.entry.fileName);
  late final TextEditingController _queryController = TextEditingController(
    text: _seedQuery(),
  );
  Timer? _debounce;
  bool _searching = false;
  int? _picking;
  String? _error;
  List<_IdentifyCandidate> _results = [];

  String _seedQuery() {
    final base = widget.entry.nfoTitle ?? widget.entry.title;
    final stripped = base
        .replaceFirst(
          RegExp(r'\s\d{1,2}[ ._-]*e\d{1,3}.*@TOKEN2@', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(r'\d{1,2}x\d{1,3}.*@TOKEN2@', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(r'season[ \s._-]*\d.*@TOKEN2@', caseSensitive: false),
          '',
        )
        .trim();
    return stripped.isEmpty ? base : stripped;
  }

  @override
  void initState() {
    super.initState();
    _queryController.addListener(_scheduleSearch);
    _scheduleSearch();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      unawaited(_search());
    });
  }

  Future<void> _search() async {
    final query = _queryController.text.trim();
    if (query.isEmpty) {
      if (mounted) {
        setState(() {
          _results = [];
          _error = null;
        });
      }
      return;
    }
    setState(() => _searching = true);
    try {
      final response = await http.get(
        Uri.https(
          'api.themoviedb.org',
          '/3/search/${_isSeries ? 'tv' : 'movie'}',
          {'api_key': tmdbApiKey, 'query': query, 'include_adult': 'false'},
        ),
      );
      if (!mounted) return;
      if (response.statusCode != 200) {
        setState(() => _error = 'Search failed. Try again.');
        return;
      }
      final raw = json.decode(response.body)['results'] as List? ?? const [];
      setState(() {
        _error = null;
        _results = raw.whereType<Map<String, dynamic>>().map((result) {
          final date =
              (result['release_date'] ?? result['first_air_date'])
                  ?.toString() ??
              '';
          final posterPath = result['poster_path']?.toString();
          return _IdentifyCandidate(
            tmdbId: result['id'] as int? ?? 0,
            title: ((result['title'] ?? result['name']) ?? '').toString(),
            year: date.isEmpty ? null : date.split('-')[0],
            poster: (posterPath == null || posterPath.isEmpty)
                ? ''
                : 'https://image.tmdb.org/t/p/w185$posterPath',
            overview: (result['overview'] ?? '').toString(),
            raw: result,
          );
        }).toList();
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not search titles.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _pick(_IdentifyCandidate candidate) async {
    setState(() => _picking = candidate.tmdbId);
    final kind = _isSeries ? 'tv' : 'movie';
    String? imdbId;
    try {
      final response = await http.get(
        Uri.https(
          'api.themoviedb.org',
          '/3/$kind/${candidate.tmdbId}/external_ids',
          {'api_key': tmdbApiKey},
        ),
      );
      if (response.statusCode == 200) {
        final imdb = json.decode(response.body)['imdb_id']?.toString() ?? '';
        imdbId = imdb.startsWith('tt') ? imdb : null;
      }
    } catch (_) {}
    if (!mounted) return;
    Navigator.of(context).pop(
      _FixMatchResult(
        item: MediaItem.fromTmdbJson(candidate.raw, forceSeries: _isSeries),
        seasonNumber: null,
        episodeNumber: null,
        imdbId: imdbId,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: const Color(0xFF211E31),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'What is this title?',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.entry.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.white.withValues(alpha: .45),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  BouncyButton(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      height: 36,
                      width: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .06),
                        shape: BoxShape.circle,
                      ),
                      child: const HarborIcon(
                        HarborIcons.close_rounded,
                        size: 16,
                        color: Colors.white54,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in const [
                    (false, 'Movie'),
                    (true, 'Series'),
                  ])
                    BouncyButton(
                      onTap: () {
                        if (_isSeries == entry.$1) return;
                        setState(() {
                          _isSeries = entry.$1;
                          _results = [];
                          _error = null;
                        });
                        _scheduleSearch();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: _isSeries == entry.$1
                              ? const Color(0xFFE9EAF2)
                              : Colors.white.withValues(alpha: .06),
                          borderRadius: BorderRadius.circular(999),
                          border: _isSeries == entry.$1
                              ? null
                              : Border.all(
                                  color: Colors.white.withValues(alpha: .12),
                                ),
                        ),
                        child: Text(
                          entry.$2,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: _isSeries == entry.$1
                                ? const Color(0xFF141420)
                                : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .05),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .10),
                  ),
                ),
                child: Row(
                  children: [
                    const HarborIcon(
                      HarborIcons.search_rounded,
                      size: 17,
                      color: Colors.white38,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BpTypedField(
                        controller: _queryController,
                        decoration: const InputDecoration(
                          hintText: 'Search TMDB…',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 13),
                        ),
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    if (_searching)
                      const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white38,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: _results.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 22),
                        child: Center(
                          child: Text(
                            _error != null
                                ? _error!
                                : _queryController.text.trim().isEmpty
                                ? 'Type a title to search.'
                                : 'No matches. Try a different search.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: _error != null
                                  ? Colors.orangeAccent
                                  : Colors.white.withValues(alpha: .45),
                            ),
                          ),
                        ),
                      )
                    : ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: _results.length,
                        separatorBuilder: (_, _) => Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: .06),
                        ),
                        itemBuilder: (context, index) {
                          final candidate = _results[index];
                          return InkWell(
                            onTap: _picking == null
                                ? () => unawaited(_pick(candidate))
                                : null,
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      height: 72,
                                      width: 48,
                                      color: elevatedColor,
                                      child: candidate.poster.isEmpty
                                          ? null
                                          : CachedNetworkImage(
                                              imageUrl: candidate.poster,
                                              fit: BoxFit.cover,
                                              errorWidget: (_, _, _) =>
                                                  ColoredBox(
                                                    color: elevatedColor,
                                                  ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                candidate.title,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  fontSize: 13.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                            if (candidate.year != null) ...[
                                              const SizedBox(width: 6),
                                              Text(
                                                candidate.year!,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.white
                                                      .withValues(alpha: .45),
                                                ),
                                              ),
                                            ],
                                            if (_picking ==
                                                candidate.tmdbId) ...[
                                              const SizedBox(width: 6),
                                              const SizedBox(
                                                width: 12,
                                                height: 12,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2,
                                                      color: Colors.white38,
                                                    ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (candidate.overview.isNotEmpty) ...[
                                          const SizedBox(height: 3),
                                          Text(
                                            candidate.overview,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              height: 1.3,
                                              color: Colors.white.withValues(
                                                alpha: .50,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
