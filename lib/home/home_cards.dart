part of 'home.dart';

// Poster cards, category bar, continue-watching cards and shared widgets.
extension _HomeCards on _NextHubHomeState {
  Widget _collectionHeaderCard({
    required String collectionTitle,
    required List<MediaItem> fullList,
    required double width,
  }) {
    final backdrop = fullList.isNotEmpty ? fullList[0].backdrop : '';
    return BouncyButton(
      onTap: () => _openCollectionPage(collectionTitle, fullList),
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
        if (action != null && context.mounted) {
          _openCollectionPage(collectionTitle, fullList);
        }
      },
      child: Container(
        width: width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B1F4D), Color(0xFF141527)],
          ),
          border: Border.all(color: cyanColor.withValues(alpha: 0.4)),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Opacity(
                  opacity: 0.35,
                  child: backdrop.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: backdrop,
                          fit: BoxFit.cover,
                          errorWidget: (_, __, ___) => const SizedBox(),
                        )
                      : const SizedBox(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HarborIcon(
                    HarborIcons.auto_awesome_motion_rounded,
                    color: cyanColor,
                    size: 26,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    collectionTitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 10 * tabletTvOrOptimizedMediaScale(context),
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${fullList.length} TITLES',
                    style: TextStyle(
                      fontSize: 8 * tabletTvOrOptimizedMediaScale(context),
                      color: cyanColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openCollectionPage(
    String title,
    List<MediaItem> list, {
    bool ranked = false,
    MediaPageFetcher? fetchPage,
  }) {
    nestedNavKey.currentState!.push(
      createSmoothRoute(
        CollectionExplorerPage(
          title: title,
          items: list,
          ranked: ranked,
          fetchPage: fetchPage,
        ),
      ),
    );
  }

  Widget _mediaPosterCard(
    MediaItem item, {
    required double width,
    String? badge,
    bool compactCaption = false,
  }) {
    final isTabletTv = isTvLayoutActive(context);
    final scale = tabletTvOrOptimizedMediaScale(context);
    final useTvSeriesCard =
        mediaDisplayPreferencesNotifier.value.cardStyle == PosterCardStyle.tv &&
        item.isSeries &&
        item.backdrop.isNotEmpty;
    return BouncyButton(
      scaleFactor: isTabletTv ? .975 : .94,
      pressDuration: isTabletTv
          ? const Duration(milliseconds: 170)
          : const Duration(milliseconds: 140),
      pressCurve: isTabletTv ? Curves.easeOutCubic : Curves.easeInOut,
      onTap: () {
        _openMediaDetails(item);
      },
      onLongPress: () => unawaited(
        showMediaContextMenu(
          context,
          item,
          onDetails: () => _openMediaDetails(item),
        ),
      ),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(
                      mediaDisplayPreferencesNotifier.value.cornerRadius,
                    ),
                    child: item.poster.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl:
                                mediaDisplayPreferencesNotifier
                                            .value
                                            .cardStyle ==
                                        PosterCardStyle.tv &&
                                    item.isSeries &&
                                    item.backdrop.isNotEmpty
                                ? item.backdrop
                                : item.poster,
                            fit: BoxFit.cover,
                            memCacheWidth: isTabletTv ? 420 : 300,
                            memCacheHeight: isTabletTv ? 630 : 450,
                            placeholder: (_, __) =>
                                Container(color: raisedColor),
                            errorWidget: (_, __, ___) =>
                                Container(color: raisedColor),
                          )
                        : Container(color: raisedColor),
                  ),

                  Positioned(
                    top: 5,
                    right: 5,
                    child: LocalMediaBadge(item: item),
                  ),

                  if (useTvSeriesCard)
                    Positioned(
                      left: 7,
                      right: 7,
                      bottom: 28,
                      child: SeriesLogoArtwork(
                        item: item,
                        maxHeight: 24 * scale,
                      ),
                    ),

                  if (badge != null)
                    Positioned(
                      top: 5,
                      left: 5,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6 * scale,
                          vertical: 3 * scale,
                        ),
                        decoration: BoxDecoration(
                          color: cyanColor.withValues(alpha: .93),
                          borderRadius: BorderRadius.circular(6 * scale),
                          boxShadow: const [
                            BoxShadow(color: Colors.black45, blurRadius: 5),
                          ],
                        ),
                        child: Text(
                          badge,
                          style: TextStyle(
                            color: const Color(0xFF11131A),
                            fontSize: 7.5 * scale,
                            fontWeight: FontWeight.w900,
                            letterSpacing: .25,
                          ),
                        ),
                      ),
                    ),

                  PosterRatingBadge(item: item),
                ],
              ),
            ),
            SizedBox(height: compactCaption ? 4 : (isTabletTv ? 8 : 5)),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: compactCaption ? TextAlign.center : TextAlign.start,
              style: TextStyle(
                fontSize: (compactCaption ? 9 : (isTabletTv ? 12 : 10)) * scale,
                fontWeight: compactCaption ? FontWeight.w600 : FontWeight.w800,
                color: compactCaption
                    ? Colors.white.withValues(alpha: .72)
                    : null,
              ),
            ),
            if (!compactCaption) ...[
              SizedBox(height: isTabletTv ? 4 : 2),
              Text(
                item.meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: (isTabletTv ? 9 : 7.5) * scale,
                  color: Colors.white54,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBar() {
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final selected = selectedCategory == i;
          return BouncyButton(
            onTap: () {
              setState(() => selectedCategory = i);
              if (i == 1 || i == 2) _selectTab(i);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: selected
                    ? const LinearGradient(
                        colors: [Color(0xFF9B70FF), Color(0xFF5C9FFF)],
                      )
                    : null,
                color: selected ? null : Colors.white.withValues(alpha: .045),
                border: Border.all(
                  color: Colors.white.withValues(alpha: selected ? .24 : .09),
                ),
              ),
              child: Text(
                categories[i],
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  color: selected ? Colors.white : Colors.white70,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildContinueWatching({double? inset}) {
    final list = WatchProgressManager().entries.value
        .where((entry) => !CwDismissStore().isDismissed(entry))
        .take(20)
        .toList(growable: false);
    if (list.isEmpty) {
      // Harbor CWSection empty state: dashed placeholder using the row's space.
      final isTabletTv = isTvLayoutActive(context);
      final scale = tabletTvOrOptimizedMediaScale(context);
      return Padding(
        padding: EdgeInsets.fromLTRB(
          inset ?? tvRailInset(context, isTabletTv),
          4,
          tabletTvOrOptimizedRowClipInset(context),
          6,
        ),
        child: Container(
          height: (isTabletTv ? 120 : 96) * scale,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16 * scale),
            border: Border.all(color: Colors.white.withValues(alpha: .16)),
          ),
          child: Text(
            'Nothing in progress yet. Press Play on something.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5 * scale,
              color: Colors.white.withValues(alpha: .5),
            ),
          ),
        ),
      );
    }
    final isTabletTv = isTvLayoutActive(context);
    final scale = tabletTvOrOptimizedMediaScale(context);
    // Harbor CW row: 260px landscape cards.
    final cardWidth = (isTabletTv ? 280.0 : 240.0) * scale;
    final cardHeight = cardWidth * 9 / 16 + 40 * scale;

    return SizedBox(
      height: cardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          inset ?? tvRailInset(context, isTabletTv),
          0,
          tabletTvOrOptimizedRowClipInset(context),
          0,
        ),
        itemCount: list.length,
        separatorBuilder: (_, __) =>
            SizedBox(width: (isTabletTv ? 18 : 12) * scale),
        itemBuilder: (_, index) => SizedBox(
          width: cardWidth,
          child: _continueWatchingPosterCard(
            list[index],
            scale: scale,
            width: cardWidth,
          ),
        ),
      ),
    );
  }

  Widget _continueWatchingPosterCard(
    WatchProgressEntry progress, {
    required double scale,
    required double width,
  }) {
    final item = progress.item;
    final menuItem = progress.seriesTitle?.isNotEmpty == true && item.isSeries
        ? MediaItem(
            id: item.id,
            title: progress.seriesTitle!,
            meta: item.meta,
            poster: item.poster,
            backdrop: item.backdrop,
            isSeries: true,
            overview: item.overview,
            rating: item.rating,
            releaseDate: item.releaseDate,
          )
        : item;
    final isTabletTv = isTvLayoutActive(context);
    final episodeLabel =
        progress.seasonNumber != null && progress.episodeNumber != null
        ? 'S${progress.seasonNumber.toString().padLeft(2, '0')} · E${progress.episodeNumber.toString().padLeft(2, '0')}'
        : null;
    // Harbor pill sub-line: remaining watch time when no episode title.
    final remainingSeconds =
        ((1 - progress.progress.clamp(0, 1)) * progress.durationSeconds)
            .round();
    final remaining = remainingSeconds > 0
        ? () {
            final minutes = (remainingSeconds / 60).round();
            if (minutes < 60) return '${minutes < 1 ? 1 : minutes}m left';
            final hours = minutes ~/ 60;
            final mins = minutes % 60;
            return mins == 0 ? '${hours}h left' : '${hours}h ${mins}m left';
          }()
        : null;
    final cardWidth = width;
    final imageHeight = cardWidth * 9 / 16;

    // The dismiss control overlays the artwork from OUTSIDE the card's
    // BouncyButton: BouncyButton fires from onTapUp, which reaches both
    // gesture detectors before the tap arena resolves, so a nested X would
    // open the source picker alongside the dismissal.
    return Stack(
      children: [
        BouncyButton(
          scaleFactor: isTabletTv ? .985 : .97,
          pressDuration: const Duration(milliseconds: 150),
          pressCurve: Curves.easeOutCubic,
          onTap: () => unawaited(resumeWatchProgress(context, progress)),
          onLongPress: () => unawaited(
            showMediaContextMenu(
              context,
              menuItem,
              progress: progress,
              videoId: progress.catalogVideoId,
              onDetails: () => _openMediaDetails(menuItem),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12 * scale),
                child: SizedBox(
                  height: imageHeight,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ContinueWatchingArtwork(
                        progress: progress,
                        width: isTabletTv ? 720 : 520,
                      ),
                      // Harbor inset vignette.
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Color(0x0F000000),
                              Color(0xB3000000),
                            ],
                            stops: [0, .55, 1],
                          ),
                        ),
                      ),
                      // Harbor pill: play icon + SxxEyy · time left.
                      Positioned(
                        left: 8 * scale,
                        bottom: 8 * scale,
                        child: Container(
                          constraints: BoxConstraints(
                            maxWidth: cardWidth - 16 * scale,
                          ),
                          padding: EdgeInsets.symmetric(
                            horizontal: 8 * scale,
                            vertical: 4 * scale,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .92),
                            borderRadius: BorderRadius.circular(6 * scale),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              HarborIcon(
                                HarborIcons.play_arrow_rounded,
                                size: 12 * scale,
                                color: Colors.white,
                              ),
                              if (episodeLabel != null) ...[
                                SizedBox(width: 4 * scale),
                                Text(
                                  episodeLabel,
                                  style: TextStyle(
                                    fontSize: 10.5 * scale,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                              if (episodeLabel != null && remaining != null)
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 4 * scale,
                                  ),
                                  child: Text(
                                    '·',
                                    style: TextStyle(
                                      fontSize: 10.5 * scale,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ),
                              if (remaining != null)
                                Flexible(
                                  child: Text(
                                    remaining,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5 * scale,
                                      color: Colors.white.withValues(alpha: .7),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: LinearProgressIndicator(
                          value: progress.progress,
                          minHeight: 3,
                          backgroundColor: Colors.white.withValues(alpha: .28),
                          color: cyanColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: 9 * scale),
              // Harbor: 13px medium title line under the art.
              Text(
                progress.seriesTitle?.isNotEmpty == true
                    ? progress.seriesTitle!
                    : item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13 * scale,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: .92),
                ),
              ),
            ],
          ),
        ),
        // Harbor's dismiss control: a small circle with an X at the
        // artwork's top-right corner, outside the card's tap handler.
        Positioned(
          top: 6 * scale,
          right: 6 * scale,
          child: CwDismissButton(progress: progress, size: 28 * scale),
        ),
      ],
    );
  }

  void _openContinueWatchingPage() {
    nestedNavKey.currentState?.push(
      createSmoothRoute(const _ContinueWatchingPage()),
    );
  }

  Widget _buildLibraryCard({
    required String title,
    required String subtitle,
    required String icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return BouncyButton(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.045),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.05),
              blurRadius: 20,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                shape: BoxShape.circle,
                border: Border.all(color: color.withValues(alpha: 0.4)),
              ),
              child: HarborIcon(icon, color: color, size: 28),
            ),
            const Spacer(),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 10,
                color: Colors.white54,
                height: 1.4,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscoverCard() => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      color: const Color(0xAA201B35),
      border: Border.all(color: violetColor.withValues(alpha: .28)),
    ),
    child: Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: LinearGradient(colors: [violetColor, pinkColor]),
          ),
          child: const HarborIcon(
            HarborIcons.auto_awesome_rounded,
            color: Colors.white,
            size: 20,
          ),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'A universe of entertainment',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 3),
              Text(
                'Movies, series and new worlds — all in one hub.',
                style: TextStyle(fontSize: 9, color: Colors.white60),
              ),
            ],
          ),
        ),
        const HarborIcon(
          HarborIcons.chevron_right_rounded,
          color: Colors.white70,
          size: 20,
        ),
      ],
    ),
  );

  Widget _sectionHeading(String title, String action, {VoidCallback? onTap}) =>
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
              ),
            ),
          ),
          if (onTap != null)
            BouncyButton(
              onTap: onTap,
              child: Text(
                action,
                style: TextStyle(
                  fontSize: 8.5,
                  color: cyanColor,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
            )
          else
            Text(
              action,
              style: TextStyle(
                fontSize: 8.5,
                color: cyanColor,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
              ),
            ),
        ],
      );

  Widget _roundIcon(String icon, {required VoidCallback onTap}) => BouncyButton(
    onTap: onTap,
    child: Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: .07),
        border: Border.all(color: Colors.white.withValues(alpha: .15)),
      ),
      child: HarborIcon(
        icon,
        size: 18,
        color: Colors.white.withValues(alpha: .9),
      ),
    ),
  );

  Widget _tag(String text, {bool violet = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: violet ? violetColor.withValues(alpha: .82) : Colors.black45,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white.withValues(alpha: .16)),
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 7.5,
        fontWeight: FontWeight.w900,
        letterSpacing: .7,
      ),
    ),
  );

  Widget _gradientButton(
    String icon,
    String label, {
    required VoidCallback onTap,
  }) => BouncyButton(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(colors: [cyanColor, Color(0xFFB6A2FF)]),
        boxShadow: [
          BoxShadow(color: cyanColor.withValues(alpha: .12), blurRadius: 10),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HarborIcon(icon, size: 15, color: surfaceColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              color: surfaceColor,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _outlineButton(
    String icon,
    String label, {
    required VoidCallback onTap,
  }) => BouncyButton(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withValues(alpha: .10),
        border: Border.all(color: Colors.white.withValues(alpha: .20)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HarborIcon(icon, size: 14),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    ),
  );

  void _showMessage(String title, String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: surfaceColor,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
