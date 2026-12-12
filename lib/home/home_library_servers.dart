part of 'home.dart';

// Library media servers, downloads, calendar rail and empty states.
extension _HomeLibraryServers on _NextHubHomeState {
  // Harbor MediaServersTab: every connected server's titles merged into one
  // grid; no servers shows the dashed empty panel with an Add action.
  // The media-servers tab builds a mix of true slivers (grids) and plain
  // boxes; only slivers may enter the outer CustomScrollView directly.
  List<Widget> _libraryMediaServersAsSlivers(List<Widget> ws) => [
        for (final w in ws)
          w is SliverGrid || w is SliverToBoxAdapter
              ? w
              : SliverToBoxAdapter(child: w),
      ];

  List<Widget> _libraryMediaServersSlivers() {
    final widgets = <Widget>[];
    if (_libraryServerLoading && _libraryServerItems.isEmpty) {
      widgets.add(
        Center(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: CircularProgressIndicator(color: cyanColor),
              ),
              if (_libraryServerSyncMessage.isNotEmpty)
                Text(
                  _libraryServerSyncMessage,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                ),
            ],
          ),
        ),
      );
      return _libraryMediaServersAsSlivers(widgets);
    }
    final servers = MediaSourceSettings().servers;
    if (servers.isEmpty) {
      widgets.add(
        _buildLibraryDashedPanel(
          icon: HarborIcons.dns_rounded,
          title: 'No media servers',
          sub: 'Connect an Emby or Jellyfin server to browse its library here.',
          action: 'Add server',
          onAction: () => openEmbyLibraryEntry(
            context,
            navigator: nestedNavKey.currentState,
          ),
        ),
      );
      return _libraryMediaServersAsSlivers(widgets);
    }
    // Harbor's server + library filter options.
    final serverOptions = <String, String>{'all': 'All servers'};
    for (final server in servers) {
      serverOptions[server.serverId.isEmpty ? server.url : server.serverId] =
          server.name;
    }
    final libraryOptions = <String, String>{'all': 'All libraries'};
    for (final item in _libraryServerItems) {
      if (item.libraryId.isEmpty) continue;
      libraryOptions[item.libraryId] = item.libraryName.isNotEmpty
          ? item.libraryName
          : item.libraryId;
    }
    final counts = _libraryCounts([
      for (final item in _libraryServerItems)
        MediaItem(
          id: item.identity.tmdbId ?? 0,
          title: item.title,
          meta: item.kind,
          poster: '',
          backdrop: '',
          isSeries: item.kind == 'series',
        ),
    ]);
    final visible = _applyServerSort(
      _libraryServerItems
          .where((item) {
            if (_libraryType == 'movie' && item.kind != 'movie') return false;
            if (_libraryType == 'series' && item.kind != 'series') return false;
            if (_libraryServerFilter != 'all' &&
                item.connectionId != _libraryServerFilter) {
              return false;
            }
            if (_libraryLibraryFilter != 'all' &&
                item.libraryId != _libraryLibraryFilter) {
              return false;
            }
            if (_libraryGenres.isNotEmpty) {
              final meta = item.identity.tmdbId == null
                  ? null
                  : TmdbMetaCache().get(item.identity.tmdbId!);
              if (!(meta?.genres.any(_libraryGenres.contains) ?? false)) {
                return false;
              }
            }
            final query = _librarySearch.text.trim().toLowerCase();
            if (query.isNotEmpty && !item.title.toLowerCase().contains(query)) {
              return false;
            }
            return true;
          })
          .toList(growable: false),
    );

    // Harbor's trailing controls: server select, library select, genre,
    // sort, direction, sync.
    final barTrailing = <Widget>[
      _buildLibraryFilterSelect(
        value: _libraryServerFilter,
        options: serverOptions,
        onChanged: (value) => setState(() => _libraryServerFilter = value),
      ),
      _buildLibraryFilterSelect(
        value: _libraryLibraryFilter,
        options: libraryOptions,
        onChanged: (value) => setState(() => _libraryLibraryFilter = value),
      ),
      _LibraryGenreMenu(
        options: _libraryGenreOptions,
        selected: _libraryGenres,
        onToggle: _toggleLibraryGenre,
        onClear: _clearLibraryGenres,
      ),
      _LibrarySortMenu(
        sortKey: _librarySortKey,
        sortDir: _librarySortDir,
        onKeyChanged: (key) {
          setState(() => _librarySortKey = key);
          unawaited(_saveLibraryFilters());
        },
        onDirChanged: (dir) {
          setState(() => _librarySortDir = dir);
          unawaited(_saveLibraryFilters());
        },
      ),
      _buildLibraryDirButton(),
      _buildLibraryServerSyncButton(),
    ];

    widgets
      ..add(
        _buildLibraryFilterBar(
          counts,
          collectionsCount: _libraryCollections.length,
          trailing: barTrailing,
        ),
      )
      ..add(const SizedBox(height: 14));

    // Harbor's Collections view: the pill switches the tab to collections.
    if (_libraryType == 'collections') {
      if (_libraryActiveCollection != null) {
        widgets
          ..add(
            Row(
              children: [
                BouncyButton(
                  onTap: () => setState(() {
                    _libraryActiveCollection = null;
                    _libraryCollectionChildren = null;
                  }),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HarborIcon(
                        HarborIcons.arrow_back_rounded,
                        size: 15,
                        color: Colors.white.withValues(alpha: .8),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'All collections',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white.withValues(alpha: .85),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _libraryActiveCollection!.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          )
          ..add(const SizedBox(height: 14));
        final children = _libraryCollectionChildren;
        if (_libraryCollectionLoading) {
          widgets.add(
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: CircularProgressIndicator(color: cyanColor),
              ),
            ),
          );
        } else if (children == null || children.isEmpty) {
          widgets.add(
            _buildLibraryEmptyState(
              'No titles in this collection',
              HarborIcons.layers_rounded,
            ),
          );
        } else {
          final serverForChildren = servers.firstWhere(
            (candidate) =>
                (candidate.serverId.isEmpty
                    ? candidate.url
                    : candidate.serverId) ==
                _libraryActiveCollection!.connectionId,
            orElse: () => servers.first,
          );
          widgets.add(
            SliverGrid(
              gridDelegate: responsivePosterGridDelegate(
                context,
                phoneCrossAxisCount: 4,
                crossAxisSpacing: 10,
                mainAxisSpacing: 16,
                childAspectRatio: 0.52,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildLibraryServerCard(children[index], [
                  serverForChildren,
                ]),
                childCount: children.length,
              ),
            ),
          );
        }
        return _libraryMediaServersAsSlivers(widgets);
      }
      // The collections grid itself, filtered by server select + query.
      final query = _librarySearch.text.trim().toLowerCase();
      final collections = _libraryCollections
          .where((collection) {
            if (_libraryServerFilter != 'all' &&
                collection.connectionId != _libraryServerFilter) {
              return false;
            }
            if (query.isNotEmpty &&
                !collection.name.toLowerCase().contains(query)) {
              return false;
            }
            return true;
          })
          .toList(growable: false);
      if (collections.isEmpty) {
        widgets.add(
          _buildLibraryEmptyState('No collections', HarborIcons.layers_rounded),
        );
        return _libraryMediaServersAsSlivers(widgets);
      }
      widgets.add(
        SliverGrid(
          gridDelegate: responsivePosterGridDelegate(
            context,
            phoneCrossAxisCount: 4,
            crossAxisSpacing: 10,
            mainAxisSpacing: 16,
            childAspectRatio: 0.62,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) =>
                _buildLibraryCollectionCard(collections[index], servers),
            childCount: collections.length,
          ),
        ),
      );
      return _libraryMediaServersAsSlivers(widgets);
    }

    if (visible.isEmpty) {
      widgets.add(
        _buildLibraryEmptyState('No titles match', HarborIcons.search_rounded),
      );
      return _libraryMediaServersAsSlivers(widgets);
    }
    widgets.add(
      SliverGrid(
        gridDelegate: responsivePosterGridDelegate(
          context,
          phoneCrossAxisCount: 4,
          crossAxisSpacing: 10,
          mainAxisSpacing: 16,
          childAspectRatio: 0.52,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => _buildLibraryServerCard(visible[index], servers),
          childCount: visible.length,
        ),
      ),
    );
    // The grids were appended as slivers; every other widget becomes a
    // single-child sliver.
    return [
      for (final widget in widgets)
        widget is SliverGrid || widget is SliverToBoxAdapter
            ? widget
            : SliverToBoxAdapter(child: widget),
    ];
  }

  // Harbor's collection card: poster, name, server · child count.
  Widget _buildLibraryCollectionCard(
    EmbyIndexCollection collection,
    List<EmbyServerConfig> servers,
  ) {
    final server = servers.firstWhere(
      (candidate) =>
          (candidate.serverId.isEmpty ? candidate.url : candidate.serverId) ==
          collection.connectionId,
      orElse: () => servers.first,
    );
    return BouncyButton(
      scaleFactor: .97,
      onTap: () => _openLibraryCollection(collection),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                color: raisedColor,
                child: collection.posterUrl.isEmpty
                    ? Center(
                        child: HarborIcon(
                          HarborIcons.layers_rounded,
                          size: 26,
                          color: Colors.white.withValues(alpha: .3),
                        ),
                      )
                    : CachedNetworkImage(
                        imageUrl: collection.posterUrl,
                        httpHeaders: {
                          'X-Emby-Token': server.accessToken,
                          'Accept': 'application/json',
                        },
                        fit: BoxFit.cover,
                        placeholder: (_, __) => ColoredBox(color: raisedColor),
                        errorWidget: (_, __, ___) =>
                            ColoredBox(color: raisedColor),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            collection.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          Text(
            server.name +
                (collection.childCount == null
                    ? ''
                    : ' · ' + collection.childCount.toString()),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: Colors.white.withValues(alpha: .45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryServerCard(
    EmbyIndexItem indexItem,
    List<EmbyServerConfig> servers,
  ) {
    final server = servers.firstWhere(
      (candidate) =>
          (candidate.serverId.isEmpty ? candidate.url : candidate.serverId) ==
          indexItem.connectionId,
      orElse: () => servers.first,
    );
    final client = EmbyClient(server);
    final tag = indexItem.posterTag ?? '';
    final posterUrl = tag.isEmpty
        ? ''
        : client.uriFor('Items/${indexItem.itemId}/Images/Primary', {
            'maxWidth': '900',
            'tag': tag,
            'api_key': server.accessToken,
          }).toString();
    final identity = indexItem.identity;
    final mediaOverview = '';
    final libraryItem = EmbyLibraryItem(
      id: indexItem.itemId,
      name: indexItem.title,
      type: indexItem.kind == 'series' ? 'Series' : 'Movie',
      productionYear: indexItem.year,
      primaryImageTag: tag,
      overview: mediaOverview,
      raw: {
        if (identity.tmdbId != null) 'ProviderIds': {'Tmdb': identity.tmdbId},
      },
    );
    final mediaItem = MediaItem(
      id: identity.tmdbId ?? 0,
      title: indexItem.title,
      meta: indexItem.kind == 'series' ? 'SERIES' : 'MOVIE',
      poster: posterUrl,
      backdrop: '',
      isSeries: indexItem.kind == 'series',
    );
    return BouncyButton(
      onTap: () => unawaited(
        openEmbyDetails(
          nestedNavKey.currentContext ?? context,
          server,
          libraryItem,
        ),
      ),
      onLongPress: identity.tmdbId == null
          ? null
          : () => unawaited(showMediaContextMenu(context, mediaItem)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: posterUrl.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: posterUrl,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => ColoredBox(color: raisedColor),
                      errorWidget: (_, __, ___) =>
                          ColoredBox(color: raisedColor),
                    )
                  : ColoredBox(color: raisedColor),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            indexItem.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
          Text(
            '${indexItem.year ?? ''}',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: .45),
            ),
          ),
        ],
      ),
    );
  }

  // Harbor TorboxTab: a flat list of cloud files with a play affordance.
  // Ours lists torrent downloads; complete entries play inline.
  List<Widget> _libraryDownloadsSlivers() {
    final entries = TorrentDownloadManager().entries.value
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    if (entries.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildLibraryDashedPanel(
            icon: HarborIcons.download_rounded,
            title: 'No downloads yet',
            sub: 'Titles you download for offline playback show up here.',
            action: 'Open downloads',
            onAction: () => nestedNavKey.currentState?.push(
              createSmoothRoute(const DownloadsPage()),
            ),
          ),
        ),
      ];
    }
    // A lazy SliverList: the rows build as they scroll into view.
    return [
      SliverList(
        delegate: SliverChildBuilderDelegate(
          (context, index) => _buildLibraryDownloadRow(entries[index]),
          childCount: entries.length,
        ),
      ),
    ];
  }

  Widget _buildLibraryDownloadRow(TorrentDownloadEntry entry) {
    final complete = entry.status == 'complete';
    final progress = entry.fileSize > 0
        ? (entry.receivedBytes / entry.fileSize).clamp(0.0, 1.0)
        : 0.0;
    String size(int bytes) => bytes <= 0
        ? ''
        : '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: BouncyButton(
        scaleFactor: .99,
        onTap: complete
            ? () => nestedNavKey.currentState?.push(
                createInstantPlayerRoute(
                  PlayerPage(
                    item: entry.item,
                    mediaUrl: entry.path,
                    watchKey: entry.watchKey,
                    watchVideoId: entry.videoId,
                    watchSourceType: 'download',
                    watchFileName: entry.fileName,
                    initialPosition:
                        WatchProgressManager().find(entry.watchKey) == null
                        ? Duration.zero
                        : Duration(
                            seconds: WatchProgressManager()
                                .find(entry.watchKey)!
                                .positionSeconds,
                          ),
                  ),
                ),
              )
            : () {},
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: .09)),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 42,
                  height: 62,
                  child: entry.item.poster.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: entry.item.poster,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: raisedColor),
                        )
                      : ColoredBox(color: raisedColor),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      entry.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: .45),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: complete ? 1 : progress,
                        minHeight: 4,
                        backgroundColor: Colors.white.withValues(alpha: .1),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          complete ? cyanColor : violetColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      complete
                          ? 'Complete • ${size(entry.fileSize)}'
                          : '${entry.status} • ${(progress * 100).toStringAsFixed(0)}% • '
                                '${size(entry.receivedBytes)} / ${size(entry.fileSize)}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: .5),
                      ),
                    ),
                  ],
                ),
              ),
              if (complete) ...[
                const SizedBox(width: 10),
                HarborIcon(
                  HarborIcons.play_circle_fill_rounded,
                  size: 30,
                  color: Colors.white.withValues(alpha: .85),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Harbor dashed empty panel (rounded-2xl border-dashed edge-soft).
  Widget _buildLibraryDashedPanel({
    required String icon,
    required String title,
    required String sub,
    required String action,
    required VoidCallback? onAction,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .03),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Column(
        children: [
          HarborIcon(
            icon,
            size: 32,
            color: Colors.white.withValues(alpha: .35),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.white.withValues(alpha: .55),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          BouncyButton(
            scaleFactor: .97,
            onTap: onAction ?? () {},
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                action,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.black,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLibraryEmptyState(String message, String icon) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .05),
                shape: BoxShape.circle,
              ),
              child: HarborIcon(
                icon,
                size: 30,
                color: Colors.white.withValues(alpha: .4),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: .8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Harbor calendar rail on the library page: upcoming episodes for the
  /// next 7 days, one poster tile each; opens the full calendar.
  Widget _buildUpcomingRail() {
    if (_upcomingLoading && _upcomingEntries.isEmpty) {
      return const SizedBox.shrink();
    }
    if (_upcomingEntries.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'AIRING THIS WEEK',
              style: TextStyle(
                color: cyanColor,
                fontSize: 9,
                letterSpacing: 2.2,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            BouncyButton(
              onTap: () => nestedNavKey.currentState?.push(
                createSmoothRoute(const CalendarPage()),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Calendar',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .55),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 3),
                  HarborIcon(
                    HarborIcons.arrow_forward_rounded,
                    size: 13,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: isTvLayoutActive(context) ? 176 : 152,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _upcomingEntries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final entry = _upcomingEntries[index];
              final poster = _upcomingPosters[entry.tmdbId];
              final aired = DateTime.tryParse(entry.airDate) ?? now;
              final days = aired.difference(now).inDays;
              final dayLabel = days <= 0
                  ? 'TODAY'
                  : aired.weekday == 6 || aired.weekday == 7
                  ? 'SAT/SUN'
                  : const [
                      'MON',
                      'TUE',
                      'WED',
                      'THU',
                      'FRI',
                      'SAT',
                      'SUN',
                    ][aired.weekday - 1];
              return BouncyButton(
                onTap: () => nestedNavKey.currentState?.push(
                  createSmoothRoute(const CalendarPage()),
                ),
                child: SizedBox(
                  width: isTvLayoutActive(context) ? 108 : 92,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: isTvLayoutActive(context) ? 126 : 106,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .1),
                          ),
                          color: Colors.white.withValues(alpha: .04),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (poster != null)
                              Image.network(
                                frameBuilder: harborImageFade(),

                                poster,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    _upcomingFallbackIcon(),
                              )
                            else
                              _upcomingFallbackIcon(),
                            PositionedDirectional(
                              top: 6,
                              start: 6,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: .66),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  dayLabel,
                                  style: TextStyle(
                                    color: days <= 0 ? cyanColor : Colors.white,
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: .6,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'S${entry.season ?? 0} · E${entry.episode ?? 0}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .45),
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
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

  Widget _upcomingFallbackIcon() => Center(
    child: HarborIcon(HarborIcons.tv_rounded, size: 22, color: Colors.white24),
  );
}
