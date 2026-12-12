import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nexthub_core/nexthub_core.dart';


// ---------------------------------------------------------------------------
// Harbor search overlay port: popularity top match, sectioned meta rows,
// filter chips with counts, intent chips (year/genre) and person filmography
// explore frames.
// ---------------------------------------------------------------------------

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPerson {
  const _SearchPerson({
    required this.id,
    required this.name,
    required this.profile,
    required this.knownFor,
    required this.popularity,
  });

  final int id;
  final String name;
  final String profile;
  final String knownFor;
  final double popularity;
}

class _SearchIntent {
  const _SearchIntent({
    required this.kind,
    required this.label,
    required this.payload,
  });

  final String kind; // 'year' | 'genre'
  final String label;
  final Map<String, dynamic> payload;
}

class _SearchExploreFrame {
  const _SearchExploreFrame({
    required this.kind,
    required this.title,
    required this.loader,
  });

  final String kind; // 'person' | 'genre' | 'year'
  final String title;
  final Future<List<MediaItem>> Function() loader;
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  List<String> _history = [];
  List<MediaItem> _movies = [];
  List<MediaItem> _series = [];
  List<_SearchPerson> _people = [];
  MediaItem? _topMatch;
  double _topMatchVote = 0;
  _SearchIntent? _intent;
  _SearchExploreFrame? _explore;
  List<MediaItem> _exploreResults = [];
  bool _exploreLoading = false;
  bool _loading = false;
  bool _typing = false;
  Timer? _debounce;
  int _requestId = 0;
  String _filter = 'all';

  static const Map<String, int> _movieGenres = {
    'Action': 28,
    'Adventure': 12,
    'Animation': 16,
    'Comedy': 35,
    'Crime': 80,
    'Documentary': 99,
    'Drama': 18,
    'Family': 10751,
    'Fantasy': 14,
    'History': 36,
    'Horror': 27,
    'Music': 10402,
    'Mystery': 9648,
    'Romance': 10749,
    'Science Fiction': 878,
    'Thriller': 53,
    'War': 10768,
    'Western': 37,
  };

  static const Map<String, int> _tvGenres = {
    'Action': 10759,
    'Adventure': 10759,
    'Animation': 16,
    'Comedy': 35,
    'Crime': 80,
    'Documentary': 99,
    'Drama': 18,
    'Family': 10751,
    'Kids': 10762,
    'Mystery': 9648,
    'News': 10763,
    'Reality': 10764,
    'Sci-Fi & Fantasy': 10765,
    'Soap': 10766,
    'War': 10768,
    'Western': 37,
  };

  @override
  void initState() {
    super.initState();
    mediaDisplayPreferencesNotifier.addListener(_onMediaPreferencesChanged);
    _loadHistory();
    // Big Picture/TV: the field is sheet-driven (BpTypedField); the
    // route-push choreography lands the ring on it after the transition.
  }

  void _onMediaPreferencesChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadHistory() async {
    final preferences = await SharedPreferences.getInstance();
    if (mounted) {
      setState(
        () => _history = preferences.getStringList('search_history') ?? [],
      );
    }
  }

  // Harbor search-context: typing -> debounced loading -> done.
  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _explore = null;
    if (query.trim().length < 2) {
      _requestId++;
      setState(() {
        _typing = false;
        _loading = false;
        _movies = [];
        _series = [];
        _people = [];
        _topMatch = null;
        _intent = null;
      });
      return;
    }
    setState(() => _typing = true);
    _debounce = Timer(const Duration(milliseconds: 300), () => _search(query));
  }

  Future<void> _search(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return;
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _typing = false;
      _movies = [];
      _series = [];
      _people = [];
      _topMatch = null;
      _intent = null;
    });
    try {
      if (tmdbApiKey.isEmpty) {
        final catalogs = await Future.wait([
          _searchCinemeta('movie', query),
          _searchCinemeta('series', query),
        ]);
        final movies = catalogs[0];
        final series = catalogs[1];
        final matches = [...movies, ...series];
        final topMatch = matches.isEmpty ? null : matches.first;
        if (!mounted || requestId != _requestId) return;
        setState(() {
          _movies = movies;
          _series = series;
          _people = [];
          _topMatch = topMatch;
          _topMatchVote = double.tryParse(topMatch?.rating ?? '') ?? 0;
          // Genre/person/year explore chips require TMDB's discovery API.
          _intent = null;
          _loading = false;
        });
        return;
      }

      final uri = Uri.https('api.themoviedb.org', '/3/search/multi', {
        'api_key': tmdbApiKey,
        'query': query,
        'include_adult': 'false',
      });
      final response = await http.get(uri);
      if (response.statusCode != 200) throw Exception('Search failed');
      final data = json.decode(response.body) as Map<String, dynamic>;
      final results = (data['results'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      // Harbor searchAll: top match is the most popular watchable result.
      final movies = <MediaItem>[];
      final series = <MediaItem>[];
      final people = <_SearchPerson>[];
      Map<String, dynamic>? topRaw;
      var topPop = -1.0;
      for (final result in results) {
        final mediaType = result['media_type']?.toString();
        if (mediaType == 'person') {
          final knownFor = <String>[];
          final known = result['known_for'] as List? ?? const [];
          for (final entry in known) {
            if (entry is! Map) continue;
            final name = (entry['title'] ?? entry['name'])?.toString() ?? '';
            if (name.isNotEmpty) knownFor.add(name);
            if (knownFor.length >= 2) break;
          }
          people.add(
            _SearchPerson(
              id: result['id'] as int? ?? 0,
              name: (result['name'] ?? '').toString(),
              profile:
                  (result['profile_path'] == null ||
                      (result['profile_path'] as String).isEmpty)
                  ? ''
                  : 'https://image.tmdb.org/t/p/w185${result['profile_path']}',
              knownFor: knownFor.join(', ').isNotEmpty
                  ? knownFor.join(', ')
                  : (result['known_for_department']?.toString() ?? 'Cast'),
              popularity: (result['popularity'] as num?)?.toDouble() ?? 0,
            ),
          );
          continue;
        }
        if (result['poster_path'] == null) continue;
        if (mediaType == 'movie') {
          movies.add(MediaItem.fromTmdbJson(result));
        } else if (mediaType == 'tv') {
          series.add(MediaItem.fromTmdbJson(result));
        } else {
          continue;
        }
        final pop = (result['popularity'] as num?)?.toDouble() ?? 0;
        if (pop > topPop) {
          topPop = pop;
          topRaw = result;
        }
      }
      people.sort((a, b) => b.popularity.compareTo(a.popularity));
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _movies = movies;
        _series = series;
        _people = people;
        if (topRaw != null) {
          _topMatch = MediaItem.fromTmdbJson(topRaw);
          _topMatchVote = (topRaw['vote_average'] as num?)?.toDouble() ?? 0;
        }
        _intent = _detectIntent(query);
        _loading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _movies = [];
        _series = [];
        _people = [];
        _topMatch = null;
        _loading = false;
      });
    }
  }

  Future<List<MediaItem>> _searchCinemeta(String type, String query) async {
    try {
      final response = await http
          .get(
            Uri.https(
              'v3-cinemeta.strem.io',
              '/catalog/$type/top.json',
              {'skip': '0', 'search': query},
            ),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return const <MediaItem>[];
      final decoded = json.decode(response.body);
      if (decoded is! Map) return const <MediaItem>[];
      final metas = decoded['metas'] as List? ?? const [];
      return metas
          .whereType<Map>()
          .map(
            (meta) => MediaItem.fromCinemetaJson(
              Map<String, dynamic>.from(meta),
              forceSeries: type == 'series',
            ),
          )
          .where((item) => item.id > 0 && item.poster.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <MediaItem>[];
    }
  }

  // Harbor detectIntent: a bare year or an exact genre name.
  _SearchIntent? _detectIntent(String query) {
    final yearMatch = RegExp(r'^(19|20)\d{2}$').firstMatch(query.trim());
    if (yearMatch != null) {
      final year = int.parse(query.trim());
      return _SearchIntent(
        kind: 'year',
        label: 'Movies from $year',
        payload: {'year': year},
      );
    }
    final lower = query.trim().toLowerCase();
    for (final name in _movieGenres.keys) {
      if (lower == name.toLowerCase() ||
          lower == '${name.toLowerCase()} movies') {
        return _SearchIntent(
          kind: 'genre',
          label: '$name movies',
          payload: {'kind': 'movie', 'id': _movieGenres[name]},
        );
      }
    }
    for (final name in _tvGenres.keys) {
      if (lower == name.toLowerCase() ||
          lower == '${name.toLowerCase()} shows') {
        return _SearchIntent(
          kind: 'genre',
          label: '$name shows',
          payload: {'kind': 'tv', 'id': _tvGenres[name]},
        );
      }
    }
    return null;
  }

  // Harbor ExplorePane: intent chips and people open an explore frame.
  void _openIntent(_SearchIntent intent) {
    _rememberSearch(_controller.text);
    final frame = switch (intent.kind) {
      'year' => _SearchExploreFrame(
        kind: 'year',
        title: intent.label,
        loader: () async {
          final response = await http.get(
            Uri.https('api.themoviedb.org', '/3/discover/movie', {
              'api_key': tmdbApiKey,
              'primary_release_year': '${intent.payload['year']}',
              'sort_by': 'popularity.desc',
              'include_adult': 'false',
            }),
          );
          final results = response.statusCode == 200
              ? (json.decode(response.body)['results'] as List? ?? const [])
              : const [];
          return results
              .whereType<Map<String, dynamic>>()
              .where((entry) => entry['poster_path'] != null)
              .map(MediaItem.fromTmdbJson)
              .toList();
        },
      ),
      _ => _SearchExploreFrame(
        kind: 'genre',
        title: intent.label,
        loader: () async {
          final isTv = intent.payload['kind'] == 'tv';
          final response = await http.get(
            Uri.https(
              'api.themoviedb.org',
              '/3/discover/${isTv ? 'tv' : 'movie'}',
              {
                'api_key': tmdbApiKey,
                'with_genres': '${intent.payload['id']}',
                'sort_by': 'popularity.desc',
                'include_adult': 'false',
              },
            ),
          );
          final results = response.statusCode == 200
              ? (json.decode(response.body)['results'] as List? ?? const [])
              : const [];
          return results
              .whereType<Map<String, dynamic>>()
              .where((entry) => entry['poster_path'] != null)
              .map(MediaItem.fromTmdbJson)
              .toList();
        },
      ),
    };
    setState(() {
      _explore = frame;
      _exploreResults = [];
      _exploreLoading = true;
    });
    unawaited(
      frame.loader().then((items) {
        if (!mounted) return;
        setState(() {
          _exploreResults = items;
          _exploreLoading = false;
        });
      }),
    );
  }

  void _openPerson(_SearchPerson person) {
    _rememberSearch(_controller.text);
    final frame = _SearchExploreFrame(
      kind: 'person',
      title: person.name,
      loader: () async {
        final response = await http.get(
          Uri.https(
            'api.themoviedb.org',
            '/3/person/${person.id}/combined_credits',
            {'api_key': tmdbApiKey},
          ),
        );
        final cast = response.statusCode == 200
            ? (json.decode(response.body)['cast'] as List? ?? const [])
            : const [];
        final items = cast
            .whereType<Map<String, dynamic>>()
            .where((entry) => entry['poster_path'] != null)
            .toList();
        items.sort((a, b) {
          final popA = (a['popularity'] as num?)?.toDouble() ?? 0;
          final popB = (b['popularity'] as num?)?.toDouble() ?? 0;
          return popB.compareTo(popA);
        });
        return items.take(30).map(MediaItem.fromTmdbJson).toList();
      },
    );
    setState(() {
      _explore = frame;
      _exploreResults = [];
      _exploreLoading = true;
    });
    unawaited(
      frame.loader().then((items) {
        if (!mounted) return;
        setState(() {
          _exploreResults = items;
          _exploreLoading = false;
        });
      }),
    );
  }

  Future<void> _clearHistory() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('search_history');
    if (mounted) setState(() => _history = []);
  }

  Future<void> _rememberSearch(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return;
    final updatedHistory = [
      query,
      ..._history.where((entry) => entry.toLowerCase() != query.toLowerCase()),
    ].take(12).toList();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList('search_history', updatedHistory);
    if (mounted) setState(() => _history = updatedHistory);
  }

  Future<void> _removeHistoryItem(String query) async {
    final updatedHistory = _history.where((entry) => entry != query).toList();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList('search_history', updatedHistory);
    if (mounted) setState(() => _history = updatedHistory);
  }

  void _openItem(MediaItem item) {
    _rememberSearch(_controller.text);
    Navigator.of(context).push(
      createSmoothRoute(
        item.isSeries
            ? SeriesDetailsPage(series: item)
            : MovieDetailsPage(movie: item),
      ),
    );
  }

  @override
  void dispose() {
    mediaDisplayPreferencesNotifier.removeListener(_onMediaPreferencesChanged);
    _controller.dispose();
    _focusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    final hasQuery = query.length >= 2;
    return Scaffold(
      backgroundColor: backgroundColor,
      body: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF11111E),
                    backgroundColor,
                    Color(0xFF171322),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: -100,
            right: -130,
            child: GlowOrb(color: violetColor, size: 300),
          ),
          Positioned(
            top: 280,
            left: -190,
            child: GlowOrb(color: cyanColor, size: 300),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Harbor search header: big input with divider underneath.
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    10,
                    6,
                    10 + tabletTvNavigationContentInset(context),
                    0,
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () {
                          if (_explore != null) {
                            setState(() => _explore = null);
                          } else {
                            Navigator.pop(context);
                          }
                        },
                        icon: HarborIcon(
                          _explore != null
                              ? HarborIcons.arrow_back_rounded
                              : HarborIcons.close_rounded,
                        ),
                      ),
                      Expanded(
                        child: Row(
                          children: [
                            const HarborIcon(
                              HarborIcons.search_rounded,
                              size: 22,
                              color: Colors.white38,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: BpTypedField(
                                controller: _controller,
                                autofocus: true,
                                focusNode: _focusNode,
                                textInputAction: TextInputAction.search,
                                onSubmitted: (value) {
                                  _debounce?.cancel();
                                  unawaited(_search(value));
                                },
                                onChanged: _onQueryChanged,
                                style: const TextStyle(
                                  fontSize: 20,
                                  color: Colors.white,
                                ),
                                decoration: InputDecoration(
                                  hintText:
                                      'Search movies, shows, people, genres, years...',
                                  hintStyle: TextStyle(
                                    fontSize: 18,
                                    color: Colors.white.withValues(
                                      alpha: .32,
                                    ),
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding:
                                      const EdgeInsets.symmetric(
                                        vertical: 16,
                                      ),
                                ),
                              ),
                            ),
                            if (_loading || _typing)
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white38,
                                ),
                              ),
                            if (_controller.text.isNotEmpty) ...[
                              const SizedBox(width: 4),
                              BouncyButton(
                                onTap: () {
                                  _debounce?.cancel();
                                  _requestId++;
                                  _controller.clear();
                                  setState(() {
                                    _typing = false;
                                    _loading = false;
                                    _movies = [];
                                    _series = [];
                                    _people = [];
                                    _topMatch = null;
                                    _intent = null;
                                    _explore = null;
                                    _focusNode.requestFocus();
                                  });
                                },
                                child: Container(
                                  height: 36,
                                  width: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .06),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const HarborIcon(
                                    HarborIcons.close_rounded,
                                    size: 17,
                                    color: Colors.white54,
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
                Divider(height: 1, color: Colors.white.withValues(alpha: .08)),
                Expanded(
                  child: _explore != null
                      ? _buildExploreBody()
                      : _buildSearchBody(hasQuery, query),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Harbor ExplorePane: back header + eyebrow + meta rows.
  Widget _buildExploreBody() {
    final frame = _explore!;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        24,
        18,
        24 + tabletTvNavigationContentInset(context),
        140,
      ),
      children: [
        Text(
          frame.kind.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 2.2,
            color: Colors.white.withValues(alpha: .38),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          frame.title,
          style: const TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 16),
        if (_exploreLoading)
          _SearchLoadingRows()
        else if (_exploreResults.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Text(
              'Nothing found.',
              style: TextStyle(color: Colors.white.withValues(alpha: .5)),
            ),
          )
        else
          for (final item in _exploreResults)
            _SearchMetaRow(
              item: item,
              onTap: () => _openItem(item),
              onLongPress: () => unawaited(showMediaContextMenu(context, item)),
            ),
      ],
    );
  }

  Widget _buildSearchBody(bool hasQuery, String query) {
    final showResults = hasQuery && !_typing && !_loading;
    final movies = _filter == 'all' || _filter == 'movies'
        ? _movies
        : <MediaItem>[];
    final series = _filter == 'all' || _filter == 'series'
        ? _series
        : <MediaItem>[];
    final people = _filter == 'all' || _filter == 'people'
        ? _people
        : <_SearchPerson>[];
    final counts = {
      'movies': _movies.length,
      'series': _series.length,
      'people': _people.length,
    };
    final personMatch =
        _people.isNotEmpty &&
            query.isNotEmpty &&
            _people.first.name.toLowerCase().startsWith(query.toLowerCase())
        ? _people.first
        : null;
    final topMatch = _filter == 'all' ? _topMatch : null;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        24,
        18,
        24 + tabletTvNavigationContentInset(context),
        140,
      ),
      children: [
        if (!hasQuery) ...[
          if (_history.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'RECENT SEARCHES',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2,
                    color: Colors.white.withValues(alpha: .38),
                  ),
                ),
                TextButton(
                  onPressed: _clearHistory,
                  child: const Text(
                    'Clear',
                    style: TextStyle(color: Colors.white38, fontSize: 13),
                  ),
                ),
              ],
            ),
            for (final entry in _history)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const HarborIcon(
                  HarborIcons.history_rounded,
                  color: Colors.white38,
                ),
                title: Text(entry, style: const TextStyle(fontSize: 14.5)),
                onTap: () {
                  _controller.text = entry;
                  _controller.selection = TextSelection.collapsed(
                    offset: _controller.text.length,
                  );
                  unawaited(_search(entry));
                },
                trailing: IconButton(
                  tooltip: 'Remove from search history',
                  onPressed: () => unawaited(_removeHistoryItem(entry)),
                  icon: const HarborIcon(
                    HarborIcons.close_rounded,
                    color: Colors.white38,
                    size: 17,
                  ),
                ),
              ),
            const SizedBox(height: 16),
          ],
          Text(
            'Search for a movie or series to get started.',
            style: TextStyle(color: Colors.white.withValues(alpha: .45)),
          ),
        ] else if (_loading || _typing) ...[
          const _SearchLoadingRows(),
        ] else ...[
          if (_intent != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: BouncyButton(
                onTap: () => _openIntent(_intent!),
                child: Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: cyanColor.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: cyanColor.withValues(alpha: .40)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        height: 36,
                        width: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: cyanColor.withValues(alpha: .20),
                          shape: BoxShape.circle,
                        ),
                        child: HarborIcon(
                          _intent!.kind == 'year'
                              ? HarborIcons.calendar_month_rounded
                              : HarborIcons.local_offer_rounded,
                          size: 16,
                          color: cyanColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'BROWSE',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.8,
                                color: cyanColor,
                              ),
                            ),
                            Text(
                              _intent!.label,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const HarborIcon(
                        HarborIcons.subdirectory_arrow_left_rounded,
                        size: 15,
                        color: Colors.white38,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (movies.isEmpty && series.isEmpty && people.isEmpty) ...[
            const SizedBox(height: 28),
            Center(
              child: Column(
                children: [
                  Text(
                    'No matches for "$query"',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Try a different spelling, a person\'s name, a year like "1972", or a genre like "Horror".',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.white.withValues(alpha: .5),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
          ] else ...[
            // Harbor SearchFilterBar: only present kinds with counts.
            if (counts.values.where((count) => count > 0).length > 1) ...[
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.zero,
                  children: [
                    _searchFilterChip(
                      'all',
                      'All',
                      _movies.length + _series.length + _people.length,
                    ),
                    if (_movies.isNotEmpty)
                      _searchFilterChip('movies', 'Movies', counts['movies']!),
                    if (_series.isNotEmpty)
                      _searchFilterChip('series', 'Series', counts['series']!),
                    if (_people.isNotEmpty)
                      _searchFilterChip('people', 'People', counts['people']!),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            // Harbor TopMatch hero.
            if (topMatch != null) ...[
              _SearchTopMatch(
                item: topMatch,
                vote: _topMatchVote,
                onTap: () => _openItem(topMatch),
                onLongPress: () =>
                    unawaited(showMediaContextMenu(context, topMatch)),
              ),
              const SizedBox(height: 18),
            ],
            // Harbor PersonTopMatch / PeopleRow.
            if (people.isNotEmpty) ...[
              if (personMatch != null && _filter == 'all')
                _SearchPersonTopMatch(
                  person: personMatch,
                  onTap: () => _openPerson(personMatch),
                  onLongPress: () => unawaited(
                    showPersonContextMenu(
                      context,
                      tmdbId: personMatch.id,
                      name: personMatch.name,
                    ),
                  ),
                ),
              for (final person in people)
                if (person != personMatch)
                  _SearchPersonRow(
                    person: person,
                    onTap: () => _openPerson(person),
                    onLongPress: () => unawaited(
                      showPersonContextMenu(
                        context,
                        tmdbId: person.id,
                        name: person.name,
                      ),
                    ),
                  ),
              const SizedBox(height: 18),
            ],
            // Harbor MetaList sections, two-up on wide screens.
            if (movies.isNotEmpty || series.isNotEmpty)
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoUp = constraints.maxWidth > 700;
                  final movieList = [
                    if (movies.isNotEmpty) ...[
                      const _SearchSectionHeader(title: 'MOVIES'),
                      for (final item in movies)
                        _SearchMetaRow(
                          item: item,
                          onTap: () => _openItem(item),
                          onLongPress: () =>
                              unawaited(showMediaContextMenu(context, item)),
                        ),
                    ],
                  ];
                  final seriesList = [
                    if (series.isNotEmpty) ...[
                      const _SearchSectionHeader(title: 'SERIES'),
                      for (final item in series)
                        _SearchMetaRow(
                          item: item,
                          onTap: () => _openItem(item),
                          onLongPress: () =>
                              unawaited(showMediaContextMenu(context, item)),
                        ),
                    ],
                  ];
                  if (!twoUp) {
                    return Column(children: [...movieList, ...seriesList]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: Column(children: movieList)),
                      const SizedBox(width: 26),
                      Expanded(child: Column(children: seriesList)),
                    ],
                  );
                },
              ),
          ],
        ],
      ],
    );
  }

  Widget _searchFilterChip(String key, String label, int count) {
    final active = _filter == key;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: BouncyButton(
        onTap: () => setState(() => _filter = key),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? Colors.white.withValues(alpha: .14)
                : Colors.white.withValues(alpha: .05),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: Colors.white.withValues(alpha: active ? .20 : .08),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : Colors.white60,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 11.5,
                  color: Colors.white.withValues(alpha: .40),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchSectionHeader extends StatelessWidget {
  const _SearchSectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 2,
          color: Colors.white.withValues(alpha: .38),
        ),
      ),
    );
  }
}

// Harbor TopMatch: poster + accent eyebrow + display title + meta row.
class _SearchTopMatch extends StatelessWidget {
  const _SearchTopMatch({
    required this.item,
    required this.vote,
    required this.onTap,
    this.onLongPress,
  });

  final MediaItem item;
  final double vote;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final rating = vote > 0 ? vote.toStringAsFixed(1) : null;
    return BouncyButton(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .10)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                height: 156,
                width: 104,
                color: elevatedColor,
                child: item.poster.isEmpty
                    ? null
                    : CachedNetworkImage(
                        imageUrl: item.poster,
                        fit: BoxFit.cover,
                        memCacheWidth: 240,
                        errorWidget: (_, _, _) =>
                            ColoredBox(color: elevatedColor),
                      ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TOP MATCH',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2.2,
                      color: cyanColor,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w500,
                      height: 1.1,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        item.isSeries ? 'Series' : 'Movie',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: .60),
                        ),
                      ),
                      if (item.releaseDate.isNotEmpty) ...[
                        _dot(),
                        Text(
                          item.releaseDate.split('-')[0],
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: .60),
                          ),
                        ),
                      ],
                      if (rating != null) ...[
                        _dot(),
                        HarborIcon(HarborIcons.star_rounded, size: 13, color: cyanColor),
                        Text(
                          rating,
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (item.overview.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      item.overview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: Colors.white.withValues(alpha: .5),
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
  }

  Widget _dot() => Container(
    width: 3,
    height: 3,
    margin: const EdgeInsets.symmetric(horizontal: 7),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .35),
      shape: BoxShape.circle,
    ),
  );
}

// Harbor PersonTopMatch: wide card with the circular profile photo.
class _SearchPersonTopMatch extends StatelessWidget {
  const _SearchPersonTopMatch({
    required this.person,
    required this.onTap,
    this.onLongPress,
  });

  final _SearchPerson person;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return BouncyButton(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: cyanColor.withValues(alpha: .30)),
        ),
        child: Row(
          children: [
            Container(
              height: 64,
              width: 64,
              decoration: BoxDecoration(
                color: elevatedColor,
                shape: BoxShape.circle,
              ),
              clipBehavior: Clip.antiAlias,
              child: person.profile.isEmpty
                  ? const HarborIcon(HarborIcons.person_rounded, color: Colors.white24)
                  : CachedNetworkImage(
                      imageUrl: person.profile,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) =>
                          ColoredBox(color: elevatedColor),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TOP PERSON MATCH',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 2.2,
                      color: cyanColor,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    person.knownFor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: .5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Harbor PeopleRow entry: compact circle + name + known for.
class _SearchPersonRow extends StatelessWidget {
  const _SearchPersonRow({
    required this.person,
    required this.onTap,
    this.onLongPress,
  });

  final _SearchPerson person;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return BouncyButton(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            Container(
              height: 44,
              width: 44,
              decoration: BoxDecoration(
                color: elevatedColor,
                shape: BoxShape.circle,
              ),
              clipBehavior: Clip.antiAlias,
              child: person.profile.isEmpty
                  ? const HarborIcon(
                      HarborIcons.person_rounded,
                      color: Colors.white24,
                      size: 20,
                    )
                  : CachedNetworkImage(
                      imageUrl: person.profile,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) =>
                          ColoredBox(color: elevatedColor),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    person.knownFor,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: .45),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Harbor MetaRow: list row with poster, name, year/rating and synopsis.
class _SearchMetaRow extends StatelessWidget {
  const _SearchMetaRow({
    required this.item,
    required this.onTap,
    this.onLongPress,
  });

  final MediaItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final year = item.releaseDate.split('-')[0];
    final rating = item.voteAverage > 0
        ? item.voteAverage.toStringAsFixed(1)
        : null;
    return BouncyButton(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 96,
              width: 64,
              decoration: BoxDecoration(
                color: elevatedColor,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x88000000),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: item.poster.isEmpty
                  ? null
                  : CachedNetworkImage(
                      imageUrl: item.poster,
                      fit: BoxFit.cover,
                      memCacheWidth: 160,
                      errorWidget: (_, _, _) =>
                          ColoredBox(color: elevatedColor),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (year.isNotEmpty && year != 'Untitled')
                        Text(
                          year,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.white.withValues(alpha: .5),
                          ),
                        ),
                      if (year.isNotEmpty && rating != null) _searchDot(),
                      if (rating != null) ...[
                        HarborIcon(HarborIcons.star_rounded, size: 12, color: cyanColor),
                        Text(
                          rating,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (item.overview.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      item.overview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.3,
                        color: Colors.white.withValues(alpha: .42),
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
  }

  Widget _searchDot() => Container(
    width: 3,
    height: 3,
    margin: const EdgeInsets.symmetric(horizontal: 6),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .35),
      shape: BoxShape.circle,
    ),
  );
}

// Harbor LoadingRows skeleton.
class _SearchLoadingRows extends StatefulWidget {
  const _SearchLoadingRows();

  @override
  State<_SearchLoadingRows> createState() => _SearchLoadingRowsState();
}

class _SearchLoadingRowsState extends State<_SearchLoadingRows>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final opacity = .18 + .16 * _controller.value;
        Widget block(double height, {double radius = 16}) => Container(
          height: height,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(radius),
          ),
        );
        return Column(
          children: [
            block(128),
            const SizedBox(height: 12),
            for (var i = 0; i < 4; i++) ...[
              block(60, radius: 12),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}
