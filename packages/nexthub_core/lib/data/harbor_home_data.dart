part of 'data.dart';

// ---------------------------------------------------------------------------
// Harbor home data layer:
//   - the TMDB collections catalog (lib/collections-catalog.ts port)
//   - home row customization (lib/home-customization.ts port)
//   - Trakt home rails (lib/trakt/home-rails.ts port)
//   - add-on catalog rows (loadAddonRows / mergeRows port)
// ---------------------------------------------------------------------------

class CatalogCollection {
  const CatalogCollection(this.id, this.name, this.cats);
  final int id;
  final String name;
  final List<String> cats;
}

const harborCollectionsCatalog = <CatalogCollection>[
  CatalogCollection(10, 'Star Wars', ['Sagas', 'Sci-Fi']),
  CatalogCollection(1241, 'Harry Potter', ['Sagas', 'Fantasy']),
  CatalogCollection(119, 'The Lord of the Rings', ['Sagas', 'Fantasy']),
  CatalogCollection(121938, 'The Hobbit', ['Sagas', 'Fantasy']),
  CatalogCollection(263, 'The Dark Knight Trilogy', ['Superheroes', 'Crime']),
  CatalogCollection(328, 'Jurassic Park', ['Adventure', 'Sci-Fi']),
  CatalogCollection(87096, 'Avatar', ['Sagas', 'Sci-Fi']),
  CatalogCollection(9485, 'The Fast and the Furious', ['Action']),
  CatalogCollection(87359, 'Mission: Impossible', ['Action']),
  CatalogCollection(645, 'James Bond 007', ['Action']),
  CatalogCollection(295, 'Pirates of the Caribbean', ['Adventure', 'Fantasy']),
  CatalogCollection(2344, 'The Matrix', ['Sci-Fi', 'Action']),
  CatalogCollection(404609, 'John Wick', ['Action']),
  CatalogCollection(84, 'Indiana Jones', ['Adventure']),
  CatalogCollection(8091, 'Alien', ['Sci-Fi', 'Horror']),
  CatalogCollection(399, 'Predator', ['Sci-Fi', 'Action']),
  CatalogCollection(528, 'The Terminator', ['Sci-Fi', 'Action']),
  CatalogCollection(264, 'Back to the Future', ['Sci-Fi', 'Adventure', 'Comedy']),
  CatalogCollection(131635, 'The Hunger Games', ['Sagas', 'Sci-Fi']),
  CatalogCollection(1575, 'Rocky', ['Action']),
  CatalogCollection(8945, 'Mad Max', ['Action', 'Sci-Fi']),
  CatalogCollection(1570, 'Die Hard', ['Action']),
  CatalogCollection(86311, 'The Avengers', ['Superheroes']),
  CatalogCollection(284433, 'Guardians of the Galaxy', ['Superheroes', 'Comedy']),
  CatalogCollection(448150, 'Deadpool', ['Superheroes', 'Comedy']),
  CatalogCollection(556, 'Spider-Man', ['Superheroes']),
  CatalogCollection(748, 'X-Men', ['Superheroes']),
  CatalogCollection(8650, 'Transformers', ['Action', 'Sci-Fi']),
  CatalogCollection(726871, 'Dune', ['Sagas', 'Sci-Fi']),
  CatalogCollection(173710, 'Planet of the Apes', ['Sci-Fi']),
  CatalogCollection(31562, 'The Bourne Series', ['Action']),
  CatalogCollection(134004, 'Taken', ['Action']),
  CatalogCollection(126125, 'The Expendables', ['Action']),
  CatalogCollection(2883, 'Kill Bill', ['Action', 'Crime']),
  CatalogCollection(2980, 'Ghostbusters', ['Comedy', 'Fantasy']),
  CatalogCollection(86055, 'Men in Black', ['Sci-Fi', 'Comedy']),
  CatalogCollection(304, "Ocean's", ['Crime', 'Comedy']),
  CatalogCollection(138101, 'Sherlock Holmes', ['Crime', 'Adventure']),
  CatalogCollection(230, 'The Godfather', ['Crime']),
  CatalogCollection(8675, 'The Mummy', ['Adventure', 'Horror']),
  CatalogCollection(313086, 'The Conjuring Universe', ['Horror']),
  CatalogCollection(91361, 'Halloween', ['Horror']),
  CatalogCollection(656, 'Saw', ['Horror']),
  CatalogCollection(2602, 'Scream', ['Horror']),
  CatalogCollection(8581, 'A Nightmare on Elm Street', ['Horror']),
  CatalogCollection(17255, 'Resident Evil', ['Horror', 'Action']),
  CatalogCollection(720879, 'Sonic the Hedgehog', ['Animation', 'Adventure']),
  CatalogCollection(10194, 'Toy Story', ['Animation']),
  CatalogCollection(468222, 'The Incredibles', ['Animation', 'Superheroes']),
  CatalogCollection(137697, 'Finding Nemo', ['Animation']),
  CatalogCollection(137696, 'Monsters, Inc.', ['Animation']),
  CatalogCollection(87118, 'Cars', ['Animation']),
  CatalogCollection(386382, 'Frozen', ['Animation', 'Fantasy']),
  CatalogCollection(2150, 'Shrek', ['Animation', 'Comedy']),
  CatalogCollection(14890, 'Madagascar', ['Animation', 'Comedy']),
  CatalogCollection(89137, 'How to Train Your Dragon', ['Animation', 'Fantasy']),
  CatalogCollection(77816, 'Kung Fu Panda', ['Animation', 'Comedy']),
  CatalogCollection(86066, 'Despicable Me', ['Animation', 'Comedy']),
  CatalogCollection(8354, 'Ice Age', ['Animation', 'Comedy']),
  CatalogCollection(420, 'The Chronicles of Narnia', ['Fantasy', 'Adventure']),
  CatalogCollection(0, 'Star Trek', ['Sci-Fi', 'Sagas']),
  CatalogCollection(0, 'Rambo', ['Action']),
  CatalogCollection(0, 'Lethal Weapon', ['Action', 'Crime']),
  CatalogCollection(0, 'Bad Boys', ['Action', 'Comedy']),
  CatalogCollection(0, 'Rush Hour', ['Action', 'Comedy']),
  CatalogCollection(0, 'The Equalizer', ['Action']),
  CatalogCollection(0, 'Top Gun', ['Action']),
  CatalogCollection(0, 'Creed', ['Action']),
  CatalogCollection(0, 'The Karate Kid', ['Action', 'Adventure']),
  CatalogCollection(0, 'Blade', ['Superheroes', 'Horror']),
  CatalogCollection(0, 'Hellboy', ['Superheroes', 'Fantasy']),
  CatalogCollection(0, 'Wonder Woman', ['Superheroes']),
  CatalogCollection(0, 'Aquaman', ['Superheroes']),
  CatalogCollection(0, 'Venom', ['Superheroes']),
  CatalogCollection(0, 'Thor', ['Superheroes']),
  CatalogCollection(0, 'Captain America', ['Superheroes']),
  CatalogCollection(0, 'Iron Man', ['Superheroes']),
  CatalogCollection(0, 'Ant-Man', ['Superheroes', 'Comedy']),
  CatalogCollection(0, 'Doctor Strange', ['Superheroes', 'Fantasy']),
  CatalogCollection(0, 'Black Panther', ['Superheroes']),
  CatalogCollection(0, 'Fantastic Beasts', ['Fantasy', 'Sagas']),
  CatalogCollection(0, 'The Maze Runner', ['Sci-Fi', 'Adventure']),
  CatalogCollection(0, 'Divergent', ['Sci-Fi', 'Adventure']),
  CatalogCollection(0, 'Percy Jackson', ['Fantasy', 'Adventure']),
  CatalogCollection(0, 'The Twilight Saga', ['Fantasy', 'Sagas']),
  CatalogCollection(0, 'Pacific Rim', ['Sci-Fi', 'Action']),
  CatalogCollection(0, 'Cloverfield', ['Sci-Fi', 'Horror']),
  CatalogCollection(0, 'A Quiet Place', ['Horror', 'Sci-Fi']),
  CatalogCollection(0, 'The Purge', ['Horror']),
  CatalogCollection(0, 'Insidious', ['Horror']),
  CatalogCollection(0, 'Annabelle', ['Horror']),
  CatalogCollection(0, 'Final Destination', ['Horror']),
  CatalogCollection(0, 'Paranormal Activity', ['Horror']),
  CatalogCollection(0, "Child's Play", ['Horror']),
  CatalogCollection(0, 'The Texas Chainsaw Massacre', ['Horror']),
  CatalogCollection(0, 'Evil Dead', ['Horror']),
  CatalogCollection(0, 'Underworld', ['Horror', 'Action']),
  CatalogCollection(0, 'Godzilla', ['Sci-Fi', 'Action']),
  CatalogCollection(0, 'Knives Out', ['Crime', 'Comedy']),
  CatalogCollection(0, 'Now You See Me', ['Crime']),
  CatalogCollection(0, 'National Treasure', ['Adventure']),
  CatalogCollection(0, 'Night at the Museum', ['Comedy', 'Fantasy']),
  CatalogCollection(0, '21 Jump Street', ['Comedy', 'Action']),
  CatalogCollection(0, 'Pitch Perfect', ['Comedy']),
  CatalogCollection(0, 'Mamma Mia!', ['Comedy']),
  CatalogCollection(0, 'Bridget Jones', ['Comedy']),
  CatalogCollection(0, 'Hotel Transylvania', ['Animation', 'Comedy']),
  CatalogCollection(0, 'The Secret Life of Pets', ['Animation', 'Comedy']),
  CatalogCollection(0, 'Sing', ['Animation']),
  CatalogCollection(0, 'Trolls', ['Animation']),
  CatalogCollection(0, 'Minions', ['Animation', 'Comedy']),
  CatalogCollection(0, 'The Lego Movie', ['Animation', 'Comedy']),
  CatalogCollection(0, 'Spider-Man: Spider-Verse', ['Animation', 'Superheroes']),
  CatalogCollection(0, 'Kingsman', ['Action', 'Comedy']),
  CatalogCollection(0, 'Sicario', ['Crime', 'Action']),
  CatalogCollection(0, 'Zoolander', ['Comedy']),
  CatalogCollection(0, 'Austin Powers', ['Comedy']),
  CatalogCollection(0, 'Scary Movie', ['Comedy', 'Horror']),
  CatalogCollection(0, 'The Hangover', ['Comedy']),
  CatalogCollection(0, 'Jackass', ['Comedy']),
  CatalogCollection(0, 'Magic Mike', ['Comedy']),
  CatalogCollection(0, 'Fifty Shades', ['Sagas']),
  CatalogCollection(0, 'After', ['Sagas']),
  CatalogCollection(0, 'To All the Boys', ['Comedy']),
  CatalogCollection(0, 'The Princess Diaries', ['Comedy']),
];

class CollectionMeta {
  const CollectionMeta({
    required this.id,
    required this.name,
    required this.backdropUrl,
    required this.count,
  });
  final int id;
  final String name;
  final String backdropUrl;
  final int count;
}

/// TMDB collection metadata with a resolve-by-name pass for the catalog
/// entries Harbor left without ids (CollectionCard's tmdbSearchCollectionId).
class HarborCollectionsData {
  HarborCollectionsData._();
  static final HarborCollectionsData instance = HarborCollectionsData._();

  final Map<String, Future<CollectionMeta?>> _metaCache = {};
  final Map<int, Future<List<MediaItem>>> _partsCache = {};

  Future<CollectionMeta?> meta(CatalogCollection entry) {
    final cacheKey = '${entry.id}:${entry.name}';
    return _metaCache.putIfAbsent(cacheKey, () => _loadMeta(entry));
  }

  Future<CollectionMeta?> _loadMeta(CatalogCollection entry) async {
    if (tmdbApiKey.isEmpty) return null;
    int id = entry.id;
    if (id <= 0) {
      id = await _searchCollectionId(entry.name) ?? 0;
    }
    if (id <= 0) return null;
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/collection/$id',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 14));
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body) as Map<String, dynamic>;
      final parts = (data['parts'] as List? ?? []).whereType<Map>().length;
      final backdropPath = data['backdrop_path'] as String?;
      return CollectionMeta(
        id: id,
        name: (data['name'] as String?)?.trim().isNotEmpty == true
            ? data['name'] as String
            : entry.name,
        backdropUrl: backdropPath == null
            ? ''
            : 'https://image.tmdb.org/t/p/w780$backdropPath',
        count: parts,
      );
    } catch (_) {
      return null;
    }
  }

  Future<int?> _searchCollectionId(String name) async {
    if (tmdbApiKey.isEmpty) return null;
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/search/collection',
              {'api_key': tmdbApiKey, 'query': name},
            ),
          )
          .timeout(const Duration(seconds: 14));
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List? ?? [];
      for (final node in results.whereType<Map>()) {
        final resultName = (node['name'] as String?)?.toLowerCase() ?? '';
        if (resultName == name.toLowerCase()) {
          return (node['id'] as num?)?.toInt();
        }
      }
      if (results.isNotEmpty) {
        return ((results.first as Map)['id'] as num?)?.toInt();
      }
    } catch (_) {}
    return null;
  }

  Future<List<MediaItem>> parts(int id) {
    return _partsCache.putIfAbsent(id, () => _loadParts(id));
  }

  Future<List<MediaItem>> _loadParts(int id) async {
    if (tmdbApiKey.isEmpty) return const <MediaItem>[];
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/collection/$id',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 14));
      if (response.statusCode != 200) return const <MediaItem>[];
      final data = json.decode(response.body) as Map<String, dynamic>;
      return (data['parts'] as List? ?? [])
          .whereType<Map>()
          .where((node) => (node['poster_path'] as String?) != null)
          .map((node) => MediaItem.fromTmdbJson(Map<String, dynamic>.from(node)))
          .toList(growable: false);
    } catch (_) {
      return const <MediaItem>[];
    }
  }
}

// ---------------------------------------------------------------------------
// Home row customization — Harbor home-customization.ts: an order list, a
// hidden list, and renamed titles, persisted and applied to the live rows.
// ---------------------------------------------------------------------------

class HomeRowCustomization {
  const HomeRowCustomization({
    this.order = const [],
    this.hidden = const [],
    this.renamed = const {},
  });

  final List<String> order;
  final List<String> hidden;
  final Map<String, String> renamed;

  Map<String, dynamic> toJson() => {
    'order': order,
    'hidden': hidden,
    'renamed': renamed,
  };

  factory HomeRowCustomization.fromJson(Map<String, dynamic> json) =>
      HomeRowCustomization(
        order: (json['order'] as List? ?? [])
            .whereType<String>()
            .toList(growable: false),
        hidden: (json['hidden'] as List? ?? [])
            .whereType<String>()
            .toList(growable: false),
        renamed: (json['renamed'] as Map? ?? {}).map(
          (key, value) => MapEntry(key.toString(), value.toString()),
        ),
      );
}

/// One per-tab row-customization store (Harbor keeps one for Home; we extend
/// the same model to the Movies and Series tabs).
class RowCustomStore {
  RowCustomStore(this.prefsKey);

  final String prefsKey;
  final ValueNotifier<HomeRowCustomization> notifier = ValueNotifier(
    const HomeRowCustomization(),
  );

  /// The live section keys, set by the owning page during build.
  List<String> keys = const [];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return;
    try {
      notifier.value = HomeRowCustomization.fromJson(
        json.decode(raw) as Map<String, dynamic>,
      );
    } catch (_) {}
  }

  Future<void> save(HomeRowCustomization value) async {
    notifier.value = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, json.encode(value.toJson()));
  }

  Future<void> move(String key, int delta) async {
    final custom = notifier.value;
    final order = rowsEffectiveOrder(keys, custom);
    final index = order.indexOf(key);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= order.length) return;
    final next = order.toList();
    final temp = next[index];
    next[index] = next[target];
    next[target] = temp;
    await save(
      HomeRowCustomization(
        order: next,
        hidden: custom.hidden,
        renamed: custom.renamed,
      ),
    );
  }

  Future<void> toggle(String key) async {
    final custom = notifier.value;
    final hidden = custom.hidden.toList();
    if (hidden.contains(key)) {
      hidden.remove(key);
    } else {
      hidden.add(key);
    }
    await save(
      HomeRowCustomization(
        order: custom.order,
        hidden: hidden,
        renamed: custom.renamed,
      ),
    );
  }

  Future<void> rename(String key, String label) async {
    final custom = notifier.value;
    final renamed = Map<String, String>.of(custom.renamed);
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      renamed.remove(key);
    } else {
      renamed[key] = trimmed;
    }
    await save(
      HomeRowCustomization(
        order: custom.order,
        hidden: custom.hidden,
        renamed: renamed,
      ),
    );
  }
}

final homeRowStore = RowCustomStore('home_row_customization');
Future<void> loadHomeRowStore() async {
  await Future.wait([
    homeRowStore.load(),
    moviesRowStore.load(),
    seriesRowStore.load(),
  ]);
}
final moviesRowStore = RowCustomStore('movies_row_customization');
final seriesRowStore = RowCustomStore('series_row_customization');

/// Harbor effectiveOrder: the stored order wins, then any live row it never
/// mentioned keeps its natural slot.
List<String> rowsEffectiveOrder(
  List<String> liveKeys,
  HomeRowCustomization custom,
) {
  final liveSet = liveKeys.toSet();
  final out = <String>[];
  for (final key in custom.order) {
    if (liveSet.remove(key)) out.add(key);
  }
  out.addAll(liveKeys.where((key) => !out.contains(key)));
  return out;
}

/// Harbor applyHomeRowCustomization over (key, title, widget) sections:
/// stored order wins, hidden rows drop, renamed titles override.
List<(String, String, Widget)> applyRowCustomization(
  List<(String, String, Widget)> sections,
  RowCustomStore store,
) {
  store.keys = [for (final section in sections) section.$1];
  final custom = store.notifier.value;
  final order = rowsEffectiveOrder(store.keys, custom);
  final byKey = {for (final section in sections) section.$1: section};
  final out = <(String, String, Widget)>[];
  for (final key in order) {
    if (custom.hidden.contains(key)) continue;
    final section = byKey[key];
    if (section == null) continue;
    final renamed = custom.renamed[key];
    out.add((key, renamed ?? section.$2, section.$3));
  }
  return out;
}

/// Default titles for the built-in home rows, in their natural slot order.
const List<(String, String)> homeRowDefaultEntries = <(String, String)>[
  ('hero', 'Featured for you'),
  ('cw', 'Jump back in'),
  ('streaming', 'Your Streaming'),
  ('top10', 'Top 10 Movies Today'),
  ('collections', 'Collections'),
  ('trakt_watchlist', 'Your Trakt Watchlist'),
  ('trakt_upcoming', 'Up Next on Trakt'),
  ('trakt_recs_movies', 'Trakt Recommends: Movies'),
  ('trakt_recs_shows', 'Trakt Recommends: Series'),
  ('in_theaters', 'In Theaters Now'),
  ('trending', 'Trending Now'),
  ('popular_movies', 'Popular Movies'),
  ('popular_series', 'Popular TV Series'),
];

/// The Movies tab rows (their natural slot order), genres included.
Future<List<(String, String)>> loadMoviesRowEntries() async {
  return [
    ('movies_hero', 'Featured tonight'),
    ('movies_streaming', 'Your Streaming'),
    ('movies_top10', 'Top 10 Movies Today'),
    ('movies_trending', 'Trending Movies'),
    ('movies_in_theaters', 'In Theaters Now'),
    ('movies_popular', 'Popular Movies'),
    ('movies_collections', 'Collections'),
    for (final genre in movieBrowseGenres) ('movies_genre:${genre.id}', genre.label),
  ];
}

/// The Series tab rows (their natural slot order), genres included.
Future<List<(String, String)>> loadSeriesRowEntries() async {
  return [
    ('series_hero', 'Shows hero'),
    ('series_streaming', 'Your Streaming'),
    ('series_top10', 'Top 10 Series Today'),
    ('series_trending', 'Trending Series'),
    ('series_popular', 'Popular Series'),
    ('series_on_air', 'On The Air'),
    for (final genre in seriesBrowseGenres) ('series_genre:${genre.id}', genre.label),
  ];
}

/// The customization list: built-in rows plus one entry per installed
/// add-on catalog (Harbor shows those in the same customization menu).
Future<List<(String, String)>> loadHomeRowEntries() async {
  final specs = await HarborAddonRows.instance.load();
  return [
    ...homeRowDefaultEntries,
    for (final spec in specs)
      (spec.key, '${spec.addonName} · ${spec.title}'),
  ];
}

// ---------------------------------------------------------------------------
// Trakt home rails — lib/trakt/home-rails.ts: watchlist, upcoming episodes,
// movie recommendations and show recommendations, hydrated through TMDB.
// ---------------------------------------------------------------------------

class TraktHomeRails {
  const TraktHomeRails({
    this.watchlist = const [],
    this.upcoming = const [],
    this.recsMovies = const [],
    this.recsShows = const [],
  });
  final List<MediaItem> watchlist;
  final List<MediaItem> upcoming;
  final List<MediaItem> recsMovies;
  final List<MediaItem> recsShows;
}

extension on TraktService {
  Future<List<Map<String, dynamic>>> fetchWatchlistRaw() async {
    if (!isAuthenticated) return const [];
    final raw = await getJson(
      Uri.https('api.trakt.tv', '/sync/watchlist', {
        'sort_by': 'added',
        'sort_how': 'desc',
      }),
    );
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> fetchRecommendationsRaw(
    bool movies,
  ) async {
    if (!isAuthenticated) return const [];
    final raw = await getJson(
      Uri.https(
        'api.trakt.tv',
        movies ? '/recommendations/movies' : '/recommendations/shows',
      ),
    );
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  /// /calendars/my/shows/{start}/{days}: the shows with episodes airing in
  /// the next [days] days (Harbor's fetchUpcomingEpisodes).
  Future<List<Map<String, dynamic>>> fetchUpcomingShowEpisodes(
    int days,
  ) async {
    if (!isAuthenticated) return const [];
    final today = DateTime.now().toUtc().toIso8601String().substring(0, 10);
    final raw = await getJson(
      Uri.https('api.trakt.tv', '/calendars/my/shows/$today/$days'),
    );
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }
}

/// Harbor hydrateTraktItems: Trakt items carry TMDB or IMDb ids; the TMDB id
/// resolves directly, the IMDb one through /find.
/// Trakt watchlist `listed_at` per TMDB id — Harbor's `contextDate`, driving
/// the library's date groups for Trakt items.
final Map<int, int> traktWatchlistListedAt = {};

Future<List<MediaItem>> hydrateTraktItems(
  List<Map<String, dynamic>> items, {
  bool recordListedAt = false,
}) async {
  final out = <MediaItem>[];
  for (final entry in items) {
    final isShow = entry['type'] == 'show' || entry['show'] != null;
    final node = entry['show'] as Map<String, dynamic>? ??
        entry['movie'] as Map<String, dynamic>? ??
        entry[isShow ? 'show' : 'movie'] as Map<String, dynamic>?;
    if (node == null) continue;
    if (recordListedAt) {
      final tmdbId = ((node['ids'] as Map<String, dynamic>?)?['tmdb'] as num?)
          ?.toInt();
      final listedAt = DateTime.tryParse(
        '${entry['listed_at'] ?? ''}',
      )?.millisecondsSinceEpoch;
      if (tmdbId != null && listedAt != null) {
        traktWatchlistListedAt[tmdbId] = listedAt;
      }
    }
    final media = await _hydrateTraktNode(
      Map<String, dynamic>.from(node),
      isSeries: isShow,
    );
    if (media != null) out.add(media);
  }
  return out;
}

Future<MediaItem?> _hydrateTraktNode(
  Map<String, dynamic> node, {
  required bool isSeries,
}) async {
  final ids = node['ids'] as Map<String, dynamic>? ?? const {};
  final tmdbId = (ids['tmdb'] as num?)?.toInt() ?? 0;
  final imdbId = ids['imdb']?.toString() ?? '';
  if (tmdbApiKey.isEmpty) {
    if (!RegExp(r'^tt\d+$').hasMatch(imdbId)) return null;
    try {
      final response = await http
          .get(
            Uri.https(
              'v3-cinemeta.strem.io',
              '/meta/${isSeries ? 'series' : 'movie'}/$imdbId.json',
            ),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final decoded = json.decode(response.body);
      if (decoded is! Map || decoded['meta'] is! Map) return null;
      return MediaItem.fromCinemetaJson(
        Map<String, dynamic>.from(decoded['meta'] as Map),
        forceSeries: isSeries,
      );
    } catch (_) {
      return null;
    }
  }
  Map<String, dynamic>? found;
  if (tmdbId > 0) {
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/${isSeries ? 'tv' : 'movie'}/$tmdbId',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        found = json.decode(response.body) as Map<String, dynamic>;
      }
    } catch (_) {}
  }
  if (found == null && imdbId.isNotEmpty) {
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/find/$imdbId',
              {'api_key': tmdbApiKey, 'external_source': 'imdb_id'},
            ),
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        final candidates =
            (isSeries
                ? data['tv_results'] as List?
                : data['movie_results'] as List?) ??
            const [];
        if (candidates.isNotEmpty) {
          found = Map<String, dynamic>.from(candidates.first as Map);
        }
      }
    } catch (_) {}
  }
  if (found == null) return null;
  return MediaItem.fromTmdbJson(found, forceSeries: isSeries);
}

Future<TraktHomeRails> loadTraktHomeRails() async {
  if (!TraktService.instance.isAuthenticated) return const TraktHomeRails();
  try {
    final results = await Future.wait([
      TraktService.instance.fetchWatchlistRaw(),
      TraktService.instance.fetchRecommendationsRaw(true),
      TraktService.instance.fetchRecommendationsRaw(false),
      TraktService.instance.fetchUpcomingShowEpisodes(14),
    ]);
    final watchlistRaw = results[0].take(24).toList(growable: false);
    final recMovieRaw = results[1].take(24).toList(growable: false);
    final recShowRaw = results[2].take(24).toList(growable: false);
    final upcomingShows = <Map<String, dynamic>>{};
    final seenShows = <String>{};
    for (final row in results[3]) {
      final show = row['show'] as Map<String, dynamic>?;
      final ids = show?['ids'] as Map<String, dynamic>?;
      final key = '${ids?['imdb'] ?? ids?['tmdb'] ?? row.hashCode}';
      if (seenShows.add(key)) upcomingShows.add(row);
    }
    final hydrated = await Future.wait([
      hydrateTraktItems(watchlistRaw, recordListedAt: true),
      hydrateTraktItems(upcomingShows.take(24).toList(growable: false)),
      hydrateTraktItems(recMovieRaw),
      hydrateTraktItems(recShowRaw),
    ]);
    return TraktHomeRails(
      watchlist: hydrated[0],
      upcoming: hydrated[1],
      recsMovies: hydrated[2],
      recsShows: hydrated[3],
    );
  } catch (_) {
    return const TraktHomeRails();
  }
}

// ---------------------------------------------------------------------------
// Add-on catalog rows — Harbor's loadAddonRows: every installed add-on's
// catalogs becomes a home row, fed from the add-on's own catalog endpoint.
// ---------------------------------------------------------------------------

class AddonCatalogRowSpec {
  const AddonCatalogRowSpec({
    required this.key,
    required this.addonName,
    required this.manifestUrl,
    required this.type,
    required this.catalogId,
    required this.title,
  });
  final String key;
  final String addonName;
  final String manifestUrl;
  final String type; // 'movie' | 'series'
  final String catalogId;
  final String title;
}

class HarborAddonRows {
  HarborAddonRows._();
  static final HarborAddonRows instance = HarborAddonRows._();

  List<AddonCatalogRowSpec>? _specs;
  Future<List<AddonCatalogRowSpec>> load() async {
    if (_specs != null) return Future.value(_specs);
    return _load();
  }

  Future<List<AddonCatalogRowSpec>> _load() async {
    final specs = <AddonCatalogRowSpec>[];
    await MediaSourceSettings().load();
    for (final url in MediaSourceSettings().stremioAddons) {
      try {
        final manifest = await StremioAddonClient.loadManifest(url);
        for (final resource in manifest.resources.whereType<Map>()) {
          if ((resource['name']?.toString() ?? '') != 'catalog') continue;
          final scopedTypes = (resource['types'] as List? ?? [])
              .map((value) => value.toString())
              .toList();
          final types = scopedTypes.isEmpty
              ? manifest.types
              : scopedTypes
                    .where((type) => type == 'movie' || type == 'series')
                    .toList();
          // A catalog that requires the search extra has no home row
          // (Harbor skips those too).
          final requiredExtras = (resource['extra'] as List? ?? const [])
              .whereType<Map>()
              .where((extra) => extra['isRequired'] == true)
              .map((extra) => extra['name']?.toString() ?? '')
              .toSet();
          if (requiredExtras.contains('search')) continue;
          for (final catalog in (resource['catalogs'] as List? ?? const [])) {
            final node = catalog is Map ? catalog : null;
            var catalogType = node?['type']?.toString() ?? '';
            if (catalogType.isEmpty) {
              catalogType = types.isNotEmpty ? types.first : '';
            }
            if (catalogType != 'movie' && catalogType != 'series') continue;
            final catalogId = node?['id']?.toString() ?? '';
            if (catalogId.isEmpty) continue;
            specs.add(
              AddonCatalogRowSpec(
                key: 'addon:${manifest.id}:$catalogType:$catalogId',
                addonName: manifest.name,
                manifestUrl: url,
                type: catalogType,
                catalogId: catalogId,
                title: node?['name']?.toString() ?? catalogId,
              ),
            );
          }
        }
      } catch (_) {
        continue;
      }
    }
    _specs = specs;
    return specs;
  }

  Future<List<MediaItem>> fetchPage(AddonCatalogRowSpec spec) async {
    try {
      final manifest = await StremioAddonClient.loadManifest(spec.manifestUrl);
      final segments = manifest.manifestUrl.pathSegments.toList();
      if (segments.isNotEmpty &&
          segments.last.toLowerCase() == 'manifest.json') {
        segments.removeLast();
      }
      final target = manifest.manifestUrl.replace(
        pathSegments: [
          ...segments,
          'catalog',
          spec.type,
          '${spec.catalogId}.json',
        ],
      );
      final response = await http
          .get(target, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const <MediaItem>[];
      }
      final data = json.decode(response.body);
      final metas = data is Map ? (data['metas'] as List? ?? []) : const [];
      return metas
          .whereType<Map>()
          .map(
            (node) => _mediaItemFromStremioMeta(
              Map<String, dynamic>.from(node),
              spec.type,
            ),
          )
          .toList(growable: false);
    } catch (_) {
      return const <MediaItem>[];
    }
  }
}

/// A Stremio meta preview → the app's MediaItem.
MediaItem _mediaItemFromStremioMeta(Map<String, dynamic> node, String type) {
  final id = node['id']?.toString() ?? '';
  final isSeries = type == 'series' || id.contains(':');
  final tmdbMatch = RegExp(r'tmdb:(\d+)').firstMatch(id);
  return MediaItem(
    id: tmdbMatch != null ? int.parse(tmdbMatch.group(1)!) : 0,
    title: node['name']?.toString() ?? 'Untitled',
    meta: type == 'series' ? 'SERIES' : 'MOVIE',
    poster: node['poster']?.toString() ?? '',
    backdrop: node['background']?.toString() ?? '',
    isSeries: isSeries,
    overview: node['description']?.toString() ?? '',
    rating: (node['rating'] as num?)?.toString() ?? 'N/A',
    releaseDate: node['releaseInfo']?.toString() ?? '',
    voteAverage: (node['rating'] as num?)?.toDouble() ?? 0.0,
  );
}
