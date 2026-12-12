/// Harbor's Stremio account + cloud watch-state sync, ported 1:1
/// (src/lib/stremio.ts, stremio-watched.ts, stremio-watched-sync.ts,
/// stremio-watched-pull.ts, stremio-write-queue.ts, stremio-item-lock.ts):
/// email sign-in against api.strem.io, the browser sign-in flow for
/// Facebook/Apple accounts, the libraryItem datastore, the watched-bitfield
/// codec (canonical episode order + deflate + anchored base64), the
/// serialized write queue, and the two-way watch-state reconciliation.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

const _api = 'https://api.strem.io/api';
const stremioCwFinishedRatio = 0.9;

Future<dynamic> _call(String path, Map<String, dynamic> body) async {
  final response = await http
      .post(
        Uri.parse('$_api/$path'),
        headers: const {'Content-Type': 'application/json'},
        body: json.encode(body),
      )
      .timeout(const Duration(seconds: 20));
  Map<String, dynamic> node;
  try {
    final decoded = jsonDecode(response.body);
    if (decoded is Map<String, dynamic>) {
      node = decoded;
    } else {
      throw Exception('stremio $path: invalid response');
    }
  } catch (_) {
    throw Exception('stremio $path ${response.statusCode}: invalid response');
  }
  if (node['error'] != null) {
    final error = node['error'];
    final message = error is Map
        ? (error['message'] ?? 'Request failed')
        : 'Request failed';
    throw Exception('stremio $path: $message');
  }
  if (response.statusCode != 200) {
    throw Exception('stremio $path failed (${response.statusCode})');
  }
  return node['result'];
}

// ---------------------------------------------------------------------------
// Models (stremio.ts LibraryItem)
// ---------------------------------------------------------------------------

class StremioUser {
  const StremioUser({required this.id, required this.email, this.fullname});

  final String id;
  final String email;
  final String? fullname;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    if (fullname != null) 'fullname': fullname,
  };

  factory StremioUser.fromJson(Map<String, dynamic> json) => StremioUser(
    id: json['id']?.toString() ?? '',
    email: json['email']?.toString() ?? '',
    fullname: json['fullname']?.toString(),
  );
}

class StremioLibraryItem {
  StremioLibraryItem({
    required this.id,
    required this.type,
    required this.name,
    this.poster,
    this.background,
    required this.removed,
    required this.temp,
    required this.ctime,
    required this.mtime,
    this.posterShape,
    this.timeOffset = 0,
    this.duration = 0,
    this.timeWatched = 0,
    this.overallTimeWatched = 0,
    this.timesWatched = 0,
    this.flaggedWatched = 0,
    this.videoId,
    this.watched,
    this.lastWatched,
    this.behaviorHints = const {},
  });

  final String id;
  final String type;
  final String name;
  final String? poster;
  final String? background;
  final String? posterShape;
  final bool removed;
  final bool temp;
  final String ctime;
  final String mtime;
  final Map<String, dynamic> behaviorHints;

  // state
  final int timeOffset;
  final int duration;
  final int timeWatched;
  final int overallTimeWatched;
  final int timesWatched;
  final int flaggedWatched;
  final String? videoId;

  /// The watched bitfield, exactly as Stremio stores it.
  final String? watched;
  final String? lastWatched;

  int get mtimeMs {
    final parsed = int.tryParse(mtime);
    if (parsed != null) return parsed;
    return DateTime.tryParse(mtime)?.millisecondsSinceEpoch ?? 0;
  }

  Map<String, dynamic> toJson() => {
    '_id': id,
    'type': type,
    'name': name,
    'poster': poster,
    'background': background,
    if (posterShape != null) 'posterShape': posterShape,
    'behaviorHints': behaviorHints,
    'removed': removed,
    'temp': temp,
    '_ctime': ctime,
    '_mtime': mtime,
    'state': {
      'timeOffset': timeOffset,
      'duration': duration,
      'timeWatched': timeWatched,
      'overallTimeWatched': overallTimeWatched,
      'timesWatched': timesWatched,
      'flaggedWatched': flaggedWatched,
      'video_id': videoId,
      'watched': watched,
      'lastWatched': lastWatched,
    },
  };

  factory StremioLibraryItem.fromJson(Map<String, dynamic> json) {
    final state = json['state'] is Map<String, dynamic>
        ? json['state'] as Map<String, dynamic>
        : const <String, dynamic>{};
    int n(Object? value) => value is num ? value.toInt() : 0;
    String? s(Object? value) =>
        value is String && value.isNotEmpty ? value : null;
    return StremioLibraryItem(
      id: json['_id']?.toString() ?? '',
      type: json['type']?.toString() ?? 'movie',
      name: json['name']?.toString() ?? '',
      poster: s(json['poster']),
      background: s(json['background']),
      posterShape: s(json['posterShape']),
      removed: json['removed'] == true,
      temp: json['temp'] == true,
      ctime: json['_ctime']?.toString() ?? '',
      mtime: json['_mtime']?.toString() ?? '',
      timeOffset: n(state['timeOffset']),
      duration: n(state['duration']),
      timeWatched: n(state['timeWatched']),
      overallTimeWatched: n(state['overallTimeWatched']),
      timesWatched: n(state['timesWatched']),
      flaggedWatched: n(state['flaggedWatched']),
      videoId: s(state['video_id']),
      watched: s(state['watched']),
      lastWatched: s(state['lastWatched']),
      behaviorHints:
          (json['behaviorHints'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }
}

bool stremioIsSeriesType(String type) =>
    type == 'series' || type == 'tv' || type == 'channel';

bool stremioMovieWatched(StremioLibraryItem? item) {
  if (item == null) return false;
  return item.flaggedWatched > 0 || item.timesWatched > 0;
}

// ---------------------------------------------------------------------------
// Identity rules (stremio.ts CLOUD_OK / ANIME_CLOUD_ID / cloudWriteId)
// ---------------------------------------------------------------------------

final RegExp stremioCloudOk = RegExp(
  r'^(tt\d|kitsu:|mal:|anilist:|anidb:|tmdb:)',
);
final RegExp stremioAnimeCloudId = RegExp(r'^(kitsu|mal|anilist|anidb):');

String? stremioCloudWriteId(String metaId, String? resolved, bool verified) {
  if (metaId.startsWith('tt')) return metaId;
  if (stremioAnimeCloudId.hasMatch(metaId)) return null;
  if (verified && resolved != null && resolved.startsWith('tt'))
    return resolved;
  return stremioCloudOk.hasMatch(metaId) ? metaId : null;
}

// ---------------------------------------------------------------------------
// Item lock (stremio-item-lock.ts) — serializes writes per item id.
// ---------------------------------------------------------------------------

final Map<String, Future<void>> _stremioLockChains = {};

Future<T> stremioWithItemLock<T>(String id, Future<T> Function() fn) {
  final prev = _stremioLockChains[id] ?? Future<void>.value();
  final run = prev.catchError((_) {}).then((_) => fn());
  final settled = run.then<void>((_) {}, onError: (_) {});
  _stremioLockChains[id] = settled;
  return run;
}

// ---------------------------------------------------------------------------
// The watched-bitfield codec (stremio-watched.ts)
// ---------------------------------------------------------------------------

class _CinemetaVideo {
  const _CinemetaVideo({
    required this.id,
    this.season,
    this.episode,
    this.released,
  });

  final String id;
  final int? season;
  final int? episode;
  final String? released;
}

int _ordKey(int? v) => v ?? -0x7fffffffffffffff;

int _releasedMs(_CinemetaVideo v) {
  final r = v.released;
  if (r == null) return -0x7fffffffffffffff;
  final t = DateTime.tryParse(r)?.toUtc();
  return t?.millisecondsSinceEpoch ?? -0x7fffffffffffffff;
}

/// Stremio (library_item.rs) indexes the watched bitfield against videos
/// sorted by (season, episode, released); bit i is the position in THAT
/// order. We must match it or checkmarks land on the wrong episode
/// cross-client.
List<_CinemetaVideo> _canonicalVideoOrder(List<_CinemetaVideo> videos) {
  final sorted = [...videos];
  sorted.sort((a, b) {
    final s = _ordKey(a.season).compareTo(_ordKey(b.season));
    if (s != 0) return s;
    final e = _ordKey(a.episode).compareTo(_ordKey(b.episode));
    if (e != 0) return e;
    return _releasedMs(a).compareTo(_releasedMs(b));
  });
  return sorted;
}

Uint8List _zlibDeflate(Uint8List bytes) =>
    Uint8List.fromList(zlib.encode(bytes));

Uint8List _zlibInflate(Uint8List bytes) =>
    Uint8List.fromList(zlib.decode(bytes));

String? stremioEncodeWatchedEpisodes(
  Set<String> watchedKeys,
  List<_CinemetaVideo>? videos,
) {
  if (videos == null || videos.isEmpty) return null;
  final sorted = _canonicalVideoOrder(videos);
  final bytes = Uint8List((sorted.length + 7) ~/ 8);
  var lastWatched = -1;
  for (var i = 0; i < sorted.length; i++) {
    final v = sorted[i];
    if (v.season != null &&
        v.episode != null &&
        watchedKeys.contains('${v.season}:${v.episode}')) {
      bytes[i >> 3] |= 1 << (i & 7);
      lastWatched = i;
    }
  }
  String b64;
  try {
    b64 = base64.encode(_zlibDeflate(bytes));
  } catch (_) {
    return null;
  }
  final anchorIdx = lastWatched < 0 ? 0 : lastWatched;
  final anchorVideoId = sorted[anchorIdx].id;
  if (anchorVideoId.isEmpty) return null;
  return '$anchorVideoId:${anchorIdx + 1}:$b64';
}

Set<String> stremioDecodeWatchedEpisodes(
  String? watchedField,
  List<_CinemetaVideo>? videos, {
  bool strict = false,
}) {
  final keys = <String>{};
  if (watchedField == null ||
      watchedField.isEmpty ||
      videos == null ||
      videos.isEmpty)
    return keys;
  final parts = watchedField.split(':');
  if (parts.length < 3) {
    if (strict) throw Exception('The saved watched state is malformed.');
    return keys;
  }
  final b64 = parts[parts.length - 1];
  final anchorLength = int.tryParse(parts[parts.length - 2]);
  final anchorVideoId = parts.sublist(0, parts.length - 2).join(':');
  if (anchorLength == null || anchorLength <= 0) {
    if (strict)
      throw Exception('The saved watched state has an invalid anchor.');
    return keys;
  }
  Uint8List bytes;
  try {
    bytes = _zlibInflate(base64.decode(b64));
  } catch (_) {
    if (strict)
      throw Exception('The saved watched state could not be decoded.');
    return keys;
  }
  bool bit(int i) =>
      i >= 0 && i < bytes.length * 8 && (bytes[i >> 3] & (1 << (i & 7))) != 0;
  final sorted = _canonicalVideoOrder(videos);
  final anchorIdx = sorted.indexWhere((v) => v.id == anchorVideoId);
  if (strict && (anchorIdx < 0 || anchorLength > bytes.length * 8)) {
    throw Exception(
      'The saved watched state cannot be aligned with this episode list.',
    );
  }
  final offset = anchorLength - anchorIdx - 1;
  for (var i = 0; i < sorted.length; i++) {
    final v = sorted[i];
    if (v.season != null && v.episode != null && bit(i + offset)) {
      keys.add('${v.season}:${v.episode}');
    }
  }
  return keys;
}

/// Cinemeta meta: the episode list Stremio's bitfield is indexed against.
/// Keyless, exactly as Harbor fetches it.
Future<List<_CinemetaVideo>?> stremioCinemetaVideos(
  String imdbId, {
  bool isSeries = true,
}) async {
  if (!imdbId.startsWith('tt')) return null;
  try {
    final response = await http
        .get(
          Uri.parse(
            'https://v3-cinemeta.strem.io/${isSeries ? 'series' : 'movie'}/$imdbId.json',
          ),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) return null;
    final body = jsonDecode(response.body);
    if (body is! Map<String, dynamic>) return null;
    final videos = body['videos'];
    if (videos is! List) return null;
    return [
      for (final entry in videos)
        if (entry is Map<String, dynamic>)
          _CinemetaVideo(
            id: entry['id']?.toString() ?? '',
            season: entry['season'] is num
                ? (entry['season'] as num).toInt()
                : null,
            episode: entry['episode'] is num
                ? (entry['episode'] as num).toInt()
                : null,
            released:
                entry['released']?.toString() ??
                entry['firstAired']?.toString(),
          ),
    ];
  } catch (_) {
    return null;
  }
}

// ---------------------------------------------------------------------------
// The service
// ---------------------------------------------------------------------------

/// One pending library write (stremio-write-queue.ts Pending).
class _PendingWrite {
  _PendingWrite({required this.authKey, required this.item});

  final String authKey;
  final StremioLibraryItem item;
}

class StremioAccountService {
  StremioAccountService._();
  static final StremioAccountService instance = StremioAccountService._();

  static const _sessionKey = 'stremio_account_session_v1';
  static const _writeQueueKey = 'stremio_write_queue_v1';
  static const _watchedStoreKey = 'stremio_watched_marks_v1';
  static const _unwatchedAtKey = 'stremio_watched_unwatched_at_v1';
  static const _freshKey = 'stremio_watched_fresh_v1';
  static const _imdbMapKey = 'stremio_imdb_map_v1';
  static const _freshCap = 300;

  final ValueNotifier<StremioUser?> session = ValueNotifier(null);
  String? _authKey;
  SharedPreferences? _prefs;
  bool _loaded = false;
  Timer? _flushTimer;
  bool _pullRunning = false;

  /// The library cache (stremio.ts libraryIfChanged).
  ({String authKey, String sig, int at, List<StremioLibraryItem> items})?
  _libraryCache;

  /// The write queue (stremio-write-queue.ts).
  final Map<String, _PendingWrite> _queue = {};
  bool _queueLoaded = false;

  /// External watched marks this service owns, in the watched-mark key
  /// format the app reads (`title:movie:imdb:tt…` /
  /// `episode:series:imdb:tt…:s2:e3`, plus their tmdb twins when resolved).
  final ValueNotifier<Set<String>> watchedMarks = ValueNotifier(
    const <String>{},
  );
  final Map<String, int> unwatchedAt = {};

  /// The fresh layer (stremio-watched-sync.ts): the most recent known cloud
  /// watched field per canonical id, so the pull never clobbers a fresher
  /// push.
  final Map<String, ({String watched, int mtime})> freshWatched = {};

  /// imdb → tmdb id cache for the external-key translation.
  final Map<String, int> imdbToTmdb = {};

  bool get isSignedIn => _authKey != null && session.value != null;
  String? get authKey => _authKey;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_sessionKey);
    if (raw != null) {
      try {
        final node = jsonDecode(raw) as Map<String, dynamic>;
        _authKey = node['authKey']?.toString();
        session.value = StremioUser.fromJson(
          (node['user'] as Map?)?.cast<String, dynamic>() ?? const {},
        );
      } catch (_) {}
    }
    _restoreWatchedStore();
    _loadQueue();
    if (isSignedIn) _startFlusher();
  }

  Future<void> _saveSession() async {
    final user = session.value;
    if (_authKey == null || user == null) {
      await _prefs?.remove(_sessionKey);
      return;
    }
    await _prefs?.setString(
      _sessionKey,
      json.encode({'authKey': _authKey, 'user': user.toJson()}),
    );
  }

  Future<void> signOut() async {
    final key = _authKey;
    _authKey = null;
    session.value = null;
    watchedMarks.value = const {};
    unwatchedAt.clear();
    _libraryCache = null;
    freshWatched.clear();
    _flushTimer?.cancel();
    _flushTimer = null;
    await _saveSession();
    try {
      await _prefs?.remove(_watchedStoreKey);
      await _prefs?.remove(_unwatchedAtKey);
      await _prefs?.remove(_freshKey);
    } catch (_) {}
    if (key != null) {
      try {
        await _call('logout', {'authKey': key});
      } catch (_) {}
    }
  }

  /// Harbor's email sign-in (auth-modal → stremio.ts login()).
  Future<StremioUser> login(String email, String password) async {
    final result = await _call('login', {
      'email': email,
      'password': password,
      'facebook': false,
    });
    final node = result is Map<String, dynamic> ? result : null;
    final authKey = node?['authKey']?.toString();
    if (authKey == null || authKey.isEmpty)
      throw Exception('Stremio rejected that sign-in.');
    final userNode = node != null && node['user'] is Map
        ? (node['user'] as Map).cast<String, dynamic>()
        : null;
    final user = userNode != null
        ? StremioUser.fromJson(userNode)
        : await getUser(authKey);
    _authKey = authKey;
    session.value = user;
    await _saveSession();
    _startFlusher();
    unawaited(prewarmPull());
    return user;
  }

  Future<StremioUser> getUser(String key) async {
    final result = await _call('getUser', {'authKey': key});
    if (result is! Map<String, dynamic>)
      throw Exception('Stremio did not return the account.');
    return StremioUser(
      id: result['_id']?.toString() ?? '',
      email: result['email']?.toString() ?? '',
      fullname: result['fullname']?.toString(),
    );
  }

  /// Harbor's browser sign-in (stremio-auth.ts): open stremio.com's login
  /// with a localhost callback, capture the key the redirect carries. Works
  /// with email, Facebook and Apple accounts.
  Future<void> startBrowserAuth() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    final loginUrl =
        'https://www.stremio.com/login?appName=Nexthub'
        '&appCallback=${Uri.encodeComponent('http://127.0.0.1:$port/cb')}';
    try {
      final launched = await launchUrl(
        Uri.parse(loginUrl),
        mode: LaunchMode.externalApplication,
      );
      if (!launched) throw Exception('The browser did not open. Try again.');
      HttpRequest request;
      try {
        request = await server.firstWhere(
          (request) => request.uri.path == '/cb' || request.uri.path == '/',
        );
      } on StateError {
        throw Exception('The sign-in did not come back to the app.');
      }
      final key =
          request.uri.queryParameters['key'] ??
          request.uri.queryParameters['token'] ??
          request.uri.queryParameters['authKey'] ??
          '';
      request.response.statusCode = 200;
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        '<html><body style="background:#0b0a14;color:#fff;font-family:sans-serif;'
        'display:flex;align-items:center;justify-content:center;height:100%">'
        '<p>You can close this tab and return to the app.</p></body></html>',
      );
      await request.response.close();
      if (key.isEmpty || key.length < 16) {
        throw Exception('The sign-in redirect carried no account key.');
      }
      final user = await getUser(key);
      _authKey = key;
      session.value = user;
      await _saveSession();
      _startFlusher();
      unawaited(prewarmPull());
    } finally {
      await server.close(force: true);
    }
  }

  // -- library datastore (stremio.ts) ---------------------------------------

  Future<List<StremioLibraryItem>> library() async {
    final key = _authKey;
    if (key == null) return const [];
    final ids = await _call('datastoreMeta', {
      'authKey': key,
      'collection': 'libraryItem',
    });
    if (ids is! List || ids.isEmpty) return const [];
    return _datastoreGet(key, [
      for (final id in ids)
        if (id is List && id.isNotEmpty) id.first,
    ]);
  }

  Future<List<StremioLibraryItem>> _datastoreGet(
    String key,
    List<dynamic> ids,
  ) async {
    final result = await _call('datastoreGet', {
      'authKey': key,
      'collection': 'libraryItem',
      'ids': ids,
      'all': true,
    });
    if (result is! List) return const [];
    return [
      for (final entry in result)
        if (entry is Map<String, dynamic>) StremioLibraryItem.fromJson(entry),
    ];
  }

  /// libraryIfChanged: meta first, a stable signature over (id, mtime), and a
  /// 5-minute force-refetch window.
  Future<List<StremioLibraryItem>> libraryIfChanged() async {
    final key = _authKey;
    if (key == null) return const [];
    final ids = await _call('datastoreMeta', {
      'authKey': key,
      'collection': 'libraryItem',
    });
    if (ids is! List || ids.isEmpty) {
      _libraryCache = null;
      return const [];
    }
    final sig = [
      for (final id in ids)
        if (id is List && id.length >= 2) '${id.first}:${id[1]}',
    ].join('|');
    final hit = _libraryCache;
    if (hit != null &&
        hit.authKey == key &&
        hit.sig == sig &&
        DateTime.now().millisecondsSinceEpoch - hit.at < 300000) {
      return hit.items;
    }
    final items = await _datastoreGet(key, [
      for (final id in ids)
        if (id is List && id.isNotEmpty) id.first,
    ]);
    _libraryCache = (
      authKey: key,
      sig: sig,
      at: DateTime.now().millisecondsSinceEpoch,
      items: items,
    );
    return items;
  }

  Future<StremioLibraryItem?> libraryGetOneStrict(String key, String id) async {
    final result = await _call('datastoreGet', {
      'authKey': key,
      'collection': 'libraryItem',
      'ids': [id],
      'all': false,
    });
    if (result is! List) return null;
    for (final entry in result) {
      if (entry is Map<String, dynamic> && entry['_id']?.toString() == id) {
        return StremioLibraryItem.fromJson(entry);
      }
    }
    return null;
  }

  Future<void> libraryPut(String key, StremioLibraryItem item) async {
    if (stremioAnimeCloudId.hasMatch(item.id) && item.removed != true) return;
    await _call('datastorePut', {
      'authKey': key,
      'collection': 'libraryItem',
      'changes': [item.toJson()],
    });
  }

  /// saveStremioBookmark: an explicit bookmark, keeping playback/history.
  Future<void> saveStremioBookmark(
    String key,
    String id, {
    String? type,
    String? name,
    String? poster,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    StremioLibraryItem? existing;
    try {
      existing = await libraryGetOneStrict(key, id);
    } catch (_) {
      return;
    }
    if (existing != null) {
      await libraryPut(
        key,
        StremioLibraryItem(
          id: existing.id,
          type: existing.type,
          name: existing.name,
          poster: existing.poster,
          background: existing.background,
          removed: false,
          temp: false,
          ctime: existing.ctime,
          mtime: now,
          posterShape: existing.posterShape,
          timeOffset: existing.timeOffset,
          duration: existing.duration,
          timeWatched: existing.timeWatched,
          overallTimeWatched: existing.overallTimeWatched,
          timesWatched: existing.timesWatched,
          flaggedWatched: existing.flaggedWatched,
          videoId: existing.videoId,
          watched: existing.watched,
          lastWatched: existing.lastWatched,
          behaviorHints: existing.behaviorHints,
        ),
      );
      return;
    }
    final item = StremioLibraryItem(
      id: id,
      name: name ?? '',
      type: type != null && stremioIsSeriesType(type) ? 'series' : 'movie',
      poster: poster,
      removed: false,
      temp: false,
      ctime: now,
      mtime: now,
      lastWatched: null,
    );
    await libraryPut(key, item);
  }

  /// removeStremioBookmark: removing a bookmark keeps playback/history, like
  /// a title watched without saving it.
  Future<void> removeStremioBookmark(String key, String id) async {
    StremioLibraryItem? existing;
    try {
      existing = await libraryGetOneStrict(key, id);
    } catch (_) {
      return;
    }
    if (existing == null || existing.removed) return;
    await libraryPut(
      key,
      StremioLibraryItem(
        id: existing.id,
        type: existing.type,
        name: existing.name,
        poster: existing.poster,
        background: existing.background,
        removed: true,
        temp: true,
        ctime: existing.ctime,
        mtime: DateTime.now().toUtc().toIso8601String(),
        posterShape: existing.posterShape,
        timeOffset: existing.timeOffset,
        duration: existing.duration,
        timeWatched: existing.timeWatched,
        overallTimeWatched: existing.overallTimeWatched,
        timesWatched: existing.timesWatched,
        flaggedWatched: existing.flaggedWatched,
        videoId: existing.videoId,
        watched: existing.watched,
        lastWatched: existing.lastWatched,
        behaviorHints: existing.behaviorHints,
      ),
    );
  }

  // -- the write queue (stremio-write-queue.ts) ------------------------------

  void _loadQueue() {
    if (_queueLoaded) return;
    _queueLoaded = true;
    try {
      final raw = _prefs?.getString(_writeQueueKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final entry in decoded) {
        if (entry is! Map<String, dynamic>) continue;
        final itemNode = entry['item'];
        final authKey = entry['authKey']?.toString();
        if (itemNode is! Map<String, dynamic> || authKey == null) continue;
        final item = StremioLibraryItem.fromJson(itemNode);
        _queue[json.encode([authKey, item.id])] = _PendingWrite(
          authKey: authKey,
          item: item,
        );
      }
    } catch (_) {}
  }

  void _persistQueue() {
    try {
      _prefs?.setString(
        _writeQueueKey,
        json.encode([
          for (final pending in _queue.values)
            {'authKey': pending.authKey, 'item': pending.item.toJson()},
        ]),
      );
    } catch (_) {}
  }

  /// Queued watched state, so the pull never reads a stale cloud field while
  /// a write is still pending.
  ({String? watched, int flaggedWatched, int mtime})? queuedWatched(String id) {
    _loadQueue();
    final pending = _queue[json.encode([_authKey ?? '', id])];
    if (pending == null) return null;
    return (
      watched: (pending.item.watched?.isEmpty ?? true)
          ? null
          : pending.item.watched,
      flaggedWatched: pending.item.flaggedWatched,
      mtime: pending.item.mtimeMs,
    );
  }

  /// cloudLibraryPut: write through; on failure park the write in the queue,
  /// newest-wins, so it flushes later.
  Future<bool> cloudLibraryPut(String key, StremioLibraryItem item) async {
    _loadQueue();
    final queueKey = json.encode([key, item.id]);
    final queuedAtStart = _queue[queueKey];
    try {
      await libraryPut(key, item);
      final queued = _queue[queueKey];
      if (queued != null &&
          queued == queuedAtStart &&
          queued.item.mtimeMs <= item.mtimeMs) {
        _queue.remove(queueKey);
        _persistQueue();
      }
      return true;
    } catch (_) {
      final existing = _queue[queueKey];
      if (existing == null || item.mtimeMs >= existing.item.mtimeMs) {
        _queue[queueKey] = _PendingWrite(authKey: key, item: item);
        _persistQueue();
      }
      return false;
    }
  }

  /// flushWriteQueue: a queued write only survives if the cloud item is
  /// older than it; queued playback progress preserves the current explicit
  /// bookmark state.
  Future<void> flushWriteQueue() async {
    _loadQueue();
    if (_queue.isEmpty) return;
    for (final pending in [..._queue.values]) {
      final queueKey = json.encode([pending.authKey, pending.item.id]);
      try {
        StremioLibraryItem? remote;
        try {
          remote = await libraryGetOneStrict(pending.authKey, pending.item.id);
        } catch (_) {
          continue;
        }
        if (_queue[queueKey] != pending) continue;
        final remoteSec = (remote != null ? remote.mtimeMs : 0) ~/ 1000;
        final queuedSec = pending.item.mtimeMs ~/ 1000;
        if (remoteSec >= queuedSec) {
          _queue.remove(queueKey);
          continue;
        }
        final removed = remote != null ? remote.removed : true;
        final temp = removed || (remote != null ? remote.temp : true);
        await libraryPut(
          pending.authKey,
          StremioLibraryItem(
            id: pending.item.id,
            type: pending.item.type,
            name: pending.item.name,
            poster: pending.item.poster,
            background: pending.item.background,
            posterShape: pending.item.posterShape,
            removed: removed,
            temp: temp,
            ctime: pending.item.ctime,
            mtime: pending.item.mtime,
            timeOffset: pending.item.timeOffset,
            duration: pending.item.duration,
            timeWatched: pending.item.timeWatched,
            overallTimeWatched: pending.item.overallTimeWatched,
            timesWatched: pending.item.timesWatched,
            flaggedWatched: pending.item.flaggedWatched,
            videoId: pending.item.videoId,
            watched: pending.item.watched,
            lastWatched: pending.item.lastWatched,
            behaviorHints: pending.item.behaviorHints,
          ),
        );
        _queue.remove(queueKey);
      } catch (_) {}
    }
    _persistQueue();
  }

  void _startFlusher() {
    if (_flushTimer != null) return;
    if (_queue.isNotEmpty) unawaited(flushWriteQueue());
    _flushTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      unawaited(flushWriteQueue());
    });
  }

  // -- the watched-sync push (stremio-watched-sync.ts) -----------------------

  void _setFresh(String id, String watched, int mtime) {
    freshWatched[id] = (watched: watched, mtime: mtime);
    if (freshWatched.length > _freshCap) {
      final sorted = freshWatched.entries.toList()
        ..sort((a, b) => a.value.mtime.compareTo(b.value.mtime));
      for (final entry in sorted.take(freshWatched.length - _freshCap)) {
        freshWatched.remove(entry.key);
      }
    }
    _persistFresh();
  }

  void _persistFresh() {
    try {
      _prefs?.setString(
        _freshKey,
        json.encode({
          for (final entry in freshWatched.entries)
            entry.key: {
              'watched': entry.value.watched,
              'mtime': entry.value.mtime,
            },
        }),
      );
    } catch (_) {}
  }

  void _restoreWatchedStore() {
    try {
      final raw = _prefs?.getString(_watchedStoreKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          watchedMarks.value = decoded.whereType<String>().toSet();
        }
      }
      final unw = _prefs?.getString(_unwatchedAtKey);
      if (unw != null) {
        final decoded = jsonDecode(unw);
        if (decoded is Map<String, dynamic>) {
          decoded.forEach((key, value) {
            final ms = value is num ? value.toInt() : null;
            if (ms != null) unwatchedAt[key] = ms;
          });
        }
      }
      final fresh = _prefs?.getString(_freshKey);
      if (fresh != null) {
        final decoded = jsonDecode(fresh);
        if (decoded is Map<String, dynamic>) {
          decoded.forEach((key, value) {
            if (value is Map<String, dynamic> && value['watched'] is String) {
              freshWatched[key] = (
                watched: value['watched'] as String,
                mtime: value['mtime'] is num
                    ? (value['mtime'] as num).toInt()
                    : 0,
              );
            }
          });
        }
      }
      final map = _prefs?.getString(_imdbMapKey);
      if (map != null) {
        final decoded = jsonDecode(map);
        if (decoded is Map<String, dynamic>) {
          decoded.forEach((key, value) {
            final tmdb = value is num ? value.toInt() : null;
            if (tmdb != null) imdbToTmdb[key] = tmdb;
          });
        }
      }
    } catch (_) {}
  }

  Future<void> _persistWatchedStore() async {
    try {
      await _prefs?.setString(
        _watchedStoreKey,
        json.encode(watchedMarks.value.toList()),
      );
      await _prefs?.setString(
        _unwatchedAtKey,
        json.encode({for (final e in unwatchedAt.entries) e.key: e.value}),
      );
      await _prefs?.setString(
        _imdbMapKey,
        json.encode({for (final e in imdbToTmdb.entries) e.key: e.value}),
      );
    } catch (_) {}
  }

  /// Is this title watched on the Stremio cloud? The mark strings use the
  /// watched-mark identity format; a local unmark wins until the title moves
  /// forward again.
  bool stremioWatchedMark(String mark, {int remoteMtime = 0}) {
    if (!isSignedIn) return false;
    final override = unwatchedAt[mark];
    if (override != null && override >= remoteMtime) return false;
    return watchedMarks.value.contains(mark);
  }

  Future<void> rememberLocalUnwatched(String mark) async {
    unwatchedAt[mark] = DateTime.now().millisecondsSinceEpoch;
    await _persistWatchedStore();
  }

  /// putWithState: read-modify-write under the item lock, merged state,
  /// newest mtime.
  Future<bool> _putWithState(
    String key,
    String canonicalId, {
    required String type,
    required String name,
    String? poster,
    String? background,
    required StremioLibraryItem Function(StremioLibraryItem? base) patch,
  }) {
    return stremioWithItemLock(canonicalId, () async {
      StremioLibraryItem? base;
      try {
        base = await libraryGetOneStrict(key, canonicalId);
      } catch (_) {
        return false;
      }
      final now = DateTime.now().toUtc().toIso8601String();
      final next = patch(base);
      final name2 = (base?.name.trim().isNotEmpty == true ? base!.name : name)
          .trim();
      if (name2.isEmpty) return false;
      final item = StremioLibraryItem(
        id: canonicalId,
        type: base?.type ?? type,
        name: name2,
        poster: poster ?? base?.poster,
        background: background ?? base?.background,
        posterShape:
            (base?.posterShape == 'square' ||
                base?.posterShape == 'landscape' ||
                base?.posterShape == 'poster')
            ? base!.posterShape
            : 'poster',
        removed: base?.removed == true,
        // Recording watched state does not create an explicit bookmark.
        temp: base != null ? base.removed || base.temp : true,
        ctime: base?.ctime ?? now,
        mtime: now,
        timeOffset: next.timeOffset,
        duration: next.duration,
        timeWatched: next.timeWatched,
        overallTimeWatched: next.overallTimeWatched,
        timesWatched: next.timesWatched,
        flaggedWatched: next.flaggedWatched,
        videoId: next.videoId,
        watched: next.watched,
        lastWatched: now,
        behaviorHints: base?.behaviorHints ?? const {},
      );
      final ok = await cloudLibraryPut(key, item);
      if (ok && item.watched != null && item.watched!.isNotEmpty) {
        _setFresh(
          canonicalId,
          item.watched!,
          DateTime.now().millisecondsSinceEpoch,
        );
      }
      return ok;
    });
  }

  /// Harbor markMovieWatchedStremio.
  Future<bool> markMovieWatched(
    String canonicalId,
    bool watched, {
    String? name,
  }) async {
    final key = _authKey;
    if (key == null) return false;
    return _putWithState(
      key,
      canonicalId,
      type: 'movie',
      name: name ?? '',
      patch: (base) => StremioLibraryItem(
        id: canonicalId,
        type: 'movie',
        name: name ?? base?.name ?? '',
        removed: base?.removed == true,
        temp: base != null ? base.removed || base.temp : true,
        ctime: base?.ctime ?? DateTime.now().toUtc().toIso8601String(),
        mtime: DateTime.now().toUtc().toIso8601String(),
        flaggedWatched: watched ? 1 : 0,
        timesWatched: watched
            ? (base != null ? base.timesWatched : 0) > 0
                  ? base!.timesWatched
                  : 1
            : 0,
        videoId: base?.videoId,
        watched: base?.watched,
        lastWatched: base?.lastWatched,
        timeOffset: base?.timeOffset ?? 0,
        duration: base?.duration ?? 0,
        timeWatched: base?.timeWatched ?? 0,
        overallTimeWatched: base?.overallTimeWatched ?? 0,
      ),
    );
  }

  /// Harbor setEpisodesWatchedStremio: the server bitfield merged with the
  /// local watched/unwatched deltas, re-encoded in the canonical order.
  Future<bool> setEpisodesWatched(
    String canonicalId, {
    required List<_CinemetaVideo> videos,
    required Set<String> localWatched,
    required Set<String> localUnwatched,
    String? name,
  }) async {
    final key = _authKey;
    if (key == null) return false;
    if (stremioAnimeCloudId.hasMatch(canonicalId)) return false;
    return _putWithState(
      key,
      canonicalId,
      type: 'series',
      name: name ?? '',
      patch: (base) {
        var serverWatched = <String>{};
        try {
          serverWatched = stremioDecodeWatchedEpisodes(
            base?.watched,
            videos,
            strict: true,
          );
        } catch (_) {
          // The fresh layer first, then decode leniently.
          final fresh = freshWatched[canonicalId];
          if (fresh != null) {
            try {
              serverWatched = stremioDecodeWatchedEpisodes(
                fresh.watched,
                videos,
              );
            } catch (_) {}
          }
        }
        final merged = {...serverWatched, ...localWatched}
          ..removeAll(localUnwatched);
        final field = stremioEncodeWatchedEpisodes(merged, videos);
        return StremioLibraryItem(
          id: canonicalId,
          type: base?.type ?? 'series',
          name: name ?? base?.name ?? '',
          removed: base?.removed == true,
          temp: base != null ? base.removed || base.temp : true,
          ctime: base?.ctime ?? DateTime.now().toUtc().toIso8601String(),
          mtime: DateTime.now().toUtc().toIso8601String(),
          watched: field,
          flaggedWatched: base?.flaggedWatched ?? 0,
          timesWatched: base?.timesWatched ?? 0,
          videoId: base?.videoId,
          lastWatched: base?.lastWatched,
          timeOffset: base?.timeOffset ?? 0,
          duration: base?.duration ?? 0,
          timeWatched: base?.timeWatched ?? 0,
          overallTimeWatched: base?.overallTimeWatched ?? 0,
        );
      },
    );
  }

  // -- the addon collection (lib/addons.ts) ---------------------------------

  /// Harbor userAddons: the account's addon collection (transportUrl,
  /// transportName, manifest, flags).
  Future<List<Map<String, dynamic>>> userAddons() async {
    final key = _authKey;
    if (key == null) return const [];
    final result = await _call('addonCollectionGet', {
      'authKey': key,
      'type': 'user',
      'update': false,
    });
    if (result is! Map<String, dynamic>) return const [];
    final addons = result['addons'];
    if (addons is! List) return const [];
    return [
      for (final a in addons)
        if (a is Map<String, dynamic>) a,
    ];
  }

  /// Harbor setUserAddons: replace the account's addon collection.
  Future<bool> setUserAddons(List<Map<String, dynamic>> addons) async {
    final key = _authKey;
    if (key == null) return false;
    final result = await _call('addonCollectionSet', {
      'authKey': key,
      'type': 'user',
      'addons': addons,
    });
    return result != null;
  }

  // -- the pull (stremio-watched-pull.ts) ------------------------------------

  final Set<String> _reconciled = {};
  final Map<String, int> _lastPullMtime = {};

  /// Harbor prewarmExternalWatched + reconcileRemoteWatched: pull the
  /// library, mark movies watched, decode series bitfields into episode
  /// marks, and translate imdb keys to tmdb twins so checkmarks match
  /// TMDB-sourced plays. [applyDelta] receives the marks to add and remove
  /// (in the app's mark-key format); [seriesVideosFor] fetches the episode
  /// list a bitfield is indexed against.
  /// Injected at wiring time: the catalog's episode-list fetcher (Cinemeta
  /// is what Stremio's bitfields index against) and the imdb→tmdb bridge.
  Future<List<_CinemetaVideo>?> Function(String imdbId)? seriesVideosFor;
  Future<int?> Function(String imdbId)? tmdbIdFor;

  Future<void> prewarmPull() async {
    if (_pullRunning || !isSignedIn) return;
    _pullRunning = true;
    try {
      final items = await libraryIfChanged();
      for (final item in items) {
        if (item.removed && !item.temp) continue;
        if (stremioAnimeCloudId.hasMatch(item.id)) continue;
        final key = '${item.id}|${item.mtime}';
        if (_reconciled.contains(key)) continue;
        _reconciled.add(key);

        if (tmdbIdFor == null) continue;
        final tmdbId = item.id.startsWith('tt')
            ? await tmdbIdFor!(item.id)
            : null;
        final add = <String>[];
        final remove = <String>{};

        if (!stremioIsSeriesType(item.type)) {
          final remoteWatched = stremioMovieWatched(item);
          for (final mark in _movieMarks(item.id, tmdbId)) {
            if (remoteWatched) {
              if (!_accepted(mark, item.mtimeMs)) add.add(mark);
            } else if (watchedMarks.value.contains(mark) &&
                _unsetAllowed(item.mtimeMs, item.id)) {
              remove.add(mark);
            }
          }
        } else {
          final watched = item.watched;
          if (watched == null || watched.isEmpty) continue;
          if (!item.id.startsWith('tt')) continue;
          if (seriesVideosFor == null) continue;
          final videos = await seriesVideosFor!(item.id);
          if (videos == null || videos.isEmpty) continue;
          Set<String> keys;
          try {
            keys = stremioDecodeWatchedEpisodes(watched, videos, strict: true);
          } catch (_) {
            final fresh = freshWatched[item.id];
            if (fresh != null && fresh.mtime >= item.mtimeMs) {
              keys = stremioDecodeWatchedEpisodes(fresh.watched, videos);
            } else {
              continue;
            }
          }
          if (keys.isEmpty) continue;
          final canUnset = item.mtimeMs > (_lastPullMtime[item.id] ?? 0);
          for (final k in keys) {
            final parts = k.split(':');
            final season = int.tryParse(parts[0]);
            final episode = int.tryParse(parts[1]);
            if (season == null || episode == null) continue;
            for (final mark in _episodeMarks(
              item.id,
              tmdbId,
              season,
              episode,
            )) {
              if (!_accepted(mark, item.mtimeMs)) add.add(mark);
            }
          }
          if (canUnset) {
            for (final mark in watchedMarks.value) {
              if (!mark.startsWith('episode:') ||
                  !mark.contains(':${item.id}:'))
                continue;
              final se = _seasonEpisodeFromMark(mark);
              if (se == null || keys.contains('${se.$1}:${se.$2}')) continue;
              remove.add(mark);
            }
            _lastPullMtime[item.id] = item.mtimeMs;
          }
        }
        if (add.isNotEmpty || remove.isNotEmpty) {
          _applyDelta(add, remove);
        }
      }
      await _persistWatchedStore();
    } finally {
      _pullRunning = false;
    }
  }

  bool _accepted(String mark, int remoteMtime) {
    if (watchedMarks.value.contains(mark)) return false;
    final override = unwatchedAt[mark];
    return override == null || override < remoteMtime;
  }

  bool _unsetAllowed(int remoteMtime, String id) =>
      remoteMtime > (_lastPullMtime[id] ?? 0);

  List<String> _movieMarks(String imdbId, int? tmdbId) => [
    'title:movie:imdb:$imdbId',
    if (tmdbId != null) 'title:movie:tmdb:$tmdbId',
  ];

  List<String> _episodeMarks(
    String imdbId,
    int? tmdbId,
    int season,
    int episode,
  ) => [
    'episode:series:imdb:$imdbId:s$season:e$episode',
    if (tmdbId != null) 'episode:series:tmdb:$tmdbId:s$season:e$episode',
  ];

  (int, int)? _seasonEpisodeFromMark(String mark) {
    final match = RegExp(r':s(\d+):e(\d+)$').firstMatch(mark);
    if (match == null) return null;
    return (int.parse(match.group(1)!), int.parse(match.group(2)!));
  }

  void _applyDelta(List<String> add, Set<String> remove) {
    final next = {...watchedMarks.value};
    next.addAll(add);
    next.removeAll(remove);
    watchedMarks.value = next;
    for (final mark in add) {
      unwatchedAt.remove(mark);
    }
  }
}
