part of 'screens.dart';

enum StreamingMediaKind { movies, series }

typedef MediaPageFetcher = Future<List<MediaItem>> Function(int page);

class StreamingPlatformCategory {
  const StreamingPlatformCategory({
    required this.id,
    required this.label,
    this.movieGenreId,
    this.seriesGenreId,
  });

  final String id;
  final String label;
  final int? movieGenreId;
  final int? seriesGenreId;

  int? genreFor(String type) => type == 'tv' ? seriesGenreId : movieGenreId;
}

const streamingPlatformCategories = <StreamingPlatformCategory>[
  StreamingPlatformCategory(id: 'all', label: 'All'),
  StreamingPlatformCategory(id: 'movies', label: 'Movies'),
  StreamingPlatformCategory(id: 'tv', label: 'TV Shows'),
  StreamingPlatformCategory(
    id: 'docs',
    label: 'Documentaries',
    movieGenreId: 99,
    seriesGenreId: 99,
  ),
  StreamingPlatformCategory(
    id: 'animation',
    label: 'Animation',
    movieGenreId: 16,
    seriesGenreId: 16,
  ),
  StreamingPlatformCategory(
    id: 'family',
    label: 'Kids & Family',
    movieGenreId: 10751,
    seriesGenreId: 10751,
  ),
  StreamingPlatformCategory(
    id: 'reality',
    label: 'Reality',
    seriesGenreId: 10764,
  ),
  StreamingPlatformCategory(
    id: 'action',
    label: 'Action',
    movieGenreId: 28,
    seriesGenreId: 10759,
  ),
  StreamingPlatformCategory(
    id: 'comedy',
    label: 'Comedy',
    movieGenreId: 35,
    seriesGenreId: 35,
  ),
  StreamingPlatformCategory(
    id: 'drama',
    label: 'Drama',
    movieGenreId: 18,
    seriesGenreId: 18,
  ),
  StreamingPlatformCategory(
    id: 'horror',
    label: 'Horror',
    movieGenreId: 27,
    seriesGenreId: 9648,
  ),
  StreamingPlatformCategory(
    id: 'scifi',
    label: 'Sci-Fi & Fantasy',
    movieGenreId: 878,
    seriesGenreId: 10765,
  ),
  StreamingPlatformCategory(
    id: 'thriller',
    label: 'Thriller',
    movieGenreId: 53,
  ),
  StreamingPlatformCategory(
    id: 'romance',
    label: 'Romance',
    movieGenreId: 10749,
  ),
];

const movieBrowseGenres = <StreamingPlatformCategory>[
  StreamingPlatformCategory(
    id: 'action',
    label: 'Top Action',
    movieGenreId: 28,
  ),
  StreamingPlatformCategory(
    id: 'comedy',
    label: 'Top Comedy',
    movieGenreId: 35,
  ),
  StreamingPlatformCategory(id: 'drama', label: 'Top Drama', movieGenreId: 18),
  StreamingPlatformCategory(
    id: 'horror',
    label: 'Top Horror',
    movieGenreId: 27,
  ),
  StreamingPlatformCategory(
    id: 'scifi',
    label: 'Top Sci-Fi',
    movieGenreId: 878,
  ),
  StreamingPlatformCategory(
    id: 'thriller',
    label: 'Top Thriller',
    movieGenreId: 53,
  ),
  StreamingPlatformCategory(
    id: 'animation',
    label: 'Top Animation',
    movieGenreId: 16,
  ),
  StreamingPlatformCategory(
    id: 'docs',
    label: 'Top Documentaries',
    movieGenreId: 99,
  ),
];

const seriesBrowseGenres = <StreamingPlatformCategory>[
  StreamingPlatformCategory(
    id: 'action',
    label: 'Top Action & Adventure',
    seriesGenreId: 10759,
  ),
  StreamingPlatformCategory(
    id: 'comedy',
    label: 'Top Comedy',
    seriesGenreId: 35,
  ),
  StreamingPlatformCategory(id: 'drama', label: 'Top Drama', seriesGenreId: 18),
  StreamingPlatformCategory(id: 'crime', label: 'Top Crime', seriesGenreId: 80),
  StreamingPlatformCategory(
    id: 'mystery',
    label: 'Top Mystery',
    seriesGenreId: 9648,
  ),
  StreamingPlatformCategory(
    id: 'scifi',
    label: 'Top Sci-Fi & Fantasy',
    seriesGenreId: 10765,
  ),
  StreamingPlatformCategory(
    id: 'reality',
    label: 'Top Reality',
    seriesGenreId: 10764,
  ),
  StreamingPlatformCategory(
    id: 'animation',
    label: 'Top Animation',
    seriesGenreId: 16,
  ),
];

class StreamingServiceDefinition {
  const StreamingServiceDefinition({
    required this.id,
    required this.name,
    required this.mark,
    required this.logoAsset,
    required this.color,
    required this.aliases,
  });

  final String id;
  final String name;
  final String mark;
  final String logoAsset;
  final Color color;
  final List<String> aliases;
}

// Keep the service order aligned with Harbor's Home, Movies and Shows rails.
const streamingServiceDefinitions = <StreamingServiceDefinition>[
  StreamingServiceDefinition(
    id: 'netflix',
    name: 'Netflix',
    mark: 'N',
    logoAsset: 'netflix.svg',
    color: Color(0xFFE50914),
    aliases: ['Netflix'],
  ),
  StreamingServiceDefinition(
    id: 'disney_plus',
    name: 'Disney+',
    mark: 'D+',
    logoAsset: 'disney.svg',
    color: Color(0xFF1434A4),
    aliases: ['Disney+', 'Disney Plus'],
  ),
  StreamingServiceDefinition(
    id: 'hulu',
    name: 'Hulu',
    mark: 'hulu',
    logoAsset: 'hulu.svg',
    color: Color(0xFF1CE783),
    aliases: ['Hulu'],
  ),
  StreamingServiceDefinition(
    id: 'prime_video',
    name: 'Prime Video',
    mark: 'prime',
    logoAsset: 'prime.svg',
    color: Color(0xFF00A8E1),
    aliases: ['Prime Video', 'Amazon Prime Video'],
  ),
  StreamingServiceDefinition(
    id: 'apple_tv',
    name: 'Apple TV+',
    mark: 'tv+',
    logoAsset: 'apple.svg',
    color: Color(0xFF55555B),
    aliases: ['Apple TV+', 'Apple TV Plus'],
  ),
  StreamingServiceDefinition(
    id: 'max',
    name: 'Max',
    mark: 'max',
    logoAsset: 'max.svg',
    color: Color(0xFF5B2B9D),
    aliases: ['Max', 'HBO Max'],
  ),
  StreamingServiceDefinition(
    id: 'paramount_plus',
    name: 'Paramount+',
    mark: 'P+',
    logoAsset: 'paramount.svg',
    color: Color(0xFF0064FF),
    aliases: [
      'Paramount+',
      'Paramount Plus',
      'Paramount Plus Premium',
      'Paramount Plus Essential',
    ],
  ),
  StreamingServiceDefinition(
    id: 'peacock',
    name: 'Peacock',
    mark: 'P',
    logoAsset: 'peacock.svg',
    color: Color(0xFF24242B),
    aliases: [
      'Peacock',
      'Peacock Premium',
      'Peacock Premium Plus',
      'Peacock Free',
      'Peacock Premium with Ads',
      'Peacock Premium Plus with Ads',
    ],
  ),
];

String streamingPlatformRegion() {
  return 'US';
}

class TmdbStreamingProvider {
  const TmdbStreamingProvider({
    required this.id,
    required this.name,
    this.logoPath,
  });

  final int id;
  final String name;
  final String? logoPath;
}

class ResolvedStreamingService {
  const ResolvedStreamingService({
    required this.service,
    this.movieProviders = const [],
    this.seriesProviders = const [],
  });

  final StreamingServiceDefinition service;
  final List<TmdbStreamingProvider> movieProviders;
  final List<TmdbStreamingProvider> seriesProviders;

  List<TmdbStreamingProvider> providersFor(StreamingMediaKind kind) =>
      kind == StreamingMediaKind.series ? seriesProviders : movieProviders;

  String providerIdsFor(StreamingMediaKind kind) =>
      providersFor(kind).map((provider) => provider.id).toSet().join('|');

  String? get logoPath => [
    ...movieProviders,
    ...seriesProviders,
  ].map((provider) => provider.logoPath).whereType<String>().firstOrNull;
}

class StreamingProviderCatalog {
  StreamingProviderCatalog._();

  static final Map<String, Future<List<ResolvedStreamingService>>> _cache = {};

  static Future<List<ResolvedStreamingService>> forRegion(String region) async {
    final cached = _cache[region];
    if (cached != null) return cached;
    final future = _load(region);
    _cache[region] = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_cache[region], future)) _cache.remove(region);
      rethrow;
    }
  }

  static Future<List<ResolvedStreamingService>> _load(String region) async {
    final responses = await Future.wait([
      _fetchProviders('movie', region),
      _fetchProviders('tv', region),
    ]).timeout(const Duration(seconds: 12));
    final movieProviders = responses[0];
    final seriesProviders = responses[1];
    return streamingServiceDefinitions
        .map(
          (service) => ResolvedStreamingService(
            service: service,
            movieProviders: _matchingProviders(service, movieProviders),
            seriesProviders: _matchingProviders(service, seriesProviders),
          ),
        )
        .toList(growable: false);
  }

  static Future<List<TmdbStreamingProvider>> _fetchProviders(
    String type,
    String region,
  ) async {
    final response = await http.get(
      Uri.https('api.themoviedb.org', '/3/watch/providers/$type', {
        'api_key': tmdbApiKey,
        'language': 'en-US',
        'watch_region': region,
      }),
    );
    if (response.statusCode != 200) {
      throw HttpException(
        'TMDB watch providers returned ${response.statusCode}',
      );
    }
    final data = json.decode(response.body) as Map<String, dynamic>;
    return (data['results'] as List? ?? [])
        .whereType<Map>()
        .map(
          (entry) => TmdbStreamingProvider(
            id: (entry['provider_id'] as num?)?.toInt() ?? 0,
            name: entry['provider_name']?.toString() ?? '',
            logoPath: entry['logo_path']?.toString(),
          ),
        )
        .where((provider) => provider.id > 0 && provider.name.isNotEmpty)
        .toList(growable: false);
  }

  static List<TmdbStreamingProvider> _matchingProviders(
    StreamingServiceDefinition service,
    List<TmdbStreamingProvider> providers,
  ) {
    String normalize(String value) =>
        value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final aliases = service.aliases.map(normalize).toSet();
    return providers
        .where((provider) {
          final normalized = normalize(provider.name);
          return aliases.contains(normalized) ||
              (service.id == 'peacock' && normalized.startsWith('peacock'));
        })
        .toList(growable: false);
  }
}

class HarborStyleCatalog {
  HarborStyleCatalog._();

  static final Map<String, Future<List<MediaItem>>> _cache = {};

  static Future<List<MediaItem>> genre(
    StreamingMediaKind kind,
    StreamingPlatformCategory category, {
    int page = 1,
  }) => _fetch(
    '${kind == StreamingMediaKind.series ? 'tv' : 'movie'}/genre',
    kind == StreamingMediaKind.series ? 'tv' : 'movie',
    genreId: category.genreFor(
      kind == StreamingMediaKind.series ? 'tv' : 'movie',
    ),
    page: page,
  );

  static Future<List<MediaItem>> nowPlayingMovies({int page = 1}) =>
      _fetch('movie/now_playing', 'movie', includeRegion: true, page: page);

  static Future<List<MediaItem>> onTheAirSeries({int page = 1}) =>
      _fetch('tv/on_the_air', 'tv', page: page);

  static Future<List<MediaItem>> _fetch(
    String path,
    String type, {
    bool includeRegion = false,
    int? genreId,
    int page = 1,
  }) {
    final region = streamingPlatformRegion();
    final cacheKey = '$path-$region-$genreId-$page';
    return _cache.putIfAbsent(cacheKey, () async {
      try {
        final parameters = <String, String>{
          'api_key': tmdbApiKey,
          'language': 'en-US',
          'page': '$page',
        };
        if (includeRegion) parameters['region'] = region;
        final requestPath = path.endsWith('/genre')
            ? '/3/discover/$type'
            : '/3/$path';
        if (genreId != null) parameters['with_genres'] = '$genreId';
        if (path.endsWith('/genre'))
          parameters['sort_by'] = 'vote_average.desc';
        final response = await http
            .get(Uri.https('api.themoviedb.org', requestPath, parameters))
            .timeout(const Duration(seconds: 18));
        if (response.statusCode != 200) return const <MediaItem>[];
        final data = json.decode(response.body) as Map<String, dynamic>;
        return (data['results'] as List? ?? [])
            .whereType<Map>()
            .where((entry) => entry['poster_path'] != null)
            .take(24)
            .map(
              (entry) => MediaItem.fromTmdbJson(
                Map<String, dynamic>.from(entry),
                forceSeries: type == 'tv',
              ),
            )
            .toList(growable: false);
      } catch (_) {
        return const <MediaItem>[];
      }
    });
  }
}

class StreamingServiceMediaContent {
  const StreamingServiceMediaContent({required this.items, this.logoPath});

  final List<MediaItem> items;
  final String? logoPath;
}

class StreamingMediaCatalog {
  static final Map<String, Future<StreamingServiceMediaContent>> _cache = {};

  static Future<StreamingServiceMediaContent> forService({
    required StreamingServiceDefinition service,
    required String region,
    required StreamingMediaKind kind,
    bool mixedMedia = false,
  }) async {
    final key = '${region}_${service.id}_${kind.name}_$mixedMedia';
    final cached = _cache[key];
    if (cached != null) return cached;

    final future = _load(
      service: service,
      region: region,
      kind: kind,
      mixedMedia: mixedMedia,
    );
    _cache[key] = future;
    try {
      return await future;
    } catch (_) {
      if (identical(_cache[key], future)) _cache.remove(key);
      rethrow;
    }
  }

  static Future<StreamingServiceMediaContent> _load({
    required StreamingServiceDefinition service,
    required String region,
    required StreamingMediaKind kind,
    required bool mixedMedia,
  }) async {
    final services = await StreamingProviderCatalog.forRegion(region);
    final resolved = services.firstWhere(
      (entry) => entry.service.id == service.id,
      orElse: () => ResolvedStreamingService(service: service),
    );
    final types = mixedMedia
        ? const ['movie', 'tv']
        : [kind == StreamingMediaKind.series ? 'tv' : 'movie'];
    final providerIds = types
        .map(
          (type) => resolved.providerIdsFor(
            type == 'tv'
                ? StreamingMediaKind.series
                : StreamingMediaKind.movies,
          ),
        )
        .where((ids) => ids.isNotEmpty)
        .toSet();
    if (providerIds.isEmpty) {
      return const StreamingServiceMediaContent(items: []);
    }

    final responses = await Future.wait(
      types.map((type) async {
        final ids = resolved.providerIdsFor(
          type == 'tv' ? StreamingMediaKind.series : StreamingMediaKind.movies,
        );
        if (ids.isEmpty) return (type: type, response: null);
        final response = await http.get(
          Uri.https('api.themoviedb.org', '/3/discover/$type', {
            'api_key': tmdbApiKey,
            'language': 'en-US',
            'page': '1',
            'sort_by': 'popularity.desc',
            'watch_region': region,
            'with_watch_providers': ids,
            'with_watch_monetization_types': 'flatrate|free|ads',
          }),
        );
        if (response.statusCode != 200) {
          throw HttpException('TMDB returned ${response.statusCode} for $type');
        }
        return (type: type, response: response);
      }),
    ).timeout(const Duration(seconds: 18));

    final items = <MediaItem>[];
    for (final result in responses) {
      final response = result.response;
      if (response == null) continue;
      final data = json.decode(response.body) as Map<String, dynamic>;
      items.addAll(
        (data['results'] as List? ?? [])
            .whereType<Map>()
            .where((entry) => entry['poster_path'] != null)
            .map(
              (entry) => MediaItem.fromTmdbJson(
                Map<String, dynamic>.from(entry),
                forceSeries: result.type == 'tv',
              ),
            ),
      );
    }
    final unique = <String, MediaItem>{};
    for (final item in items) {
      unique['${item.isSeries ? 'tv' : 'movie'}-${item.id}'] = item;
    }
    final sorted = unique.values.toList();
    if (mixedMedia) {
      sorted.sort((a, b) => b.voteAverage.compareTo(a.voteAverage));
    }
    return StreamingServiceMediaContent(
      items: sorted.take(30).toList(growable: false),
      logoPath: resolved.logoPath,
    );
  }
}

class StreamingServiceMediaRail extends StatefulWidget {
  const StreamingServiceMediaRail({
    super.key,
    required this.service,
    required this.region,
    required this.kind,
    required this.onItemTap,
    this.mixedMedia = false,
  });

  final StreamingServiceDefinition service;
  final String region;
  final StreamingMediaKind kind;
  final ValueChanged<MediaItem> onItemTap;
  final bool mixedMedia;

  @override
  State<StreamingServiceMediaRail> createState() =>
      _StreamingServiceMediaRailState();
}

class _StreamingServiceMediaRailState extends State<StreamingServiceMediaRail> {
  late Future<StreamingServiceMediaContent> _contentFuture;

  @override
  void initState() {
    super.initState();
    mediaDisplayPreferencesNotifier.addListener(
      _onMediaDisplayPreferencesChanged,
    );
    _load();
  }

  void _onMediaDisplayPreferencesChanged() {
    if (mounted) setState(() {});
  }

  void _load() {
    _contentFuture = StreamingMediaCatalog.forService(
      service: widget.service,
      region: widget.region,
      kind: widget.kind,
      mixedMedia: widget.mixedMedia,
    );
  }

  void _retry() => setState(_load);

  @override
  void dispose() {
    mediaDisplayPreferencesNotifier.removeListener(
      _onMediaDisplayPreferencesChanged,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = widget.service;
    final isTabletTv = isTvLayoutActive(context);
    final size = MediaQuery.sizeOf(context);
    final scale = tabletTvOrOptimizedMediaScale(context);
    final preferences = mediaDisplayPreferencesNotifier.value;
    final posterWidth = isTabletTv
        ? (size.width * .137).clamp(154.0, 190.0).toDouble()
        : (size.width * .31).clamp(108.0, 132.0).toDouble();
    final scaledPosterWidth = posterWidth * preferences.size;
    final wideSeriesCards =
        preferences.cardStyle == PosterCardStyle.tv &&
        widget.kind == StreamingMediaKind.series &&
        !widget.mixedMedia;
    final rowHeight =
        scaledPosterWidth / (wideSeriesCards ? 16 / 9 : 2 / 3) + 56;
    return FutureBuilder<StreamingServiceMediaContent>(
      future: _contentFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SizedBox(
            height: rowHeight,
            child: Center(
              child: TextButton.icon(
                onPressed: _retry,
                icon: const HarborIcon(HarborIcons.refresh_rounded, size: 15),
                label: Text(
                  'Could not load ${service.name} — retry',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return SizedBox(
            height: rowHeight,
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: service.color.withValues(alpha: .8),
                ),
              ),
            ),
          );
        }
        final content = snapshot.data!;
        final items = content.items;
        if (items.isEmpty) {
          return SizedBox(
            height: rowHeight,
            child: Center(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isTabletTv ? 42 : 16,
                  0,
                  tabletTvOrOptimizedRowClipInset(context),
                  0,
                ),
                child: Text(
                  'No titles available in ${widget.region}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ),
            ),
          );
        }
        return SizedBox(
          height: rowHeight,
          child: ListView.separated(
            key: PageStorageKey<String>(
              'streaming-${service.id}-${widget.kind.name}-${widget.region}',
            ),
            scrollDirection: Axis.horizontal,
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              isTabletTv ? 42 : 16,
              0,
              tabletTvOrOptimizedRowClipInset(context),
              0,
            ),
            cacheExtent: scaledPosterWidth * 2.5,
            itemCount: items.length,
            separatorBuilder: (_, __) => SizedBox(width: isTabletTv ? 20 : 12),
            itemBuilder: (context, index) {
              final item = items[index];
              return BouncyButton(
                scaleFactor: isTabletTv ? .975 : .94,
                pressDuration: const Duration(milliseconds: 150),
                pressCurve: Curves.easeOutCubic,
                onTap: () => widget.onItemTap(item),
                onLongPress: () => unawaited(
                  showMediaContextMenu(
                    context,
                    item,
                    onDetails: () => widget.onItemTap(item),
                  ),
                ),
                child: SizedBox(
                  width: scaledPosterWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                preferences.cornerRadius,
                              ),
                              child:
                                  item.poster.isEmpty &&
                                      !(wideSeriesCards &&
                                          item.backdrop.isNotEmpty)
                                  ? ColoredBox(color: raisedColor)
                                  : ProviderArtworkImage(
                                      item: item,
                                      fallbackUrl:
                                          wideSeriesCards &&
                                              item.backdrop.isNotEmpty
                                          ? item.backdrop
                                          : item.poster,
                                      fit: BoxFit.cover,
                                      memCacheWidth: isTabletTv ? 900 : 600,
                                      memCacheHeight: wideSeriesCards
                                          ? 600
                                          : (isTabletTv ? 1350 : 900),
                                      backdrop: wideSeriesCards,
                                    ),
                            ),
                            Positioned(
                              top: 5,
                              right: 5,
                              child: LocalMediaBadge(item: item),
                            ),
                            if (wideSeriesCards)
                              Positioned(
                                left: 7,
                                right: 30,
                                bottom: 27,
                                child: SeriesLogoArtwork(
                                  item: item,
                                  maxHeight: 23 * scale,
                                ),
                              ),
                            if (wideSeriesCards)
                              Positioned(
                                left: 8,
                                bottom: 7,
                                right: 35,
                                child: Text(
                                  item.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11 * scale,
                                    fontWeight: FontWeight.w900,
                                    shadows: const [
                                      Shadow(
                                        color: Colors.black87,
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            PosterRatingBadge(item: item),
                          ],
                        ),
                      ),
                      SizedBox(height: isTabletTv ? 8 : 5),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (isTabletTv ? 12 : 10) * scale,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: isTabletTv ? 4 : 2),
                      Text(
                        item.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: (isTabletTv ? 9 : 7.5) * scale,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class StreamingServiceLogo extends StatelessWidget {
  const StreamingServiceLogo({
    super.key,
    required this.service,
    this.logoPath,
    this.size = 28,
  });

  final StreamingServiceDefinition service;
  final String? logoPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    final imageUrl = logoPath == null || logoPath!.isEmpty
        ? null
        : 'https://image.tmdb.org/t/p/w185$logoPath';
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: service.color.withValues(alpha: .18),
        borderRadius: BorderRadius.circular(size * .28),
        border: Border.all(color: service.color.withValues(alpha: .42)),
      ),
      clipBehavior: Clip.antiAlias,
      child: imageUrl == null
          ? Center(
              child: Text(
                service.mark,
                maxLines: 1,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: size * .34,
                ),
              ),
            )
          : CachedNetworkImage(
              imageUrl: imageUrl,
              fit: BoxFit.contain,
              memCacheWidth: 100,
              placeholder: (_, __) => Center(
                child: Text(
                  service.mark,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: size * .34,
                  ),
                ),
              ),
              errorWidget: (_, __, ___) => Center(
                child: Text(
                  service.mark,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: size * .34,
                  ),
                ),
              ),
            ),
    );
  }
}

class StreamingServicePill extends StatelessWidget {
  const StreamingServicePill({
    super.key,
    required this.resolved,
    required this.onTap,
    this.wide = false,
  });

  final ResolvedStreamingService resolved;
  final VoidCallback onTap;
  final bool wide;

  @override
  Widget build(BuildContext context) => BouncyButton(
    scaleFactor: .96,
    pressDuration: const Duration(milliseconds: 150),
    pressCurve: Curves.easeOutCubic,
    onTap: onTap,
    child: Tooltip(
      message: resolved.service.name,
      child: Container(
        width: wide ? 160 : 116,
        height: wide ? 70 : 54,
        padding: EdgeInsets.symmetric(horizontal: wide ? 18 : 12, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .055),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              resolved.service.color.withValues(alpha: .22),
              Colors.white.withValues(alpha: .035),
            ],
          ),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: resolved.service.color.withValues(alpha: .48),
          ),
        ),
        child: HarborStreamingLogo(
          service: resolved.service,
          width: wide ? 128 : 92,
          height: wide ? 32 : 24,
        ),
      ),
    ),
  );
}

class HarborStreamingLogo extends StatelessWidget {
  const HarborStreamingLogo({
    super.key,
    required this.service,
    this.width = 112,
    this.height = 28,
  });

  final StreamingServiceDefinition service;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/harbor/services/${service.logoAsset}',
    width: width,
    height: height,
    fit: BoxFit.contain,
    colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
    placeholderBuilder: (_) => Text(
      service.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
    ),
  );
}

class PlatformPage extends StatefulWidget {
  const PlatformPage({
    super.key,
    required this.service,
    required this.region,
    this.initialKind = StreamingMediaKind.movies,
  });

  final StreamingServiceDefinition service;
  final String region;
  final StreamingMediaKind initialKind;

  @override
  State<PlatformPage> createState() => _PlatformPageState();
}

class _PlatformPageState extends State<PlatformPage> {
  final ScrollController _scrollController = ScrollController();
  List<MediaItem> _platformItems = [];
  ResolvedStreamingService? _resolvedService;
  late StreamingMediaKind _kind;
  bool _showBothKinds = true;
  String _selectedCategoryId = 'all';
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  int _page = 0;
  int _totalPages = 1;
  int _requestGeneration = 0;
  SortOption currentSort = SortOption.defaultSort;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    mediaDisplayPreferencesNotifier.addListener(
      _onMediaDisplayPreferencesChanged,
    );
    _scrollController.addListener(_loadNextPageWhenNearEnd);
    unawaited(_fetchPlatformContent(reset: true));
  }

  void _onMediaDisplayPreferencesChanged() {
    if (mounted) setState(() {});
  }

  void _loadNextPageWhenNearEnd() {
    if (!_scrollController.hasClients || _isLoadingMore || _isLoading) return;
    if (_scrollController.position.extentAfter < 700) {
      unawaited(_fetchPlatformContent());
    }
  }

  Future<void> _selectKind(StreamingMediaKind kind) async {
    if (!_showBothKinds && _kind == kind) return;
    setState(() {
      _kind = kind;
      _showBothKinds = false;
    });
    await _fetchPlatformContent(reset: true);
  }

  Future<void> _selectBothKinds() async {
    if (_showBothKinds) return;
    setState(() => _showBothKinds = true);
    await _fetchPlatformContent(reset: true);
  }

  Future<void> _selectCategory(String categoryId) async {
    if (_selectedCategoryId == categoryId) return;
    setState(() {
      _selectedCategoryId = categoryId;
      _showBothKinds = true;
      _kind = StreamingMediaKind.movies;
    });
    await _fetchPlatformContent(reset: true);
  }

  Future<void> _fetchPlatformContent({bool reset = false}) async {
    if ((_isLoadingMore && !reset) || (_isLoading && !reset)) return;
    final generation = reset ? ++_requestGeneration : _requestGeneration;
    final requestedPage = reset ? 1 : _page + 1;
    if (!reset && requestedPage > _totalPages) return;
    setState(() {
      if (reset) {
        _isLoading = true;
        _isLoadingMore = false;
        _platformItems = [];
        _page = 0;
        _totalPages = 1;
      } else {
        _isLoadingMore = true;
      }
      _error = null;
    });

    try {
      final services = await StreamingProviderCatalog.forRegion(widget.region);
      final resolved = services.firstWhere(
        (entry) => entry.service.id == widget.service.id,
        orElse: () => ResolvedStreamingService(service: widget.service),
      );
      final category = streamingPlatformCategories.firstWhere(
        (entry) => entry.id == _selectedCategoryId,
      );
      final types = _showBothKinds
          ? const ['movie', 'tv']
                .where(
                  (type) =>
                      category.id == 'all' ||
                      category.id == 'movies' && type == 'movie' ||
                      category.id == 'tv' && type == 'tv' ||
                      category.genreFor(type) != null,
                )
                .toList(growable: false)
          : [_kind == StreamingMediaKind.series ? 'tv' : 'movie'];
      if (!types.any(
        (type) => resolved
            .providerIdsFor(
              type == 'tv'
                  ? StreamingMediaKind.series
                  : StreamingMediaKind.movies,
            )
            .isNotEmpty,
      )) {
        throw StateError('This service is not listed in ${widget.region}.');
      }
      final results = await Future.wait(
        types.map((type) async {
          final mediaKind = type == 'tv'
              ? StreamingMediaKind.series
              : StreamingMediaKind.movies;
          final ids = resolved.providerIdsFor(mediaKind);
          if (ids.isEmpty) return (type: type, data: <String, dynamic>{});
          final genreId = category.genreFor(type);
          final parameters = <String, String>{
            'api_key': tmdbApiKey,
            'language': 'en-US',
            'page': '$requestedPage',
            'sort_by': 'popularity.desc',
            'watch_region': widget.region,
            'with_watch_providers': ids,
            'with_watch_monetization_types': 'flatrate|free|ads',
          };
          if (genreId != null) parameters['with_genres'] = '$genreId';
          final response = await http
              .get(
                Uri.https(
                  'api.themoviedb.org',
                  '/3/discover/$type',
                  parameters,
                ),
              )
              .timeout(const Duration(seconds: 18));
          if (response.statusCode != 200) {
            throw HttpException(
              'TMDB returned ${response.statusCode} for $type',
            );
          }
          return (
            type: type,
            data: json.decode(response.body) as Map<String, dynamic>,
          );
        }),
      );
      final items = <MediaItem>[];
      var totalPages = 1;
      for (final result in results) {
        final data = result.data;
        if (data.isEmpty) continue;
        totalPages = math.max(
          totalPages,
          ((data['total_pages'] as num?)?.toInt() ?? requestedPage)
              .clamp(1, 500)
              .toInt(),
        );
        items.addAll(
          (data['results'] as List? ?? [])
              .whereType<Map>()
              .where((entry) => entry['poster_path'] != null)
              .map(
                (entry) => MediaItem.fromTmdbJson(
                  Map<String, dynamic>.from(entry),
                  forceSeries: result.type == 'tv',
                ),
              ),
        );
      }
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _resolvedService = resolved;
        final unique = <String, MediaItem>{
          for (final item in reset ? items : [..._platformItems, ...items])
            '${item.isSeries ? 'tv' : 'movie'}-${item.id}': item,
        };
        _platformItems = unique.values.toList(growable: false);
        _page = requestedPage;
        _totalPages = totalPages;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (error) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _error = error is StateError
            ? 'This service is not listed in ${widget.region}.'
            : 'Could not load ${widget.service.name} right now.';
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  @override
  void dispose() {
    mediaDisplayPreferencesNotifier.removeListener(
      _onMediaDisplayPreferencesChanged,
    );
    _scrollController
      ..removeListener(_loadNextPageWhenNearEnd)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayItems = applySorting(_platformItems, currentSort);
    final resolved =
        _resolvedService ?? ResolvedStreamingService(service: widget.service);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            HarborStreamingLogo(service: widget.service, width: 76, height: 24),
            const SizedBox(width: 10),
            Text(
              widget.service.name,
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
            ),
          ],
        ),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        actions: [
          BouncyButton(
            onTap: () => openSortModal(
              context,
              currentSort,
              (opt) => setState(() => currentSort = opt),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: HarborIcon(
                HarborIcons.filter_list_rounded,
                color: cyanColor,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Popular on ${widget.service.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Available in ${widget.region}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ),
                _kindButton('All', _showBothKinds, _selectBothKinds),
                const SizedBox(width: 6),
                _kindButton(
                  'Movies',
                  !_showBothKinds && _kind == StreamingMediaKind.movies,
                  () => _selectKind(StreamingMediaKind.movies),
                ),
                const SizedBox(width: 6),
                _kindButton(
                  'TV Shows',
                  !_showBothKinds && _kind == StreamingMediaKind.series,
                  () => _selectKind(StreamingMediaKind.series),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(
                16,
                0,
                tabletTvOrOptimizedRowTrailingInset(context),
                isTvLayoutActive(context) ? 0 : 0,
              ),
              scrollDirection: Axis.horizontal,
              itemCount: streamingPlatformCategories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 7),
              itemBuilder: (context, index) {
                final category = streamingPlatformCategories[index];
                return _kindButton(
                  category.label,
                  _selectedCategoryId == category.id,
                  () => _selectCategory(category.id),
                  compact: true,
                );
              },
            ),
          ),
          Expanded(
            child: _isLoading
                ? Center(
                    child: CircularProgressIndicator(
                      color: widget.service.color,
                    ),
                  )
                : _error != null
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HarborIcon(
                          HarborIcons.live_tv_outlined,
                          size: 34,
                          color: widget.service.color,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 12),
                        TextButton.icon(
                          onPressed: () => _fetchPlatformContent(reset: true),
                          icon: const HarborIcon(HarborIcons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      ],
                    ),
                  )
                : displayItems.isEmpty
                ? Center(
                    child: Text(
                      'No ${_kind == StreamingMediaKind.series ? 'series' : 'movies'} found for ${widget.service.name} in ${widget.region}.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60),
                    ),
                  )
                : GridView.builder(
                    controller: _scrollController,
                    padding: tabletTvOrOptimizedContentPadding(
                      context,
                      EdgeInsets.fromLTRB(
                        16,
                        8,
                        16,
                        isTvLayoutActive(context) ? 200 : 140,
                      ),
                      wideBottom: 16,
                    ),
                    itemCount: displayItems.length + (_isLoadingMore ? 1 : 0),
                    gridDelegate: responsivePosterGridDelegate(
                      context,
                      phoneCrossAxisCount: 4,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 14,
                      childAspectRatio:
                          _kind == StreamingMediaKind.series &&
                              mediaDisplayPreferencesNotifier.value.cardStyle ==
                                  PosterCardStyle.tv
                          ? 1.55
                          : .52,
                    ),
                    itemBuilder: (context, index) {
                      if (index >= displayItems.length) {
                        return Center(
                          child: CircularProgressIndicator(
                            color: widget.service.color,
                          ),
                        );
                      }
                      return _platformMediaCard(displayItems[index], resolved);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _kindButton(
    String label,
    bool selected,
    VoidCallback onTap, {
    bool compact = false,
  }) => BouncyButton(
    scaleFactor: .97,
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 10,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: selected
            ? widget.service.color.withValues(alpha: .24)
            : Colors.white.withValues(alpha: .055),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: selected
              ? widget.service.color.withValues(alpha: .68)
              : Colors.white.withValues(alpha: .11),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.white : Colors.white70,
          fontSize: compact ? 10 : 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );

  Widget _platformMediaCard(
    MediaItem item,
    ResolvedStreamingService resolved,
  ) => BouncyButton(
    onTap: () {
      Navigator.push(
        context,
        createSmoothRoute(
          _kind == StreamingMediaKind.series
              ? SeriesDetailsPage(series: item)
              : MovieDetailsPage(movie: item),
        ),
      );
    },
    onLongPress: () => unawaited(showMediaContextMenu(context, item)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(
                  mediaDisplayPreferencesNotifier.value.cornerRadius,
                ),
                child: item.poster.isEmpty
                    ? ColoredBox(color: raisedColor)
                    : ProviderArtworkImage(
                        item: item,
                        fallbackUrl:
                            mediaDisplayPreferencesNotifier.value.cardStyle ==
                                    PosterCardStyle.tv &&
                                item.isSeries &&
                                item.backdrop.isNotEmpty
                            ? item.backdrop
                            : item.poster,
                        fit: BoxFit.cover,
                        memCacheWidth: 780,
                        memCacheHeight: 1170,
                        backdrop:
                            mediaDisplayPreferencesNotifier.value.cardStyle ==
                                PosterCardStyle.tv &&
                            item.isSeries &&
                            item.backdrop.isNotEmpty,
                      ),
              ),
              Positioned(top: 5, right: 5, child: LocalMediaBadge(item: item)),
              if (mediaDisplayPreferencesNotifier.value.cardStyle ==
                      PosterCardStyle.tv &&
                  item.isSeries &&
                  item.backdrop.isNotEmpty)
                Positioned(
                  left: 7,
                  right: 30,
                  bottom: 27,
                  child: SeriesLogoArtwork(
                    item: item,
                    maxHeight: 23 * tabletTvOrOptimizedMediaScale(context),
                  ),
                ),
              PosterRatingBadge(item: item),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10 * tabletTvOrOptimizedMediaScale(context),
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          item.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 7.5 * tabletTvOrOptimizedMediaScale(context),
            color: Colors.white54,
          ),
        ),
      ],
    ),
  );
}

class AllStreamingPlatformsPage extends StatelessWidget {
  const AllStreamingPlatformsPage({
    super.key,
    required this.region,
    this.initialKind = StreamingMediaKind.movies,
  });

  final String region;
  final StreamingMediaKind initialKind;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        'Streaming Platforms',
        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
      ),
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
    ),
    body: FutureBuilder<List<ResolvedStreamingService>>(
      future: StreamingProviderCatalog.forRegion(region),
      builder: (context, snapshot) {
        final services =
            snapshot.data ??
            streamingServiceDefinitions
                .map((service) => ResolvedStreamingService(service: service))
                .toList(growable: false);
        return GridView.builder(
          padding: tabletTvOrOptimizedContentPadding(
            context,
            EdgeInsets.fromLTRB(
              16,
              12,
              16,
              isTvLayoutActive(context) ? 200 : 140,
            ),
            wideBottom: 16,
          ),
          itemCount: services.length,
          gridDelegate: isTvLayoutActive(context)
              ? const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 270,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 2.35,
                )
              : const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.55,
                ),
          itemBuilder: (context, index) {
            final resolved = services[index];
            return BouncyButton(
              onTap: () => Navigator.of(context).push(
                createSmoothRoute(
                  PlatformPage(
                    service: resolved.service,
                    region: region,
                    initialKind: initialKind,
                  ),
                ),
              ),
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .055),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      resolved.service.color.withValues(alpha: .20),
                      Colors.white.withValues(alpha: .035),
                    ],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: resolved.service.color.withValues(alpha: .40),
                  ),
                ),
                child: Row(
                  children: [
                    HarborStreamingLogo(
                      service: resolved.service,
                      width: 76,
                      height: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            resolved.service.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 3),
                          const Text(
                            'Movies & series',
                            style: TextStyle(
                              fontSize: 9,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const HarborIcon(
                      HarborIcons.arrow_forward_ios_rounded,
                      size: 13,
                      color: Colors.white70,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class CollectionExplorerPage extends StatefulWidget {
  final String title;
  final List<MediaItem> items;
  final bool ranked;
  final MediaPageFetcher? fetchPage;

  const CollectionExplorerPage({
    super.key,
    required this.title,
    required this.items,
    this.ranked = false,
    this.fetchPage,
  });

  @override
  State<CollectionExplorerPage> createState() => _CollectionExplorerPageState();
}

class _CollectionExplorerPageState extends State<CollectionExplorerPage> {
  final ScrollController _scrollController = ScrollController();
  late List<MediaItem> _items;
  SortOption currentSort = SortOption.defaultSort;
  String _kindFilter = 'all';
  String _query = '';
  int _page = 1;
  bool _loadingMore = false;
  bool _hasMore = false;

  @override
  void initState() {
    super.initState();
    _items = List<MediaItem>.of(widget.items);
    _hasMore = widget.fetchPage != null;
    mediaDisplayPreferencesNotifier.addListener(
      _onMediaDisplayPreferencesChanged,
    );
    _scrollController.addListener(_loadMoreWhenNearEnd);
  }

  void _onMediaDisplayPreferencesChanged() {
    if (mounted) setState(() {});
  }

  void _loadMoreWhenNearEnd() {
    if (!_scrollController.hasClients || !_hasMore || _loadingMore) return;
    if (_scrollController.position.extentAfter < 500) {
      _loadNextPage();
    }
  }

  Future<void> _loadNextPage() async {
    final fetchPage = widget.fetchPage;
    if (fetchPage == null || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final nextPage = _page + 1;
      final incoming = await fetchPage(nextPage);
      if (!mounted) return;
      final known = _items
          .map((item) => '${item.isSeries ? 'tv' : 'movie'}-${item.id}')
          .toSet();
      final fresh = incoming
          .where(
            (item) => known.add('${item.isSeries ? 'tv' : 'movie'}-${item.id}'),
          )
          .toList(growable: false);
      setState(() {
        _items.addAll(fresh);
        _page = nextPage;
        _hasMore = incoming.isNotEmpty && fresh.isNotEmpty;
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  void dispose() {
    mediaDisplayPreferencesNotifier.removeListener(
      _onMediaDisplayPreferencesChanged,
    );
    _scrollController
      ..removeListener(_loadMoreWhenNearEnd)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final matchingItems = _items
        .where((item) {
          final matchesKind =
              _kindFilter == 'all' ||
              (_kindFilter == 'series' ? item.isSeries : !item.isSeries);
          final matchesText =
              _query.isEmpty ||
              item.title.toLowerCase().contains(_query.trim().toLowerCase());
          return matchesKind && matchesText;
        })
        .toList(growable: false);
    final displayItems = applySorting(matchingItems, currentSort);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        actions: [
          BouncyButton(
            onTap: () => openSortModal(
              context,
              currentSort,
              (opt) => setState(() => currentSort = opt),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: HarborIcon(
                HarborIcons.filter_list_rounded,
                color: cyanColor,
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16 + tabletTvNavigationContentInset(context),
              7,
            ),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 42,
                    child: BpTypedField(
                      onChanged: (value) => setState(() => _query = value),
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                      decoration: InputDecoration(
                        hintText: 'Search ${widget.title}',
                        hintStyle: const TextStyle(color: Colors.white54),
                        prefixIcon: const HarborIcon(
                          HarborIcons.search_rounded,
                          size: 18,
                          color: Colors.white60,
                        ),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: .055),
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: .12),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(
                            color: Colors.white.withValues(alpha: .12),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(22),
                          borderSide: BorderSide(color: cyanColor),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _collectionFilterChip('All', 'all'),
                const SizedBox(width: 5),
                _collectionFilterChip('Movies', 'movies'),
                const SizedBox(width: 5),
                _collectionFilterChip('Shows', 'series'),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              18,
              0,
              18 + tabletTvNavigationContentInset(context),
              2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${displayItems.length} titles${widget.ranked ? ' · Ranked' : ''}',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => openSortModal(
                    context,
                    currentSort,
                    (opt) => setState(() => currentSort = opt),
                  ),
                  icon: const HarborIcon(HarborIcons.sort_rounded, size: 15),
                  label: const Text('Sort', style: TextStyle(fontSize: 11)),
                  style: TextButton.styleFrom(foregroundColor: cyanColor),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              controller: _scrollController,
              padding: tabletTvOrOptimizedContentPadding(
                context,
                EdgeInsets.fromLTRB(
                  16,
                  8,
                  16,
                  isTvLayoutActive(context) ? 200 : 140,
                ),
                wideBottom: 16,
              ),
              itemCount: displayItems.length + (_loadingMore ? 1 : 0),
              gridDelegate: responsivePosterGridDelegate(
                context,
                phoneCrossAxisCount: 4,
                crossAxisSpacing: 8,
                mainAxisSpacing: 14,
                childAspectRatio:
                    _kindFilter == 'series' &&
                        mediaDisplayPreferencesNotifier.value.cardStyle ==
                            PosterCardStyle.tv
                    ? 1.55
                    : 0.52,
              ),
              itemBuilder: (context, index) {
                if (index >= displayItems.length) {
                  return Center(
                    child: CircularProgressIndicator(color: cyanColor),
                  );
                }
                final item = displayItems[index];
                return BouncyButton(
                  onTap: () {
                    if (item.isSeries) {
                      Navigator.push(
                        context,
                        createSmoothRoute(SeriesDetailsPage(series: item)),
                      );
                    } else {
                      Navigator.push(
                        context,
                        createSmoothRoute(MovieDetailsPage(movie: item)),
                      );
                    }
                  },
                  onLongPress: () =>
                      unawaited(showMediaContextMenu(context, item)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                mediaDisplayPreferencesNotifier
                                    .value
                                    .cornerRadius,
                              ),
                              child: item.poster.isNotEmpty
                                  ? ProviderArtworkImage(
                                      item: item,
                                      fallbackUrl:
                                          mediaDisplayPreferencesNotifier
                                                      .value
                                                      .cardStyle ==
                                                  PosterCardStyle.tv &&
                                              item.isSeries &&
                                              item.backdrop.isNotEmpty
                                          ? item.backdrop
                                          : item.poster,
                                      fit: BoxFit.cover,
                                      memCacheWidth: 300,
                                      memCacheHeight: 450,
                                      backdrop:
                                          mediaDisplayPreferencesNotifier
                                                  .value
                                                  .cardStyle ==
                                              PosterCardStyle.tv &&
                                          item.isSeries &&
                                          item.backdrop.isNotEmpty,
                                    )
                                  : Container(color: raisedColor),
                            ),
                            Positioned(
                              top: 6,
                              left: 6,
                              child: LocalMediaBadge(item: item),
                            ),
                            if (_kindFilter == 'series' &&
                                mediaDisplayPreferencesNotifier
                                        .value
                                        .cardStyle ==
                                    PosterCardStyle.tv &&
                                item.isSeries &&
                                item.backdrop.isNotEmpty)
                              Positioned(
                                left: 7,
                                right: 7,
                                bottom: 27,
                                child: SeriesLogoArtwork(
                                  item: item,
                                  maxHeight:
                                      23 *
                                      tabletTvOrOptimizedMediaScale(context),
                                ),
                              ),
                            PosterRatingBadge(item: item),
                            if (widget.ranked)
                              Positioned(
                                left: 4,
                                bottom: 2,
                                child: Text(
                                  '${index + 1}',
                                  style: TextStyle(
                                    fontSize:
                                        34 *
                                        tabletTvOrOptimizedMediaScale(context),
                                    height: .95,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white.withValues(alpha: .84),
                                    shadows: const [
                                      Shadow(
                                        color: Colors.black87,
                                        blurRadius: 8,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10 * tabletTvOrOptimizedMediaScale(context),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize:
                              7.5 * tabletTvOrOptimizedMediaScale(context),
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _collectionFilterChip(String label, String value) => BouncyButton(
    scaleFactor: .97,
    onTap: () => setState(() => _kindFilter = value),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 170),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: _kindFilter == value
            ? cyanColor.withValues(alpha: .22)
            : Colors.white.withValues(alpha: .055),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: _kindFilter == value
              ? cyanColor.withValues(alpha: .62)
              : Colors.white.withValues(alpha: .12),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: _kindFilter == value ? Colors.white : Colors.white70,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
  );
}
