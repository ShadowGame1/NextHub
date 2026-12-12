part of 'data.dart';

// Harbor enriches library items with TMDB metadata (genres, runtime) so the
// library toolbar can offer a genre filter and the Duration sort. This cache
// stores that enrichment per TMDB id, shared by the library tabs and the
// media-servers tab, with a week-long persistence window.

class TmdbMetaInfo {
  const TmdbMetaInfo({required this.genres, this.runtime});
  final List<String> genres;
  final int? runtime;
}

class TmdbMetaCache {
  TmdbMetaCache._();
  static final TmdbMetaCache _instance = TmdbMetaCache._();
  factory TmdbMetaCache() => _instance;

  static const _preferenceKey = 'tmdb_meta_cache_v1';
  static const _expiry = Duration(days: 7);

  final Map<int, TmdbMetaInfo> _memory = {};
  bool _loaded = false;
  final Set<int> _inFlight = {};
  final ValueNotifier<int> version = ValueNotifier(0);

  TmdbMetaInfo? get(int tmdbId) => _memory[tmdbId];

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_preferenceKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      decoded.forEach((key, value) {
        final id = int.tryParse(key.toString());
        if (id == null || value is! Map) return;
        final at = value['at'];
        if (at is! int || now - at > _expiry.inMilliseconds) return;
        final genres = (value['genres'] as List? ?? const [])
            .whereType<String>()
            .toList(growable: false);
        final runtime = value['runtime'] is num
            ? (value['runtime'] as num).toInt()
            : null;
        if (genres.isNotEmpty || runtime != null) {
          _memory[id] = TmdbMetaInfo(genres: genres, runtime: runtime);
        }
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final out = <String, dynamic>{
        for (final entry in _memory.entries)
          entry.key.toString(): {
            'at': now,
            'genres': entry.value.genres,
            if (entry.value.runtime != null) 'runtime': entry.value.runtime,
          },
      };
      await preferences.setString(_preferenceKey, jsonEncode(out));
    } catch (_) {}
  }

  /// Prefetches enrichment for a batch of ids, skipping what is already
  /// cached or loading. Bumps [version] as results land so toolbars rebuild.
  Future<void> prefetch(Iterable<int> tmdbIds) async {
    await _load();
    if (tmdbApiKey.isEmpty) return;
    final todo = <int>[];
    for (final id in tmdbIds) {
      if (id <= 0 || _memory.containsKey(id) || _inFlight.contains(id))
        continue;
      todo.add(id);
    }
    if (todo.isEmpty) return;
    for (final id in todo) _inFlight.add(id);
    try {
      final metas = await Future.wait(todo.take(30).map(_fetch));
      var changed = false;
      for (var i = 0; i < todo.length && i < metas.length; i++) {
        if (metas[i] != null) {
          _memory[todo[i]] = metas[i]!;
          changed = true;
        }
      }
      if (changed) {
        await _save();
        version.value++;
      }
    } finally {
      for (final id in todo) _inFlight.remove(id);
    }
  }

  Future<TmdbMetaInfo?> _fetch(int tmdbId) async {
    final known = _memory[tmdbId];
    if (known != null) return known;
    // The kind is only known by the caller; try movie then tv.
    for (final path in ['movie/$tmdbId', 'tv/$tmdbId']) {
      try {
        final response = await http.get(
          Uri.https('api.themoviedb.org', path, {'api_key': tmdbApiKey}),
        );
        if (response.statusCode != 200) continue;
        final data = jsonDecode(response.body);
        if (data is! Map) continue;
        final genres = (data['genres'] as List? ?? const [])
            .whereType<Map>()
            .map((genre) => genre['name']?.toString() ?? '')
            .where((name) => name.isNotEmpty)
            .toList(growable: false);
        final runtimeRaw =
            data['runtime'] ??
            ((data['episode_run_time'] as List? ?? const []).isNotEmpty
                ? (data['episode_run_time'] as List).first
                : null);
        final runtime = runtimeRaw is num && runtimeRaw > 0
            ? runtimeRaw.toInt()
            : null;
        if (genres.isEmpty && runtime == null) continue;
        return TmdbMetaInfo(genres: genres, runtime: runtime);
      } catch (_) {
        continue;
      }
    }
    return null;
  }
}

/// English-only display data for any source: the app shows English titles,
/// posters and backdrops no matter where an item came from (Emby metadata
/// can be Arabic, Stremio add-ons serve localized art). Every consumer reads
/// through this cache; entries persist for a week.
class TmdbEnglishMeta {
  const TmdbEnglishMeta({
    required this.title,
    required this.poster,
    required this.backdrop,
  });
  final String title;
  final String poster;
  final String backdrop;
}

class TmdbEnglishCache {
  TmdbEnglishCache._();
  static final TmdbEnglishCache instance = TmdbEnglishCache._();

  static const _preferenceKey = 'tmdb_english_cache_v1';
  static const _expiry = Duration(days: 7);

  final Map<int, TmdbEnglishMeta> _memory = {};
  bool _loaded = false;
  final Set<int> _inFlight = {};
  final ValueNotifier<int> version = ValueNotifier(0);

  TmdbEnglishMeta? get(int tmdbId) => _memory[tmdbId];

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final preferences = await SharedPreferences.getInstance();
      final raw = preferences.getString(_preferenceKey);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      decoded.forEach((key, value) {
        final id = int.tryParse(key.toString());
        if (id == null || value is! Map) return;
        final at = value['at'];
        if (at is! int || now - at > _expiry.inMilliseconds) return;
        final title = value['title']?.toString() ?? '';
        if (title.isEmpty) return;
        _memory[id] = TmdbEnglishMeta(
          title: title,
          poster: value['poster']?.toString() ?? '',
          backdrop: value['backdrop']?.toString() ?? '',
        );
      });
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final out = <String, dynamic>{
        for (final entry in _memory.entries)
          entry.key.toString(): {
            'at': now,
            'title': entry.value.title,
            'poster': entry.value.poster,
            'backdrop': entry.value.backdrop,
          },
      };
      await preferences.setString(_preferenceKey, jsonEncode(out));
    } catch (_) {}
  }

  /// Fetches the English (TMDB default-language) title and art for an id,
  /// caching the result. Fire-and-forget friendly.
  Future<TmdbEnglishMeta?> fetch(int tmdbId, {bool isSeries = false}) async {
    if (tmdbId <= 0) return null;
    await _load();
    final cached = _memory[tmdbId];
    if (cached != null) return cached;
    if (tmdbApiKey.isEmpty) return null;
    if (_inFlight.contains(tmdbId)) return null;
    _inFlight.add(tmdbId);
    try {
      final response = await http
          .get(
            Uri.parse(
              'https://api.themoviedb.org/3/${isSeries ? 'tv' : 'movie'}'
              '/$tmdbId?api_key=$tmdbApiKey',
            ),
          )
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body);
      if (data is! Map) return null;
      final title = (data['title'] ?? data['name'])?.toString() ?? '';
      if (title.isEmpty) return null;
      final posterPath = data['poster_path']?.toString();
      final backdropPath = data['backdrop_path']?.toString();
      final meta = TmdbEnglishMeta(
        title: title,
        poster: posterPath == null || posterPath.isEmpty
            ? ''
            : 'https://image.tmdb.org/t/p/w780$posterPath',
        backdrop: backdropPath == null || backdropPath.isEmpty
            ? ''
            : 'https://image.tmdb.org/t/p/original$backdropPath',
      );
      _memory[tmdbId] = meta;
      unawaited(_save());
      version.value++;
      return meta;
    } catch (_) {
      return null;
    } finally {
      _inFlight.remove(tmdbId);
    }
  }
}
