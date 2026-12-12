part of 'home.dart';

// Library filter bar, selects, sort controls and grouping.
extension _HomeLibraryFilter on _NextHubHomeState {
  // Harbor FilterBar + virtual grid of WatchlistCards. The grids are
  // slivers: the outer CustomScrollView lays them out lazily, exactly
  // like home's rows.
  List<Widget> _libraryPosterSlivers(
    List<MediaItem> items, {
    bool showAiringRail = false,
  }) {
    final counts = _libraryCounts(items);
    bool hasGenre(MediaItem item) {
      if (_libraryGenres.isEmpty) return true;
      final meta = item.id > 0 ? TmdbMetaCache().get(item.id) : null;
      return meta?.genres.any(_libraryGenres.contains) ?? false;
    }

    final genreFiltered = items.where(hasGenre).toList(growable: false);
    final filtered = _applyLibrarySort(_libraryApplyFilter(genreFiltered));
    final isWatchlist = _libraryTab == 'watchlist';
    final isHistory = _libraryTab == 'history';
    // Harbor's trailing order: [HistoryViewToggle] [SortControl]
    // [ViewModeToggle (recent only)]. The library tab carries the same
    // SortControl + ViewModeToggle; the genre menu lives on the Local tab.
    final sortRecent = _librarySortKey == 'added';
    final List<Widget> barTrailing = [
      if (isHistory)
        _buildLibraryHistoryViewToggle(
          () => _setLibraryHistoryView('posters'),
          () => _setLibraryHistoryView('episodes'),
        ),
      _buildLibrarySegmentedSort(),
      if (sortRecent && (isWatchlist || isHistory || _libraryTab == 'library'))
        _buildLibraryViewModeToggle(
          isHistory ? _libraryHistoryFlat : _libraryWatchlistFlat,
          () => isHistory
              ? _setLibraryHistoryFlat(!_libraryHistoryFlat)
              : _setLibraryWatchlistFlat(!_libraryWatchlistFlat),
        ),
    ];
    // Harbor's date source per item: My Box `addedAt`, the Trakt watchlist's
    // `listed_at`, and watch-progress `updatedAt` for the played rows.
    int? watchDateOf(MediaItem item) {
      if (item.id > 0) {
        final saved = MyBoxManager().addedAt[item.id];
        if (saved != null) return saved;
        final listed = traktWatchlistListedAt[item.id];
        if (listed != null) return listed;
      }
      for (final entry in WatchProgressManager().entries.value) {
        final matches = item.id > 0
            ? entry.item.id == item.id
            : entry.item.title == item.title;
        if (matches) return entry.updatedAt;
      }
      return null;
    }

    final widgets = <Widget>[
      SliverToBoxAdapter(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildLibraryFilterBar(counts, trailing: barTrailing),
            const SizedBox(height: 10),
            if (isWatchlist || _libraryTab == 'library')
              // Harbor's watchlist/library subtitle: per-source counts.
              _buildLibraryWatchlistSubtitle()
            else if (isHistory)
              _buildLibraryCountRow(
                filtered.length,
                trailing: _buildLibraryRefreshButton(
                  onTap: () => _refreshLibraryHistory(),
                ),
              ),
            const SizedBox(height: 10),
            if (filtered.isEmpty)
              _buildLibraryEmptyState(
                _libraryTab == 'watchlist'
                    ? (TraktService.instance.isAuthenticated
                          ? 'Your watchlist is empty'
                          : 'Connect Trakt or save titles to My Box')
                    : _libraryTab == 'history'
                    ? 'Nothing watched yet'
                    : _libraryTab == 'favorites'
                    ? 'No favorites yet'
                    : 'Your library is empty',
                _libraryTab == 'watchlist'
                    ? HarborIcons.bookmark_border_rounded
                    : _libraryTab == 'history'
                    ? HarborIcons.schedule_rounded
                    : _libraryTab == 'favorites'
                    ? HarborIcons.star_border_rounded
                    : HarborIcons.local_library_rounded,
              ),
          ],
        ),
      ),
    ];
    if (filtered.isNotEmpty) {
      if (isHistory && _libraryHistoryView == 'episodes') {
        // Harbor's Episodes view: every episode entry as a wide card, in the
        // same date groups.
        final episodes = WatchProgressManager().entries.value
            .where(
              (entry) =>
                  entry.seasonNumber != null && entry.episodeNumber != null,
            )
            .where(_libraryHistoryEpisodeMatches)
            .toList(growable: false);
        final episodeFiltered = episodes
            .where(
              (entry) => filtered.any(
                (item) => item.title == (entry.seriesTitle ?? entry.item.title),
              ),
            )
            .toList(growable: false);
        final groups = _librarySortedGroups<WatchProgressEntry>(
          episodeFiltered,
          dateOf: _libraryEntryDate,
          flat: _libraryHistoryFlat,
        );
        widgets.addAll(_buildLibraryEpisodesSlivers(groups));
      } else if (isHistory) {
        // Harbor groups history posters by their watched date: keep the
        // deduped entries (not just their items) so the buckets are real.
        final seen = <String>{};
        final entries = <WatchProgressEntry>[];
        for (final entry in WatchProgressManager().entries.value) {
          final key = entry.item.id > 0
              ? 'id:${entry.item.id}'
              : 't:${entry.item.title}';
          if (!seen.add(key)) continue;
          if (!filtered.any(
            (item) => item.title == (entry.seriesTitle ?? entry.item.title),
          )) {
            continue;
          }
          entries.add(entry);
        }
        final groups = _librarySortedGroups<WatchProgressEntry>(
          entries,
          dateOf: _libraryEntryDate,
          flat: _libraryHistoryFlat,
        );
        widgets.addAll(
          _buildLibraryGroupedPosterSlivers([
            for (final group in groups)
              LibraryGroup(group.rank, group.label, [
                for (final entry in group.items) entry.item,
              ]),
          ]),
        );
      } else {
        final groups = _librarySortedGroups<MediaItem>(
          filtered,
          dateOf: watchDateOf,
          flat: _libraryWatchlistFlat,
        );
        widgets.addAll(_buildLibraryGroupedPosterSlivers(groups));
      }
    }
    if (showAiringRail && _upcomingEntries.isNotEmpty) {
      widgets.add(
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [const SizedBox(height: 20), _buildUpcomingRail()],
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _buildLibraryFilterBar(
    (int, int, int) counts, {
    List<Widget> trailing = const [],
    int? collectionsCount,
  }) {
    final (all, movies, series) = counts;
    final wide = isTvLayoutActive(context);
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .06),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: .1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildLibraryFilterPill('All', 'all', all),
              _buildLibraryFilterPill('Movies', 'movie', movies),
              _buildLibraryFilterPill('Shows', 'series', series),
              // Harbor's Collections pill (media-servers tab only).
              if (collectionsCount != null)
                _buildLibraryFilterPill(
                  'Collections',
                  'collections',
                  collectionsCount,
                ),
            ],
          ),
        ),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 420 : 240),
          child: SizedBox(
            width: wide ? 420 : 240,
            child: BpTypedField(
              controller: _librarySearch,
              onChanged: (_) => setState(() {}),
              style: const TextStyle(fontSize: 13, color: Colors.white),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search title…',
                hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: .35),
                  fontSize: 13,
                ),
                prefixIcon: HarborIcon(
                  HarborIcons.search_rounded,
                  size: 17,
                  color: Colors.white.withValues(alpha: .4),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 36),
                filled: true,
                fillColor: Colors.white.withValues(alpha: .06),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: .12),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: .12),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(999),
                  borderSide: BorderSide(
                    color: Colors.white.withValues(alpha: .3),
                  ),
                ),
              ),
            ),
          ),
        ),
        ...trailing,
      ],
    );
  }

  // Harbor's FilterSelect: pill trigger opening the held-menu dropdown.
  Widget _buildLibraryFilterSelect({
    required String value,
    required Map<String, String> options,
    required ValueChanged<String> onChanged,
  }) {
    final selectedLabel = options[value] ?? options['all'] ?? '';
    return Builder(
      builder: (pillContext) => BouncyButton(
        scaleFactor: .97,
        onTap: () {
          unawaited(
            showHeldContextMenu<String>(
              pillContext,
              belowAnchor: true,
              items: [
                for (final entry in options.entries)
                  SpringMenuItem(
                    entry.key,
                    entry.value,
                    entry.key == value
                        ? HarborIcons.check_rounded
                        : HarborIcons.radio_button_unchecked_rounded,
                    accent: entry.key == value,
                  ),
              ],
            ).then((selected) {
              if (selected != null) onChanged(selected);
            }),
          );
        },
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: .1)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                selectedLabel,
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
      ),
    );
  }

  // Harbor's sort-direction toggle beside the sort menu.
  Widget _buildLibraryDirButton() {
    final asc = _librarySortDir == 'asc';
    return BouncyButton(
      scaleFactor: .95,
      onTap: () {
        setState(() => _librarySortDir = asc ? 'desc' : 'asc');
        unawaited(_saveLibraryFilters());
      },
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: HarborIcon(
          asc
              ? HarborIcons.arrow_upward_rounded
              : HarborIcons.arrow_downward_rounded,
          size: 15,
          color: Colors.white.withValues(alpha: .8),
        ),
      ),
    );
  }

  // Harbor's SortControl: the Recent / A-Z / Year segmented control used by
  // the watchlist and history tabs.
  Widget _buildLibrarySegmentedSort() {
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
          for (final option in const [
            ('added', 'Recent'),
            ('title', 'A-Z'),
            ('year', 'Year'),
          ])
            _buildLibrarySegmentPill(option.$1, option.$2),
        ],
      ),
    );
  }

  Widget _buildLibrarySegmentPill(String key, String label) {
    final active = _librarySortKey == key;
    return BouncyButton(
      scaleFactor: 1,
      onTap: () {
        setState(() => _librarySortKey = key);
        unawaited(_saveLibraryFilters());
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? Colors.black : Colors.white.withValues(alpha: .6),
          ),
        ),
      ),
    );
  }

  // Harbor's RefreshButton (shared.tsx): circular refresh, spinning while
  // its work runs.
  Widget _buildLibraryRefreshButton({
    required VoidCallback onTap,
    bool spinning = false,
  }) {
    return BouncyButton(
      scaleFactor: .95,
      onTap: spinning ? () {} : onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: .1)),
        ),
        child: spinning
            ? const Padding(
                padding: EdgeInsets.all(9),
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : HarborIcon(
                HarborIcons.refresh_rounded,
                size: 15,
                color: Colors.white.withValues(alpha: .8),
              ),
      ),
    );
  }

  // Harbor's per-tab count row: "n items" under the filter bar.
  Widget _buildLibraryCountRow(int count, {Widget? trailing}) {
    return Row(
      children: [
        Text(
          count == 1 ? '1 item' : '$count items',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Colors.white.withValues(alpha: .55),
          ),
        ),
        const Spacer(),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _buildLibraryFilterPill(String label, String type, int count) {
    final active = _libraryType == type;
    return BouncyButton(
      scaleFactor: 1,
      onTap: () => setState(() => _libraryType = type),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active
                    ? Colors.black
                    : Colors.white.withValues(alpha: .6),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active
                    ? Colors.black.withValues(alpha: .55)
                    : Colors.white.withValues(alpha: .3),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Harbor's grouped library grids (shared.tsx GroupedGrid + groupByDate) and
  // the view-mode toggles from watchlist-tab.tsx / history-tab.tsx.
  // ---------------------------------------------------------------------------

  // History entries for the Episodes view: every episode row (not deduped).
  bool _libraryHistoryEpisodeMatches(WatchProgressEntry entry) {
    final query = _librarySearch.text.trim().toLowerCase();
    final title =
        (entry.seriesTitle?.isNotEmpty == true
                ? entry.seriesTitle!
                : entry.item.title)
            .toLowerCase();
    if (_libraryType == 'movie' && entry.item.isSeries) return false;
    if (_libraryType == 'series' && !entry.item.isSeries) return false;
    if (query.isNotEmpty && !title.contains(query)) return false;
    if (_libraryGenres.isNotEmpty) {
      final meta = entry.item.id > 0
          ? TmdbMetaCache().get(entry.item.id)
          : null;
      if (!(meta?.genres.any(_libraryGenres.contains) ?? false)) return false;
    }
    return true;
  }

  (int, String) _libraryBucketFor(int? ms) {
    if (ms == null) return (1000, 'No date');
    final now = DateTime.now().millisecondsSinceEpoch;
    final days = (now - ms) / 86400000;
    if (days < 1) return (0, 'Today');
    if (days < 7) return (1, 'This week');
    if (days < 30) return (2, 'This month');
    final year = DateTime.fromMillisecondsSinceEpoch(ms).year;
    final thisYear = DateTime.now().year;
    return (10 + (thisYear - year), '$year');
  }

  int _libraryEntryDate(WatchProgressEntry entry) => entry.updatedAt;

  List<LibraryGroup<T>> _librarySortedGroups<T>(
    List<T> entries, {
    int? Function(T)? dateOf,
    bool flat = false,
  }) {
    if (_librarySortKey == 'title') {
      String titleOf(T e) =>
          e is MediaItem ? e.title : (e as WatchProgressEntry).item.title;
      final items = [...entries]
        ..sort(
          (a, b) =>
              titleOf(a).toLowerCase().compareTo(titleOf(b).toLowerCase()),
        );
      return [LibraryGroup(0, 'A to Z', items)];
    }
    if (_librarySortKey == 'year') {
      int yearOf(T e) {
        final date = e is MediaItem
            ? e.releaseDate
            : (e as WatchProgressEntry).item.releaseDate;
        return int.tryParse(date.length >= 4 ? date.substring(0, 4) : '') ?? 0;
      }

      final items = [...entries]
        ..sort((a, b) => yearOf(b).compareTo(yearOf(a)));
      return [LibraryGroup(0, 'By year', items)];
    }
    // Recent: Grouped buckets the entries by date; One list is a single group.
    if (dateOf == null) {
      return [
        LibraryGroup(1000, 'No date', [...entries]),
      ];
    }
    if (flat) {
      final items = [...entries]
        ..sort(
          (a, b) =>
              (dateOf(b) ?? -(1 << 62)).compareTo(dateOf(a) ?? -(1 << 62)),
        );
      return [LibraryGroup(0, 'Everything', items)];
    }
    final groups = <String, LibraryGroup<T>>{};
    final sorted = [...entries]
      ..sort(
        (a, b) => (dateOf(b) ?? -(1 << 62)).compareTo(dateOf(a) ?? -(1 << 62)),
      );
    for (final entry in sorted) {
      final (rank, label) = _libraryBucketFor(dateOf(entry));
      final group = groups.putIfAbsent(
        label,
        () => LibraryGroup(rank, label, <T>[]),
      );
      group.items.add(entry);
    }
    final list = groups.values.toList()
      ..sort((a, b) => a.rank.compareTo(b.rank));
    return list;
  }
}
