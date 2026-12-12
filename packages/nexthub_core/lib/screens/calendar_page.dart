part of 'screens.dart';

// ---------------------------------------------------------------------------
// Harbor calendar, ported from views/calendar.tsx + lib/calendar-core.ts +
// lib/trakt/calendar.ts:
// - month grid (weeks start Monday) with per-day poster stacks
// - Trakt calendar episodes (next 21 days) + movies (next 45 days)
// - filters All / Shows / Movies, today highlight, day sheet, month paging
// - tapping an entry resolves it on TMDB and opens the details page
// ---------------------------------------------------------------------------

class CalendarEntry {
  const CalendarEntry({
    required this.isShow,
    required this.title,
    required this.airDate,
    required this.tmdbId,
    this.season,
    this.episode,
    this.episodeTitle,
    this.year,
  });

  final bool isShow;
  final String title;
  final String airDate; // yyyy-MM-dd
  final int tmdbId; // trakt ids.tmdb, 0 when unknown
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final int? year;

  String get dateKey => airDate.substring(0, 10);
}

class CalendarPage extends StatefulWidget {
  const CalendarPage({super.key});

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage> {
  final DateTime _now = DateTime.now();
  late int _year = _now.year;
  late int _month = _now.month;
  String _filter = 'all'; // Harbor CalendarFilter: all | tv | movie
  bool _loading = true;
  List<CalendarEntry> _entries = const [];

  /// Harbor library poster lookups: TMDB search per title, memoized.
  final Map<String, String?> _posterMemo = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        TraktService.instance.fetchCalendarShows(days: 21),
        TraktService.instance.fetchCalendarMovies(days: 45),
      ]);
      final entries = <CalendarEntry>[];
      for (final row in results[0]) {
        final episode = row['episode'] as Map<String, dynamic>?;
        final show = row['show'] as Map<String, dynamic>?;
        if (episode == null || show == null) continue;
        final ids = show['ids'] as Map<String, dynamic>?;
        entries.add(
          CalendarEntry(
            isShow: true,
            title: show['title']?.toString() ?? '',
            airDate: row['first_aired']?.toString() ?? '',
            tmdbId: (ids?['tmdb'] as num?)?.toInt() ?? 0,
            season: (episode['season'] as num?)?.toInt(),
            episode: (episode['number'] as num?)?.toInt(),
            episodeTitle: episode['title']?.toString(),
            year: (show['year'] as num?)?.toInt(),
          ),
        );
      }
      for (final row in results[1]) {
        final movie = row['movie'] as Map<String, dynamic>?;
        if (movie == null) continue;
        final ids = movie['ids'] as Map<String, dynamic>?;
        entries.add(
          CalendarEntry(
            isShow: false,
            title: movie['title']?.toString() ?? '',
            airDate: row['released']?.toString() ?? '',
            tmdbId: (ids?['tmdb'] as num?)?.toInt() ?? 0,
            year: (movie['year'] as num?)?.toInt(),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
      unawaited(_loadPosters());
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Resolve TMDB posters for entries without a trakt tmdb id via search.
  Future<void> _loadPosters() async {
    final pending = _entries
        .where(
          (entry) =>
              entry.title.isNotEmpty && !_posterMemo.containsKey(entry.title),
        )
        .toList();
    for (final entry in pending.take(60)) {
      final kind = entry.isShow ? 'tv' : 'movie';
      final query = <String, String>{
        'api_key': tmdbApiKey,
        'query': entry.title,
        if (entry.year != null) 'year': '${entry.year}',
      };
      try {
        final response = await http
            .get(Uri.https('api.themoviedb.org', '/3/search/$kind', query))
            .timeout(const Duration(seconds: 12));
        String? poster;
        if (response.statusCode == 200) {
          final decoded = json.decode(response.body);
          final results = decoded['results'];
          if (results is List && results.isNotEmpty && results.first is Map) {
            final path = results.first['poster_path']?.toString();
            if (path != null && path.isNotEmpty) {
              poster = 'https://image.tmdb.org/t/p/w185$path';
            }
          }
        }
        if (!mounted) return;
        setState(() => _posterMemo[entry.title] = poster);
      } catch (_) {
        _posterMemo[entry.title] = null;
      }
    }
  }

  List<CalendarEntry> get _filtered => switch (_filter) {
    'tv' => _entries.where((entry) => entry.isShow).toList(),
    'movie' => _entries.where((entry) => !entry.isShow).toList(),
    _ => _entries,
  };

  /// Harbor groupByDate.
  Map<String, List<CalendarEntry>> get _byDate {
    final out = <String, List<CalendarEntry>>{};
    for (final entry in _filtered) {
      if (entry.dateKey.isEmpty) continue;
      out.putIfAbsent(entry.dateKey, () => []).add(entry);
    }
    return out;
  }

  Future<void> _openDay(List<CalendarEntry> entries) async {
    // Harbor DayModal: a sheet listing that date's releases.
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * .68,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF111111),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      entries.first.airDate.substring(0, 10),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: const HarborIcon(
                      HarborIcons.close_rounded,
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: EdgeInsets.fromLTRB(
                  0,
                  8,
                  0,
                  isTvLayoutActive(context) ? 200 : 140,
                ),
                itemCount: entries.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: .05),
                ),
                itemBuilder: (context, index) =>
                    _CalendarEntryTile(entry: entries[index]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final byDate = _byDate;
    final monthName = const [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ][_month - 1];
    final signedIn = TraktService.instance.isAuthenticated;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        surfaceTintColor: Colors.transparent,
        title: Row(
          children: [
            Text(
              '$monthName $_year',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            IconButton(
              onPressed: () {
                setState(() {
                  if (_month == 1) {
                    _month = 12;
                    _year--;
                  } else {
                    _month--;
                  }
                });
              },
              icon: const HarborIcon(
                HarborIcons.chevron_left_rounded,
                color: Colors.white70,
              ),
            ),
            IconButton(
              onPressed: () {
                setState(() {
                  if (_month == 12) {
                    _month = 1;
                    _year++;
                  } else {
                    _month++;
                  }
                });
              },
              icon: const HarborIcon(
                HarborIcons.chevron_right_rounded,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
      body: !signedIn
          ? _calendarNotSignedIn()
          : _loading
          ? Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: cyanColor,
                ),
              ),
            )
          : _buildGrid(byDate),
    );
  }

  Widget _calendarNotSignedIn() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HarborIcon(
          HarborIcons.calendar_month_rounded,
          size: 42,
          color: Colors.white24,
        ),
        const SizedBox(height: 12),
        Text(
          'Sign in to Trakt to see what airs next.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .55),
            fontSize: 13.5,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            Navigator.of(context).push(
              createSmoothRoute(
                const HarborSettingsPage(initialSection: 'trakt'),
              ),
            );
          },
          style: FilledButton.styleFrom(backgroundColor: cyanColor),
          child: const Text(
            'Connect Trakt',
            style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );

  Widget _buildGrid(Map<String, List<CalendarEntry>> byDate) {
    final first = DateTime(_year, _month, 1);
    // Harbor month-grid: weeks start Monday.
    final leading = (first.weekday - 1) % 7;
    final daysInMonth = DateTime(_year, _month + 1, 0).day;
    final cells = <int?>[
      for (var index = 0; index < leading; index++) null,
      for (var day = 1; day <= daysInMonth; day++) day,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
          child: Row(
            children: [
              for (final filter in const [
                ('all', 'All'),
                ('tv', 'Shows'),
                ('movie', 'Movies'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(filter.$2),
                    selected: _filter == filter.$1,
                    onSelected: (_) => setState(() => _filter = filter.$1),
                    labelStyle: TextStyle(
                      color: _filter == filter.$1
                          ? Colors.black
                          : Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    selectedColor: cyanColor,
                    backgroundColor: Colors.white.withValues(alpha: .06),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    showCheckmark: false,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final day in const [
                'Mo',
                'Tu',
                'We',
                'Th',
                'Fr',
                'Sa',
                'Su',
              ])
                Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .35),
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: GridView.builder(
            padding: tabletTvOrOptimizedContentPadding(
              context,
              const EdgeInsets.fromLTRB(12, 8, 12, 24),
            ),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: .72,
              mainAxisSpacing: 6,
              crossAxisSpacing: 4,
            ),
            itemCount: cells.length,
            itemBuilder: (context, index) {
              final day = cells[index];
              if (day == null) return const SizedBox.shrink();
              final key =
                  '$_year-${_month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
              final entries = byDate[key] ?? const <CalendarEntry>[];
              final isToday =
                  _now.year == _year && _now.month == _month && _now.day == day;
              return InkWell(
                onTap: entries.isEmpty
                    ? null
                    : () => unawaited(_openDay(entries)),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  decoration: BoxDecoration(
                    color: isToday
                        ? cyanColor.withValues(alpha: .10)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: isToday
                        ? Border.all(color: cyanColor.withValues(alpha: .45))
                        : null,
                  ),
                  padding: const EdgeInsets.all(3),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$day',
                        style: TextStyle(
                          color: isToday
                              ? cyanColor
                              : Colors.white.withValues(alpha: .6),
                          fontSize: 10.5,
                          fontWeight: isToday
                              ? FontWeight.w900
                              : FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Expanded(
                        child: entries.isEmpty
                            ? const SizedBox.shrink()
                            : Stack(
                                children: [
                                  for (final (index, entry)
                                      in entries.take(3).indexed)
                                    Positioned(
                                      left: index * 12.0,
                                      top: 0,
                                      child: _CalendarCellPoster(
                                        entry: entry,
                                        poster: entry.tmdbId > 0
                                            ? null
                                            : _posterMemo[entry.title],
                                      ),
                                    ),
                                  if (entries.length > 3)
                                    Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black87,
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                        ),
                                        child: Text(
                                          '+${entries.length - 3}',
                                          style: const TextStyle(
                                            color: Colors.white70,
                                            fontSize: 8,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CalendarCellPoster extends StatelessWidget {
  const _CalendarCellPoster({required this.entry, this.poster});

  final CalendarEntry entry;
  final String? poster;

  @override
  Widget build(BuildContext context) {
    final url = poster;
    return Container(
      width: 24,
      height: 34,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
        color: Colors.white.withValues(alpha: .05),
      ),
      child: url == null
          ? Center(
              child: HarborIcon(
                entry.isShow
                    ? HarborIcons.tv_rounded
                    : HarborIcons.movie_rounded,
                size: 11,
                color: Colors.white24,
              ),
            )
          : Image.network(
              frameBuilder: harborImageFade(),

              url,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
  }
}

class _CalendarEntryTile extends StatelessWidget {
  const _CalendarEntryTile({required this.entry});

  final CalendarEntry entry;

  @override
  Widget build(BuildContext context) {
    final subtitle = entry.isShow
        ? 'S${entry.season ?? 0} · E${entry.episode ?? 0}'
              '${(entry.episodeTitle ?? '').isEmpty ? '' : ' — ${entry.episodeTitle}'}'
        : (entry.year == null ? 'Movie' : 'Movie · ${entry.year}');
    return HeldPressRegion(
      // Harbor calendar row right-click: the title's menu at the press
      // point. The item resolves the same way the tap resolves it.
      capture: false,
      onLongPress: () async {
        final item = await _resolveEntryItem(context);
        if (item == null || !context.mounted) return;
        await showMediaContextMenu(context, item);
      },
      child: ListTile(
        onTap: () async {
          final navigator = Navigator.of(context);
          final item = await _resolveEntryItem(context);
          if (item == null || !context.mounted) {
            showAppToast(context, 'Could not find this title on TMDB.');
            return;
          }
          navigator.pop();
          await navigator.push(
            createSmoothRoute(
              item.isSeries
                  ? SeriesDetailsPage(series: item)
                  : MovieDetailsPage(movie: item),
            ),
          );
        },
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: Container(
            width: 42,
            height: 60,
            color: Colors.white.withValues(alpha: .05),
            child: FutureBuilder<String?>(
              future: _entryPoster(),
              builder: (context, snapshot) {
                final url = snapshot.data;
                if (url == null) {
                  return Center(
                    child: HarborIcon(
                      entry.isShow
                          ? HarborIcons.tv_rounded
                          : HarborIcons.movie_rounded,
                      size: 16,
                      color: Colors.white24,
                    ),
                  );
                }
                return Image.network(
                  frameBuilder: harborImageFade(),

                  url,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                );
              },
            ),
          ),
        ),
        title: Text(
          entry.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white.withValues(alpha: .5),
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  /// Resolve the TMDB item for this entry, like Harbor's calendarToMeta.
  Future<MediaItem?> _resolveEntryItem(BuildContext context) async {
    final kind = entry.isShow ? 'tv' : 'movie';
    Map<String, dynamic>? found;
    if (entry.tmdbId > 0) {
      try {
        final response = await http
            .get(
              Uri.https('api.themoviedb.org', '/3/$kind/${entry.tmdbId}', {
                'api_key': tmdbApiKey,
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          found = json.decode(response.body) as Map<String, dynamic>;
        }
      } catch (_) {}
    }
    found ??= await _calendarTmdbSearch(kind, entry);
    if (found == null) return null;
    return MediaItem.fromTmdbJson(found);
  }

  Future<String?> _entryPoster() async {
    if (entry.tmdbId > 0) {
      final kind = entry.isShow ? 'tv' : 'movie';
      try {
        final response = await http
            .get(
              Uri.https('api.themoviedb.org', '/3/$kind/${entry.tmdbId}', {
                'api_key': tmdbApiKey,
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (response.statusCode == 200) {
          final decoded = json.decode(response.body);
          final path = decoded['poster_path']?.toString();
          if (path != null && path.isNotEmpty) {
            return 'https://image.tmdb.org/t/p/w185$path';
          }
        }
      } catch (_) {}
    }
    return null;
  }
}

Future<Map<String, dynamic>?> _calendarTmdbSearch(
  String kind,
  CalendarEntry entry,
) async {
  try {
    final response = await http
        .get(
          Uri.https('api.themoviedb.org', '/3/search/$kind', {
            'api_key': tmdbApiKey,
            'query': entry.title,
            if (entry.year != null) 'year': '${entry.year}',
          }),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return null;
    final decoded = json.decode(response.body);
    final results = decoded['results'];
    if (results is List && results.isNotEmpty && results.first is Map) {
      return Map<String, dynamic>.from(results.first as Map);
    }
  } catch (_) {}
  return null;
}
