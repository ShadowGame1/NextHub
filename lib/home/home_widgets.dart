part of 'home.dart';

// Tablet glass surface, continue-watching page, collections browse and library dialogs.
class _TabletTvGlassSurface extends StatelessWidget {
  const _TabletTvGlassSurface({
    required this.radius,
    required this.fallbackDecoration,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.circular = false,
  });

  final BorderRadius radius;
  final BoxDecoration fallbackDecoration;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool circular;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: lightweightUiEffectsNotifier,
    builder: (context, lightweight, _) {
      final lightweightDecoration = BoxDecoration(
        shape: circular ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: circular ? null : radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: .16),
            Colors.white.withValues(alpha: .08),
            Colors.white.withValues(alpha: .045),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .20)),
        boxShadow: [
          BoxShadow(
            color: Colors.white.withValues(alpha: .045),
            blurRadius: 12,
            spreadRadius: -5,
            offset: const Offset(0, -2),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      );

      final surface = BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: lightweight ? 3 : 16,
          sigmaY: lightweight ? 3 : 16,
        ),
        child: Container(
          padding: padding,
          decoration: lightweight ? lightweightDecoration : fallbackDecoration,
          child: child,
        ),
      );

      return circular
          ? ClipOval(child: surface)
          : ClipRRect(borderRadius: radius, child: surface);
    },
  );
}

class _ContinueWatchingPage extends StatefulWidget {
  const _ContinueWatchingPage();

  @override
  State<_ContinueWatchingPage> createState() => _ContinueWatchingPageState();
}

class _ContinueWatchingPageState extends State<_ContinueWatchingPage> {
  @override
  void initState() {
    super.initState();
    unawaited(WatchProgressManager().load());
    WatchProgressManager().entries.addListener(_onEntriesChanged);
  }

  @override
  void dispose() {
    WatchProgressManager().entries.removeListener(_onEntriesChanged);
    super.dispose();
  }

  void _onEntriesChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final entries = WatchProgressManager().entries.value
        .where((entry) => !CwDismissStore().isDismissed(entry))
        .toList(growable: false);
    final isTabletTv = isTvLayoutActive(context);
    final scale = tabletTvOrOptimizedMediaScale(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Continue watching',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
        ),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: entries.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HarborIcon(
                    HarborIcons.history_rounded,
                    size: 42 * scale,
                    color: Colors.white24,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Nothing to resume yet.\nStart watching something and it will show up here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white54,
                      fontSize: 13 * scale,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: tabletTvOrOptimizedContentPadding(
                context,
                // The rail's content edge floors the right inset on tablet.
                EdgeInsets.fromLTRB(
                  16,
                  10,
                  16,
                  isTvLayoutActive(context) ? 200 : 120,
                ),
                wideBottom: 18,
              ),
              gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: isTabletTv ? 420 : 340,
                mainAxisSpacing: 14,
                crossAxisSpacing: 12,
                childAspectRatio: 1.4,
              ),
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final cardWidth = (isTabletTv ? 420.0 : 340.0) * scale;
                return _buildFullContinueCard(
                  entries[index],
                  scale: scale,
                  width: cardWidth,
                );
              },
            ),
    );
  }

  Widget _buildFullContinueCard(
    WatchProgressEntry progress, {
    required double scale,
    required double width,
  }) {
    final item = progress.item;
    final menuItem = progress.seriesTitle?.isNotEmpty == true && item.isSeries
        ? MediaItem(
            id: item.id,
            title: progress.seriesTitle!,
            meta: item.meta,
            poster: item.poster,
            backdrop: item.backdrop,
            isSeries: true,
            overview: item.overview,
            rating: item.rating,
            releaseDate: item.releaseDate,
          )
        : item;
    final episodeLabel =
        progress.seasonNumber != null && progress.episodeNumber != null
        ? 'S${progress.seasonNumber.toString().padLeft(2, '0')} · E${progress.episodeNumber.toString().padLeft(2, '0')}'
        : null;
    return Stack(
      children: [
        BouncyButton(
          scaleFactor: .98,
          pressDuration: const Duration(milliseconds: 150),
          pressCurve: Curves.easeOutCubic,
          onTap: () => unawaited(resumeWatchProgress(context, progress)),
          onLongPress: () => unawaited(
            showMediaContextMenu(
              context,
              menuItem,
              progress: progress,
              videoId: progress.catalogVideoId,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12 * scale),
                child: SizedBox(
                  width: width,
                  height: width * 9 / 16,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ContinueWatchingArtwork(progress: progress, width: 700),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xB8000000)],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 10 * scale,
                        bottom: 10 * scale,
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8 * scale,
                            vertical: 5 * scale,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .78),
                            borderRadius: BorderRadius.circular(6 * scale),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              HarborIcon(
                                HarborIcons.play_arrow_rounded,
                                size: 14 * scale,
                              ),
                              if (episodeLabel != null) ...[
                                SizedBox(width: 4 * scale),
                                Text(
                                  episodeLabel,
                                  style: TextStyle(
                                    fontSize: 10 * scale,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                              SizedBox(width: 5 * scale),
                              Text(
                                'Continue watching',
                                style: TextStyle(
                                  fontSize: 10 * scale,
                                  color: Colors.white70,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: progress.progress,
                          minHeight: 3 * scale,
                          backgroundColor: Colors.white30,
                          color: cyanColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 7 * scale),
              Text(
                progress.seriesTitle?.isNotEmpty == true
                    ? progress.seriesTitle!
                    : item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12 * scale,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: 10 * scale,
          right: 10 * scale,
          child: CwDismissButton(progress: progress, size: 28 * scale),
        ),
      ],
    );
  }

  Widget _continueWatchingGridCard(
    WatchProgressEntry progress,
    bool isTabletTv,
    double scale,
  ) {
    final item = progress.item;
    final episodeLabel =
        progress.seasonNumber != null && progress.episodeNumber != null
        ? 'S${progress.seasonNumber.toString().padLeft(2, '0')}\u2022E${progress.episodeNumber.toString().padLeft(2, '0')}'
        : null;
    final borderRadius = BorderRadius.circular(isTabletTv ? 18 : 14);
    final decoration = BoxDecoration(
      color: Colors.white.withValues(alpha: isTabletTv ? .07 : .055),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: isTabletTv ? .15 : .12),
          Colors.white.withValues(alpha: isTabletTv ? .055 : .035),
        ],
      ),
      borderRadius: borderRadius,
      border: Border.all(
        color: Colors.white.withValues(alpha: isTabletTv ? .18 : .10),
      ),
    );
    final card = Container(
      padding: EdgeInsets.all(isTabletTv ? 10 : 8),
      decoration: decoration,
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(isTabletTv ? 12 : 9),
            child: item.poster.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: item.poster,
                    width: (isTabletTv ? 75 : 55) * scale,
                    height: double.infinity,
                    fit: BoxFit.cover,
                    memCacheWidth: 260,
                    errorWidget: (_, __, ___) => Container(
                      width: (isTabletTv ? 75 : 55) * scale,
                      color: Colors.white10,
                    ),
                  )
                : Container(
                    width: (isTabletTv ? 75 : 55) * scale,
                    color: Colors.white10,
                  ),
          ),
          SizedBox(width: (isTabletTv ? 13 : 9) * scale),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: (isTabletTv ? 13 : 11) * scale,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (episodeLabel != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    episodeLabel,
                    style: TextStyle(
                      fontSize: (isTabletTv ? 9.5 : 8.5) * scale,
                      color: cyanColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  'Continue watching',
                  style: TextStyle(
                    fontSize: (isTabletTv ? 9.5 : 8) * scale,
                    color: Colors.white60,
                  ),
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: LinearProgressIndicator(
                    value: progress.progress,
                    minHeight: (isTabletTv ? 4 : 3) * scale,
                    backgroundColor: Colors.white12,
                    color: cyanColor,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 6 * scale),
          HarborIcon(
            HarborIcons.play_circle_fill_rounded,
            color: cyanColor,
            size: (isTabletTv ? 27 : 22) * scale,
          ),
        ],
      ),
    );
    return Stack(
      children: [
        BouncyButton(
          scaleFactor: isTabletTv ? .975 : .94,
          pressDuration: isTabletTv
              ? const Duration(milliseconds: 170)
              : const Duration(milliseconds: 140),
          pressCurve: Curves.easeOutCubic,
          onTap: () => unawaited(resumeWatchProgress(context, progress)),
          onLongPress: () => unawaited(
            showMediaContextMenu(
              context,
              item,
              progress: progress,
              videoId: progress.catalogVideoId,
            ),
          ),
          child: card,
        ),
        Positioned(
          top: (isTabletTv ? 10 : 8) * scale,
          right: (isTabletTv ? 10 : 8) * scale,
          child: CwDismissButton(progress: progress, size: 22 * scale),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Harbor shows/hero-curation.ts port: time-of-day mast copy and the curated
// show hero pool (17 TMDB sources, 240 candidates, daily seeded rotation).
// ---------------------------------------------------------------------------

const _showHeroPoolCacheKey = 'harbor.shows.hero.pool.v2';
const _showHeroPoolTarget = 6;
const _showHeroPoolCandidateTarget = 240;

class _BucketCopy {
  const _BucketCopy(this.kicker, this.title, this.subtitle);
  final String kicker;
  final String title;
  final String subtitle;
}

const _showBucketVariants = <String, List<List<String>>>{
  'morning': [
    [
      'Morning Lineup',
      'Easing into series',
      'Slow-burn worlds and bright chapters worth opening with coffee.',
    ],
    [
      'Good Morning',
      "Today's openers",
      'Series to ease into while the day is still quiet.',
    ],
    [
      'Daybreak',
      'First-light picks',
      'Worlds to step into before the inbox catches up.',
    ],
    [
      'AM Picks',
      'Coffee-and-couch',
      'Half-hours, anthologies, and a few epics for the morning routine.',
    ],
    [
      'Open the Day',
      'Series with mileage',
      'Long-running comforts and new chapters worth pressing play on.',
    ],
    [
      'Quiet Hours',
      'Slow-burn starts',
      'Stories that reward your attention before the day gets loud.',
    ],
    [
      'This Morning',
      'Worth catching up on',
      "What everyone has been quietly binging this week.",
    ],
  ],
  'afternoon': [
    [
      'Afternoon Picks',
      'Daytime watching',
      'Easy half-hours and lighter dramas to ride out the afternoon.',
    ],
    [
      'Midday Lineup',
      'Between meetings',
      'Episodes you can drop into without losing the thread.',
    ],
    [
      'Afternoon Roll',
      'Pick up an episode',
      'Lunch-break comedies and slow-cooker dramas, ready when you are.',
    ],
    [
      'The Long Lunch',
      'Series to disappear into',
      'Worlds wide enough for an hour or a whole free afternoon.',
    ],
    [
      'Daylight Watching',
      'Bright-side series',
      'Sharp comedies, sunny worlds, and the occasional binge bait.',
    ],
    [
      'Holdover Picks',
      'Carry it through the day',
      'Companion series for whatever the afternoon throws at you.',
    ],
    [
      'PM Picks',
      'Couch hours',
      'Series for the part of the day that runs on coffee and snacks.',
    ],
  ],
  'evening': [
    [
      'Tonight',
      "Tonight's lineup",
      'Prestige drama, weekly chapters, and series worth disappearing into.',
    ],
    [
      'Prime Time',
      'What to watch tonight',
      "Crowd-pleasers, prestige picks, and the kind of series people text about.",
    ],
    [
      'Sundown',
      'Evening on the couch',
      'Drop-in chapters and long arcs for the post-dinner stretch.',
    ],
    [
      'Press Play',
      "Tonight's marquee",
      'The series that make the rest of the night disappear.',
    ],
    [
      "Tonight's Slate",
      'Episodes worth the evening',
      "What's hot this week, what's prestige forever, what's worth the hours.",
    ],
    [
      'Showtime',
      "Tonight's main event",
      'Series for the part of the day you actually look forward to.',
    ],
    [
      'Saved for Now',
      "Tonight's binge bait",
      'Pilots that pull you in and finales that earn the season.',
    ],
  ],
  'night': [
    [
      'Late Night',
      'After-hours picks',
      'Dark, immersive, and binge-worthy when the house is quiet.',
    ],
    [
      'Past Midnight',
      'One more episode',
      "Series for the part of the night that won't let you sleep.",
    ],
    [
      'Witching Hour',
      'Late-night chapters',
      'Stories for the quietest part of the day.',
    ],
    [
      'Lights Out',
      'Headphone series',
      'Slow, strange, and absorbing. Best with the lights down low.',
    ],
    [
      'Insomnia Lineup',
      'Worth the lost hour',
      'Dense plots and rich worlds for when sleep is not happening.',
    ],
    [
      'Late Show',
      'After the news',
      'Quiet dramas, sharp thrillers, and series you save for yourself.',
    ],
    [
      'Night Owl',
      "While the world's asleep",
      'Series with the patience to match your late-night hours.',
    ],
  ],
};

const _showBucketIndex = <String, int>{
  'morning': 0,
  'afternoon': 1,
  'evening': 2,
  'night': 3,
};

String _showDayBucket(DateTime now) {
  final hour = now.hour;
  if (hour >= 5 && hour < 12) return 'morning';
  if (hour >= 12 && hour < 17) return 'afternoon';
  if (hour >= 17 && hour < 22) return 'evening';
  return 'night';
}

int _showDayOfYear(DateTime d) {
  final start = DateTime(d.year, 1, 1);
  return d.difference(start).inDays;
}

int _showRotationSeed() {
  final now = DateTime.now();
  return _showDayOfYear(now) * 4 + (_showBucketIndex[_showDayBucket(now)] ?? 0);
}

// Harbor bucketCopy: idx = (dayOfYear + bucketIndex * 3) % variants.length.
_BucketCopy showBucketCopy() {
  final now = DateTime.now();
  final bucket = _showDayBucket(now);
  final variants = _showBucketVariants[bucket] ?? const [];
  if (variants.isEmpty) {
    return const _BucketCopy(
      'Late Night',
      "While the world's asleep",
      'Series with the patience to match your late-night hours.',
    );
  }
  final index =
      (_showDayOfYear(now) + (_showBucketIndex[bucket] ?? 0) * 3) %
      variants.length;
  final variant = variants[index];
  return _BucketCopy(variant[0], variant[1], variant[2]);
}

// Harbor mulberry32.
class _PeekRandom {
  _PeekRandom(int seed) : _s = seed & 0xFFFFFFFF;
  int _s;

  double next() {
    var s = (_s + 0x6D2B79F5) & 0xFFFFFFFF;
    _s = s;
    var t = s;
    t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF;
    t = (t ^ (t + ((t ^ (t >> 7)) * (t | 61) & 0xFFFFFFFF))) & 0xFFFFFFFF;
    return ((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296;
  }
}

List<MediaItem> _seededShuffle(List<MediaItem> items, int seed) {
  final out = List<MediaItem>.of(items);
  final random = _PeekRandom(seed);
  for (var i = out.length - 1; i > 0; i--) {
    final j = (random.next() * (i + 1)).floor();
    final tmp = out[i];
    out[i] = out[j];
    out[j] = tmp;
  }
  return out;
}

List<Map<String, String>> _showHeroFetchers(String isoDaysAgo90) => [
  {'path': '/3/trending/tv/week'},
  {'path': '/3/tv/popular'},
  {'path': '/3/tv/on_the_air'},
  {'path': '/3/tv/top_rated'},
  {
    'path': '/3/discover/tv',
    'vote_average.gte': '8.6',
    'vote_count.gte': '2000',
    'sort_by': 'vote_average.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_genres': '18',
    'vote_average.gte': '8.2',
    'vote_count.gte': '1000',
    'first_air_date.gte': '2018-01-01',
    'sort_by': 'popularity.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_genres': '35',
    'vote_average.gte': '8.0',
    'vote_count.gte': '700',
    'sort_by': 'vote_average.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_genres': '80',
    'vote_average.gte': '8.0',
    'vote_count.gte': '600',
    'sort_by': 'vote_count.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_genres': '10765',
    'vote_average.gte': '8.0',
    'vote_count.gte': '600',
    'sort_by': 'vote_count.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_genres': '99',
    'vote_average.gte': '8.0',
    'vote_count.gte': '150',
    'sort_by': 'vote_average.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_type': '2',
    'vote_average.gte': '7.8',
    'vote_count.gte': '300',
    'sort_by': 'vote_count.desc',
  },
  {
    'path': '/3/discover/tv',
    'first_air_date.gte': isoDaysAgo90,
    'vote_count.gte': '60',
    'vote_average.gte': '7.4',
    'sort_by': 'popularity.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_origin_country': 'GB',
    'vote_average.gte': '8.0',
    'vote_count.gte': '300',
    'sort_by': 'vote_average.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_origin_country': 'KR',
    'vote_average.gte': '7.8',
    'vote_count.gte': '120',
    'sort_by': 'popularity.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_networks': '49',
    'vote_count.gte': '250',
    'sort_by': 'vote_average.desc',
  },
  {
    'path': '/3/discover/tv',
    'with_networks': '213',
    'vote_average.gte': '7.8',
    'vote_count.gte': '400',
    'sort_by': 'vote_average.desc',
  },
  {
    'path': '/3/discover/tv',
    'vote_average.gte': '7.8',
    'vote_count.gte': '500',
    'first_air_date.lte': '2010-12-31',
    'sort_by': 'vote_count.desc',
  },
];

Future<List<Map<String, dynamic>>> _showHeroFetch(
  Map<String, String> spec,
) async {
  try {
    final query = <String, String>{'api_key': tmdbApiKey};
    spec.forEach((key, value) {
      if (key != 'path') query[key] = value;
    });
    final response = await http.get(
      Uri.https('api.themoviedb.org', spec['path']!, query),
    );
    if (response.statusCode != 200) return const [];
    final data = json.decode(response.body);
    return (data['results'] as List? ?? const [])
        .whereType<Map<String, dynamic>>()
        .toList();
  } catch (_) {
    return const [];
  }
}

// Harbor fetchPool: 17 sources, batches of 4, round-robin merge to 240.
Future<List<MediaItem>> _showHeroFetchPool() async {
  final isoDaysAgo90 = DateTime.now()
      .subtract(const Duration(days: 90))
      .toIso8601String()
      .split('T')
      .first;
  final fetchers = _showHeroFetchers(isoDaysAgo90);
  final sources = <List<Map<String, dynamic>>>[];
  const batch = 4;
  for (var i = 0; i < fetchers.length; i += batch) {
    final chunk = fetchers.sublist(i, math.min(i + batch, fetchers.length));
    final results = await Future.wait(chunk.map(_showHeroFetch));
    sources.addAll(results);
  }
  final seen = <int>{};
  final pool = <MediaItem>[];
  for (var i = 0; i < 24 && pool.length < _showHeroPoolCandidateTarget; i++) {
    for (final list in sources) {
      if (i >= list.length) continue;
      final raw = list[i];
      final id = raw['id'] as int? ?? 0;
      final backdrop = raw['backdrop_path'] as String?;
      if (id == 0 || backdrop == null || backdrop.isEmpty) continue;
      if (!seen.add(id)) continue;
      pool.add(MediaItem.fromTmdbJson(raw));
      if (pool.length >= _showHeroPoolCandidateTarget) break;
    }
  }
  return pool;
}

// Harbor buildShowHero: 24h cache, daily seeded shuffle, 6 slides.
Future<List<MediaItem>> buildShowHero() async {
  final preferences = await SharedPreferences.getInstance();
  final raw = preferences.getString(_showHeroPoolCacheKey);
  List<MediaItem>? pool;
  if (raw != null) {
    try {
      final parsed = json.decode(raw) as Map<String, dynamic>;
      final expires = parsed['expires'] as int? ?? 0;
      final metas = parsed['metas'] as List? ?? const [];
      if (expires > DateTime.now().millisecondsSinceEpoch &&
          metas.length >= _showHeroPoolTarget) {
        pool = metas
            .whereType<Map<String, dynamic>>()
            .map(MediaItem.fromJson)
            .toList();
      }
    } catch (_) {}
  }
  if (pool == null) {
    pool = await _showHeroFetchPool();
    if (pool.isEmpty) return const [];
    try {
      await preferences.setString(
        _showHeroPoolCacheKey,
        json.encode({
          'expires': DateTime.now()
              .add(const Duration(hours: 24))
              .millisecondsSinceEpoch,
          'metas': pool.map((item) => item.toJson()).toList(),
        }),
      );
    } catch (_) {}
  }
  final shuffled = _seededShuffle(pool, _showRotationSeed());
  return shuffled.take(_showHeroPoolTarget).toList(growable: false);
}

// ---------------------------------------------------------------------------
// Harbor collections view: the full TMDB collections catalog as a card grid.
// ---------------------------------------------------------------------------

class _CollectionsBrowsePage extends StatefulWidget {
  const _CollectionsBrowsePage();

  @override
  State<_CollectionsBrowsePage> createState() => _CollectionsBrowsePageState();
}

class _CollectionsBrowsePageState extends State<_CollectionsBrowsePage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final isTablet = isTvLayoutActive(context);
    final entries = harborCollectionsCatalog
        .where(
          (entry) =>
              _query.trim().isEmpty ||
              entry.name.toLowerCase().contains(_query.trim().toLowerCase()),
        )
        .toList(growable: false);
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: backgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const HarborIcon(HarborIcons.arrow_back_rounded, size: 22),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        titleSpacing: 0,
        title: Text(
          'Collections',
          style: TextStyle(
            color: appPaletteNotifier.value.ink,
            fontSize: 20,
            fontWeight: FontWeight.w900,
            letterSpacing: -.4,
          ),
        ),
        actions: [
          IconButton(
            icon: const HarborIcon(HarborIcons.search_rounded, size: 20),
            onPressed: () async {
              final label = await showDialog<String>(
                context: context,
                builder: (dialogContext) {
                  final controller = TextEditingController(text: _query);
                  return AlertDialog(
                    backgroundColor: surfaceColor,
                    title: const Text('Filter collections'),
                    content: BpTypedField(
                      controller: controller,
                      decoration: const InputDecoration(hintText: 'Name'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, ''),
                        child: const Text('Clear'),
                      ),
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(dialogContext, controller.text),
                        child: const Text('Apply'),
                      ),
                    ],
                  );
                },
              );
              if (label != null && mounted) setState(() => _query = label);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: GridView.builder(
        padding: EdgeInsets.fromLTRB(
          isTablet ? 42 : 16,
          12,
          tabletTvOrOptimizedRowTrailingInset(context),
          40,
        ),
        physics: const ClampingScrollPhysics(),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 300,
          mainAxisExtent: isTablet ? 160 : 140,
          mainAxisSpacing: 14,
          crossAxisSpacing: 12,
        ),
        itemCount: entries.length,
        itemBuilder: (context, index) => _CollectionsBrowseCard(entries[index]),
      ),
    );
  }
}

class _CollectionsBrowseCard extends StatelessWidget {
  const _CollectionsBrowseCard(this.entry);

  final CatalogCollection entry;

  @override
  Widget build(BuildContext context) {
    return BouncyButton(
      scaleFactor: .975,
      pressDuration: const Duration(milliseconds: 170),
      pressCurve: Curves.easeOutCubic,
      onTap: () async {
        final meta = await HarborCollectionsData.instance.meta(entry);
        if (meta == null || !context.mounted) return;
        final parts = await HarborCollectionsData.instance.parts(meta.id);
        if (!context.mounted || parts.isEmpty) return;
        Navigator.of(context, rootNavigator: true).push(
          createSmoothRoute(
            CollectionExplorerPage(title: meta.name, items: parts),
          ),
        );
      },
      child: SizedBox(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: FutureBuilder<CollectionMeta?>(
            future: HarborCollectionsData.instance.meta(entry),
            builder: (context, snapshot) {
              final meta = snapshot.data;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (meta != null && meta.backdropUrl.isNotEmpty)
                    CachedNetworkImage(
                      imageUrl: meta.backdropUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => ColoredBox(color: raisedColor),
                      errorWidget: (_, __, ___) =>
                          ColoredBox(color: raisedColor),
                    )
                  else
                    ColoredBox(color: raisedColor),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: .03),
                          const Color(0xFF151321).withValues(alpha: .58),
                          surfaceColor.withValues(alpha: .94),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          entry.cats.first.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .76),
                            fontSize: 8.5,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          meta?.name ?? entry.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          meta == null ? 'Collection' : '${meta.count} titles',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: .72),
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Harbor's library SortMenu (local-tab/toolbar.tsx): Date added, Title,
/// Year, Rating, Duration — plus the Ascending/Descending direction rows,
/// all in the held-menu dropdown look.
class _LibrarySortMenu extends StatelessWidget {
  const _LibrarySortMenu({
    required this.sortKey,
    required this.sortDir,
    required this.onKeyChanged,
    required this.onDirChanged,
  });

  final String sortKey;
  final String sortDir;
  final ValueChanged<String> onKeyChanged;
  final ValueChanged<String> onDirChanged;

  static const _options = <(String, String, String)>[
    ('added', 'Date added', HarborIcons.schedule_rounded),
    ('title', 'Title', HarborIcons.sort_by_alpha_rounded),
    ('year', 'Year', HarborIcons.calendar_month_outlined),
    ('rating', 'Rating', HarborIcons.star_border_rounded),
    ('runtime', 'Duration', HarborIcons.timer_outlined),
  ];

  @override
  Widget build(BuildContext context) {
    final active = _options
        .firstWhere((o) => o.$1 == sortKey, orElse: () => _options.first)
        .$2;
    return BouncyButton(
      scaleFactor: .97,
      onTap: () {
        unawaited(
          showHeldContextMenu<String>(
            context,
            belowAnchor: true,
            items: [
              for (final (key, label, icon) in _options)
                SpringMenuItem(
                  key,
                  label,
                  key == sortKey ? HarborIcons.check_rounded : icon,
                  accent: key == sortKey,
                ),
              SpringMenuItem(
                'desc',
                'Descending',
                HarborIcons.arrow_downward_rounded,
                accent: sortDir == 'desc',
              ),
              SpringMenuItem(
                'asc',
                'Ascending',
                HarborIcons.arrow_upward_rounded,
                accent: sortDir == 'asc',
              ),
            ],
          ).then((selected) {
            if (selected == null) return;
            if (selected == 'asc' || selected == 'desc') {
              onDirChanged(selected);
            } else {
              onKeyChanged(selected);
            }
          }),
        );
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 13),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              HarborIcons.sort_rounded,
              size: 15,
              color: Colors.white.withValues(alpha: .7),
            ),
            const SizedBox(width: 6),
            Text(
              active,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: .85),
              ),
            ),
            const SizedBox(width: 5),
            HarborIcon(
              HarborIcons.keyboard_arrow_down_rounded,
              size: 14,
              color: Colors.white.withValues(alpha: .6),
            ),
          ],
        ),
      ),
    );
  }
}

/// Harbor's library GenreMenu (local-tab/toolbar.tsx): a multi-select genre
/// picker in the held-menu dropdown — checkbox rows stay open while
/// toggling, like Harbor's popover.
class _LibraryGenreMenu extends StatelessWidget {
  const _LibraryGenreMenu({
    required this.options,
    required this.selected,
    required this.onToggle,
    required this.onClear,
  });

  final List<(String, int)> options;
  final Set<String> selected;
  final ValueChanged<String> onToggle;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) return const SizedBox.shrink();
    final count = selected.length;
    return BouncyButton(
      scaleFactor: .97,
      onTap: () {
        unawaited(
          showHeldContextMenu<Object>(
            context,
            belowAnchor: true,
            itemsProvider: () => [
              if (selected.isNotEmpty)
                const SpringMenuItem(
                  '__clear',
                  'Clear genres',
                  HarborIcons.close_rounded,
                  destructive: true,
                ),
              for (final (genre, _) in options.take(24))
                SpringMenuItem(
                  genre,
                  genre,
                  selected.contains(genre)
                      ? HarborIcons.check_box_rounded
                      : HarborIcons.check_box_outline_blank_rounded,
                  accent: selected.contains(genre),
                  sticky: true,
                ),
            ],
            onStickyTap: (item) {
              if (item.value == '__clear') {
                onClear();
              } else {
                onToggle(item.value as String);
              }
            },
          ),
        );
      },
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: count > 0 ? Colors.white : Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: count > 0
                ? Colors.transparent
                : Colors.white.withValues(alpha: .1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              HarborIcons.local_offer_rounded,
              size: 15,
              color: count > 0 ? Colors.black : Colors.white70,
            ),
            const SizedBox(width: 6),
            Text(
              count == 0 ? 'Genre' : '$count genres',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: count > 0 ? Colors.black : Colors.white,
              ),
            ),
            HarborIcon(
              HarborIcons.keyboard_arrow_down_rounded,
              size: 14,
              color: count > 0 ? Colors.black45 : Colors.white54,
            ),
          ],
        ),
      ),
    );
  }
}

// Harbor FoldersModal: "Your folders", a row per scanned source with its
// file count, a circular Rescan and a circular Remove, and the rescan action
// button. The device scan's source row stands in for Harbor's folder list.
class _LibraryFoldersDialog extends StatefulWidget {
  const _LibraryFoldersDialog({required this.onRescan, required this.onRemove});

  final VoidCallback onRescan;
  final Future<void> Function() onRemove;

  @override
  State<_LibraryFoldersDialog> createState() => _LibraryFoldersDialogState();
}

class _LibraryFoldersDialogState extends State<_LibraryFoldersDialog> {
  bool _busy = false;
  bool _removeArmed = false;
  int _fileCount = 0;

  @override
  void initState() {
    super.initState();
    final manager = LocalLibraryManager();
    if (!manager.loaded) {
      unawaited(
        manager.load().then((_) {
          if (mounted) setState(() => _fileCount = manager.entries.length);
        }),
      );
    } else {
      _fileCount = manager.entries.length;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _fileCount = LocalLibraryManager().entries.length;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 40),
      child: HeldMenuSurface(
        radius: 22,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 520),
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Your folders',
                          style: TextStyle(
                            inherit: false,
                            fontFamily: 'ThmanyahSerifText',
                            fontSize: 19,
                            fontWeight: FontWeight.w500,
                            color: heldMenuLabel,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Folders Harbor imported your movies and shows from. '
                          'Rescan to pick up new files.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: heldMenuLabel.withValues(alpha: .55),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  BouncyButton(
                    scaleFactor: .92,
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .07),
                        shape: BoxShape.circle,
                      ),
                      child: HarborIcon(
                        HarborIcons.close_rounded,
                        size: 16,
                        color: Colors.white.withValues(alpha: .7),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: heldMenuPressed,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: heldMenuSeparator),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .08),
                        ),
                      ),
                      child: HarborIcon(
                        HarborIcons.folder_open_rounded,
                        size: 17,
                        color: heldMenuIcon,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'This device',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              inherit: false,
                              fontFamily: 'ThmanyahSerifText',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: heldMenuLabel,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'All video folders MediaStore finds on this device',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: heldMenuLabel.withValues(alpha: .4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _fileCount == 1 ? '1 file' : '$_fileCount files',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: heldMenuLabel.withValues(alpha: .55),
                      ),
                    ),
                    const SizedBox(width: 10),
                    BouncyButton(
                      scaleFactor: .9,
                      onTap: _busy
                          ? () {}
                          : () => _run(() async => widget.onRescan()),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .07),
                          shape: BoxShape.circle,
                        ),
                        child: _busy
                            ? Padding(
                                padding: const EdgeInsets.all(8),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white.withValues(alpha: .8),
                                ),
                              )
                            : HarborIcon(
                                HarborIcons.refresh_rounded,
                                size: 14,
                                color: Colors.white.withValues(alpha: .7),
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    BouncyButton(
                      scaleFactor: .9,
                      onTap: _busy
                          ? () {}
                          : () {
                              if (_removeArmed) {
                                _run(() async {
                                  await widget.onRemove();
                                  if (mounted) Navigator.of(context).pop();
                                });
                              } else {
                                setState(() => _removeArmed = true);
                              }
                            },
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: _removeArmed
                              ? const Color(0xFFED1C24)
                              : Colors.white.withValues(alpha: .07),
                          shape: BoxShape.circle,
                        ),
                        child: HarborIcon(
                          HarborIcons.delete_outline_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_removeArmed) ...[
                const SizedBox(height: 12),
                Text(
                  'Tap the red button again to remove every scanned entry from '
                  'this device.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: heldMenuLabel.withValues(alpha: .5),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 40,
                child: BouncyButton(
                  scaleFactor: .98,
                  onTap: _busy
                      ? () {}
                      : () => _run(() async => widget.onRescan()),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Center(
                      child: _busy
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                HarborIcon(
                                  HarborIcons.refresh_rounded,
                                  size: 14,
                                  color: Colors.black,
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Rescan device',
                                  style: TextStyle(
                                    inherit: false,
                                    fontFamily: 'ThmanyahSerifText',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}