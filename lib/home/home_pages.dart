part of 'home.dart';

// Movies/Series/Library page builders (tablet and phone).
extension _HomePages on _NextHubHomeState {
  Widget _buildMoviesPage() {
    return _buildTabletMoviesPage();
  }

  Widget _buildSeriesPage() {
    return _buildTabletSeriesPage();
  }

  // Movies tab: the same descriptor/customization system as Home, with its
  // own store (rows: hero, streaming, top10, trending, theaters, popular,
  // collections, then one row per genre).
  List<(String, String, Widget)> _moviesSections({
    bool allKeys = false,
    bool includeHero = true,
  }) {
    final displayMovies = applySorting(popularMoviesList, currentSort);
    final trendingMovies = trendingList
        .where((item) => !item.isSeries)
        .toList(growable: false);
    final allMovieHeroItems = _uniqueItems([
      ...trendingMovies,
      ...displayMovies,
    ]);
    final topMovies = allMovieHeroItems.take(10).toList(growable: false);
    final heroItems = allMovieHeroItems.take(6).toList(growable: false);

    final sections = <(String, String, Widget)>[
      // Big Picture builds its own spotlight hero on top of the page.
      if (includeHero)
        (
          'movies_hero',
          'Featured tonight',
          _buildTabletHeroCarousel(items: heroItems, eyebrow: 'Featured tonight'),
        ),
      (
        'movies_streaming',
        'Your Streaming',
        _buildTabletRowSection(
          title: 'Your Streaming',
          action: 'BROWSE',
          onAction: _openAllPlatformsPage,
          child: _buildPlatformsBar(),
        ),
      ),
      (
        'movies_top10',
        'Top 10 Movies Today',
        _buildTabletRowSection(
          title: 'Top 10 Movies Today',
          action: 'SEE ALL',
          onAction: () => _openCollectionPage(
            'Top 10 Movies Today',
            topMovies,
            ranked: true,
          ),
          child: _buildTabletPosterRail(topMovies, ranked: true),
        ),
      ),
      (
        'movies_trending',
        'Trending Movies',
        _buildTabletRowSection(
          title: 'Trending Movies',
          action: 'SEE ALL',
          onAction: () =>
              _openCollectionPage('Trending Movies', trendingMovies),
          child: _buildTabletPosterRail(trendingMovies),
        ),
      ),
      (
        'movies_in_theaters',
        'In Theaters Now',
        _buildDynamicCatalogSection(
          title: 'In Theaters Now',
          future: HarborStyleCatalog.nowPlayingMovies(),
          badge: 'IN CINEMA',
          fetchPage: (page) => HarborStyleCatalog.nowPlayingMovies(page: page),
        ),
      ),
      (
        'movies_popular',
        'Popular Movies',
        _buildTabletRowSection(
          title: 'Popular Movies',
          action: 'SEE ALL',
          onAction: () => _openCollectionPage('Popular Movies', displayMovies),
          child: _buildTabletPosterRail(displayMovies),
        ),
      ),
      ('movies_collections', 'Collections', _buildCuratedCollectionsSection()),
    ];
    for (final genre in movieBrowseGenres) {
      sections.add((
        'movies_genre:${genre.id}',
        genre.label,
        _buildDynamicCatalogSection(
          title: genre.label,
          future: HarborStyleCatalog.genre(StreamingMediaKind.movies, genre),
          fetchPage: (page) => HarborStyleCatalog.genre(
            StreamingMediaKind.movies,
            genre,
            page: page,
          ),
        ),
      ));
    }
    if (allKeys) return sections;
    return applyRowCustomization(sections, moviesRowStore);
  }

  Widget _buildTabletMoviesPage() {
    final isTabletTv = isTvLayoutActive(context);
    final sections = _moviesSections();
    return ListView.builder(
      controller: _moviesPageScrollController,
      key: ValueKey(isTabletTv ? 'movies-tablet-tv' : 'movies-phone-harbor'),
      physics: const ClampingScrollPhysics(),
      padding: tabletTvOrOptimizedContentPadding(
        context,
        EdgeInsets.only(bottom: isTabletTv ? 200 : 120),
        wideBottom: 18,
        railReserve: true,
      ),
      itemCount: sections.length + _NextHubHomeState._serviceSectionCount,
      itemBuilder: (context, index) {
        if (index < sections.length) {
          return sections[index].$3;
        }
        return _buildStreamingServiceSection(
          index - sections.length,
          kind: StreamingMediaKind.movies,
        );
      },
    );
  }

  // Series tab: same descriptor/customization system with its own store.
  List<(String, String, Widget)> _seriesSections({
    bool allKeys = false,
    bool includeHero = true,
  }) {
    final displaySeries = applySorting(popularSeriesList, currentSort);
    final trendingSeries = trendingList
        .where((item) => item.isSeries)
        .toList(growable: false);
    List<MediaItem> heroItems = _uniqueItems([
      ...trendingSeries,
      ...displaySeries,
    ]).take(6).toList(growable: false);
    // Harbor buildShowHero: curated daily pool once loaded.
    if (_showHeroPool != null && _showHeroPool!.isNotEmpty) {
      heroItems = _showHeroPool!;
    } else if (!_showHeroPoolLoading) {
      _showHeroPoolLoading = true;
      unawaited(
        buildShowHero().then((pool) {
          if (!mounted) return;
          if (pool.isNotEmpty) setState(() => _showHeroPool = pool);
        }),
      );
    }
    final topSeries = _uniqueItems([...trendingSeries, ...displaySeries])
        .take(10)
        .toList(growable: false);
    final topPadding = MediaQuery.of(context).padding.top;
    final isTabletTv = isTvLayoutActive(context);

    final sections = <(String, String, Widget)>[
      // Big Picture builds its own spotlight hero on top of the page.
      if (includeHero)
        (
          'series_hero',
          'Shows hero',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  isTabletTv ? 42 : 16,
                  // Match the Home/Movies hero header offset (status bar + 42 on
                  // phone, + 59 on tablet/TV) so all three tabs align identically.
                  topPadding + (isTabletTv ? 59 : 42),
                  tabletTvOrOptimizedRowClipInset(context),
                  isTabletTv ? 15 : 12,
                ),
                child: _buildSeriesPageMast(isTabletTv),
              ),
              _buildSeriesHarborHero(heroItems),
            ],
          ),
        ),
      (
        'series_streaming',
        'Your Streaming',
        _buildTabletRowSection(
          title: 'Your Streaming',
          action: 'BROWSE',
          onAction: () =>
              _openAllPlatformsPage(initialKind: StreamingMediaKind.series),
          child: _buildPlatformsBar(initialKind: StreamingMediaKind.series),
        ),
      ),
      (
        'series_top10',
        'Top 10 Series Today',
        _buildTabletRowSection(
          title: 'Top 10 Series Today',
          action: 'SEE ALL',
          onAction: () => _openCollectionPage(
            'Top 10 Series Today',
            topSeries,
            ranked: true,
          ),
          child: _buildTabletPosterRail(
            topSeries,
            ranked: true,
            wideSeriesCards: true,
          ),
        ),
      ),
      (
        'series_trending',
        'Trending Series',
        _buildTabletRowSection(
          title: 'Trending Series',
          action: 'SEE ALL',
          onAction: () =>
              _openCollectionPage('Trending Series', trendingSeries),
          child: _buildTabletPosterRail(trendingSeries, wideSeriesCards: true),
        ),
      ),
      (
        'series_popular',
        'Popular Series',
        _buildTabletRowSection(
          title: 'Popular Series',
          action: 'SEE ALL',
          onAction: () => _openCollectionPage('Popular Series', displaySeries),
          child: _buildTabletPosterRail(displaySeries, wideSeriesCards: true),
        ),
      ),
      (
        'series_on_air',
        'On The Air',
        _buildDynamicCatalogSection(
          title: 'On The Air',
          future: HarborStyleCatalog.onTheAirSeries(),
          badge: 'ON AIR',
          wideSeriesCards: true,
          fetchPage: (page) => HarborStyleCatalog.onTheAirSeries(page: page),
        ),
      ),
    ];
    for (final genre in seriesBrowseGenres) {
      sections.add((
        'series_genre:${genre.id}',
        genre.label,
        _buildDynamicCatalogSection(
          title: genre.label,
          future: HarborStyleCatalog.genre(StreamingMediaKind.series, genre),
          wideSeriesCards: true,
          fetchPage: (page) => HarborStyleCatalog.genre(
            StreamingMediaKind.series,
            genre,
            page: page,
          ),
        ),
      ));
    }
    if (allKeys) return sections;
    return applyRowCustomization(sections, seriesRowStore);
  }

  Widget _buildTabletSeriesPage() {
    final isTabletTv = isTvLayoutActive(context);
    final sections = _seriesSections();
    return ListView.builder(
      controller: _seriesPageScrollController,
      key: ValueKey(isTabletTv ? 'series-tablet-tv' : 'series-phone-harbor'),
      physics: const ClampingScrollPhysics(),
      padding: tabletTvOrOptimizedContentPadding(
        context,
        EdgeInsets.only(bottom: isTabletTv ? 200 : 120),
        wideBottom: 18,
        railReserve: true,
      ),
      itemCount: sections.length + _NextHubHomeState._serviceSectionCount,
      itemBuilder: (context, index) {
        if (index < sections.length) {
          return sections[index].$3;
        }
        return _buildStreamingServiceSection(
          index - sections.length,
          kind: StreamingMediaKind.series,
        );
      },
    );
  }

  Widget _buildLibraryPage() {
    unawaited(_ensureLibraryLoaded());
    final isTablet = isTvLayoutActive(context);
    // A CustomScrollView like home's: the tab content's grids are true
    // lazy slivers now — the old shrinkWrap grids built every card at
    // once.
    final pagePad = tabletTvOrOptimizedContentPadding(
      context,
      // Tablet: the rail edge (84.5) minus the page's own 42.5 reserve.
      // Phone keeps the backup's 16.
      EdgeInsets.fromLTRB(
        16,
        90,
        tabletTvOrOptimizedRowClipInset(context),
        isTvLayoutActive(context) ? 200 : 130,
      ),
      wideBottom: 18,
      railReserve: false,
    );
    // The rail reserve wraps the whole scroll: the viewport — grids
    // included — ends at the rail's content edge.
    return Padding(
      padding: EdgeInsets.only(
        right: isTvLayoutActive(context) ? tabletTvRailContentEdge : 0,
      ),
      child: CustomScrollView(
        key: const ValueKey('library'),
        slivers: [
          SliverPadding(
            padding: pagePad.copyWith(bottom: 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLibraryHeader(isTablet),
                  const SizedBox(height: 18),
                  _buildLibraryHero(),
                  _buildLibraryTabBar(isTablet),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          ..._libraryTabContent(),
          // The nav bar's reserve: the content ends above it on every tab.
          SliverToBoxAdapter(child: SizedBox(height: pagePad.bottom)),
        ],
      ),
    );
  }

  // Harbor Header: eyebrow + display headline + explainer, with the Featured
  // toggle on the right.
  Widget _buildLibraryHeader(bool isTablet) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'MY LIBRARY',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .45),
                  fontSize: 11,
                  letterSpacing: 2.8,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Your collection.',
                style: TextStyle(
                  fontSize: isTablet ? 40 : 32,
                  height: 1.05,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -.8,
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Text(
                  "Library is everything from Stremio, Trakt, and this device. "
                  "Watchlist is only titles you haven't watched yet. History is "
                  "what you've watched. Local is files on your computer.",
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .62),
                    fontSize: 13.5,
                    height: 1.45,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        BouncyButton(
          onTap: _toggleLibraryHero,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HarborIcon(
                _libraryHeroEnabled
                    ? HarborIcons.visibility_rounded
                    : HarborIcons.visibility_off_rounded,
                size: 15,
                color: _libraryHeroEnabled
                    ? Colors.white
                    : Colors.white.withValues(alpha: .55),
              ),
              const SizedBox(width: 6),
              Text(
                'Featured',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: _libraryHeroEnabled
                      ? Colors.white
                      : Colors.white.withValues(alpha: .55),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Harbor LibraryHero: a featured carousel drawn from the open tab's items,
  // hidden below two slides.
  Widget _buildLibraryHero() {
    if (!_libraryHeroEnabled) return const SizedBox.shrink();
    // Per-tab hero slides (user preference): the page's vertical scroll is
    // pinned on every tab switch, so the hero's collapse/expand no longer
    // moves the page.
    final items = switch (_libraryTab) {
      'watchlist' => _libraryWatchlistItems(),
      'history' => _libraryHistoryItems(),
      'favorites' => FavoritesManager().savedItems,
      'lists' => const <MediaItem>[],
      _ => _libraryMergedItems(),
    };
    final slides = _uniqueItems(items).take(6).toList(growable: false);
    if (slides.length < 2) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: _buildSeriesHarborHero(slides),
    );
  }
}
