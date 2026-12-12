part of 'home.dart';

// Home page section building (Harbor sections + collections row).
extension _HomeSections on _NextHubHomeState {
  Widget _buildHomePage() {
    final double topPadding = MediaQuery.of(context).padding.top;
    if (isLoadingHome) {
      return Center(child: CircularProgressIndicator(color: cyanColor));
    }

    final showUpdateCard = AppUpdateService.instance.shouldShowHomeCard;
    return ListView.builder(
      controller: _scrollController,
      key: ValueKey(
        isTvLayoutActive(context) ? 'home-tablet-tv' : 'home-phone-harbor',
      ),
      physics: const ClampingScrollPhysics(),
      padding: tabletTvOrOptimizedContentPadding(
        context,
        EdgeInsets.only(bottom: isTvLayoutActive(context) ? 200 : 120),
        wideBottom: 18,
        railReserve: true,
      ),
      itemCount: _homeSectionCount() + (showUpdateCard ? 1 : 0),
      itemBuilder: (context, index) {
        if (showUpdateCard && index == 0) return const AppUpdateHomeCard();
        final sectionIndex = showUpdateCard ? index - 1 : index;
        return _buildTabletHomeSection(sectionIndex, topPadding: topPadding);
      },
    );
  }

  int _homeSectionCount() =>
      _homeSections(allKeys: true).length +
      _NextHubHomeState._serviceSectionCount;

  /// One home section: its stable key, its display title, and its widget.
  /// The customization (order / hidden / renamed) is applied over these.
  List<(String, String, Widget)> _homeSections({
    bool allKeys = false,
    bool includeHero = true,
  }) {
    final topMovies = _uniqueItems([
      ...trendingList.where((item) => !item.isSeries),
      ...popularMoviesList,
    ]).take(10).toList(growable: false);

    final sections = <(String, String, Widget)>[
      // Big Picture builds its own spotlight hero on top of the page.
      if (includeHero)
        (
          'hero',
          '',
          _buildTabletHeroCarousel(
            items: featuredList,
            eyebrow: 'Featured for you',
          ),
        ),
      (
        'cw',
        'Jump back in',
        _buildTabletRowSection(
          title: 'Jump back in',
          action: 'YOUR LIBRARY',
          onAction: _openContinueWatchingPage,
          child: _buildContinueWatching(),
        ),
      ),
      (
        'streaming',
        'Your Streaming',
        _buildTabletRowSection(
          title: 'Your Streaming',
          action: 'BROWSE',
          onAction: _openAllPlatformsPage,
          child: _buildPlatformsBar(),
        ),
      ),
      (
        'top10',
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
      ('collections', 'Collections', _buildCuratedCollectionsSection()),
    ];

    // Harbor's Trakt rails sit before the TMDB rows.
    final rails = _traktRails;
    if (rails != null) {
      if (rails.watchlist.length >= 4) {
        sections.add((
          'trakt_watchlist',
          'Your Trakt Watchlist',
          _buildTabletRowSection(
            title: 'Your Trakt Watchlist',
            action: 'SEE ALL',
            onAction: _openContinueWatchingPage,
            child: _buildTabletPosterRail(rails.watchlist),
          ),
        ));
      }
      if (rails.upcoming.length >= 4) {
        sections.add((
          'trakt_upcoming',
          'Up Next on Trakt',
          _buildTabletRowSection(
            title: 'Up Next on Trakt',
            action: 'EXPLORE',
            onAction: () => _selectTab(2),
            child: _buildTabletPosterRail(
              rails.upcoming,
              wideSeriesCards: true,
            ),
          ),
        ));
      }
      if (rails.recsMovies.length >= 4) {
        sections.add((
          'trakt_recs_movies',
          'Trakt Recommends: Movies',
          _buildTabletRowSection(
            title: 'Trakt Recommends: Movies',
            action: 'EXPLORE',
            onAction: () => _selectTab(1),
            child: _buildTabletPosterRail(rails.recsMovies),
          ),
        ));
      }
      if (rails.recsShows.length >= 4) {
        sections.add((
          'trakt_recs_shows',
          'Trakt Recommends: Series',
          _buildTabletRowSection(
            title: 'Trakt Recommends: Series',
            action: 'EXPLORE',
            onAction: () => _selectTab(2),
            child: _buildTabletPosterRail(
              rails.recsShows,
              wideSeriesCards: true,
            ),
          ),
        ));
      }
    }

    sections.addAll([
      (
        'in_theaters',
        'In Theaters Now',
        _buildDynamicCatalogSection(
          title: 'In Theaters Now',
          future: HarborStyleCatalog.nowPlayingMovies(),
          badge: 'IN CINEMA',
          fetchPage: (page) => HarborStyleCatalog.nowPlayingMovies(page: page),
        ),
      ),
      (
        'trending',
        'Trending Now',
        _buildTabletRowSection(
          title: 'Trending Now',
          action: 'EXPLORE',
          onAction: () => _openCollectionPage('Trending Now', trendingList),
          child: _buildTabletPosterRail(trendingList),
        ),
      ),
      (
        'popular_movies',
        'Popular Movies',
        _buildTabletRowSection(
          title: 'Popular Movies',
          action: 'SEE ALL',
          onAction: () => _selectTab(1),
          child: _buildTabletPosterRail(popularMoviesList),
        ),
      ),
      (
        'popular_series',
        'Popular TV Series',
        _buildTabletRowSection(
          title: 'Popular TV Series',
          action: 'EXPLORE',
          onAction: () => _selectTab(2),
          child: _buildTabletPosterRail(
            popularSeriesList,
            wideSeriesCards: true,
          ),
        ),
      ),
    ]);

    // Every installed add-on's catalogs become rows (Harbor mergeRows).
    final specs = _addonRowSpecs;
    if (specs != null) {
      for (final spec in specs) {
        sections.add((
          spec.key,
          spec.title,
          _buildDynamicCatalogSection(
            title: spec.title,
            future: HarborAddonRows.instance.fetchPage(spec),
            fetchPage: (page) => page <= 1
                ? HarborAddonRows.instance.fetchPage(spec)
                : Future.value(const []),
          ),
        ));
      }
    }

    sections.add((
      'discover',
      'Discover',
      Padding(
        padding: EdgeInsets.fromLTRB(
          tvRailInset(context, isTvLayoutActive(context)),
          18,
          tabletTvOrOptimizedRowClipInset(context),
          12,
        ),
        child: _buildDiscoverCard(),
      ),
    ));

    if (allKeys) return sections;
    return applyRowCustomization(sections, homeRowStore);
  }

  Widget _buildTabletHomeSection(int index, {required double topPadding}) {
    final sections = _homeSections();
    if (index < sections.length) {
      return sections[index].$3;
    }
    final serviceIndex = index - sections.length;
    return _buildStreamingServiceSection(
      serviceIndex,
      kind: StreamingMediaKind.movies,
      mixedMedia: true,
    );
  }

  Widget _buildDynamicCatalogSection({
    required String title,
    required Future<List<MediaItem>> future,
    String? badge,
    MediaPageFetcher? fetchPage,
    bool wideSeriesCards = false,
    double? inset,
  }) {
    final isTabletTv = isTvLayoutActive(context);
    final posterWidth =
        (isTabletTv
            ? (MediaQuery.sizeOf(context).width * .137)
                  .clamp(154.0, 190.0)
                  .toDouble()
            : (MediaQuery.sizeOf(context).width * .31)
                  .clamp(108.0, 132.0)
                  .toDouble()) *
        mediaDisplayPreferencesNotifier.value.size;
    return FutureBuilder<List<MediaItem>>(
      future: future,
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <MediaItem>[];
        final useWideSeriesCards =
            wideSeriesCards &&
            mediaDisplayPreferencesNotifier.value.cardStyle ==
                PosterCardStyle.tv;
        final stableRowHeight =
            posterWidth / (useWideSeriesCards ? 16 / 9 : 2 / 3) + 56;
        return _buildTabletRowSection(
          title: title,
          action: 'SEE ALL',
          inset: inset,
          onAction: items.isEmpty
              ? () {}
              : () => _openCollectionPage(title, items, fetchPage: fetchPage),
          child: snapshot.connectionState == ConnectionState.waiting
              ? SizedBox(
                  height: stableRowHeight,
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        color: cyanColor,
                        strokeWidth: 2,
                      ),
                    ),
                  ),
                )
              : items.isEmpty
              ? SizedBox(
                  height: stableRowHeight,
                  child: Center(
                    child: Text(
                      'No titles available right now',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .38),
                        fontSize: 10 * tabletTvOrOptimizedMediaScale(context),
                      ),
                    ),
                  ),
                )
              : _buildTabletPosterRail(
                  items,
                  badge: badge,
                  wideSeriesCards: wideSeriesCards,
                  inset: inset,
                ),
        );
      },
    );
  }

  // Harbor collections-row: the first 30 entries of the collections catalog
  // as landscape CollectionCards, with a view-all browse page.
  Widget _buildCuratedCollectionsSection({double? inset}) {
    final isTabletTv = isTvLayoutActive(context);
    final entries = harborCollectionsCatalog.take(30).toList(growable: false);
    return _buildTabletRowSection(
      title: 'Collections',
      action: 'BROWSE',
      inset: inset,
      onAction: () => _openCollectionsBrowsePage(),
      child: SizedBox(
        height: isTabletTv ? 160 : 140,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const ClampingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            inset ?? tvRailInset(context, isTabletTv),
            0,
            tabletTvOrOptimizedRowClipInset(context),
            0,
          ),
          itemCount: entries.length,
          separatorBuilder: (_, __) => SizedBox(width: isTabletTv ? 16 : 11),
          itemBuilder: (context, index) => _collectionCatalogCard(
            entries[index],
            width: isTabletTv ? 300 : 250,
          ),
        ),
      ),
    );
  }

  Widget _collectionCatalogCard(
    CatalogCollection entry, {
    required double width,
  }) {
    return BouncyButton(
      scaleFactor: .975,
      pressDuration: const Duration(milliseconds: 170),
      pressCurve: Curves.easeOutCubic,
      onTap: () async {
        final meta = await HarborCollectionsData.instance.meta(entry);
        if (meta == null || !mounted) return;
        final parts = await HarborCollectionsData.instance.parts(meta.id);
        if (!mounted || parts.isEmpty) return;
        _openCollectionPage(meta.name, parts);
      },
      // Harbor collection-card right-click: one action, open the collection.
      onLongPress: () async {
        final action = await showHeldContextMenu<Object>(
          context,
          items: [
            const SpringMenuItem(
              'open',
              'Open collection',
              HarborIcons.folder_open_rounded,
            ),
          ],
        );
        if (action == null || !mounted) return;
        final meta = await HarborCollectionsData.instance.meta(entry);
        if (meta == null) return;
        final parts = await HarborCollectionsData.instance.parts(meta.id);
        if (!mounted || parts.isEmpty) return;
        _openCollectionPage(meta.name, parts);
      },
      child: SizedBox(
        width: width,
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
                      memCacheWidth: width.round() * 2,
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

  // Harbor's collections view: every catalog entry as a CollectionCard grid.
  void _openCollectionsBrowsePage() {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 380),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, __, ___) => const _CollectionsBrowsePage(),
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  Widget _buildTabletHeroCarousel({
    required List<MediaItem> items,
    required String eyebrow,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: EdgeInsets.fromLTRB(
          isTvLayoutActive(context) ? 42 : 16,
          MediaQuery.of(context).padding.top +
              (isTvLayoutActive(context) ? 59 : 42),
          tabletTvOrOptimizedRowClipInset(context),
          0,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'YOUR NEXT BINGE',
              style: TextStyle(
                color: cyanColor,
                fontSize: 9,
                letterSpacing: 2.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              eyebrow == 'Featured tonight'
                  ? 'Movies worth staying up for.'
                  : 'Stories worth staying up for.',
              style: TextStyle(
                fontSize: 22,
                height: 1.1,
                fontWeight: FontWeight.w900,
                letterSpacing: -.5,
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _buildSeriesHarborHero(items),
    ],
  );

  Future<void> _precachePeekArtwork(List<MediaItem> items) async {
    for (final item in items) {
      final background = item.backdrop.isNotEmpty ? item.backdrop : item.poster;
      if (background.isEmpty || !_precachedPeekArt.add(background)) continue;
      try {
        await precacheImage(
          // Same 1280 decode width the hero widgets use, so the resized
          // memory cache entry is shared instead of decoded twice.
          ResizeImage(
            CachedNetworkImageProvider(background),
            width: 1280,
            allowUpscaling: false,
          ),
          context,
        );
      } catch (_) {
        // Unmounted mid-precache: nothing to do.
      }
    }
  }

  // Harbor useTmdbImdbId/logo + meta genres enrichment for hero slides.
  Future<void> _ensurePeekItemMeta(MediaItem item) async {
    if (item.id == 0 || !item.hasTmdbId || tmdbApiKey.isEmpty) return;
    // Home/Movies heroes mix movies and series: pick the TMDB kind per item.
    final kind = item.isSeries ? 'tv' : 'movie';
    if (!_peekGenres.containsKey(item.id)) {
      _peekGenres[item.id] = const [];
      try {
        final response = await http.get(
          Uri.https('api.themoviedb.org', '/3/$kind/${item.id}', {
            'api_key': tmdbApiKey,
          }),
        );
        if (response.statusCode == 200) {
          final genres =
              (json.decode(response.body)['genres'] as List? ?? const [])
                  .whereType<Map<String, dynamic>>()
                  .map((genre) => genre['name'].toString())
                  .toList();
          if (mounted) setState(() => _peekGenres[item.id] = genres);
        }
      } catch (_) {}
    }
    if (!_peekLogos.containsKey(item.id)) {
      _peekLogos[item.id] = '';
      try {
        final response = await http.get(
          Uri.https('api.themoviedb.org', '/3/$kind/${item.id}/images', {
            'api_key': tmdbApiKey,
            'include_image_language': 'en,null',
          }),
        );
        if (response.statusCode == 200) {
          // Flutter cannot decode SVG: keep PNG wordmarks only.
          final logos =
              (json.decode(response.body)['logos'] as List? ?? const [])
                  .whereType<Map<String, dynamic>>()
                  .where(
                    (logo) =>
                        (logo['file_path']?.toString() ?? '').endsWith('.png'),
                  )
                  .toList();
          final path = logos.isNotEmpty
              ? logos.first['file_path'].toString()
              : '';
          if (mounted) {
            setState(
              () => _peekLogos[item.id] = path.isEmpty
                  ? ''
                  : 'https://image.tmdb.org/t/p/w500$path',
            );
            // Harbor loads logos with the slide; precache so the wordmark
            // swaps in without a flash when the slide appears.
            if (path.isNotEmpty) {
              unawaited(
                precacheImage(
                  NetworkImage('https://image.tmdb.org/t/p/w500$path'),
                  context,
                ).catchError((_) => 0),
              );
            }
          }
        }
      } catch (_) {}
    }
    // Harbor useImdbRating: resolve the IMDb id (TMDB external_ids) then the
    // OMDb rating, exactly the fallback chain Harbor renders in the meta row.
    if (!_peekImdbRating.containsKey(item.id)) {
      _peekImdbRating[item.id] = '';
      try {
        final idsResponse = await http.get(
          Uri.https('api.themoviedb.org', '/3/$kind/${item.id}/external_ids', {
            'api_key': tmdbApiKey,
          }),
        );
        final imdbId = idsResponse.statusCode == 200
            ? (json.decode(idsResponse.body)['imdb_id']?.toString() ?? '')
            : '';
        final omdbKey = effectiveOmdbApiKey;
        if (imdbId.startsWith('tt') && omdbKey.isNotEmpty) {
          final omdbResponse = await http.get(
            Uri.https('www.omdbapi.com', '/', {'apikey': omdbKey, 'i': imdbId}),
          );
          if (omdbResponse.statusCode == 200) {
            final rating =
                json.decode(omdbResponse.body)['imdbRating']?.toString() ?? '';
            if (rating.isNotEmpty && rating != 'N/A' && mounted) {
              setState(() => _peekImdbRating[item.id] = rating);
            }
          }
        }
      } catch (_) {}
    }
  }

  /// Harbor ImdbIcon: yellow rounded plate with the black IMDb wordmark.
  Widget _harborImdbIcon() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFF5C518),
      borderRadius: BorderRadius.circular(2.5),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          offset: Offset(0, 1),
          blurRadius: 3,
        ),
      ],
    ),
    child: const Text(
      'IMDb',
      style: TextStyle(
        color: Colors.black,
        fontSize: 9.5,
        fontWeight: FontWeight.w900,
        letterSpacing: -.4,
        height: 1,
      ),
    ),
  );
}
