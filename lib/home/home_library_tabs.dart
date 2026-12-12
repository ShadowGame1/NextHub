part of 'home.dart';

// Library tabs: Stremio items, tab bar, filters load/save, sorting.
extension _HomeLibraryTabs on _NextHubHomeState {
  Future<void> _loadStremioLibraryItems() async {
    if (_stremioLibraryLoading) return;
    _stremioLibraryLoading = true;
    try {
      final items = await StremioAccountService.instance.libraryIfChanged();
      final uniqueSourceItems = <String, StremioLibraryItem>{};
      for (final item in items) {
        if (item.removed && !item.temp) continue;
        final sourceKey = '${item.type.toLowerCase()}:${item.id.toLowerCase()}';
        final previous = uniqueSourceItems[sourceKey];
        if (previous == null) {
          uniqueSourceItems[sourceKey] = item;
        } else if ((_stremioImageUrl(previous.poster).isEmpty &&
                _stremioImageUrl(item.poster).isNotEmpty) ||
            (_stremioImageUrl(previous.background).isEmpty &&
                _stremioImageUrl(item.background).isNotEmpty)) {
          uniqueSourceItems[sourceKey] = StremioLibraryItem(
            id: item.id,
            type: item.type,
            name: item.name.isNotEmpty ? item.name : previous.name,
            poster: _stremioImageUrl(item.poster).isNotEmpty
                ? item.poster
                : previous.poster,
            background: _stremioImageUrl(item.background).isNotEmpty
                ? item.background
                : previous.background,
            posterShape: item.posterShape ?? previous.posterShape,
            removed: item.removed,
            temp: item.temp,
            ctime: item.ctime,
            mtime: item.mtime,
            timeOffset: item.timeOffset,
            duration: item.duration,
            timeWatched: item.timeWatched,
            overallTimeWatched: item.overallTimeWatched,
            timesWatched: item.timesWatched,
            flaggedWatched: item.flaggedWatched,
            videoId: item.videoId ?? previous.videoId,
            watched: item.watched ?? previous.watched,
            lastWatched: item.lastWatched ?? previous.lastWatched,
            behaviorHints: item.behaviorHints,
          );
        }
      }

      final out = <MediaItem>[];
      final positions = <String, int>{};
      final sources = uniqueSourceItems.values.toList(growable: false);
      for (var start = 0; start < sources.length; start += 6) {
        final batch = sources.skip(start).take(6);
        final resolved = await Future.wait(
          batch.map(_resolveStremioLibraryItem),
        );
        for (final item in resolved) {
          final key = _stremioCanonicalKey(item.source, item.media);
          final existingIndex = positions[key];
          if (existingIndex == null) {
            positions[key] = out.length;
            out.add(item.media);
            continue;
          }
          final previous = out[existingIndex];
          out[existingIndex] = MediaItem(
            id: previous.id > 0 ? previous.id : item.media.id,
            title: previous.title.isNotEmpty
                ? previous.title
                : item.media.title,
            originalTitle: previous.originalTitle.isNotEmpty
                ? previous.originalTitle
                : item.media.originalTitle,
            meta: previous.meta,
            poster: previous.poster.isNotEmpty
                ? previous.poster
                : item.media.poster,
            backdrop: previous.backdrop.isNotEmpty
                ? previous.backdrop
                : item.media.backdrop,
            isSeries: previous.isSeries,
            overview: previous.overview.isNotEmpty
                ? previous.overview
                : item.media.overview,
            rating: previous.rating.isNotEmpty
                ? previous.rating
                : item.media.rating,
            releaseDate: previous.releaseDate.isNotEmpty
                ? previous.releaseDate
                : item.media.releaseDate,
            voteAverage: previous.voteAverage > 0
                ? previous.voteAverage
                : item.media.voteAverage,
          );
        }
      }
      if (mounted) setState(() => _stremioLibraryItemsCache = out);
    } catch (_) {
      if (mounted)
        setState(() => _stremioLibraryItemsCache = const <MediaItem>[]);
    }
    _stremioLibraryLoading = false;
  }

  Future<({StremioLibraryItem source, MediaItem media})>
  _resolveStremioLibraryItem(StremioLibraryItem source) async {
    final isSeries = stremioIsSeriesType(source.type);
    final sourceId = source.id.trim();
    int? tmdbId;
    if (sourceId.startsWith('tt')) {
      tmdbId = await StremioBridges.tmdbIdForImdb(sourceId);
    } else {
      final match = RegExp(r'^tmdb:(?:movie|tv):(\d+)$').firstMatch(sourceId);
      tmdbId = match == null ? null : int.tryParse(match.group(1)!);
    }

    final seed = MediaItem(
      id: tmdbId ?? 0,
      title: source.name.trim(),
      meta: isSeries ? 'SERIES' : 'MOVIE',
      poster: _stremioImageUrl(source.poster),
      backdrop: _stremioImageUrl(source.background),
      isSeries: isSeries,
    );
    if ((tmdbId == null || tmdbId <= 0) &&
        (seed.poster.isEmpty || seed.backdrop.isEmpty)) {
      tmdbId = (await TmdbIdentity.forItem(seed, imdbHint: sourceId))?.tmdbId;
    }

    final official = tmdbId != null && tmdbId > 0
        ? await TmdbEnglishCache.instance.fetch(tmdbId, isSeries: isSeries)
        : null;
    var poster = official?.poster.isNotEmpty == true
        ? official!.poster
        : seed.poster;
    var backdrop = official?.backdrop.isNotEmpty == true
        ? official!.backdrop
        : seed.backdrop;
    if (poster.isEmpty) poster = backdrop;
    if (backdrop.isEmpty) backdrop = poster;

    return (
      source: source,
      media: MediaItem(
        id: tmdbId ?? 0,
        title: official?.title.isNotEmpty == true
            ? official!.title
            : seed.title,
        meta: seed.meta,
        poster: poster,
        backdrop: highestQualityTmdbBackdrop(backdrop),
        isSeries: isSeries,
      ),
    );
  }

  String _stremioImageUrl(String? value) {
    final url = value?.trim() ?? '';
    if (url.isEmpty) return '';
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty) {
      return '';
    }
    return url;
  }

  String _stremioCanonicalKey(StremioLibraryItem source, MediaItem media) {
    final type = media.isSeries ? 'tv' : 'movie';
    if (media.id > 0) return '$type:tmdb:${media.id}';
    final title = source.name
        .toLowerCase()
        .replaceAll(RegExp(r'\b(19|20)\d{2}\b'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    final year = RegExp(r'\b(?:19|20)\d{2}\b')
        .firstMatch(source.name)
        ?.group(0);
    if (title.isEmpty) return '$type:id:${source.id.toLowerCase()}';
    return '$type:title:$title:${year ?? ''}';
  }

  List<MediaItem> _libraryWatchlistItems() {
    if (TraktService.instance.isAuthenticated) {
      return _traktRails?.watchlist ?? const <MediaItem>[];
    }
    return MyBoxManager().savedItems;
  }

  List<MediaItem> _libraryHistoryItems() {
    final items = <MediaItem>[];
    final seen = <String>{};
    final sortedEntries = WatchProgressManager().entries.value.toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    for (final entry in sortedEntries) {
      final item = entry.item;
      final key = item.id > 0 ? 'id:${item.id}' : 't:${item.title}';
      if (!seen.add(key)) continue;
      items.add(item);
    }
    return items;
  }

  // Harbor TabBtn row: icon + label, active = ink text with a rounded
  // underline, the whole bar sitting on a bottom edge line.
  Widget _buildLibraryTabBar(bool isTablet) {
    final tabs = <(String, String, String)>[
      ('library', 'Library', HarborIcons.local_library_rounded),
      ('watchlist', 'Watchlist', HarborIcons.bookmark_rounded),
      ('history', 'History', HarborIcons.schedule_rounded),
      ('local', 'Local', 'hard-drive'),
      ('stremio', 'Stremio', HarborIcons.link_rounded),
      ('media-servers', 'Media Servers', HarborIcons.dns_rounded),
      ('downloads', 'Downloads', HarborIcons.download_rounded),
      ('lists', 'My Lists', HarborIcons.format_list_bulleted_rounded),
      ('favorites', 'Favorites', HarborIcons.star_rounded),
    ];
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: Colors.white.withValues(alpha: .08)),
        ),
      ),
      child: SizedBox(
        height: 42,
        child: ListView.separated(
          controller: _libraryTabBarController,
          key: const PageStorageKey('libraryTabBar'),
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: tabs.length,
          separatorBuilder: (_, _) => const SizedBox(width: 2),
          itemBuilder: (context, index) {
            final (key, label, icon) = tabs[index];
            final active = _libraryTab == key;
            final tabIndex = index;
            return KeyedSubtree(
              key: _libraryTabKeys[tabIndex],
              child: BouncyButton(
                scaleFactor: 1,
                onTap: () {
                  if (_libraryTab == key) return;
                  unawaited(_loadLibraryFilters(key));
                  setState(() {
                    _libraryTab = key;
                    _libraryType = 'all';
                    if (key == 'lists' &&
                        TraktService.instance.isAuthenticated &&
                        _libraryTraktLists.isEmpty) {
                      unawaited(_loadLibraryTraktLists());
                    }
                  });
                  // Harbor: the chosen tab slides into view — the tab bar
                  // itself only, never the page behind it.
                  _scrollLibraryTabIntoView(tabIndex);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          HarborIcon(
                            icon,
                            size: 14,
                            color: active
                                ? Colors.white
                                : Colors.white.withValues(alpha: .55),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: active
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: .55),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Container(
                        height: 2,
                        width: (label.length * 7.5) + 24,
                        decoration: BoxDecoration(
                          color: active ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _libraryTabContent() {
    switch (_libraryTab) {
      case 'library':
        return _libraryPosterSlivers(
          _libraryMergedItems(),
          showAiringRail: true,
        );
      case 'watchlist':
        return _libraryPosterSlivers(_libraryWatchlistItems());
      case 'history':
        return _libraryPosterSlivers(_libraryHistoryItems());
      case 'favorites':
        return _libraryPosterSlivers(FavoritesManager().savedItems);
      case 'stremio':
        if (_stremioLibraryItemsCache == null) {
          unawaited(_loadStremioLibraryItems());
        }
        final stremioItems = _stremioLibraryItemsCache ?? const <MediaItem>[];
        if (stremioItems.isEmpty && _stremioLibraryLoading) {
          return [
            const SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            ),
          ];
        }
        if (stremioItems.isEmpty) {
          return [
            SliverToBoxAdapter(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    StremioAccountService.instance.isSignedIn
                        ? 'Your Stremio library is empty.'
                        : 'Sign in to a Stremio account in Settings to sync its library here.',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                ),
              ),
            ),
          ];
        }
        return _libraryPosterSlivers(stremioItems);
      case 'lists':
        return _libraryListsSlivers();
      case 'local':
        return _libraryLocalSlivers();
      case 'media-servers':
        return _libraryMediaServersSlivers();
      case 'downloads':
        return _libraryDownloadsSlivers();
      default:
        return [const SliverToBoxAdapter(child: SizedBox.shrink())];
    }
  }

  Future<void> _loadLibraryFilters([String? sectionOverride]) async {
    final section = sectionOverride ?? _libraryFiltersSection;
    if (_libraryFiltersLoadedFor == section) return;
    _libraryFiltersLoadedFor = section;
    final preferences = await SharedPreferences.getInstance();
    String sortKey = 'added';
    String sortDir = 'desc';
    final genres = <String>{};
    try {
      final raw = preferences.getString('harbor.library.filters.$section');
      if (raw != null) {
        final value = jsonDecode(raw);
        if (value is Map) {
          sortKey = value['sort'] is String ? value['sort'] as String : sortKey;
          sortDir = value['sortDir'] is String
              ? value['sortDir'] as String
              : sortDir;
          if (value['genres'] is List) {
            genres.addAll((value['genres'] as List).whereType<String>());
          }
        }
      }
    } catch (_) {}
    if (mounted) {
      setState(() {
        _librarySortKey = sortKey;
        _librarySortDir = sortDir;
        _libraryGenres = genres;
        _libraryGenreOptionsKey = '';
      });
    }
    unawaited(_prefetchLibraryMeta());
  }

  /// Harbor's library toolbar genre options come from TMDB-enriched meta;
  /// prefetch the enrichment for the visible items.
  Future<void> _prefetchLibraryMeta() async {
    final items = _currentLibraryItemsForMeta();
    if (items.isEmpty) return;
    TmdbMetaCache().version.addListener(_onLibraryMetaChanged);
    await TmdbMetaCache().prefetch(items);
  }

  /// The TMDB ids of the current tab's items (deduped).
  List<int> _currentLibraryItemsForMeta() {
    final ids = <int>{};
    void add(int? id) {
      if (id != null && id > 0) ids.add(id);
    }

    if (_libraryTab == 'media-servers') {
      for (final item in _libraryServerItems.take(120)) {
        add(item.identity.tmdbId);
      }
    } else {
      for (final item in _libraryMergedItems().take(120)) {
        add(item.id > 0 ? item.id : null);
      }
    }
    return ids.toList(growable: false);
  }

  void _onLibraryMetaChanged() {
    if (mounted) setState(() {});
  }

  /// Genre options for the toolbar: Harbor shows the genres present in the
  /// library, most common first, and hides the menu entirely when empty.
  List<(String, int)> get _libraryGenreOptions {
    final counts = <String, int>{};
    void tally(Iterable<String> genres) {
      for (final genre in genres) {
        counts[genre] = (counts[genre] ?? 0) + 1;
      }
    }

    if (_libraryTab == 'media-servers') {
      for (final item in _libraryServerItems) {
        final meta = item.identity.tmdbId == null
            ? null
            : TmdbMetaCache().get(item.identity.tmdbId!);
        if (meta != null) tally(meta.genres);
      }
    } else {
      for (final item in _libraryMergedItems()) {
        final meta = item.id > 0 ? TmdbMetaCache().get(item.id) : null;
        if (meta != null) tally(meta.genres);
      }
    }
    final options = counts.entries
        .map((entry) => (entry.key, entry.value))
        .toList(growable: false);
    options.sort((a, b) => b.$2.compareTo(a.$2));
    return options;
  }

  void _toggleLibraryGenre(String genre) {
    setState(() {
      final next = Set<String>.of(_libraryGenres);
      if (!next.remove(genre)) next.add(genre);
      _libraryGenres = next;
    });
    unawaited(_saveLibraryFilters());
  }

  void _clearLibraryGenres() {
    setState(() => _libraryGenres = {});
    unawaited(_saveLibraryFilters());
  }

  Future<void> _saveLibraryFilters() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'harbor.library.filters.${_libraryFiltersSection}',
      jsonEncode({
        'sort': _librarySortKey,
        'sortDir': _librarySortDir,
        'genres': _libraryGenres.toList(growable: false),
      }),
    );
  }

  /// Harbor's sortGroups semantics: nulls always sink to the bottom,
  /// titles compare case-insensitively, and 'added' keeps the list's own
  /// arrival order (descending) or reverses it (ascending).
  List<MediaItem> _applyLibrarySort(List<MediaItem> items) {
    if (_librarySortKey == 'added' && _librarySortDir == 'desc') return items;
    int? yearOf(MediaItem item) {
      final raw = item.releaseDate.isNotEmpty
          ? item.releaseDate
          : RegExp(r'(19|20)\d{2}').firstMatch(item.meta)?.group(0) ?? '';
      final year = int.tryParse(raw.isEmpty ? '' : raw.split('-').first);
      return year == null || year == 0 ? null : year;
    }

    int mul = _librarySortDir == 'asc' ? 1 : -1;
    final decorated = [for (var i = 0; i < items.length; i++) (i, items[i])];
    decorated.sort((a, b) {
      if (_librarySortKey == 'title') {
        return mul *
            a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase());
      }
      if (_librarySortKey == 'added') return mul * (a.$1 - b.$1);
      final av = _librarySortKey == 'year'
          ? yearOf(a.$2)
          : _librarySortKey == 'runtime'
          ? a.$2.id > 0
                ? TmdbMetaCache().get(a.$2.id)?.runtime
                : null
          : a.$2.voteAverage > 0
          ? a.$2.voteAverage
          : null;
      final bv = _librarySortKey == 'year'
          ? yearOf(b.$2)
          : _librarySortKey == 'runtime'
          ? b.$2.id > 0
                ? TmdbMetaCache().get(b.$2.id)?.runtime
                : null
          : b.$2.voteAverage > 0
          ? b.$2.voteAverage
          : null;
      if (av == null && bv == null) return 0;
      if (av == null) return 1;
      if (bv == null) return -1;
      return mul * av.compareTo(bv);
    });
    return [for (final (_, item) in decorated) item];
  }

  /// The media-servers variant over EmbyIndexItem (added = index order).
  List<EmbyIndexItem> _applyServerSort(List<EmbyIndexItem> items) {
    if (_librarySortKey == 'added' && _librarySortDir == 'desc') return items;
    int mul = _librarySortDir == 'asc' ? 1 : -1;
    final decorated = [for (var i = 0; i < items.length; i++) (i, items[i])];
    decorated.sort((a, b) {
      if (_librarySortKey == 'title') {
        return mul *
            a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase());
      }
      if (_librarySortKey == 'added') return mul * (a.$1 - b.$1);
      final av = _librarySortKey == 'year' ? a.$2.year : null;
      final bv = _librarySortKey == 'year' ? b.$2.year : null;
      if (av == null && bv == null) return 0;
      if (av == null) return 1;
      if (bv == null) return -1;
      return mul * av.compareTo(bv);
    });
    return [for (final (_, item) in decorated) item];
  }
}
