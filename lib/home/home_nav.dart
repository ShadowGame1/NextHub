part of 'home.dart';

// Navigation, remote keys, search fetching and data refresh.
extension _HomeNav on _NextHubHomeState {
  void _openSearchFromNav() {
    final navigator = nestedNavKey.currentState;
    if (_isSearchPageOpen || navigator == null) return;
    _isSearchPageOpen = true;
    navigator
        .push(createSmoothRoute(const SearchPage()))
        .whenComplete(() => _isSearchPageOpen = false);
  }

  KeyEventResult _handleRemoteNavigationKey({
    required bool wideNavigation,
    required bool playerOpen,
    required KeyEvent event,
  }) {
    if (playerOpen) return KeyEventResult.ignored;
    if (wideNavigation) {
      // OK/Enter short press activates; held ≥ 550ms opens the context menu
      // (the same one a touch long-press opens).
      if (event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.select ||
              event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
        TvFocusEngine.instance.onOkKey(event);
        return KeyEventResult.handled;
      }
      if (event is KeyUpEvent &&
          (event.logicalKey == LogicalKeyboardKey.select ||
              event.logicalKey == LogicalKeyboardKey.enter ||
              event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
        TvFocusEngine.instance.onOkKey(event);
        return KeyEventResult.handled;
      }
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final entersNavigation = wideNavigation
        ? event.logicalKey == LogicalKeyboardKey.arrowRight
        : event.logicalKey == LogicalKeyboardKey.arrowDown;
    if (!entersNavigation) return KeyEventResult.ignored;

    final primaryFocus = FocusManager.instance.primaryFocus;
    if (RemoteNavigationFocus.contains(primaryFocus)) {
      return KeyEventResult.ignored;
    }

    final direction = wideNavigation
        ? TraversalDirection.right
        : TraversalDirection.down;
    if (primaryFocus != null && primaryFocus.focusInDirection(direction)) {
      return KeyEventResult.handled;
    }
    return RemoteNavigationFocus.focusSelectedTab()
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  /// Harbor's exit confirm: Back on the home page asks instead of killing
  /// the app outright.
  Future<void> _confirmExit() async {
    final exit = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surfaceColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Exit NextHub?'),
        content: const Text('Your playback continues in the background.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    if (exit == true && mounted) SystemNavigator.pop();
  }

  void _selectTab(int index) {
    if (!mounted || index < 0 || index > 3) return;
    setState(() => selectedTab = index);
    nestedNavKey.currentState?.popUntil((route) => route.isFirst);
  }

  Future<List<MediaItem>> _fetchMultiPages(
    String urlPattern, {
    int pages = 3,
    bool isTv = false,
  }) async {
    if (urlPattern.contains('api.themoviedb.org') && tmdbApiKey.isEmpty) {
      return const <MediaItem>[];
    }
    List<MediaItem> items = [];
    try {
      final requests = List.generate(
        pages,
        (index) => http.get(Uri.parse('$urlPattern&page=${index + 1}')),
      );
      final responses = await Future.wait(requests);
      for (var res in responses) {
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final resList = (data['results'] as List)
              .where((e) => e['poster_path'] != null)
              .map((e) => MediaItem.fromTmdbJson(e, forceSeries: isTv))
              .toList();
          items.addAll(resList);
        }
      }
    } catch (_) {}
    return items;
  }

  /// Harbor's keyless startup path: Cinemeta supplies movie and series
  /// catalogs until the user adds an optional TMDB key in Settings.
  Future<List<MediaItem>> _fetchCinemetaCatalog({
    required bool isSeries,
    String? search,
  }) async {
    try {
      final response = await http
          .get(
            Uri.https(
              'v3-cinemeta.strem.io',
              '/catalog/${isSeries ? 'series' : 'movie'}/top.json',
              {
                'skip': '0',
                if (search != null && search.trim().isNotEmpty)
                  'search': search.trim(),
              },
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
              forceSeries: isSeries,
            ),
          )
          .where((item) => item.id > 0 && item.poster.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      return const <MediaItem>[];
    }
  }

  Future<List<MediaItem>> _fetchCompanyContent(
    int companyId, {
    int pages = 3,
  }) async {
    if (tmdbApiKey.isEmpty) return const <MediaItem>[];
    List<MediaItem> items = [];
    try {
      final requests = List.generate(
        pages,
        (index) => http.get(
          Uri.parse(
            'https://api.themoviedb.org/3/discover/movie?api_key=$tmdbApiKey&with_companies=$companyId&sort_by=popularity.desc&page=${index + 1}',
          ),
        ),
      );
      final responses = await Future.wait(requests);
      for (var res in responses) {
        if (res.statusCode == 200) {
          final data = json.decode(res.body);
          final resList = (data['results'] as List)
              .where((e) => e['poster_path'] != null)
              .map((e) => MediaItem.fromTmdbJson(e, forceSeries: false))
              .toList();
          items.addAll(resList);
        }
      }
    } catch (_) {}
    return items;
  }

  Future<void> _fetchHomeData() async {
    try {
      if (tmdbApiKey.isEmpty) {
        final catalogs = await Future.wait([
          _fetchCinemetaCatalog(isSeries: false),
          _fetchCinemetaCatalog(isSeries: true),
        ]);
        if (!mounted) return;
        final movies = catalogs[0];
        final series = catalogs[1];
        final combined = <MediaItem>[];
        for (var i = 0; i < 6; i++) {
          if (i < movies.length) combined.add(movies[i]);
          if (i < series.length) combined.add(series[i]);
        }
        setState(() {
          trendingList = _uniqueItems([...movies, ...series]);
          popularMoviesList = movies;
          popularSeriesList = series;
          mcuList = const [];
          dcList = const [];
          featuredList = combined;
          isLoadingHome = false;
        });
        _startHeroTimer();
        return;
      }

      final results = await Future.wait([
        _fetchMultiPages(
          'https://api.themoviedb.org/3/trending/all/day?api_key=$tmdbApiKey',
          pages: 2,
        ),
        _fetchMultiPages(
          'https://api.themoviedb.org/3/movie/popular?api_key=$tmdbApiKey',
          pages: 4,
        ),
        _fetchMultiPages(
          'https://api.themoviedb.org/3/tv/popular?api_key=$tmdbApiKey',
          pages: 4,
          isTv: true,
        ),
        _fetchCompanyContent(420, pages: 3),
        _fetchCompanyContent(429, pages: 3),
      ]);

      if (mounted) {
        final movies = results[1];
        final series = results[2];

        List<MediaItem> combinedFeatured = [];
        for (int i = 0; i < 3; i++) {
          if (i < movies.length) combinedFeatured.add(movies[i]);
          if (i < series.length) combinedFeatured.add(series[i]);
        }

        setState(() {
          trendingList = results[0];
          popularMoviesList = movies;
          popularSeriesList = series;
          mcuList = results[3];
          dcList = results[4];
          featuredList = combinedFeatured;
          isLoadingHome = false;
        });

        _startHeroTimer();
      }
    } catch (_) {
      if (mounted) setState(() => isLoadingHome = false);
    }
  }

  List<MediaItem> get _tabletMovieHeroItems => _uniqueItems([
    ...trendingList.where((item) => !item.isSeries),
    ...popularMoviesList,
  ]).take(6).toList(growable: false);

  List<MediaItem> _uniqueItems(Iterable<MediaItem> items) {
    final seen = <int>{};
    return items.where((item) => seen.add(item.id)).toList(growable: false);
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (query.trim().isEmpty) {
        setState(() {
          searchResultsList.clear();
          isSearching = false;
        });
        return;
      }

      setState(() => isSearching = true);
      try {
        final List<MediaItem> items;
        if (tmdbApiKey.isEmpty) {
          final catalogs = await Future.wait([
            _fetchCinemetaCatalog(isSeries: false, search: query),
            _fetchCinemetaCatalog(isSeries: true, search: query),
          ]);
          items = _uniqueItems([...catalogs[0], ...catalogs[1]]);
        } else {
          items = await _fetchMultiPages(
            'https://api.themoviedb.org/3/search/multi?api_key=$tmdbApiKey&query=${Uri.encodeComponent(query.trim())}',
            pages: 2,
          );
        }
        if (mounted) {
          setState(() {
            searchResultsList = items;
            isSearching = false;
          });
        }
      } catch (_) {
        if (mounted) setState(() => isSearching = false);
      }
    });
  }

  void _openAllPlatformsPage({
    StreamingMediaKind initialKind = StreamingMediaKind.movies,
  }) {
    nestedNavKey.currentState!.push(
      createSmoothRoute(
        AllStreamingPlatformsPage(
          region: streamingPlatformRegion(),
          initialKind: initialKind,
        ),
      ),
    );
  }
}
