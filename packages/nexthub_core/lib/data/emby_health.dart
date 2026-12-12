part of 'data.dart';

// Harbor's media-server/health.ts: per-server health with three states,
// probed with a cheap authenticated endpoint and re-probed on a 30s timer.
// Surfaces across the app read this store: the source picker greys its
// home-server rows with an Offline pill, the settings list shows a status
// dot, and the library keeps serving cached titles while a server is down.

enum MediaServerHealthStatus { checking, active, inactive }

class MediaServerHealthStore {
  MediaServerHealthStore._();
  static final MediaServerHealthStore _instance = MediaServerHealthStore._();
  factory MediaServerHealthStore() => _instance;

  /// Bumped on every snapshot change so listeners can rebuild.
  final ValueNotifier<int> version = ValueNotifier(0);

  final Map<String, MediaServerHealthStatus> _snapshot = {};
  final Map<String, Future<void>> _pending = {};
  Timer? _timer;

  /// Harbor keys connections by id; nexthub keys by serverId (or url).
  static String keyOf(EmbyServerConfig server) =>
      server.serverId.isEmpty ? server.url : server.serverId;

  MediaServerHealthStatus statusOf(EmbyServerConfig server) {
    if (!server.isConnected) return MediaServerHealthStatus.inactive;
    return _snapshot[keyOf(server)] ?? MediaServerHealthStatus.checking;
  }

  void markInactive(String key) => _set(key, MediaServerHealthStatus.inactive);

  void _set(String key, MediaServerHealthStatus status) {
    if (_snapshot[key] == status) return;
    _snapshot[key] = status;
    version.value++;
  }

  /// Probes every connected server once; concurrent probes per server are
  /// collapsed, exactly like Harbor's pending map.
  void probeAll() {
    for (final server in MediaSourceSettings().servers) {
      final key = keyOf(server);
      if (!server.isConnected) {
        _set(key, MediaServerHealthStatus.inactive);
        continue;
      }
      if (_snapshot[key] == null) {
        _set(key, MediaServerHealthStatus.checking);
      }
      if (_pending.containsKey(key)) continue;
      final request = _probeWithRecovery(server, key)
          .whenComplete(() => _pending.remove(key));
      _pending[key] = request;
    }
  }

  /// Probes the direct origin; when it fails, Harbor's discovery candidates
  /// are tried (scheme + default-port variants). If a candidate answers, the
  /// saved server's URL is updated in place — a server that came back at a
  /// new address is re-found without a manual edit.
  Future<void> _probeWithRecovery(
    EmbyServerConfig server,
    String key,
  ) async {
    try {
      await EmbyClient(server).getJson('System/Info/Public');
      _set(key, MediaServerHealthStatus.active);
      return;
    } catch (_) {}

    for (final origin in embyCandidateOrigins(server.url)) {
      if (origin == server.url) continue;
      final candidate = EmbyServerConfig(
        name: server.name,
        url: origin,
        username: server.username,
        userId: server.userId,
        serverId: server.serverId,
        accessToken: server.accessToken,
        writeProgress: server.writeProgress,
        fanOut: server.fanOut,
        preferredQuality: server.preferredQuality,
      );
      try {
        await EmbyClient(candidate).getJson('System/Info/Public');
      } catch (_) {
        continue;
      }
      // The moved server answered: persist the new origin.
      final settings = MediaSourceSettings();
      final index = settings.servers.indexWhere(
        (entry) => keyOf(entry) == key,
      );
      if (index >= 0) {
        settings.servers[index] = candidate;
        await settings.saveServers();
        if (server.serverId.isEmpty) {
          // URL-keyed connection: carry the index to the new key so the
          // cached titles survive the move.
          await _rekeyEmbyIndexStore(key, keyOf(candidate));
        }
      }
      _set(key, MediaServerHealthStatus.active);
      version.value++;
      return;
    }
    _set(key, MediaServerHealthStatus.inactive);
  }

  /// Harbor's hook probes on mount, then every 30 seconds and on focus.
  void startProbing() {
    probeAll();
    _timer ??= Timer.periodic(
      const Duration(seconds: 30),
      (_) => probeAll(),
    );
  }
}

/// Harbor's "Offline" / "Checking…" pill shown on unavailable server rows.
class MediaServerStatusPill extends StatelessWidget {
  const MediaServerStatusPill({super.key, required this.status});

  final MediaServerHealthStatus status;

  @override
  Widget build(BuildContext context) {
    final label = status == MediaServerHealthStatus.checking
        ? 'Checking…'
        : 'Offline';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w800,
          letterSpacing: .5,
          color: Colors.white.withValues(alpha: .65),
        ),
      ),
    );
  }
}
