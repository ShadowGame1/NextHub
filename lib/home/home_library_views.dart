part of 'home.dart';

// Library view modes: grouped posters, episodes grid, watchlist cards.
extension _HomeLibraryViews on _NextHubHomeState {
  // Harbor ViewModeToggle: Grouped / One list.
  Widget _buildLibraryViewModeToggle(bool flat, VoidCallback onToggle) {
    Widget pill(String label, bool active, VoidCallback onTap) {
      return BouncyButton(
        scaleFactor: 1,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.black : Colors.white.withValues(alpha: .6),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          pill('Grouped', !flat, () {
            if (flat) onToggle();
          }),
          pill('One list', flat, () {
            if (!flat) onToggle();
          }),
        ],
      ),
    );
  }

  // Harbor HistoryViewToggle: Posters / Episodes.
  Widget _buildLibraryHistoryViewToggle(
    VoidCallback onPosters,
    VoidCallback onEpisodes,
  ) {
    Widget pill(String label, bool active, VoidCallback onTap) {
      return BouncyButton(
        scaleFactor: 1,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.black : Colors.white.withValues(alpha: .6),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .1)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          pill('Posters', _libraryHistoryView == 'posters', onPosters),
          pill('Episodes', _libraryHistoryView == 'episodes', onEpisodes),
        ],
      ),
    );
  }

  // Harbor's watchlist subtitle: the per-source counts row under the toolbar.
  Widget _buildLibraryWatchlistSubtitle() {
    final traktConnected = TraktService.instance.isAuthenticated;
    final parts = <String>[
      if (traktConnected)
        '${(_traktRails?.watchlist ?? const <MediaItem>[]).length} on Trakt'
      else
        'Connect Trakt in Settings to sync',
      '${MyBoxManager().savedItems.length} saved on this device',
      '${_libraryMergedItems().length} in your Stremio library',
    ];
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(
        parts.join(' · '),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: Colors.white.withValues(alpha: .55),
        ),
      ),
    );
  }

  // Harbor GroupedGrid: a section per group with an uppercase header and the
  // item count, then the poster grid.
  List<Widget> _buildLibraryGroupedPosterSlivers(
    List<LibraryGroup<MediaItem>> groups,
  ) {
    PosterRatingsService.prefetch(
      [for (final group in groups) ...group.items].take(40),
    );
    return [
      for (final group in groups) ...[
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      group.label.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.4,
                        color: Colors.white.withValues(alpha: .4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${group.items.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: .28),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        SliverGrid(
          gridDelegate: responsivePosterGridDelegate(
            context,
            phoneCrossAxisCount: 4,
            crossAxisSpacing: 10,
            mainAxisSpacing: 16,
            childAspectRatio: 0.52,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) => _buildLibraryWatchlistCard(group.items[index]),
            childCount: group.items.length,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    ];
  }

  // Harbor EpisodesGrid (history-tab.tsx): the same date groups, rendered as
  // wide episode cards.
  List<Widget> _buildLibraryEpisodesSlivers(
    List<LibraryGroup<WatchProgressEntry>> groups,
  ) {
    return [
      for (final group in groups) ...[
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      group.label.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.4,
                        color: Colors.white.withValues(alpha: .4),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${group.items.length}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: .28),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        SliverGrid(
          gridDelegate: responsivePosterGridDelegate(
            context,
            phoneCrossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
            childAspectRatio: 1.35,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) =>
                _buildLibraryHistoryEpisodeCard(group.items[index]),
            childCount: group.items.length,
          ),
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    ];
  }

  Widget _buildLibraryHistoryEpisodeCard(WatchProgressEntry entry) {
    unawaited(_ensureLibraryEpisodeStill(entry));
    final still = _libraryEpisodeStills[entry.key];
    final remaining = entry.durationSeconds > 0 && entry.progress < 1
        ? () {
            final left = entry.durationSeconds - entry.positionSeconds;
            if (left <= 0) return '';
            return '${(left / 60).round()} min left';
          }()
        : '';
    final stillUrl = still != null && still.isNotEmpty
        ? still
        : (entry.item.backdrop.isNotEmpty
              ? entry.item.backdrop
              : entry.item.poster);
    return BouncyButton(
      onTap: () async {
        if (entry.item.isSeries) {
          await nestedNavKey.currentState?.push(
            createSmoothRoute(SeriesDetailsPage(series: entry.item)),
          );
        } else {
          await nestedNavKey.currentState?.push(
            createSmoothRoute(MovieDetailsPage(movie: entry.item)),
          );
        }
        if (mounted) setState(() {});
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: stillUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: stillUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              ColoredBox(color: raisedColor),
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: raisedColor),
                        )
                      : ColoredBox(color: raisedColor),
                ),
                // The watched progress along the card's bottom edge.
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    height: 3,
                    color: Colors.white.withValues(alpha: .2),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: entry.progress.clamp(0.0, 1.0),
                      child: ColoredBox(color: cyanColor),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 8,
                  child: BouncyButton(
                    scaleFactor: .9,
                    onTap: () {
                      HapticFeedback.lightImpact();
                      unawaited(WatchProgressManager().remove(entry));
                      if (mounted) setState(() {});
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .8),
                        shape: BoxShape.circle,
                      ),
                      child: HarborIcon(
                        HarborIcons.close_rounded,
                        size: 12,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'S${entry.seasonNumber ?? 0} · E${entry.episodeNumber ?? 0}',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: .4,
              color: Colors.white.withValues(alpha: .45),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            entry.seriesTitle?.isNotEmpty == true
                ? entry.seriesTitle!
                : entry.item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
          if (remaining.isNotEmpty)
            Text(
              remaining,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: .45),
              ),
            ),
        ],
      ),
    );
  }

  // Harbor WatchlistCard: 2:3 poster (rounded 12), a filled bookmark badge
  // when saved, then title (13) and release info (11.5) underneath.
  Widget _buildLibraryWatchlistCard(MediaItem item) {
    final saved = MyBoxManager().savedItems.any((entry) => entry.id == item.id);
    return BouncyButton(
      onTap: () async {
        if (item.isSeries) {
          await nestedNavKey.currentState?.push(
            createSmoothRoute(SeriesDetailsPage(series: item)),
          );
        } else {
          await nestedNavKey.currentState?.push(
            createSmoothRoute(MovieDetailsPage(movie: item)),
          );
        }
        if (mounted) setState(() {});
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
                  borderRadius: BorderRadius.circular(12),
                  child: item.poster.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: item.poster,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              ColoredBox(color: raisedColor),
                          errorWidget: (_, __, ___) =>
                              ColoredBox(color: raisedColor),
                        )
                      : ColoredBox(color: raisedColor),
                ),
                if (saved)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .8),
                        shape: BoxShape.circle,
                      ),
                      child: HarborIcon(
                        HarborIcons.bookmark_rounded,
                        size: 12,
                        color: backgroundColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
          Text(
            item.releaseDate.length >= 4
                ? item.releaseDate.substring(0, 4)
                : item.releaseDate,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: .45),
            ),
          ),
        ],
      ),
    );
  }

  // Harbor My Lists tab: one card per Trakt list, tapping opens its items.
  List<Widget> _libraryListsSlivers() {
    if (!TraktService.instance.isAuthenticated) {
      return [
        SliverToBoxAdapter(
          child: _buildLibraryEmptyState(
            'Connect Trakt to see your lists',
            HarborIcons.format_list_bulleted_rounded,
          ),
        ),
      ];
    }
    if (_libraryTraktLists.isEmpty && _libraryListsLoading) {
      return [
        SliverToBoxAdapter(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: CircularProgressIndicator(color: cyanColor),
            ),
          ),
        ),
      ];
    }
    if (_libraryTraktLists.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: _buildLibraryEmptyState(
            'No lists yet',
            HarborIcons.format_list_bulleted_rounded,
          ),
        ),
      ];
    }
    return [
      SliverGrid(
        gridDelegate: responsivePosterGridDelegate(
          context,
          phoneCrossAxisCount: 3,
          crossAxisSpacing: 10,
          mainAxisSpacing: 12,
          childAspectRatio: 1.3,
        ),
        delegate: SliverChildBuilderDelegate((context, index) {
          final list = _libraryTraktLists[index];
          return BouncyButton(
            onTap: () async {
              var items = _libraryTraktListItems[list.traktId];
              if (items == null) {
                final raw = await TraktService.instance.fetchListItems(
                  list.traktId,
                );
                items = await hydrateTraktItems(raw);
                _libraryTraktListItems[list.traktId] = items;
              }
              if (!mounted) return;
              if (items.isEmpty) {
                showAppToast(context, 'This list is empty');
                return;
              }
              nestedNavKey.currentState?.push(
                createSmoothRoute(
                  CollectionExplorerPage(title: list.name, items: items),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .05),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: .1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  HarborIcon(
                    HarborIcons.format_list_bulleted_rounded,
                    size: 20,
                    color: cyanColor,
                  ),
                  const Spacer(),
                  Text(
                    list.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${list.itemCount} titles',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: .5),
                    ),
                  ),
                ],
              ),
            ),
          );
        }, childCount: _libraryTraktLists.length),
      ),
    ];
  }

  // Harbor LocalTab (views/library/local-tab.tsx): FilterBar over the
  // device titles with an Add-folder scan button, then the owned grid.
  List<Widget> _libraryLocalSlivers() {
    final items = _libraryLocalItems;
    final media = <MediaItem>[for (final pair in items) pair.$2];
    final counts = _libraryCounts(media);
    final filtered = _libraryApplyFilter(media);
    final head = <Widget>[
      _buildLibraryFilterBar(
        counts,
        trailing: [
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
          _buildLibraryLocalActions(),
          _buildLibraryLocalSelectButton(),
        ],
      ),
      const SizedBox(height: 14),
      if (_libraryLocalSelectMode) ...[
        _libraryBulkBar(filtered, items),
        const SizedBox(height: 14),
      ],
      if (_libraryLocalLoading && items.isEmpty)
        Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 60),
            child: CircularProgressIndicator(color: cyanColor),
          ),
        )
      else if (items.isEmpty)
        _buildLibraryDashedPanel(
          icon: HarborIcons.storage_rounded,
          title: 'No local files yet',
          sub: 'Scan your device to add media files to your library.',
          action: _libraryLocalScanBusy ? 'Scanning…' : 'Scan device',
          onAction: _libraryLocalScanBusy ? null : _scanLibraryLocal,
        )
      else if (filtered.isEmpty)
        _buildLibraryEmptyState('No titles match', HarborIcons.search_rounded),
    ];
    final widgets = <Widget>[
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: head,
        ),
      ),
    ];
    if (items.isNotEmpty && filtered.isNotEmpty) {
      widgets.add(_buildLibraryLocalGrid(filtered, items));
    }
    return widgets;
  }
}
