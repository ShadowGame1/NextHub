part of 'home.dart';

// Library tab: data loading, filters state helpers, local scan, server items.
extension _HomeLibraryData on _NextHubHomeState {
  Future<void> _ensureLibraryLoaded() async {
    unawaited(_loadLibraryFilters());
    _ensureUpcomingLoaded();
    if (_libraryStoreLoadAttempted) return;
    _libraryStoreLoadAttempted = true;
    final preferences = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _libraryHeroEnabled =
            preferences.getBool('library_hero_enabled') ?? true;
      });
    }
    await Future.wait([
      MyBoxManager().load(),
      FavoritesManager().load(),
      WatchProgressManager().load(),
    ]);
    if (mounted) setState(() {});
    if (TraktService.instance.isAuthenticated) {
      unawaited(_loadLibraryTraktLists());
    }
    unawaited(_loadLibraryLocal(autoScan: true));
    unawaited(_loadLibraryServerItems());
  }

  Future<void> _loadLibraryTraktLists() async {
    if (_libraryListsLoading) return;
    _libraryListsLoading = true;
    try {
      final lists = await TraktService.instance.fetchUserListsWithCounts();
      if (mounted) setState(() => _libraryTraktLists = lists);
    } catch (_) {
    } finally {
      _libraryListsLoading = false;
    }
  }

  Future<void> _loadLibraryViewModes() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _libraryWatchlistFlat = prefs.getString('harbor.watchlist.flat') == '1';
      _libraryHistoryFlat = prefs.getString('harbor.history.flat') == '1';
      _libraryHistoryView = prefs.getString('harbor.history.view') == 'episodes'
          ? 'episodes'
          : 'posters';
    });
  }

  void _setLibraryWatchlistFlat(bool value) {
    setState(() => _libraryWatchlistFlat = value);
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setString('harbor.watchlist.flat', value ? '1' : '0'),
      ),
    );
  }

  void _setLibraryHistoryFlat(bool value) {
    setState(() => _libraryHistoryFlat = value);
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setString('harbor.history.flat', value ? '1' : '0'),
      ),
    );
  }

  void _setLibraryHistoryView(String value) {
    setState(() => _libraryHistoryView = value);
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setString('harbor.history.view', value),
      ),
    );
  }

  Future<void> _ensureLibraryEpisodeStill(WatchProgressEntry entry) async {
    final key = entry.key;
    if (_libraryEpisodeStillTried.contains(key)) return;
    _libraryEpisodeStillTried.add(key);
    final tmdbId = entry.item.id;
    final season = entry.seasonNumber;
    if (tmdbId <= 0 || season == null) return;
    try {
      final response = await http.get(
        Uri.parse(
          'https://api.themoviedb.org/3/tv/$tmdbId/season/$season'
          '?api_key=$tmdbApiKey',
        ),
      );
      if (response.statusCode != 200) return;
      final data = json.decode(response.body);
      for (final episode in (data['episodes'] as List<dynamic>? ?? [])) {
        if ((episode['episode_number'] as num?)?.toInt() ==
            entry.episodeNumber) {
          final still = episode['still_path']?.toString() ?? '';
          if (still.isNotEmpty && mounted) {
            setState(
              () => _libraryEpisodeStills[key] =
                  'https://image.tmdb.org/t/p/w500$still',
            );
          }
          return;
        }
      }
    } catch (_) {}
  }

  void _scrollLibraryTabIntoView(int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_libraryTabBarController.hasClients) return;
      final position = _libraryTabBarController.position;
      final box = _libraryTabKeys[index].currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) return;
      final viewportBox = position.context.notificationContext
          ?.findRenderObject();
      if (viewportBox is! RenderBox || !viewportBox.attached) return;
      final offset = position.pixels;
      // The tab's centre, in the bar's own scroll coordinates.
      final centerInViewport =
          viewportBox.globalToLocal(box.localToGlobal(Offset.zero)).dx +
          box.size.width / 2;
      final viewport = position.viewportDimension;
      double target = offset;
      if (centerInViewport < 0) {
        target = offset + centerInViewport;
      } else if (centerInViewport > viewport) {
        target = offset + centerInViewport - viewport;
      }
      target = target.clamp(0.0, position.maxScrollExtent);
      if ((target - offset).abs() < 1) return;
      _libraryTabBarController.animateTo(
        target,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    });
  }

  Future<void> _loadLibraryLocal({bool autoScan = false}) async {
    if (_libraryLocalLoading) return;
    _libraryLocalLoading = true;
    try {
      final manager = LocalLibraryManager();
      await manager.load();
      manager.mergeCompletedDownloads();
      if (autoScan && manager.entries.isEmpty) {
        unawaited(_scanLibraryLocal());
        return;
      }
      await manager.hydrateNfoSidecars();
      if (manager.needsCatalogEnrichment) {
        unawaited(
          manager.enrichWithCatalog().then((_) async {
            _libraryLocalItems = buildLocalCatalogItems(LocalLibraryManager());
            if (mounted) setState(() {});
          }),
        );
      }
      if (!mounted) return;
      setState(() {
        _libraryLocalItems = buildLocalCatalogItems(LocalLibraryManager());
      });
    } catch (_) {
    } finally {
      _libraryLocalLoading = false;
    }
  }

  Future<void> _scanLibraryLocal() async {
    if (_libraryLocalScanBusy) return;
    setState(() => _libraryLocalScanBusy = true);
    try {
      final manager = LocalLibraryManager();
      await manager.scanDevice();
      await manager.hydrateNfoSidecars();
      if (manager.needsCatalogEnrichment) {
        await manager.enrichWithCatalog();
      }
      if (!mounted) return;
      setState(() {
        _libraryLocalItems = buildLocalCatalogItems(LocalLibraryManager());
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _libraryLocalScanBusy = false);
    }
  }

  Future<void> _loadLibraryServerItems() async {
    if (_libraryServerLoading) return;
    _libraryServerLoading = true;
    try {
      await MediaSourceSettings().load();
      final servers = MediaSourceSettings().servers;
      if (servers.isEmpty) {
        if (mounted) setState(() => _libraryServerItems = const []);
        return;
      }
      var items = await embyIndexItemsForServers(servers);
      // The index store is filled by the Emby sync; a freshly connected
      // server has none, so run the Harbor synchronizeMediaServer pass first.
      if (items.isEmpty) {
        for (final server in servers) {
          if (mounted) {
            setState(
              () => _libraryServerSyncMessage = 'Syncing ${server.name}…',
            );
          }
          try {
            await synchronizeEmbyServer(server);
          } catch (_) {
            continue;
          }
        }
        if (mounted) setState(() => _libraryServerSyncMessage = '');
        items = await embyIndexItemsForServers(servers);
      }
      final collections = await embyIndexCollections(servers);
      if (mounted) {
        setState(() {
          _libraryServerItems = items
              .where((item) => item.kind == 'movie' || item.kind == 'series')
              .toList(growable: false);
          _libraryCollections = collections;
        });
      }
    } catch (_) {
    } finally {
      _libraryServerLoading = false;
    }
  }

  // Harbor's media-servers-tab syncAll: re-sync every enabled connection,
  // then reload the tab.
  Future<void> _syncAllLibraryServers() async {
    if (_libraryServerSyncing) return;
    final servers = MediaSourceSettings().servers
        .where((server) => server.isConnected)
        .toList(growable: false);
    setState(() {
      _libraryServerSyncing = true;
      _libraryServerSyncMessage = servers.isEmpty
          ? 'Connecting to home servers…'
          : 'Connecting to home servers…';
    });
    var synced = 0;
    try {
      for (final server in servers) {
        if (mounted) {
          setState(() => _libraryServerSyncMessage = 'Syncing ${server.name}…');
        }
        try {
          await synchronizeEmbyServer(server);
          synced += 1;
        } catch (_) {
          MediaServerHealthStore().markInactive(
            MediaServerHealthStore.keyOf(server),
          );
        }
      }
      if (mounted) {
        setState(() => _libraryServerSyncMessage = 'Reloading…');
      }
      await _loadLibraryServerItems();
      if (mounted && synced > 0) {
        showAppToast(
          context,
          'Synced $synced server${synced == 1 ? '' : 's'}.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _libraryServerSyncing = false;
          _libraryServerSyncMessage = '';
        });
      }
    }
  }

  // Harbor's toolbar: a circular Refresh button, replaced by a spinner pill
  // with the sync message while a sync runs.
  Widget _buildLibraryServerSyncButton() {
    if (_libraryServerSyncing) {
      return Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              _libraryServerSyncMessage.isEmpty
                  ? 'Loading your media server library…'
                  : _libraryServerSyncMessage,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: .7),
              ),
            ),
          ],
        ),
      );
    }
    return BouncyButton(
      scaleFactor: .95,
      onTap: _syncAllLibraryServers,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          shape: BoxShape.circle,
        ),
        child: HarborIcon(
          HarborIcons.refresh_rounded,
          size: 15,
          color: Colors.white.withValues(alpha: .8),
        ),
      ),
    );
  }

  // Harbor history-tab RefreshButton: re-reads the progress store.
  Future<void> _refreshLibraryHistory() async {
    await WatchProgressManager().load();
    if (mounted) setState(() {});
  }

  // Harbor's collection children view: resolve the Movie/Series members.
  Future<void> _openLibraryCollection(EmbyIndexCollection collection) async {
    if (_libraryCollectionLoading) return;
    setState(() {
      _libraryCollectionLoading = true;
      _libraryActiveCollection = collection;
    });
    try {
      final servers = MediaSourceSettings().servers;
      EmbyServerConfig? server;
      for (final entry in servers) {
        if ((entry.serverId.isEmpty ? entry.url : entry.serverId) ==
            collection.connectionId) {
          server = entry;
          break;
        }
      }
      if (server == null) throw 'Server not connected';
      final children = await embyIndexCollectionItems(
        server,
        collection.collectionId,
      );
      if (!mounted) return;
      setState(() => _libraryCollectionChildren = children);
    } catch (error) {
      if (mounted) {
        setState(() => _libraryCollectionChildren = const []);
        showAppToast(context, '$error', error: true);
      }
    } finally {
      if (mounted) setState(() => _libraryCollectionLoading = false);
    }
  }

  Future<void> _toggleLibraryHero() async {
    setState(() => _libraryHeroEnabled = !_libraryHeroEnabled);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('library_hero_enabled', _libraryHeroEnabled);
  }

  /// Harbor WatchlistTab mode=library: everything merged. My Box, favorites
  /// and watched titles dedupe into one collection.
  List<MediaItem> _libraryMergedItems() {
    final seen = <String, MediaItem>{};
    final out = <MediaItem>[];
    void add(MediaItem item) {
      final key = item.id > 0
          ? 'id:${item.id}'
          : 't:${item.title}:${item.releaseDate}';
      if (seen.containsKey(key)) return;
      seen[key] = item;
      out.add(item);
    }

    for (final item in MyBoxManager().savedItems) {
      add(item);
    }
    for (final item in FavoritesManager().savedItems) {
      add(item);
    }
    for (final entry in WatchProgressManager().entries.value) {
      if (entry.item.id > 0 || entry.item.title.isNotEmpty) add(entry.item);
    }
    return out;
  }

  /// Harbor applyFilter + countByType (views/library/shared.tsx).
  List<MediaItem> _libraryApplyFilter(List<MediaItem> items) {
    final query = _librarySearch.text.trim().toLowerCase();
    return items
        .where((item) {
          if (_libraryType == 'movie' && item.isSeries) return false;
          if (_libraryType == 'series' && !item.isSeries) return false;
          if (query.isNotEmpty && !item.title.toLowerCase().contains(query)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  (int, int, int) _libraryCounts(List<MediaItem> items) {
    final movies = items.where((item) => !item.isSeries).length;
    return (items.length, movies, items.length - movies);
  }
}
