/// Harbor's tracker-resolve subsystem, ported 1:1 (src/lib/tracker-resolve/*):
/// when Trakt 404s the verbatim season/episode numbering (a renumbered,
/// merged or split season, or a special catalogued elsewhere), the episode is
/// re-resolved against Trakt's own catalog and retried with Trakt's ids.
/// Matching runs on three signals, exactly as Harbor's match.ts does:
/// the episode's own tvdb/imdb id (exact), the episode title (distinctive
/// titles only), and the air date (3-day window).
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../theme/theme.dart';

/// The catalog's client id — search endpoints work with the client id alone,
/// the way Harbor's trakt-catalog sends `authed: false`.
String traktResolveClientId = 'wL17DxIVWSRSKgCXLJGnRvwT2c8vUcqUtxSo5u4Mt7Q';

// ---------------------------------------------------------------------------
// Types (types.ts)
// ---------------------------------------------------------------------------

class ExternalShowIds {
  const ExternalShowIds({this.imdb, this.tmdb, this.tvdb, this.trakt, this.slug});

  final String? imdb;
  final int? tmdb;
  final int? tvdb;
  final int? trakt;
  final String? slug;

  Map<String, dynamic> toJson() => {
    if (imdb != null) 'imdb': imdb,
    if (tmdb != null) 'tmdb': tmdb,
    if (tvdb != null) 'tvdb': tvdb,
    if (trakt != null) 'trakt': trakt,
    if (slug != null) 'slug': slug,
  };

  bool get isEmpty => imdb == null && tmdb == null && tvdb == null && trakt == null && slug == null;
}

class EpisodeIdentity {
  const EpisodeIdentity({
    required this.showTitle,
    this.showYear,
    required this.season,
    required this.number,
    this.name,
    this.airDate,
    this.episodeTvdbId,
    this.episodeImdbId,
  });

  final String showTitle;
  final int? showYear;
  final int season;
  final int number;
  final String? name;
  final String? airDate;
  final int? episodeTvdbId;
  final String? episodeImdbId;
}

class EpisodeCandidate {
  const EpisodeCandidate({required this.number, this.title, this.airDate, this.tvdbId, this.imdbId});

  final int number;
  final String? title;
  final String? airDate;
  final int? tvdbId;
  final String? imdbId;
}

class SeasonListing {
  const SeasonListing({required this.number, required this.episodes});

  final int number;
  final List<EpisodeCandidate> episodes;
}

class ShowCandidate {
  const ShowCandidate({required this.showIds, required this.title, this.year});

  final ExternalShowIds showIds;
  final String title;
  final int? year;
}

class MovieCandidate {
  const MovieCandidate({required this.ids, required this.title, this.year});

  final ExternalShowIds ids;
  final String title;
  final int? year;
}

class ResolvedEpisode {
  const ResolvedEpisode({required this.showIds, required this.season, required this.number});

  final ExternalShowIds showIds;
  final int season;
  final int number;
}

class ResolutionResult {
  const ResolutionResult.ok(ResolvedEpisode this.episode)
    : ok = true,
      reason = null;
  const ResolutionResult.miss(this.reason)
    : ok = false,
      episode = null;

  final bool ok;
  final ResolvedEpisode? episode;
  /// null on success; 'not-found' or 'error' on a miss.
  final String? reason;
}

// ---------------------------------------------------------------------------
// match.ts
// ---------------------------------------------------------------------------

const traktDateWindowDays = 3;

final RegExp _diacritics = RegExp(r'[\u0300-\u036f]');
final List<RegExp> _genericTitles = [
  RegExp(r'^episode\s*\d+$'),
  RegExp(r'^part\s*\d+$'),
  RegExp(r'^chapter\s*\d+$'),
  RegExp(r'^special\b'),
];

String normalizeTitle(String? value) {
  if (value == null) return '';
  var folded = value;
  // NFD-fold so the diacritic strip matches Harbor's normalize().
  folded = folded
      .toLowerCase()
      .replaceAll(_diacritics, '')
      // Precomposed accents survive a plain codepoint strip; decompose the
      // common ones first so the strip catches them too.
      .replaceAll('á', 'a')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('ä', 'a')
      .replaceAll('ã', 'a')
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('ë', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ì', 'i')
      .replaceAll('î', 'i')
      .replaceAll('ï', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ò', 'o')
      .replaceAll('ô', 'o')
      .replaceAll('ö', 'o')
      .replaceAll('õ', 'o')
      .replaceAll('ú', 'u')
      .replaceAll('ù', 'u')
      .replaceAll('û', 'u')
      .replaceAll('ü', 'u')
      .replaceAll('ñ', 'n')
      .replaceAll('ç', 'c');
  var stripped = folded
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (stripped.startsWith('the ')) stripped = stripped.substring(4);
  return stripped;
}

bool isDistinctiveTitle(String? value) {
  final normalized = normalizeTitle(value);
  if (normalized.length < 4) return false;
  return !_genericTitles.any((pattern) => pattern.hasMatch(normalized));
}

int? _parseTime(String? value) {
  if (value == null || value.isEmpty) return null;
  var normalized = value;
  if (normalized.length == 10) normalized = '${normalized}T00:00:00Z';
  final time = DateTime.tryParse(normalized)?.toUtc();
  if (time == null) return null;
  return time.millisecondsSinceEpoch;
}

int? daysBetween(String? a, String? b) {
  final left = _parseTime(a);
  final right = _parseTime(b);
  if (left == null || right == null) return null;
  return ((left - right).abs() / 86400000).round();
}

/// The episode's own external id is the tracker's identifier for that exact
/// episode, so it outranks every heuristic.
bool _sameEpisodeId(EpisodeIdentity identity, EpisodeCandidate candidate) {
  if (identity.episodeTvdbId != null && candidate.tvdbId != null) {
    return identity.episodeTvdbId == candidate.tvdbId;
  }
  if (identity.episodeImdbId != null && candidate.imdbId != null) {
    return identity.episodeImdbId == candidate.imdbId;
  }
  return false;
}

bool hasComparableSignal(EpisodeIdentity identity, EpisodeCandidate candidate) {
  if (_sameEpisodeId(identity, candidate)) return true;
  if (daysBetween(identity.airDate, candidate.airDate) != null) return true;
  return isDistinctiveTitle(identity.name) && isDistinctiveTitle(candidate.title);
}

/// Both sides carry an id for the same scheme and they disagree: this is a
/// different episode, so no date or title heuristic may rescue it.
bool _conflictingEpisodeId(EpisodeIdentity identity, EpisodeCandidate candidate) {
  if (identity.episodeTvdbId != null && candidate.tvdbId != null) {
    return identity.episodeTvdbId != candidate.tvdbId;
  }
  if (identity.episodeImdbId != null && candidate.imdbId != null) {
    return identity.episodeImdbId != candidate.imdbId;
  }
  return false;
}

bool episodeMatches(EpisodeIdentity identity, EpisodeCandidate candidate) {
  if (_sameEpisodeId(identity, candidate)) return true;
  if (_conflictingEpisodeId(identity, candidate)) return false;
  if (isDistinctiveTitle(identity.name) && isDistinctiveTitle(candidate.title)) {
    return normalizeTitle(identity.name) == normalizeTitle(candidate.title);
  }
  final delta = daysBetween(identity.airDate, candidate.airDate);
  return delta != null && delta <= traktDateWindowDays;
}

int? yearFromDate(String? value) {
  final time = _parseTime(value);
  if (time == null) return null;
  return DateTime.fromMillisecondsSinceEpoch(time, isUtc: true).year;
}

/// Specials are often catalogued as movies whose title contains the episode
/// title, so containment plus a year gate is the rule here rather than title
/// equality.
bool movieMatches(EpisodeIdentity identity, MovieCandidate candidate) {
  if (!isDistinctiveTitle(identity.name)) return false;
  final episodeName = normalizeTitle(identity.name);
  final movieTitle = normalizeTitle(candidate.title);
  if (movieTitle.isEmpty) return false;
  if (movieTitle != episodeName && !movieTitle.contains(episodeName)) return false;
  final airYear = yearFromDate(identity.airDate);
  if (airYear == null) return true;
  if (candidate.year == null) return false;
  return (airYear - candidate.year!).abs() <= 1;
}

List<int> seasonSearchOrder(int target) {
  final order = <int>[];
  void push(int value) {
    if (value >= 0 && !order.contains(value)) order.add(value);
  }

  push(target);
  push(1);
  push(0);
  for (var distance = 1; distance <= 5; distance += 1) {
    push(target - distance);
    push(target + distance);
  }
  return order;
}

List<(int, EpisodeCandidate)> _orderedCandidates(
  EpisodeIdentity identity,
  List<SeasonListing> seasons,
) {
  final byNumber = {for (final season in seasons) season.number: season};
  final order = seasonSearchOrder(identity.season);
  final ordered = <(int, EpisodeCandidate)>[];
  for (final seasonNumber in order) {
    final season = byNumber[seasonNumber];
    if (season == null) continue;
    for (final candidate in season.episodes) {
      ordered.add((seasonNumber, candidate));
    }
  }
  for (final season in seasons) {
    if (order.contains(season.number)) continue;
    for (final candidate in season.episodes) {
      ordered.add((season.number, candidate));
    }
  }
  return ordered;
}

/// The episode's own external id is the tracker's identifier for that exact
/// episode, so it wins wherever it sits in the search order — and for the
/// caller, wherever it sits in the candidate set.
(int, int)? findExactEpisodeInSeasons(EpisodeIdentity identity, List<SeasonListing> seasons) {
  for (final (season, candidate) in _orderedCandidates(identity, seasons)) {
    if (_sameEpisodeId(identity, candidate)) return (season, candidate.number);
  }
  return null;
}

(int, int)? findEpisodeInSeasons(EpisodeIdentity identity, List<SeasonListing> seasons) {
  final ordered = _orderedCandidates(identity, seasons);
  for (final (season, candidate) in ordered) {
    if (_sameEpisodeId(identity, candidate)) return (season, candidate.number);
  }
  // A date can describe an entire released batch. Never pick its first
  // episode when the catalog provides no unique episode identity.
  final matches = ordered.where(((it) => episodeMatches(identity, it.$2))).toList();
  final titled = matches
      .where(
        (it) =>
            isDistinctiveTitle(identity.name) &&
            isDistinctiveTitle(it.$2.title) &&
            normalizeTitle(identity.name) == normalizeTitle(it.$2.title),
      )
      .toList();
  final hits = titled.isNotEmpty ? titled : matches;
  if (hits.length == 1) return (hits.first.$1, hits.first.$2.number);
  return null;
}

bool hasAnyComparableSignal(EpisodeIdentity identity, List<SeasonListing> seasons) {
  for (final season in seasons) {
    for (final candidate in season.episodes) {
      if (hasComparableSignal(identity, candidate)) return true;
    }
  }
  return false;
}

// ---------------------------------------------------------------------------
// trakt-catalog.ts
// ---------------------------------------------------------------------------

const _maxSearchResults = 10;

Map<String, dynamic>? _asRecord(Object? value) =>
    value is Map<String, dynamic> ? value : null;

int? _num(Object? value) => value is num ? value.toInt() : null;

String? _str(Object? value) => value is String && value.isNotEmpty ? value : null;

ExternalShowIds _parseShowIds(Object? value) {
  final raw = _asRecord(value);
  if (raw == null) return const ExternalShowIds();
  final imdb = _str(raw['imdb']);
  final ids = ExternalShowIds(
    imdb: imdb != null && RegExp(r'^tt\d+$').hasMatch(imdb) ? imdb : null,
    tmdb: _num(raw['tmdb']),
    tvdb: _num(raw['tvdb']),
    trakt: _num(raw['trakt']),
    slug: _str(raw['slug']),
  );
  return ids;
}

/// Foreign numeric ids cannot be used as numeric Trakt ids.
String? showIdParam(ExternalShowIds ids) {
  if (ids.trakt != null) return ids.trakt.toString();
  if (ids.imdb != null) return ids.imdb;
  if (ids.slug != null) return ids.slug;
  return null;
}

Future<dynamic> _traktGet(String path, {Map<String, String>? query}) async {
  final uri = Uri.https(
    'api.trakt.tv',
    path,
    query ?? const {},
  );
  final response = await http
      .get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'trakt-api-version': '2',
          'trakt-api-key': traktResolveClientId,
        },
      )
      .timeout(const Duration(seconds: 15));
  if (response.statusCode != 200) return null;
  return json.decode(response.body);
}

/// Deliberately unfiltered by year: the entries we need carry a different
/// year than the catalog reports.
Future<List<ShowCandidate>> searchShows(String title) async {
  final rows = await _traktGet(
    '/search/show',
    query: {'query': title, 'limit': '$_maxSearchResults'},
  );
  if (rows is! List) return const [];
  final seen = <String>{};
  final out = <ShowCandidate>[];
  for (final row in rows) {
    final show = _asRecord(_asRecord(row)?['show']);
    if (show == null) continue;
    final showIds = _parseShowIds(show['ids']);
    final key = showIdParam(showIds);
    if (key == null || seen.contains(key)) continue;
    seen.add(key);
    out.add(
      ShowCandidate(showIds: showIds, title: _str(show['title']) ?? '', year: _num(show['year'])),
    );
  }
  return out;
}

final Map<int, ExternalShowIds> _tmdbShowCache = {};

/// /shows/{id} only accepts a trakt id or slug, so a foreign id has to go
/// through /search/{id_type}/{id}. Successes are kept in memory because show
/// ids never move.
Future<ExternalShowIds?> showIdsByTmdb(int tmdbId) async {
  if (tmdbId <= 0) return null;
  final cached = _tmdbShowCache[tmdbId];
  if (cached != null) return cached;
  try {
    final rows = await _traktGet('/search/tmdb/$tmdbId', query: {'type': 'show'});
    if (rows is! List) return null;
    for (final row in rows) {
      final show = _asRecord(_asRecord(row)?['show']);
      if (show == null) continue;
      final ids = _parseShowIds(show['ids']);
      if (ids.imdb != null || ids.trakt != null) {
        _tmdbShowCache[tmdbId] = ids;
        return ids;
      }
    }
    return null;
  } catch (_) {
    return null;
  }
}

Future<List<MovieCandidate>> searchMovies(String title) async {
  final rows = await _traktGet(
    '/search/movie',
    query: {'query': title, 'limit': '$_maxSearchResults'},
  );
  if (rows is! List) return const [];
  final seen = <String>{};
  final out = <MovieCandidate>[];
  for (final row in rows) {
    final movie = _asRecord(_asRecord(row)?['movie']);
    if (movie == null) continue;
    final ids = _parseShowIds(movie['ids']);
    final key = showIdParam(ids);
    if (key == null || seen.contains(key)) continue;
    seen.add(key);
    out.add(MovieCandidate(ids: ids, title: _str(movie['title']) ?? '', year: _num(movie['year'])));
  }
  return out;
}

List<EpisodeCandidate> _parseEpisodes(Object? value) {
  if (value is! List) return const [];
  final out = <EpisodeCandidate>[];
  for (final entry in value) {
    final raw = _asRecord(entry);
    if (raw == null) continue;
    final number = _num(raw['number']);
    if (number == null) continue;
    final ids = _asRecord(raw['ids']) ?? const {};
    out.add(
      EpisodeCandidate(
        number: number,
        title: _str(raw['title']),
        airDate: _str(raw['first_aired']) ?? _str(raw['released']),
        tvdbId: _num(ids['tvdb']),
        imdbId: _str(ids['imdb']),
      ),
    );
  }
  return out;
}

/// One call per candidate show: `extended=episodes` returns every season with
/// its episodes and their external ids, which is what makes exact episode
/// matching affordable inside the resolution budget.
Future<List<SeasonListing>?> fetchShowSeasons(ExternalShowIds showIds) async {
  final id = showIdParam(showIds);
  if (id == null) return null;
  final rows = await _traktGet('/shows/$id/seasons', query: {'extended': 'episodes'});
  if (rows is! List) return null;
  final seasons = <SeasonListing>[];
  for (final entry in rows) {
    final raw = _asRecord(entry);
    if (raw == null) continue;
    final number = _num(raw['number']);
    if (number == null) continue;
    seasons.add(SeasonListing(number: number, episodes: _parseEpisodes(raw['episodes'])));
  }
  return seasons;
}

// ---------------------------------------------------------------------------
// cache.ts
// ---------------------------------------------------------------------------

const _positiveTtlMs = 7 * 24 * 60 * 60 * 1000;
// Short on purpose: a wrong negative suppresses every later retry for that
// episode.
const _negativeTtlMs = 10 * 60 * 1000;
const _maxEntries = 400;

final Map<String, ({int at, ResolutionResult result})> _cacheEntries = {};
final Map<String, Future<ResolutionResult>> _inflight = {};

bool _isFresh(({int at, ResolutionResult result}) entry) =>
    DateTime.now().millisecondsSinceEpoch - entry.at <
    (entry.result.ok ? _positiveTtlMs : _negativeTtlMs);

String _makeKey(EpisodeIdentity identity) =>
    '${normalizeTitle(identity.showTitle)}|${identity.showYear ?? ''}|'
    '${identity.episodeTvdbId ?? ''}|${identity.episodeImdbId ?? ''}|'
    '${identity.airDate ?? ''}|${normalizeTitle(identity.name)}|'
    '${identity.season}|${identity.number}';

ResolutionResult? _getResolved(String key) {
  final entry = _cacheEntries[key];
  if (entry == null) return null;
  if (!_isFresh(entry)) {
    _cacheEntries.remove(key);
    return null;
  }
  return entry.result;
}

void _setResolved(String key, ResolutionResult result) {
  _cacheEntries[key] = (at: DateTime.now().millisecondsSinceEpoch, result: result);
  if (_cacheEntries.length > _maxEntries) {
    final ordered = _cacheEntries.entries.toList()
      ..sort((a, b) => a.value.at.compareTo(b.value.at));
    for (final entry in ordered.take(_cacheEntries.length - _maxEntries)) {
      _cacheEntries.remove(entry.key);
    }
  }
}

/// A second play of the same episode while the first resolution is still in
/// flight must join it, not start a parallel search against the tracker.
Future<ResolutionResult> _resolveOnce(String key, Future<ResolutionResult> Function() run) {
  final running = _inflight[key];
  if (running != null) return running;
  final started = run()
      .then((result) {
        // Transient failures stay uncached so a later attempt can still
        // resolve them.
        if (result.ok || result.reason == 'not-found') _setResolved(key, result);
        return result;
      })
      .catchError((_) => const ResolutionResult.miss('error'))
      .whenComplete(() => _inflight.remove(key));
  _inflight[key] = started;
  return started;
}

// ---------------------------------------------------------------------------
// resolve.ts + resolve-default.ts + special.ts
// ---------------------------------------------------------------------------

const _maxCandidates = 5;
const _maxFetches = 6;

Future<ResolutionResult> _runResolution(EpisodeIdentity identity) async {
  if (identity.showTitle.trim().isEmpty) return const ResolutionResult.miss('error');

  List<ShowCandidate> candidates;
  try {
    candidates = await searchShows(identity.showTitle);
  } catch (_) {
    return const ResolutionResult.miss('error');
  }
  if (candidates.isEmpty) return const ResolutionResult.miss('not-found');

  var fetches = 0;
  var evaluated = false;
  ResolvedEpisode? fallback;
  for (final candidate in candidates.take(_maxCandidates)) {
    if (fetches >= _maxFetches) break;
    fetches += 1;
    List<SeasonListing>? seasons;
    try {
      seasons = await fetchShowSeasons(candidate.showIds);
    } catch (_) {
      return const ResolutionResult.miss('error');
    }
    if (seasons == null || seasons.isEmpty) continue;
    if (hasAnyComparableSignal(identity, seasons)) evaluated = true;
    // An exact episode id anywhere outranks a date guess anywhere, so an
    // earlier show's heuristic hit is only held as a fallback while later
    // candidates are still tried.
    final exact = findExactEpisodeInSeasons(identity, seasons);
    if (exact != null) {
      return ResolutionResult.ok(
        ResolvedEpisode(showIds: candidate.showIds, season: exact.$1, number: exact.$2),
      );
    }
    if (fallback == null &&
        normalizeTitle(candidate.title) == normalizeTitle(identity.showTitle) &&
        (identity.showYear == null || candidate.year == identity.showYear)) {
      final hit = findEpisodeInSeasons(identity, seasons);
      if (hit != null) {
        fallback = ResolvedEpisode(showIds: candidate.showIds, season: hit.$1, number: hit.$2);
      }
    }
  }
  if (fallback != null) return ResolutionResult.ok(fallback);

  // A miss we could actually evaluate is a real one, and is worth remembering
  // so the same impossible id is not re-probed. A search where nothing was
  // comparable tells us nothing, so it must stay retryable instead of being
  // cached as absent.
  return ResolutionResult.miss(evaluated ? 'not-found' : 'error');
}

/// Cinemeta only serves imdb ids, and a tmdb-sourced play is numbered by the
/// catalog that owns it, so the show id has to be bridged before the identity
/// can be read. Same as Harbor's cinemetaSeriesId, with this catalog's id
/// scheme.
Future<String?> _cinemetaSeriesId(String metaId) async {
  final head = metaId.split(':').first;
  if (RegExp(r'^tt\d+$').hasMatch(head)) return head;
  final match = RegExp(r'^tmdb:(?:tv|movie):(\d+)').firstMatch(metaId);
  final tmdb = int.tryParse(match?.group(1) ?? '');
  if (tmdb != null) {
    final ids = await showIdsByTmdb(tmdb);
    return ids?.imdb;
  }
  return null;
}

/// The catalog already carries the tracker's own tvdb/imdb episode id (and the
/// air date) for exactly the shows whose season numbering disagrees, so the
/// identity is read from the local catalog rather than trusted to be present
/// on the call site. Harbor hydrates from Cinemeta; this catalog hydrates
/// from TMDB, which ships the same external ids.
Future<EpisodeIdentity?> hydrateIdentity(
  String metaId,
  int season,
  int number, {
  http.Client? client,
}) async {
  final apiKey = tmdbApiKey;
  if (apiKey.isEmpty) return null;
  final seriesId = await _cinemetaSeriesId(metaId);
  if (seriesId == null) return null;
  try {
    final showRes = await http
        .get(
          Uri.https('api.themoviedb.org', '/3/tv/$seriesId', {'api_key': apiKey}),
        )
        .timeout(const Duration(seconds: 15));
    if (showRes.statusCode != 200) return null;
    final show = json.decode(showRes.body) as Map<String, dynamic>;
    final epRes = await http
        .get(
          Uri.https(
            'api.themoviedb.org',
            '/3/tv/$seriesId/season/$season/episode/$number',
            {'api_key': apiKey, 'append_to_response': 'external_ids'},
          ),
        )
        .timeout(const Duration(seconds: 15));
    if (epRes.statusCode != 200) return null;
    final episode = json.decode(epRes.body) as Map<String, dynamic>;
    final external = episode['external_ids'] as Map<String, dynamic>?;
    final imdb = _str(external?['imdb_id']);
    return EpisodeIdentity(
      showTitle: show['name']?.toString() ?? '',
      showYear: () {
        final firstAir = show['first_air_date']?.toString();
        final year = yearFromDate(firstAir);
        return year;
      }(),
      season: season,
      number: number,
      name: _str(episode['name']),
      airDate: _str(episode['air_date']),
      episodeTvdbId: _num(external?['tvdb_id']),
      episodeImdbId: imdb != null && RegExp(r'^tt\d+$').hasMatch(imdb) ? imdb : null,
    );
  } catch (_) {
    return null;
  }
}

Future<ResolutionResult> resolveEpisode(EpisodeIdentity identity) {
  final key = _makeKey(identity);
  final cached = _getResolved(key);
  if (cached != null) return Future.value(cached);
  return _resolveOnce(key, () => _runResolution(identity));
}

/// Harbor resolveForMeta: hydrate the identity from the catalog, then resolve.
Future<ResolutionResult> resolveForMeta(String metaId, int season, int number) async {
  final identity = await hydrateIdentity(metaId, season, number);
  if (identity == null) return const ResolutionResult.miss('error');
  return resolveEpisode(identity);
}

final Map<String, ExternalShowIds?> _specialCache = {};
const _maxSpecialEntries = 200;

/// Harbor resolveSpecialMovie: specials (season 0) are often catalogued as
/// movies whose title contains the episode title, so the search runs over
/// movies instead of shows.
Future<ExternalShowIds?> resolveSpecialMovie(String metaId, int season, int number) async {
  final identity = await hydrateIdentity(metaId, season, number);
  if (identity == null) return null;
  final key =
      '${normalizeTitle(identity.showTitle)}|${identity.showYear ?? ''}|'
      '${normalizeTitle(identity.name)}';
  if (_specialCache.containsKey(key)) return _specialCache[key];

  List<MovieCandidate> candidates;
  try {
    candidates = await searchMovies(identity.name ?? '');
  } catch (_) {
    return null;
  }
  ExternalShowIds? result;
  for (final candidate in candidates) {
    if (movieMatches(identity, candidate)) {
      result = candidate.ids;
      break;
    }
  }
  if (_specialCache.length >= _maxSpecialEntries) _specialCache.clear();
  _specialCache[key] = result;
  return result;
}

// ---------------------------------------------------------------------------
// Trakt request plumbing for the commit paths
// ---------------------------------------------------------------------------

/// A status-aware authenticated Trakt GET/POST client. The service owns the
/// session; the resolve module only needs raw access with the same headers.
/// Returns {status, body}.
Future<Map<String, dynamic>> traktAuthedPost(
  Uri uri,
  Map<String, dynamic> body,
  Map<String, String> headers,
) async {
  try {
    final response = await http
        .post(uri, headers: headers, body: json.encode(body))
        .timeout(const Duration(seconds: 20));
    return {'status': response.statusCode, 'body': response.body};
  } catch (error) {
    return {'status': -1, 'body': '$error'};
  }
}

Future<dynamic> traktAuthedGet(Uri uri, Map<String, String> headers) async {
  try {
    final response = await http.get(uri, headers: headers).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return null;
    return json.decode(response.body);
  } catch (_) {
    return null;
  }
}

final RegExp traktAnimeIdRx = RegExp(r'^(kitsu|mal|anilist|anidb):');
