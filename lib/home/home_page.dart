part of 'home.dart';

class NextHubHome extends StatefulWidget {
  const NextHubHome({super.key});
  @override
  State<NextHubHome> createState() => _NextHubHomeState();
}

class _NextHubHomeState extends State<NextHubHome> {
  final GlobalKey<NavigatorState> nestedNavKey = nestedAppNavKey;

  int selectedTab = 0;
  int selectedCategory = 0;
  bool _isSearchPageOpen = false;
  bool _startupSheetsSettled = false;
  bool _updateReleaseSheetOpen = false;
  String? _lastPromptedUpdateVersion;

  final TextEditingController searchController = TextEditingController();

  /// Re-open guard for the mini player (dynamic island): a double-tap —
  /// or a tap racing the pull-up gesture — must not push a second player
  /// page over the same held session. Two pages fight over the mpv
  /// surface, and the extra page's dispose kills immersive mode and
  /// flips the orientation under the live one.
  bool _miniPlayerRouteOpening = false;

  void _openHeldMiniPlayer(MediaItem item) {
    if (_miniPlayerRouteOpening || playerOpenNotifier.value) return;
    _miniPlayerRouteOpening = true;
    final future = nestedNavKey.currentState?.push(
      createInstantPlayerRoute(PlayerPage(item: item)),
    );
    future?.whenComplete(() => _miniPlayerRouteOpening = false);
  }

  final FocusNode searchFocus = FocusNode();
  final ScrollController _scrollController = ScrollController();
  final ScrollController _moviesPageScrollController = ScrollController();
  final ScrollController _seriesPageScrollController = ScrollController();

  List<MediaItem> featuredList = [];
  int currentHeroIndex = 0;
  final PageController _heroPageController = PageController();
  final PageController _tabletHeroPageController = PageController(
    viewportFraction: .64,
  );
  int _currentMovieHeroIndex = 0;
  final PageController _movieHeroPageController = PageController();
  final PageController _tabletMovieHeroPageController = PageController(
    viewportFraction: .64,
  );
  final PageController _seriesHeroPageController = PageController();
  final PageController _tabletSeriesHeroPageController = PageController(
    viewportFraction: .64,
  );
  Timer? _heroTimer;
  // Harbor buildShowHero pool + per-slide TMDB enrichment.
  List<MediaItem>? _showHeroPool;
  bool _showHeroPoolLoading = false;
  final Map<int, List<String>> _peekGenres = {};
  final Map<int, String> _peekLogos = {};
  // Harbor useImdbRating: OMDb rating per hero item, shown with the IMDb
  // icon instead of a TMDB star.
  final Map<int, String> _peekImdbRating = {};

  List<MediaItem> trendingList = [];
  List<MediaItem> popularMoviesList = [];
  List<MediaItem> popularSeriesList = [];
  List<MediaItem> mcuList = [];
  List<MediaItem> dcList = [];
  List<MediaItem> searchResultsList = [];

  SortOption currentSort = SortOption.defaultSort;
  bool isLoadingHome = true;
  bool isSearching = false;
  Timer? _debounce;

  final List<String> categories = const [
    'For you',
    'Movies',
    'TV Series',
    'Animation',
    'Mystery',
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_loadLibraryViewModes());
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (!playerOpenNotifier.value) {
        await maybeShowOnboardingSheet(context);
      }
      if (!mounted) return;
      _startupSheetsSettled = true;
      _showAvailableUpdateIfNeeded();
    });
    playerOpenNotifier.addListener(_onPlayerOpenChanged);
    WatchProgressManager().entries.addListener(_onWatchProgressChanged);
    FavoritesManager().revision.addListener(_onFavoritesChanged);
    libraryTabRequestNotifier.addListener(_onLibraryTabRequest);
    mediaDisplayPreferencesNotifier.addListener(
      _onMediaDisplayPreferencesChanged,
    );

    homeRowStore.notifier.addListener(_onHarborDataChanged);
    tmdbApiKeyOverrideNotifier.addListener(_onTmdbApiKeyChanged);
    AppUpdateService.instance.addListener(_onAppUpdateChanged);
    _fetchHomeData();
    unawaited(loadHomeRowStore());
    unawaited(_loadHarborHomeData());
  }

  // Harbor home rails: Trakt (watchlist / Up Next / recommendations) and the
  // installed add-ons' catalog rows load beside the built-in TMDB rows.
  TraktHomeRails? _traktRails;
  List<AddonCatalogRowSpec>? _addonRowSpecs;
  bool _harborDataLoading = false;

  // ---------------------------------------------------------------------------
  // Harbor library redesign (views/library.tsx): tab bar + tab content.
  // ---------------------------------------------------------------------------
  String _libraryTab = 'library';
  // Harbor's library filter preferences (filter-preferences.ts): sort key,
  // direction, persisted per section and restored when the tab changes.
  String _librarySortKey = 'added';
  String _librarySortDir = 'desc';
  String _libraryFiltersLoadedFor = '';
  Set<String> _libraryGenres = {};
  String _libraryGenreOptionsKey = '';
  String _libraryType = 'all';
  final TextEditingController _librarySearch = TextEditingController();
  bool _libraryHeroEnabled = true;
  bool _libraryStoreLoadAttempted = false;
  List<({int traktId, String name, int itemCount})> _libraryTraktLists =
      const [];
  bool _libraryListsLoading = false;
  final Map<int, List<MediaItem>> _libraryTraktListItems = {};
  List<(LocalVideoEntry, MediaItem)> _libraryLocalItems = const [];

  bool _libraryLocalLoading = false;
  bool _libraryLocalScanBusy = false;
  // Harbor's local-tab select mode + bulk bar.
  bool _libraryLocalSelectMode = false;
  Set<String> _libraryLocalSelection = {};
  // Harbor's media-servers tab Sync now (refresh) state.
  bool _libraryServerSyncing = false;
  // The library tab bar: horizontal-only auto-scroll (never the page).
  final ScrollController _libraryTabBarController = ScrollController();
  // The library page's vertical scroll: pinned across tab switches so the
  // page keeps its placing no matter how the tab content changes.
  final List<GlobalKey> _libraryTabKeys = List.generate(9, (_) => GlobalKey());

  // Harbor library view modes: Grouped/One list (watchlist-tab.tsx) and the
  // history Posters/Episodes view (history-tab.tsx), persisted like Harbor's
  // localStorage keys.
  bool _libraryWatchlistFlat = false;
  bool _libraryHistoryFlat = false;
  String _libraryHistoryView = 'posters';

  // History episode stills (TMDB), fetched lazily like Harbor's
  // HistoryEpisodeCard IntersectionObserver fetch.
  final Map<String, String> _libraryEpisodeStills = {};
  final Set<String> _libraryEpisodeStillTried = {};

  // Inline Media Servers tab state (Harbor media-servers-tab.tsx).
  List<EmbyIndexItem> _libraryServerItems = const [];
  bool _libraryServerLoading = false;
  String _libraryServerSyncMessage = '';
  // Harbor's server/library filter selects + collections view.
  String _libraryServerFilter = 'all';
  String _libraryLibraryFilter = 'all';
  List<EmbyIndexCollection> _libraryCollections = const [];
  EmbyIndexCollection? _libraryActiveCollection;
  List<EmbyIndexItem>? _libraryCollectionChildren;
  bool _libraryCollectionLoading = false;

  // ---------------------------------------------------------------------------
  // Library page: Harbor calendar (views/calendar.tsx) surfaces as an
  // "Upcoming" rail here instead of a nav button.
  // ---------------------------------------------------------------------------
  bool _upcomingLoadAttempted = false;
  bool _upcomingLoading = false;
  List<CalendarEntry> _upcomingEntries = const [];
  final Map<int, String?> _upcomingPosters = {};

  void _startHeroTimer() {
    _heroTimer?.cancel();
    _scheduleHeroAdvance();
  }

  void _scheduleHeroAdvance() {
    if (!mounted) return;
    final isTabletTv = isTvLayoutActive(context);
    _heroTimer = Timer(Duration(seconds: isTabletTv ? 13 : 5), () {
      if (!mounted) return;
      _advanceCurrentHero(isTabletTv);
      _scheduleHeroAdvance();
    });
  }

  void _advanceCurrentHero(bool isTabletTv) {
    final PageController controller;
    final int itemCount;
    final int currentIndex;
    final ScrollController scrollController;

    switch (selectedTab) {
      case 0:
        controller = _heroPageController;
        itemCount = featuredList.length;
        currentIndex = currentHeroIndex;
        scrollController = _scrollController;
        break;
      case 1:
        controller = _movieHeroPageController;
        itemCount = _tabletMovieHeroItems.length;
        currentIndex = _currentMovieHeroIndex;
        scrollController = _moviesPageScrollController;
        break;
      case 2:
        // Harbor peek hero rotates on its own 9.5s timer
        return;
      default:
        return;
    }

    if (itemCount < 2 || !controller.hasClients) return;
    if (scrollController.hasClients &&
        scrollController.position.isScrollingNotifier.value) {
      return;
    }

    controller.animateToPage(
      (currentIndex + 1) % itemCount,
      duration: Duration(milliseconds: isTabletTv ? 720 : 500),
      curve: isTabletTv ? const Cubic(.32, .72, .24, 1) : Curves.easeInOutCubic,
    );
  }

  @override
  void dispose() {
    WatchProgressManager().entries.removeListener(_onWatchProgressChanged);
    FavoritesManager().revision.removeListener(_onFavoritesChanged);
    libraryTabRequestNotifier.removeListener(_onLibraryTabRequest);
    mediaDisplayPreferencesNotifier.removeListener(
      _onMediaDisplayPreferencesChanged,
    );
    homeRowStore.notifier.removeListener(_onHarborDataChanged);
    tmdbApiKeyOverrideNotifier.removeListener(_onTmdbApiKeyChanged);
    AppUpdateService.instance.removeListener(_onAppUpdateChanged);
    playerOpenNotifier.removeListener(_onPlayerOpenChanged);
    _scrollController.dispose();
    _libraryTabBarController.dispose();
    _moviesPageScrollController.dispose();
    _seriesPageScrollController.dispose();
    searchController.dispose();
    searchFocus.dispose();
    _heroPageController.dispose();
    _tabletHeroPageController.dispose();
    _movieHeroPageController.dispose();
    _tabletMovieHeroPageController.dispose();
    _seriesHeroPageController.dispose();
    _tabletSeriesHeroPageController.dispose();
    _heroTimer?.cancel();
    _peekTimer?.cancel();
    _debounce?.cancel();
    super.dispose();
  }

  void _showAvailableUpdateIfNeeded() {
    final service = AppUpdateService.instance;
    final release = service.release;
    if (!mounted ||
        !_startupSheetsSettled ||
        playerOpenNotifier.value ||
        release == null ||
        service.phase != AppUpdatePhase.available ||
        _updateReleaseSheetOpen ||
        _lastPromptedUpdateVersion == release.version) {
      return;
    }
    _lastPromptedUpdateVersion = release.version;
    _updateReleaseSheetOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _updateReleaseSheetOpen = false;
        return;
      }
      try {
        await showAppUpdateReleaseSheet(context, release: release);
      } finally {
        _updateReleaseSheetOpen = false;
      }
    });
  }

  void _onPlayerOpenChanged() {
    if (!playerOpenNotifier.value) _showAvailableUpdateIfNeeded();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (nestedNavKey.currentState?.canPop() ?? false) {
          nestedNavKey.currentState!.pop();
        } else {
          unawaited(_confirmExit());
        }
      },
      child: Scaffold(
        body: Builder(
          builder: (context) {
            final wideNavigation = isTvLayoutActive(context);
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                navigationMode: wideNavigation
                    ? NavigationMode.directional
                    : NavigationMode.traditional,
              ),
              child: ValueListenableBuilder<bool>(
                valueListenable: playerOpenNotifier,
                builder: (context, playerOpen, _) {
                  const navigationRailWidth = 72.0;
                  TvFocusEngine.instance.spaceContext = null;
                  // The tablet layout hosts the ring overlay; the phone one
                  // has none, so controls keep their own ring there.
                  TvFocusEngine.instance.overlayVisible.value = wideNavigation;
                  return Stack(
                    children: [
                      // The TV focus ring: an overlay layer above every
                      // pushed route, styled like the held-menu plate. Only
                      // appears while a remote drives the UI.
                      if (wideNavigation && !playerOpen) ...[
                        const Positioned.fill(child: TvFocusRing()),
                        const Positioned(
                          left: 24,
                          bottom: 24,
                          child: IgnorePointer(child: TvHintBar()),
                        ),
                      ],
                      Positioned.fill(
                        child: Listener(
                          behavior: HitTestBehavior.translucent,
                          onPointerDown: (_) =>
                              TvFocusEngine.instance.touchSeen(),
                          child: Focus(
                            onKeyEvent: (_, event) =>
                                _handleRemoteNavigationKey(
                                  wideNavigation: wideNavigation,
                                  playerOpen: playerOpen,
                                  event: event,
                                ),
                            child: Navigator(
                              key: nestedNavKey,
                              onGenerateRoute: (settings) {
                                return MaterialPageRoute(
                                  builder: (context) {
                                    return BitNavBarScrollConnection(
                                      child: Stack(
                                        children: [
                                          Positioned(
                                            top: -130,
                                            right: -130,
                                            child: GlowOrb(
                                              color: violetColor,
                                              size: 330,
                                            ),
                                          ),
                                          Positioned(
                                            top: 320,
                                            left: -190,
                                            child: GlowOrb(
                                              color: cyanColor,
                                              size: 340,
                                            ),
                                          ),
                                          Positioned(
                                            bottom: 60,
                                            right: -160,
                                            child: GlowOrb(
                                              color: pinkColor,
                                              size: 300,
                                            ),
                                          ),
                                          Positioned.fill(
                                            child: ValueListenableBuilder<bool>(
                                              valueListenable:
                                                  tabletTvDetailsLayoutNotifier,
                                              builder: (context, _, __) {
                                                final page =
                                                    switch (selectedTab) {
                                                      0 => _buildHomePage(),
                                                      1 => _buildMoviesPage(),
                                                      2 => _buildSeriesPage(),
                                                      _ => _buildLibraryPage(),
                                                    };
                                                return AnimatedSwitcher(
                                                  duration: const Duration(
                                                    milliseconds: 340,
                                                  ),
                                                  reverseDuration:
                                                      const Duration(
                                                        milliseconds: 260,
                                                      ),
                                                  switchInCurve:
                                                      Curves.easeOutCubic,
                                                  switchOutCurve:
                                                      Curves.easeInCubic,
                                                  transitionBuilder:
                                                      (child, animation) {
                                                        final slide =
                                                            Tween<Offset>(
                                                              begin:
                                                                  const Offset(
                                                                    0,
                                                                    .018,
                                                                  ),
                                                              end: Offset.zero,
                                                            ).animate(
                                                              animation,
                                                            );
                                                        return FadeTransition(
                                                          opacity: animation,
                                                          child:
                                                              SlideTransition(
                                                                position: slide,
                                                                child: child,
                                                              ),
                                                        );
                                                      },
                                                  // Harbor never centers a page inside
                                                  // another page's box. The default
                                                  // layoutBuilder centers, so while a
                                                  // taller outgoing page is still
                                                  // fading, the incoming page is
                                                  // pushed down by half the height
                                                  // difference — the "top gap".
                                                  layoutBuilder:
                                                      (
                                                        currentChild,
                                                        previousChildren,
                                                      ) {
                                                        return Stack(
                                                          alignment:
                                                              Alignment.topLeft,
                                                          children: [
                                                            ...previousChildren,
                                                            if (currentChild !=
                                                                null)
                                                              currentChild,
                                                          ],
                                                        );
                                                      },
                                                  child: KeyedSubtree(
                                                    key: ValueKey(
                                                      'wide-tab-$selectedTab',
                                                    ),
                                                    // The rail's content reserve, tablet
                                                    // layout only: rows end at the rail's
                                                    // column instead of running under it.
                                                    // The phone layout is untouched.
                                                    child: page,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          Positioned(
                                            top: 0,
                                            left: 0,
                                            right: 0,
                                            child: buildTopBlurHeader(context),
                                          ),
                                          Positioned(
                                            // BitChord's top-right control: a
                                            // 44dp circle 16dp off the edge, 4dp
                                            // under the status inset. The virtual
                                            // canvas divides these by the
                                            // interface scale so they render at
                                            // true device size.
                                            top:
                                                MediaQuery.paddingOf(context)
                                                    .top +
                                                4 /
                                                    interfaceScaleNotifier
                                                        .value,
                                            right:
                                                16 /
                                                interfaceScaleNotifier.value,
                                            child: BitGlassCircleButton(
                                              size:
                                                  44 /
                                                  interfaceScaleNotifier.value,
                                              icon:
                                                  HarborIcons.settings_outlined,
                                              onTap: () => nestedNavKey
                                                  .currentState
                                                  ?.push(
                                                    createSmoothRoute(
                                                      const ProfileSourcesPage(),
                                                    ),
                                                  ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                      if (!playerOpen && wideNavigation)
                        Positioned(
                          top: 0,
                          bottom: 0,
                          // The phone bar's 19dp gutter, on the side. The
                          // slot must hold the rail's design box at the
                          // smallest interface scale (62 / 0.65), or the
                          // counter-scale's FittedBox overflows and the
                          // rail renders clipped and half-sized.
                          right: 15,
                          // The slot hugs the rail's design box exactly
                          // (62 / interface scale), so the capsule sits at
                          // precisely the 15dp edge gap at every scale.
                          width: 62 / interfaceScaleNotifier.value,
                          child: BitChordBottomNav(
                            selectedIndex: selectedTab,
                            onSelected: _selectTab,
                            onSearch: _openSearchFromNav,
                            vertical: true,
                            railMiniAccessory:
                                ValueListenableBuilder<MediaItem?>(
                                  valueListenable: bitMiniPlayerMediaNotifier,
                                  builder: (context, miniItem, _) =>
                                      miniItem == null
                                      ? const SizedBox.shrink()
                                      : BitRailMiniAccessory(
                                          item: miniItem,
                                          onOpen: () =>
                                              _openHeldMiniPlayer(miniItem),
                                        ),
                                ),
                          ),
                        ),
                      if (!playerOpen && !wideNavigation)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          // GlassNavBar: the mini player is the bar's
                          // accessory, docked into it rather than stacked
                          // above — the pair folds together on scroll.
                          child: ValueListenableBuilder<MediaItem?>(
                            valueListenable: bitMiniPlayerMediaNotifier,
                            builder: (context, miniItem, _) =>
                                BitChordBottomNav(
                                  selectedIndex: selectedTab,
                                  onSelected: _selectTab,
                                  onSearch: _openSearchFromNav,
                                  miniPlayer: miniItem == null
                                      ? null
                                      : (inlineT) => BitMiniPlayer(
                                          item: miniItem,
                                          inlineT: inlineT,
                                          bare: true,
                                          onOpen: () =>
                                              _openHeldMiniPlayer(miniItem),
                                        ),
                                ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  static const int _serviceSectionCount = 8;

  final Set<String> _precachedPeekArt = <String>{};

  // ------------------------------------------------------------------
  // Harbor PeekHero, ported 1:1 from peek-hero.tsx:
  // - one discrete active slide; every change animates transform+opacity
  //   over 720ms with cubic-bezier(0.32,0.72,0.24,1)
  // - while dragging transitions are OFF and slides follow the finger,
  //   coupled as dragPx/trackWidth*100 % of the card width
  // - flick (450px/s) or 15% of track width snaps one slide
  // - rotation interval 9.5s, paused while dragging / tab hidden
  // - card 920x420 max 70% of track, radius 12,
  //   shadow 0 28px 60px -26px rgba(0,0,0,0.7)
  // - zIndex: active 10 on top, neighbors 5
  // ------------------------------------------------------------------
  int _peekActive = 0;
  int _peekCount = 0;
  double _peekTrackWidth = 1;
  bool _peekDragging = false;
  double _peekDragPx = 0;
  Timer? _peekTimer;

  // The Stremio account library: bookmarks and in-progress items read from
  // the account's datastore, cards built from the bridge's imdb→tmdb ids.
  List<MediaItem>? _stremioLibraryItemsCache;
  bool _stremioLibraryLoading = false;

  // Harbor's library filter preferences: read/write per section.
  String get _libraryFiltersSection =>
      _libraryTab == 'media-servers' ? 'media-servers' : 'library';
}
