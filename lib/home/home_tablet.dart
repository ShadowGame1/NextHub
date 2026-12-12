part of 'home.dart';

// Tablet rows, ranked cards, glass widgets and platform rails.
extension _HomeTabletRows on _NextHubHomeState {
  Widget _buildTabletRowSection({
    required String title,
    required String action,
    required VoidCallback onAction,
    required Widget child,
    Widget? leading,
    double? inset,
  }) {
    final isTabletTv = isTvLayoutActive(context);
    final scale = tabletTvOrOptimizedMediaScale(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              inset ?? tvRailInset(context, isTabletTv),
              isTabletTv ? 28 : 22,
              tabletTvOrOptimizedRowClipInset(context),
              isTabletTv ? 15 : 11,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      if (leading != null) ...[
                        leading,
                        const SizedBox(width: 9),
                      ],
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: (isTabletTv ? 20 : 16) * scale,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                BouncyButton(
                  scaleFactor: .975,
                  pressDuration: const Duration(milliseconds: 170),
                  pressCurve: Curves.easeOutCubic,
                  onTap: onAction,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        action,
                        style: TextStyle(
                          fontSize: (isTabletTv ? 10.5 : 9) * scale,
                          letterSpacing: 1.0,
                          color: cyanColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 5),
                      HarborIcon(
                        HarborIcons.chevron_right_rounded,
                        size: (isTabletTv ? 18 : 15) * scale,
                        color: cyanColor,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 12 * (1 - value)),
          child: child,
        ),
      ),
    );
  }

  Widget _buildTabletPosterRail(
    List<MediaItem> items, {
    bool ranked = false,
    String? badge,
    bool wideSeriesCards = false,
    double? inset,
  }) {
    // Harbor prefetches scores as cards become visible; the caches make the
    // badge appear without the per-card network wait.
    PosterRatingsService.prefetch(items.take(24));
    final size = MediaQuery.sizeOf(context);
    final isTabletTv = isTvLayoutActive(context);
    final posterWidth =
        (isTabletTv
            ? (size.width * .137).clamp(154.0, 190.0).toDouble()
            : (size.width * .31).clamp(108.0, 132.0).toDouble()) *
        mediaDisplayPreferencesNotifier.value.size;
    final preferencesScale = mediaDisplayPreferencesNotifier.value.size;
    final horizontalInset = inset ?? tvRailInset(context, isTabletTv);
    final trailingInset = tabletTvOrOptimizedRowClipInset(context);
    // Harbor: 228:246 rank cell, 20px track gap, poster width is 60%.
    // Keep the ranked cell at Harbor sizing across phone/tablet/TV; don't
    // squeeze ten tiny cards into a wide display.
    const rankGeometryScale = 1.0;
    final rankedGap = 20.0 * preferencesScale;
    final rankedMinCell = 180.0 * preferencesScale;
    final rankedAvailableWidth = size.width - horizontalInset - trailingInset;
    final rankedCellsFit = ranked
        ? ((rankedAvailableWidth + rankedGap) / (rankedMinCell + rankedGap))
              .floor()
              .clamp(1, 10)
        : 1;
    final rankedTileWidth = ranked
        ? (isTabletTv
              ? posterWidth / .60
              : (rankedAvailableWidth - (rankedCellsFit - 1) * rankedGap) /
                    rankedCellsFit)
        : posterWidth / .60;
    final rankPosterWidth = ranked
        ? (isTabletTv ? posterWidth : rankedTileWidth * .60)
        : posterWidth;
    // Harbor's Top 10 always uses portrait poster art, including series.
    // Other rails may switch to landscape series cards based on the user's style.
    final useWideSeriesCards =
        !ranked &&
        mediaDisplayPreferencesNotifier.value.cardStyle == PosterCardStyle.tv &&
        (wideSeriesCards ||
            (items.isNotEmpty && items.every((item) => item.isSeries)));
    final posterHeight =
        rankPosterWidth / (useWideSeriesCards ? 16 / 9 : 2 / 3);
    final rankedTileHeight = rankedTileWidth * (246 / 228);
    final rowHeight = ranked ? rankedTileHeight : posterHeight + 56;
    if (items.isEmpty) return SizedBox(height: rowHeight);
    final visibleItems = items.take(30).toList(growable: false);
    return SizedBox(
      height: rowHeight,
      child: ListView.separated(
        key: PageStorageKey<String>(
          'wide-poster-row-${ranked ? 'ranked-' : ''}${visibleItems.first.id}',
        ),
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(horizontalInset, 0, trailingInset, 0),
        cacheExtent: posterWidth * 2.5,
        itemCount: visibleItems.length,
        separatorBuilder: (_, __) =>
            SizedBox(width: ranked ? rankedGap : (isTabletTv ? 20 : 12)),
        itemBuilder: (context, index) => ranked
            ? _buildTabletRankedCard(
                visibleItems[index],
                index: index,
                posterWidth: rankPosterWidth,
                tileWidth: rankedTileWidth,
                tileHeight: rankedTileHeight,
              )
            : _mediaPosterCard(
                visibleItems[index],
                width: posterWidth,
                badge: badge,
              ),
      ),
    );
  }

  Widget _buildTabletRankedCard(
    MediaItem item, {
    required int index,
    required double posterWidth,
    required double tileWidth,
    required double tileHeight,
  }) {
    final scale = mediaDisplayPreferencesNotifier.value.size;
    final digitFontSize = tileWidth * (230 / 228);
    final rank = index + 1;
    final digitStyle = TextStyle(
      fontSize: digitFontSize,
      height: 1,
      fontFamily: 'HarborRank',
      fontWeight: FontWeight.w600,
      letterSpacing: -digitFontSize * .01,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6 * scale
        ..color = Colors.white.withValues(alpha: .58),
    );
    final digit = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: [0, .12, .54, .82],
      ).createShader(bounds),
      child: rank >= 10
          ? Row(
              mainAxisSize: MainAxisSize.min,
              textDirection: TextDirection.ltr,
              children: [
                Text('1', style: digitStyle),
                Transform.translate(
                  offset: Offset(-digitFontSize * .2, 0),
                  child: Text('0', style: digitStyle),
                ),
              ],
            )
          : Text('$rank', textDirection: TextDirection.ltr, style: digitStyle),
    );
    final captionHeight = 12 * scale * 1.35 + 3 * scale;
    final posterHeight = tileHeight - captionHeight;
    final radius = BorderRadius.circular(12 * scale);
    return SizedBox(
      width: tileWidth,
      height: tileHeight,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: rank == 1 ? tileWidth * .18 : -tileWidth * .03,
            top: 0,
            bottom: captionHeight,
            child: Align(alignment: Alignment.centerLeft, child: digit),
          ),
          Positioned(
            right: 0,
            top: 0,
            width: posterWidth,
            height: posterHeight,
            child: SpringPressable(
              pressScale: .90,
              onTap: () => _openMediaDetails(item),
              onLongPress: () => showMediaContextMenu(
                context,
                item,
                onDetails: () => _openMediaDetails(item),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: radius,
                    child: item.poster.isEmpty
                        ? ColoredBox(color: raisedColor)
                        : CachedNetworkImage(
                            imageUrl: item.poster,
                            fit: BoxFit.cover,
                            memCacheWidth: (posterWidth * 2).round(),
                            errorWidget: (_, __, ___) =>
                                ColoredBox(color: raisedColor),
                          ),
                  ),
                  if (MyBoxManager().isInBox(item.id))
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .78),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white24),
                        ),
                        child: const HarborIcon(
                          HarborIcons.bookmark_rounded,
                          size: 12,
                        ),
                      ),
                    ),
                  PosterRatingBadge(item: item),
                ],
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: posterHeight + 2 * scale,
            width: posterWidth * 1.05,
            child: Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12 * scale,
                height: 1.35,
                color: Colors.white.withValues(alpha: .42),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabletGlassBadge(
    String label, {
    String? icon,
    Color iconColor = Colors.white,
  }) {
    final isTabletTv = isTvLayoutActive(context);
    final radius = BorderRadius.circular(isTabletTv ? 22 : 18);
    return _TabletTvGlassSurface(
      radius: radius,
      padding: EdgeInsets.symmetric(
        horizontal: isTabletTv ? 12 : 9,
        vertical: isTabletTv ? 7 : 5,
      ),
      fallbackDecoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: .15),
            Colors.white.withValues(alpha: .055),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .17),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            HarborIcon(icon, size: isTabletTv ? 14 : 12, color: iconColor),
            SizedBox(width: isTabletTv ? 5 : 4),
          ],
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isTabletTv ? 11 : 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: .2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabletGlassAction(
    String icon,
    String label, {
    required VoidCallback onTap,
    bool primary = false,
  }) {
    final isTabletTv = isTvLayoutActive(context);
    final borderRadius = BorderRadius.circular(isTabletTv ? 28 : 22);
    return BouncyButton(
      scaleFactor: isTabletTv ? .975 : .96,
      pressDuration: Duration(milliseconds: isTabletTv ? 170 : 145),
      pressCurve: Curves.easeOutCubic,
      onTap: onTap,
      child: _TabletTvGlassSurface(
        radius: borderRadius,
        padding: EdgeInsets.symmetric(
          horizontal: isTabletTv ? 21 : 14,
          vertical: isTabletTv ? 12 : 9,
        ),
        fallbackDecoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: primary
                ? [
                    Colors.white.withValues(alpha: .26),
                    Colors.white.withValues(alpha: .12),
                  ]
                : [
                    Colors.white.withValues(alpha: .15),
                    Colors.white.withValues(alpha: .055),
                  ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: primary ? .30 : .18),
          ),
          boxShadow: [
            BoxShadow(
              color: primary
                  ? cyanColor.withValues(alpha: .13)
                  : Colors.black.withValues(alpha: .18),
              blurRadius: primary ? 20 : 15,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              icon,
              size: isTabletTv ? 19 : 16,
              color: primary ? cyanColor : Colors.white,
            ),
            SizedBox(width: isTabletTv ? 8 : 6),
            Text(
              label,
              style: TextStyle(
                fontSize: isTabletTv ? 13 : 11,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabletGlassIconButton(String icon, {required VoidCallback onTap}) {
    final isTabletTv = isTvLayoutActive(context);
    final buttonSize = isTabletTv ? 48.0 : 42.0;
    final iconSize = isTabletTv ? 22.0 : 19.0;
    return BouncyButton(
      scaleFactor: isTabletTv ? .97 : .95,
      pressDuration: Duration(milliseconds: isTabletTv ? 170 : 145),
      pressCurve: Curves.easeOutCubic,
      onTap: onTap,
      child: _TabletTvGlassSurface(
        radius: BorderRadius.circular(24),
        circular: true,
        padding: EdgeInsets.all((buttonSize - iconSize) / 2),
        fallbackDecoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: .15),
              Colors.white.withValues(alpha: .055),
            ],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: .18)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .18),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: HarborIcon(icon, size: iconSize, color: Colors.white),
      ),
    );
  }

  void _openMediaDetails(MediaItem item) {
    if (item.isSeries) {
      nestedNavKey.currentState?.push(
        createSmoothRoute(SeriesDetailsPage(series: item)),
      );
    } else {
      nestedNavKey.currentState?.push(
        createSmoothRoute(MovieDetailsPage(movie: item)),
      );
    }
  }

  void _openPlatformPage(
    StreamingServiceDefinition service,
    String region,
    StreamingMediaKind kind,
  ) {
    nestedNavKey.currentState?.push(
      createSmoothRoute(
        PlatformPage(service: service, region: region, initialKind: kind),
      ),
    );
  }

  Widget _buildStreamingServiceSection(
    int index, {
    required StreamingMediaKind kind,
    bool mixedMedia = false,
  }) {
    if (index < 0 || index >= streamingServiceDefinitions.length) {
      return const SizedBox.shrink();
    }
    final service = streamingServiceDefinitions[index];
    final region = streamingPlatformRegion();
    final isTabletTv = isTvLayoutActive(context);
    return _buildTabletRowSection(
      title: service.name,
      leading: HarborStreamingLogo(
        service: service,
        width: isTabletTv ? 96 : 72,
        height: isTabletTv ? 28 : 22,
      ),
      action: 'SEE ALL',
      onAction: () => _openPlatformPage(service, region, kind),
      child: StreamingServiceMediaRail(
        service: service,
        region: region,
        kind: kind,
        mixedMedia: mixedMedia,
        onItemTap: _openMediaDetails,
      ),
    );
  }

  Widget _buildPlatformsBar({
    StreamingMediaKind initialKind = StreamingMediaKind.movies,
    double? inset,
  }) {
    final isTabletTv = isTvLayoutActive(context);
    final region = streamingPlatformRegion();
    return FutureBuilder<List<ResolvedStreamingService>>(
      future: StreamingProviderCatalog.forRegion(region),
      builder: (context, snapshot) {
        final services =
            snapshot.data ??
            streamingServiceDefinitions
                .map((service) => ResolvedStreamingService(service: service))
                .toList(growable: false);
        return SizedBox(
          height: isTabletTv ? 88 : 67,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(
              inset ?? tvRailInset(context, isTabletTv),
              0,
              tabletTvOrOptimizedRowClipInset(context),
              0,
            ),
            itemCount: services.length,
            separatorBuilder: (_, __) => SizedBox(width: isTabletTv ? 14 : 10),
            itemBuilder: (context, index) {
              final resolved = services[index];
              return StreamingServicePill(
                resolved: resolved,
                wide: isTabletTv,
                onTap: () =>
                    _openPlatformPage(resolved.service, region, initialKind),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildHorizontalList(
    List<MediaItem> list, {
    bool isSpecialCollection = false,
    String collectionTitle = '',
  }) {
    if (list.isEmpty) return const SizedBox(height: 165);

    final isTabletTv = isTvLayoutActive(context);
    final posterWidth = isTabletTv
        ? (MediaQuery.sizeOf(context).width * .11)
              .clamp(135.0, 185.0)
              .toDouble()
        : 95.0 * mediaDisplayPreferencesNotifier.value.size;
    final rowHeight = isTabletTv
        ? posterWidth * 1.65
        : 165.0 * mediaDisplayPreferencesNotifier.value.size;

    return SizedBox(
      height: rowHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(16, 0, tabletTvOrOptimizedRowClipInset(context), 0),
        itemCount: list.length + (isSpecialCollection ? 1 : 0),
        separatorBuilder: (_, __) => SizedBox(width: isTabletTv ? 16 : 10),
        itemBuilder: (_, i) {
          if (isSpecialCollection && i == 0) {
            return _collectionHeaderCard(
              collectionTitle: collectionTitle,
              fullList: list,
              width: isTabletTv ? posterWidth : 100,
            );
          }
          final item = list[isSpecialCollection ? i - 1 : i];
          return HeldPressRegion(
            onLongPress: () => unawaited(
              showMediaContextMenu(
                context,
                item,
                onDetails: () => _openMediaDetails(item),
              ),
            ),
            child: _mediaPosterCard(item, width: posterWidth),
          );
        },
      ),
    );
  }
}
