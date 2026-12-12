part of 'data.dart';

/// Small provider adapters used by the detail pages. Fanart is a fallback
/// artwork source; the TMDB artwork remains the immediate first choice.
class ProviderArtwork {
  const ProviderArtwork({this.poster, this.backdrop, this.logo});

  final String? poster;
  final String? backdrop;
  final String? logo;
}

class TvdbEpisodeMetadata {
  const TvdbEpisodeMetadata({
    required this.number,
    this.seasonNumber,
    this.name,
    this.overview,
    this.aired,
    this.runtime,
    this.image,
  });

  final int number;
  final int? seasonNumber;
  final String? name;
  final String? overview;
  final String? aired;
  final int? runtime;
  final String? image;
}

class MediaArtworkProviders {
  MediaArtworkProviders._();

  static const _fanartBase = 'https://webservice.fanart.tv/v3';
  static const _tvdbBase = 'https://api4.thetvdb.com/v4';
  static const _fanartTtl = Duration(hours: 6);
  static const _tvdbTokenTtl = Duration(hours: 23);
  static final Map<String, ({DateTime storedAt, ProviderArtwork value})>
  _fanartCache = {};
  static final Map<String, Future<ProviderArtwork?>> _fanartInflight = {};
  static final Map<String, ({String value, DateTime storedAt})> _tvdbTokens =
      {};
  static final Map<String, Future<String?>> _tvdbTokenInflight = {};
  static final Map<String, Future<dynamic>> _tvdbRequests = {};

  /// Harbor asks RPDB for an artwork URL using the TMDB identity and lets
  /// the poster component fall back to the catalog image if the service fails.
  static String? rpdbPosterUrl(
    String apiKey,
    MediaItem item, {
    bool backdrop = false,
  }) {
    final key = apiKey.trim();
    if (key.isEmpty || item.id <= 0) return null;
    final type = item.isSeries ? 'series' : 'movie';
    return Uri.https(
      'api.ratingposterdb.com',
      '/$key/tmdb/${backdrop ? 'backdrop' : 'poster'}-default/$type-${item.id}.jpg',
      {'fallback': 'true'},
    ).toString();
  }

  static Future<ProviderArtwork?> fanartMovie(String apiKey, int tmdbId) =>
      _fanart(apiKey, '/movies/$tmdbId');

  static Future<ProviderArtwork?> fanartSeries(String apiKey, int tvdbId) =>
      _fanart(apiKey, '/tv/$tvdbId');

  static Future<ProviderArtwork?> _fanart(String apiKey, String path) async {
    final key = apiKey.trim();
    if (key.isEmpty) return null;
    final cacheKey = '$key|$path';
    final cached = _fanartCache[cacheKey];
    if (cached != null &&
        DateTime.now().difference(cached.storedAt) < _fanartTtl) {
      return cached.value;
    }
    final pending = _fanartInflight[cacheKey];
    if (pending != null) return pending;
    final request = () async {
      try {
        final response = await http
            .get(
              Uri.parse('$_fanartBase$path')
                  .replace(queryParameters: {'api_key': key}),
            )
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 200) return null;
        final data = jsonDecode(response.body);
        if (data is! Map) return null;
        final art = ProviderArtwork(
          poster: _pickArt(
            path.startsWith('/movies/')
                ? data['movieposter']
                : data['tvposter'],
          ),
          backdrop: _pickArt(
            path.startsWith('/movies/')
                ? data['moviebackground']
                : data['showbackground'],
          ),
          logo: _pickArt(
            path.startsWith('/movies/')
                ? (data['hdmovielogo'] ?? data['movielogo'])
                : (data['hdtvlogo'] ?? data['clearlogo']),
          ),
        );
        _fanartCache[cacheKey] = (storedAt: DateTime.now(), value: art);
        return art;
      } catch (_) {
        return null;
      } finally {
        _fanartInflight.remove(cacheKey);
      }
    }();
    _fanartInflight[cacheKey] = request;
    return request;
  }

  static String? _pickArt(dynamic raw) {
    if (raw is! List) return null;
    final entries = raw.whereType<Map>().toList()
      ..sort((a, b) {
        int languageScore(dynamic value) => value == 'en'
            ? 2
            : value == '00'
            ? 1
            : 0;

        final language = languageScore(b['lang'])
            .compareTo(languageScore(a['lang']));
        if (language != 0) return language;
        return (int.tryParse('${b['likes'] ?? 0}') ?? 0).compareTo(
          int.tryParse('${a['likes'] ?? 0}') ?? 0,
        );
      });
    for (final entry in entries) {
      final url = entry['url']?.toString().trim() ?? '';
      if (url.startsWith('https://') || url.startsWith('http://')) return url;
    }
    return null;
  }

  /// Harbor's TVDB v4 flow: exchange the user's API key for a short-lived
  /// bearer token, then use the remote IMDb id to identify the series.
  static Future<int?> tvdbSeriesIdForImdb(String apiKey, String imdbId) async {
    if (!imdbId.startsWith('tt')) return null;
    final data = await _tvdbGet(apiKey, '/search/remoteid/$imdbId');
    final results = data is List
        ? data
        : data is Map
        ? data['data']
        : null;
    if (results is! List) return null;
    for (final hit in results.whereType<Map>()) {
      final series = hit['series'];
      final rawId = series is Map ? series['id'] : hit['tvdb_id'];
      final id = int.tryParse('$rawId');
      if (id != null && id > 0) return id;
    }
    return null;
  }

  static Future<List<TvdbEpisodeMetadata>> tvdbEpisodes({
    required String apiKey,
    required int seriesId,
    required int season,
    String languageCode = 'eng',
  }) async {
    if (apiKey.trim().isEmpty || seriesId <= 0 || season < 0) return const [];
    final data = await _tvdbGet(
      apiKey,
      '/series/$seriesId/episodes/default?season=$season&language=$languageCode',
    );
    final payload = data is Map ? data['episodes'] : null;
    if (payload is! List) return const [];
    return payload
        .whereType<Map>()
        .map((episode) {
          final imageRaw = episode['image']?.toString().trim() ?? '';
          final image = imageRaw.isEmpty
              ? null
              : imageRaw.startsWith('http')
              ? imageRaw
              : 'https://artworks.thetvdb.com${imageRaw.startsWith('/') ? '' : '/'}$imageRaw';
          return TvdbEpisodeMetadata(
            number: int.tryParse('${episode['number']}') ?? 0,
            seasonNumber: int.tryParse('${episode['seasonNumber']}'),
            name: _nonEmpty(episode['name']),
            overview: _nonEmpty(episode['overview']),
            aired: _nonEmpty(episode['aired']),
            runtime: int.tryParse('${episode['runtime']}'),
            image: image,
          );
        })
        .where((episode) => episode.number > 0)
        .toList(growable: false);
  }

  static String tvdbLanguageCode(String languageCode) =>
      switch (languageCode.toLowerCase().split('-').first) {
        'ar' => 'ara',
        'de' => 'deu',
        'en' => 'eng',
        'es' => 'spa',
        'fr' => 'fra',
        'it' => 'ita',
        'ja' => 'jpn',
        'ko' => 'kor',
        'pt' => 'por',
        'ru' => 'rus',
        'tr' => 'tur',
        'zh' => 'zho',
        _ => 'eng',
      };

  static String? _nonEmpty(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static Future<dynamic> _tvdbGet(String apiKey, String path) async {
    final key = apiKey.trim();
    if (key.isEmpty) return null;
    final cacheKey = '$key|$path';
    final pending = _tvdbRequests[cacheKey];
    if (pending != null) return pending;
    final request = () async {
      try {
        var token = await _tvdbToken(key);
        if (token == null) return null;
        var response = await http
            .get(
              Uri.parse('$_tvdbBase$path'),
              headers: {
                'accept': 'application/json',
                'authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 8));
        if (response.statusCode == 401) {
          _tvdbTokens.remove(key);
          token = await _tvdbToken(key, force: true);
          if (token == null) return null;
          response = await http
              .get(
                Uri.parse('$_tvdbBase$path'),
                headers: {
                  'accept': 'application/json',
                  'authorization': 'Bearer $token',
                },
              )
              .timeout(const Duration(seconds: 8));
        }
        if (response.statusCode != 200) return null;
        final decoded = jsonDecode(response.body);
        return decoded is Map ? decoded['data'] : null;
      } catch (_) {
        return null;
      } finally {
        _tvdbRequests.remove(cacheKey);
      }
    }();
    _tvdbRequests[cacheKey] = request;
    return request;
  }

  static Future<String?> _tvdbToken(String apiKey, {bool force = false}) async {
    final cached = _tvdbTokens[apiKey];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.storedAt) < _tvdbTokenTtl) {
      return cached.value;
    }
    final pending = _tvdbTokenInflight[apiKey];
    if (pending != null) return pending;
    final request = () async {
      try {
        final response = await http
            .post(
              Uri.parse('$_tvdbBase/login'),
              headers: {
                'accept': 'application/json',
                'content-type': 'application/json',
              },
              body: jsonEncode({'apikey': apiKey}),
            )
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 200) return null;
        final decoded = jsonDecode(response.body);
        final tokenData = decoded is Map ? decoded['data'] : null;
        final token = tokenData is Map ? tokenData['token']?.toString() : null;
        if (token == null || token.isEmpty) return null;
        _tvdbTokens[apiKey] = (value: token, storedAt: DateTime.now());
        return token;
      } catch (_) {
        return null;
      } finally {
        _tvdbTokenInflight.remove(apiKey);
      }
    }();
    _tvdbTokenInflight[apiKey] = request;
    return request;
  }

  static void clearFanartCache() {
    _fanartCache.clear();
    _fanartInflight.clear();
  }

  static void clearTvdbCache() {
    _tvdbTokens.clear();
    _tvdbTokenInflight.clear();
    _tvdbRequests.clear();
  }
}
