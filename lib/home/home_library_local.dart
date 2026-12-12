part of 'home.dart';

// Library local tab: folders modal, bulk select bar, local grid.
extension _HomeLibraryLocal on _NextHubHomeState {
  // ---------------------------------------------------------------------------
  // Harbor's FoldersModal (local-tab/folders-modal.tsx): the Scan device
  // button opens the same modal — the scanned source list with per-source
  // rescan and remove.
  // ---------------------------------------------------------------------------

  void _showLibraryFoldersModal() {
    HapticFeedback.lightImpact();
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .30),
      builder: (dialogContext) => _LibraryFoldersDialog(
        onRescan: () async => _scanLibraryLocal(),
        onRemove: () async {
          // Harbor removes the folder's imported rows; the device scan's rows
          // are every MediaStore entry except torrent downloads (those live
          // in their own storage and re-merge on their own).
          final manager = LocalLibraryManager();
          final downloadPaths = TorrentDownloadManager().entries.value
              .map((download) => download.path)
              .toSet();
          manager.entries.removeWhere(
            (entry) => !downloadPaths.any(entry.location.startsWith),
          );
          await manager.persist();
        },
      ),
    );
  }

  Widget _buildLibraryLocalActions() {
    return BouncyButton(
      scaleFactor: .97,
      onTap: _libraryLocalScanBusy ? () {} : _showLibraryFoldersModal,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_libraryLocalScanBusy)
              SizedBox(
                width: 13,
                height: 13,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white.withValues(alpha: .7),
                ),
              )
            else
              HarborIcon(
                HarborIcons.folder_open_rounded,
                size: 13,
                color: Colors.white.withValues(alpha: .8),
              ),
            const SizedBox(width: 6),
            Text(
              _libraryLocalScanBusy ? 'Scanning…' : 'Scan device',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Colors.white.withValues(alpha: .85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Harbor's Select button: toggles bulk selection mode.
  Widget _buildLibraryLocalSelectButton() {
    final active = _libraryLocalSelectMode;
    return BouncyButton(
      scaleFactor: .97,
      onTap: () {
        setState(() {
          _libraryLocalSelectMode = !active;
          if (!active) _libraryLocalSelection = {};
        });
      },
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? Colors.white : Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              active
                  ? HarborIcons.check_box_outlined
                  : HarborIcons.check_box_outline_blank_rounded,
              size: 13,
              color: active ? Colors.black : Colors.white.withValues(alpha: .8),
            ),
            const SizedBox(width: 6),
            Text(
              active ? 'Done' : 'Select',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active
                    ? Colors.black
                    : Colors.white.withValues(alpha: .85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Harbor's BulkBar: Select all / Invert / Remove / Cancel.
  Widget _libraryBulkBar(
    List<MediaItem> filtered,
    List<(LocalVideoEntry, MediaItem)> items,
  ) {
    final byItem = {for (final pair in items) pair.$2: pair.$1};
    final selectableLocations = <String>{
      for (final item in filtered)
        if (byItem[item] != null) byItem[item]!.location,
    };
    final count = _libraryLocalSelection.length;
    final allSelected =
        selectableLocations.isNotEmpty &&
        _libraryLocalSelection.containsAll(selectableLocations);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .1)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            count == 1 ? '1 selected' : '$count selected',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          _bulkButton(
            icon: HarborIcons.check_box_outlined,
            label: allSelected ? 'Deselect all' : 'Select all',
            onTap: () {
              setState(() {
                _libraryLocalSelection = allSelected
                    ? <String>{}
                    : {...selectableLocations};
              });
            },
          ),
          _bulkButton(
            icon: HarborIcons.swap_horiz_rounded,
            label: 'Invert',
            onTap: () {
              setState(() {
                _libraryLocalSelection = {
                  ...selectableLocations.where(
                    (l) => !_libraryLocalSelection.contains(l),
                  ),
                };
              });
            },
          ),
          const SizedBox(width: 12),
          FilledButton.icon(
            onPressed: count == 0 ? null : () => _removeSelectedLocal(),
            icon: const HarborIcon(
              HarborIcons.delete_outline_rounded,
              size: 15,
            ),
            label: const Text('Remove'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent.withValues(alpha: .9),
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _libraryLocalSelectMode = false;
                _libraryLocalSelection = {};
              });
            },
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Widget _bulkButton({
    required String icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return BouncyButton(
      scaleFactor: .95,
      onTap: onTap,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              icon,
              size: 13,
              color: Colors.white.withValues(alpha: .8),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: .85),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _removeSelectedLocal() async {
    final locations = Set<String>.from(_libraryLocalSelection);
    if (locations.isEmpty) return;
    await LocalLibraryManager().removeEntries(locations);
    if (!mounted) return;
    setState(() {
      _libraryLocalItems = _libraryLocalItems
          .where((pair) => !locations.contains(pair.$1.location))
          .toList(growable: false);
      _libraryLocalSelection = {};
      showAppToast(context, 'Removed ${locations.length} from the library.');
    });
  }

  Widget _buildLibraryLocalGrid(
    List<MediaItem> filtered,
    List<(LocalVideoEntry, MediaItem)> items,
  ) {
    // The filter drops media items; map each back to its local entry.
    final byItem = {for (final pair in items) pair.$2: pair.$1};
    return SliverGrid(
      gridDelegate: responsivePosterGridDelegate(
        context,
        phoneCrossAxisCount: 4,
        crossAxisSpacing: 10,
        mainAxisSpacing: 16,
        childAspectRatio: 0.52,
      ),
      delegate: SliverChildBuilderDelegate((context, index) {
        final item = filtered[index];
        return _buildLibraryLocalCard(item, byItem[item]);
      }, childCount: filtered.length),
    );
  }

  // Harbor OwnedCard: the same WatchlistCard look; unidentified files play
  // directly from disk, identified ones open their details.
  Widget _buildLibraryLocalCard(MediaItem item, LocalVideoEntry? entry) {
    final isUnmatched = item.id == 0 && entry != null;
    if (_libraryLocalSelectMode && entry != null) {
      final selected = _libraryLocalSelection.contains(entry.location);
      return BouncyButton(
        onTap: () {
          setState(() {
            if (selected) {
              _libraryLocalSelection.remove(entry.location);
            } else {
              _libraryLocalSelection.add(entry.location);
            }
          });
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
                  if (selected)
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: selected ? Colors.white : Colors.black38,
                        shape: BoxShape.circle,
                      ),
                      child: HarborIcon(
                        HarborIcons.check_rounded,
                        size: 15,
                        color: selected ? Colors.black : Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: Colors.white),
            ),
          ],
        ),
      );
    }
    return BouncyButton(
      onTap: () async {
        if (isUnmatched) {
          await nestedNavKey.currentState?.push(
            createInstantPlayerRoute(
              PlayerPage(
                item: item,
                mediaUrl: entry.location,
                watchKey: 'local:${entry.location}',
                watchSourceType: 'local',
                watchFileName: entry.fileName,
                subtitleType: item.isSeries ? 'series' : 'movie',
                subtitleVideoId: entry.metadataSource == 'imdb'
                    ? entry.metadataId
                    : null,
                subtitleFileName: entry.fileName,
                subtitleFileSize: entry.sizeBytes,
              ),
            ),
          );
          return;
        }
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
      onLongPress: item.id == 0
          ? null
          : () => unawaited(showMediaContextMenu(context, item)),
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
                if (isUnmatched)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFB443).withValues(alpha: .85),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text(
                        'REVIEW',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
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
                : isUnmatched
                ? 'On this device'
                : '',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: .45),
            ),
          ),
        ],
      ),
    );
  }
}
