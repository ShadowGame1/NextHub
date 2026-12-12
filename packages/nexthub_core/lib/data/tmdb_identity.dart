part of 'data.dart';

// Harbor never leaves a title without an identity: meta objects carry their
// ids, and anything that arrives without one resolves against the catalog
// before it can matter (picker, detail pages, sync writes). Watch entries
// imported from Stremio/Trakt and plays started from add-on metas can reach
// this app with item.id == 0 — every TMDB lookup then silently fails and
// the picker shows no add-on sources. Resolve once, cache the answer under
// the lowercased title, and every later hop reads the same identity.

class TmdbIdentityResolution {
  const TmdbIdentityResolution(this.tmdbId, this.imdbId);
  final int tmdbId;
  final String? imdbId;
}

class TmdbIdentity {
  TmdbIdentity._();

  static const String _prefsKey = 'tmdb_identity_cache_v1';
  static final Map<String, TmdbIdentityResolution?> _memory = {};
  static final Map<String, Future<TmdbIdentityResolution?>> _inFlight = {};
  static bool _loaded = false;
  static Timer? _persistTimer;
  static final Map<String, Map<String, dynamic>> _pendingPersist = {};

  static Future<void> _ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      decoded.forEach((key, value) {
        if (key is! String || value is! Map) return;
        final tmdb = (value['tmdb'] as num?)?.toInt() ?? 0;
        if (tmdb <= 0) return;
        final imdb = value['imdb']?.toString();
        _memory[key] = TmdbIdentityResolution(
          tmdb,
          imdb != null && imdb.startsWith('tt') ? imdb : null,
        );
      });
    } catch (_) {}
  }

  /// Resolves an item without a TMDB id. Order: an IMDb id hint (watch
  /// entries carry tt… ids) is exact, otherwise a TMDB title search with
  /// the exact-name match preferred. Persisted for later sessions.
  static Future<TmdbIdentityResolution?> forItem(
    MediaItem item, {
    String? imdbHint,
  }) {
    if (tmdbApiKey.isEmpty) return Future.value(null);
    final title = item.title.trim();
    if (title.isEmpty) return Future.value(null);
    final key = '${item.isSeries ? 'tv' : 'movie'}|${title.toLowerCase()}';
    final pending = _inFlight[key];
    if (pending != null) return pending;
    final future = _resolve(key, item, imdbHint)
        .then(
          (value) => value,
          // A stalled TMDB connection must never hold the picker or the
          // repair pass: the resolution is best-effort identity work.
          onError: (_) => null,
        )
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () => Future.value(null),
        )
        // Braces on purpose: Map.remove returns the REMOVED value (this very
        // future) — an expression-bodied callback would make whenComplete
        // await the chain's own future and deadlock every await forever.
        .whenComplete(() {
          _inFlight.remove(key);
        });
    _inFlight[key] = future;
    return future;
  }

  static Future<TmdbIdentityResolution?> _resolve(
    String key,
    MediaItem item,
    String? imdbHint,
  ) async {
    await _ensureLoaded();
    final cached = _memory[key];

    TmdbIdentityResolution? resolved;
    final hint = imdbHint?.trim() ?? '';
    if (hint.startsWith('tt')) {
      resolved = await _forImdb(hint, item.isSeries);
    } else {
      // Catalog ids often arrive as 'tmdb:movie:986056' / 'tmdb:tv:42' —
      // an exact TMDB id needs no search at all.
      final tmdbMatch = RegExp(r'^tmdb:(?:movie|tv):(\d+)').firstMatch(hint);
      if (tmdbMatch != null) {
        final tmdb = int.tryParse(tmdbMatch.group(1)!) ?? 0;
        if (tmdb > 0) {
          resolved = await _withImdb(tmdb, item.isSeries, hint);
        }
      }
    }
    resolved ??= await _forTitle(item);
    _memory[key] = resolved;
    if (resolved != null) _schedulePersist(key, resolved);
    return resolved;
  }

  static Future<TmdbIdentityResolution?> _forImdb(
    String imdbId,
    bool isSeries,
  ) async {
    try {
      final response = await http
          .get(
            Uri.https('api.themoviedb.org', '/3/find/$imdbId', {
              'api_key': tmdbApiKey,
              'external_source': 'imdb_id',
            }),
          )
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      final bucket = data is Map
          ? (data[isSeries ? 'tv_results' : 'movie_results'] as List?)
          : null;
      final first = bucket?.whereType<Map>().firstOrNull;
      if (first == null) return null;
      final tmdb = (first['id'] as num?)?.toInt() ?? 0;
      if (tmdb <= 0) return null;
      return TmdbIdentityResolution(tmdb, imdbId);
    } catch (_) {
      return null;
    }
  }

  /// Wraps a known TMDB id with its IMDb id (external_ids), cached like
  /// every other identity path.
  static Future<TmdbIdentityResolution?> _withImdb(
    int tmdbId,
    bool isSeries,
    String hint,
  ) async {
    String? imdb;
    try {
      final idsResponse = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/${isSeries ? 'tv' : 'movie'}/$tmdbId/external_ids',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 7));
      if (idsResponse.statusCode == 200) {
        final ids = jsonDecode(idsResponse.body);
        if (ids is Map) {
          final value = ids['imdb_id']?.toString().trim();
          if (value != null && value.startsWith('tt')) imdb = value;
        }
      }
    } catch (_) {}
    return TmdbIdentityResolution(tmdbId, imdb);
  }

  static Future<TmdbIdentityResolution?> _forTitle(MediaItem item) async {
    final candidates = <String>[
      item.title.trim(),
      // Localized (Arabic, …) titles can search poorly against TMDB's index
      // — the language-independent original title is the second, global
      // candidate so no title is left unresolved.
      if (item.originalTitle.trim().toLowerCase() !=
          item.title.trim().toLowerCase())
        item.originalTitle.trim(),
    ];
    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;
      final resolved = await _forTitleQuery(candidate, item);
      if (resolved != null) return resolved;
    }
    return null;
  }

  static Future<TmdbIdentityResolution?> _forTitleQuery(
    String query,
    MediaItem item,
  ) async {
    try {
      final response = await http
          .get(
            Uri.https('api.themoviedb.org', '/3/search/${item.isSeries ? 'tv' : 'movie'}', {
              'api_key': tmdbApiKey,
              'query': query,
            }),
          )
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      final results = data is Map
          ? (data['results'] as List? ?? const [])
          : const [];
      Map? match;
      for (final node in results.whereType<Map>()) {
        final name = (node['name'] ?? node['title'])?.toString() ?? '';
        if (name.toLowerCase() == query.toLowerCase()) {
          match = node;
          break;
        }
      }
      match ??= results.whereType<Map>().firstOrNull;
      final tmdb = match == null ? 0 : ((match['id'] as num?)?.toInt() ?? 0);
      if (tmdb <= 0) return null;
      String? imdb;
      try {
        final idsResponse = await http
            .get(
              Uri.https('api.themoviedb.org', '/3/${item.isSeries ? 'tv' : 'movie'}/$tmdb/external_ids', {
                'api_key': tmdbApiKey,
              }),
            )
            .timeout(const Duration(seconds: 7));
        if (idsResponse.statusCode == 200) {
          final ids = jsonDecode(idsResponse.body);
          if (ids is Map) {
            final value = ids['imdb_id']?.toString().trim();
            if (value != null && value.startsWith('tt')) imdb = value;
          }
        }
      } catch (_) {}
      return TmdbIdentityResolution(tmdb, imdb);
    } catch (_) {
      return null;
    }
  }

  static void _schedulePersist(String key, TmdbIdentityResolution resolution) {
    _pendingPersist[key] = {
      'tmdb': resolution.tmdbId,
      'imdb': resolution.imdbId,
    };
    _persistTimer ??= Timer(const Duration(seconds: 3), () async {
      _persistTimer = null;
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_prefsKey);
        final existing = raw == null
            ? <String, dynamic>{}
            : jsonDecode(raw) is Map
            ? Map<String, dynamic>.from(jsonDecode(raw) as Map)
            : <String, dynamic>{};
        existing.addAll(_pendingPersist);
        _pendingPersist.clear();
        await prefs.setString(_prefsKey, jsonEncode(existing));
      } catch (_) {}
    });
  }
}
