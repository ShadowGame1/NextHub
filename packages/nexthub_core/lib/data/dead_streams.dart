part of 'data.dart';

// ---------------------------------------------------------------------------
// Harbor dead-streams, ported 1:1 from lib/dead-streams.ts:
// - sources that fail to load are remembered and skipped by auto-play
// - "stub" sources (short fake playback) are flagged for a shorter TTL
// - fingerprints match by torrent hash+file, url, or addon+title
// ---------------------------------------------------------------------------

const _deadStreamsStorageKey = 'harbor.dead-streams.v1';
const Duration deadStreamsDefaultTtl = Duration(days: 7);
const Duration deadStreamsStubTtl = Duration(hours: 4);
const Duration deadStreamsShortPlayback = Duration(seconds: 180);
const Duration _deadStreamsShortRuntimeFloor = Duration(seconds: 90);

final Map<String, Map<String, dynamic>> _deadStreamsCache = {};
bool _deadStreamsLoaded = false;

Future<void> ensureDeadStreamsLoaded() async {
  if (_deadStreamsLoaded) return;
  _deadStreamsLoaded = true;
  final preferences = await SharedPreferences.getInstance();
  final raw = preferences.getString(_deadStreamsStorageKey);
  if (raw == null || raw.isEmpty) return;
  try {
    final decoded = json.decode(raw);
    if (decoded is! Map) return;
    decoded.forEach((key, value) {
      if (key is String && value is Map) {
        _deadStreamsCache[key] = Map<String, dynamic>.from(value);
      }
    });
  } catch (_) {}
}

/// Harbor streamFingerprint: hash+file, else url, else addon+title.
String? deadStreamFingerprint({
  String? infoHash,
  int? fileIdx,
  String? url,
  String? addonId,
  String? title,
}) {
  if (infoHash != null && infoHash.isNotEmpty) {
    return 'h:${infoHash.toLowerCase()}:${fileIdx ?? ''}';
  }
  if (url != null && url.isNotEmpty) return 'u:$url';
  if ((addonId != null && addonId.isNotEmpty) &&
      (title != null && title.isNotEmpty)) {
    return 't:$addonId:$title';
  }
  return null;
}

/// The fingerprint keys a stream matches against (itself + the bare hash).
List<String> deadStreamKeys({
  String? infoHash,
  int? fileIdx,
  String? url,
  String? addonId,
  String? title,
}) {
  final keys = <String>[];
  final id = deadStreamFingerprint(
    infoHash: infoHash,
    fileIdx: fileIdx,
    url: url,
    addonId: addonId,
    title: title,
  );
  if (id != null) keys.add(id);
  if (infoHash != null && infoHash.isNotEmpty) {
    keys.add('h:${infoHash.toLowerCase()}:');
  }
  return keys;
}

/// Harbor isStreamDead (sync against the in-memory cache).
bool isStreamDead({
  String? infoHash,
  int? fileIdx,
  String? url,
  String? addonId,
  String? title,
}) {
  final keys = deadStreamKeys(
    infoHash: infoHash,
    fileIdx: fileIdx,
    url: url,
    addonId: addonId,
    title: title,
  );
  if (keys.isEmpty) return false;
  final now = DateTime.now().millisecondsSinceEpoch;
  var expired = false;
  for (final key in keys) {
    final entry = _deadStreamsCache[key];
    if (entry == null) continue;
    final ts = (entry['ts'] as num?)?.toInt() ?? 0;
    final ttl = (entry['ttl'] as num?)?.toInt() ??
        deadStreamsDefaultTtl.inMilliseconds;
    if (now - ts > ttl) {
      _deadStreamsCache.remove(key);
      expired = true;
      continue;
    }
    if (expired) unawaited(_persistDeadStreams());
    return true;
  }
  if (expired) unawaited(_persistDeadStreams());
  return false;
}

/// Harbor markStreamDead.
Future<void> markStreamDead({
  String? infoHash,
  int? fileIdx,
  String? url,
  String? addonId,
  String? title,
  required String reason,
  Duration? ttl,
}) async {
  final id = deadStreamFingerprint(
    infoHash: infoHash,
    fileIdx: fileIdx,
    url: url,
    addonId: addonId,
    title: title,
  );
  if (id == null) return;
  _deadStreamsCache[id] = {
    'ts': DateTime.now().millisecondsSinceEpoch,
    'reason': reason,
    if (ttl != null) 'ttl': ttl.inMilliseconds,
  };
  await _persistDeadStreams();
}

Future<void> _persistDeadStreams() async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString(
    _deadStreamsStorageKey,
    json.encode(_deadStreamsCache),
  );
}

/// Harbor shouldFlagAsStub: playback that dies far shorter than the runtime
/// (or with far fewer bytes than advertised) is a fake source.
bool shouldFlagAsStub({
  required int durationSec,
  int? runtimeMinutes,
  int? bytesAdvertised,
}) {
  if (durationSec <= 0 || durationSec >= deadStreamsShortPlayback.inSeconds) {
    return false;
  }
  final runtimeSec = runtimeMinutes != null && runtimeMinutes > 0
      ? runtimeMinutes * 60
      : null;
  if (runtimeSec != null && runtimeSec < _deadStreamsShortRuntimeFloor.inSeconds) {
    return false;
  }
  if (bytesAdvertised != null &&
      bytesAdvertised > 0 &&
      bytesAdvertised < 100 * 1024 * 1024) {
    return false;
  }
  return true;
}

/// Harbor clearDeadStreams (exposed for future settings row).
Future<void> clearDeadStreams() async {
  _deadStreamsCache.clear();
  final preferences = await SharedPreferences.getInstance();
  await preferences.remove(_deadStreamsStorageKey);
}
