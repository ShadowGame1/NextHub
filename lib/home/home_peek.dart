part of 'home.dart';

// Peek hero: rotation, drag, slides and Harbor Peek cards.
extension _HomePeek on _NextHubHomeState {
  // Harbor ROTATE_MS = 9500; paused while dragging or tab hidden.
  void _startPeekRotation() {
    _peekTimer?.cancel();
    if (_peekCount < 2) return;
    _peekTimer = Timer.periodic(const Duration(milliseconds: 9500), (_) {
      if (!mounted || _peekDragging) return;
      // The peek hero now lives on Home, Movies and Series alike; rotate
      // only for the visible tab and only while its hero is on screen.
      final ScrollController scroll;
      switch (selectedTab) {
        case 0:
          scroll = _scrollController;
        case 1:
          scroll = _moviesPageScrollController;
        case 2:
          scroll = _seriesPageScrollController;
        default:
          return;
      }
      // Harbor inViewport: pause while the hero is scrolled off-screen.
      final threshold = isTvLayoutActive(context) ? 780.0 : 430.0;
      if (scroll.hasClients && scroll.position.pixels > threshold) return;
      setState(() => _peekActive = (_peekActive + 1) % _peekCount);
    });
  }

  void _peekSelect(int index) {
    if (index == _peekActive || _peekDragging) return;
    setState(() => _peekActive = index);
  }

  void _onPeekDragStart(DragStartDetails details) {
    _peekTimer?.cancel();
    setState(() {
      _peekDragging = true;
      _peekDragPx = 0;
    });
  }

  void _onPeekDragUpdate(DragUpdateDetails details) {
    if (!_peekDragging) return;
    setState(() => _peekDragPx += details.delta.dx);
  }

  // Harbor endDrag: flick 0.45px/ms or 15% of track width advances.
  void _onPeekDragEnd(DragEndDetails details) {
    if (!_peekDragging) return;
    final dx = _peekDragPx;
    setState(() {
      _peekDragging = false;
      _peekDragPx = 0;
    });
    if (dx.abs() > 8 && _peekCount > 1) {
      final flick = details.velocity.pixelsPerSecond.dx.abs() > 450;
      final passed = (dx / _peekTrackWidth).abs() > .15;
      if (flick || passed) {
        final dir = dx < 0 ? 1 : -1;
        _peekActive = (_peekActive + dir + _peekCount) % _peekCount;
        setState(() {});
      }
    }
    _startPeekRotation();
  }

  void _onPeekDragCancel() {
    if (!_peekDragging) return;
    setState(() {
      _peekDragging = false;
      _peekDragPx = 0;
    });
    _startPeekRotation();
  }

  List<int> _peekDrawOrder(int count) {
    // Harbor zIndex: active 10 on top, neighbors 5 underneath.
    final order = <int>[
      for (var i = 0; i < count; i++)
        if (i != _peekActive) i,
    ];
    if (_peekActive < count) order.add(_peekActive);
    return order;
  }

  Widget _buildSeriesHarborHero(List<MediaItem> items) {
    if (items.isEmpty) {
      return Container(
        height: 440,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: CircularProgressIndicator(color: cyanColor),
      );
    }
    // Harbor renders every slide in the DOM, so the neighbours are always
    // loaded before they become active. Flutter only mounts |offset| <= 1,
    // so precache every hero backdrop once to remove the first-show flash.
    unawaited(_precachePeekArtwork(items));
    if (_peekActive >= items.length) _peekActive = items.length - 1;
    _peekCount = items.length;
    if (_peekTimer == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _peekTimer == null && selectedTab <= 2) {
          _startPeekRotation();
        }
      });
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _peekTrackWidth = constraints.maxWidth;
        final phone = !isTvLayoutActive(context);
        // Harbor: card 920 wide, max 70% of the track. Phone uses nearly
        // the full track with the 920x420 aspect preserved.
        final cardWidth = phone
            ? _peekTrackWidth * .92
            : math.min(920.0, _peekTrackWidth * .7);
        final cardHeight = phone ? cardWidth * 420.0 / 920.0 : 420.0;
        return Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: _onPeekDragStart,
              onHorizontalDragUpdate: _onPeekDragUpdate,
              onHorizontalDragEnd: _onPeekDragEnd,
              onHorizontalDragCancel: _onPeekDragCancel,
              // Tablet: the rail owns the screen's right edge, so the
              // neighbor peek slides clip at the track — nothing paints
              // under the nav. Phone keeps its full-bleed peek.
              child: phone
                  ? SizedBox(
                      height: cardHeight + 8,
                      width: double.infinity,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          for (final i in _peekDrawOrder(items.length))
                            _buildPeekSlide(
                              items[i],
                              i,
                              items.length,
                              cardWidth,
                              cardHeight,
                            ),
                        ],
                      ),
                    )
                  : ClipRect(
                      child: SizedBox(
                        height: 440,
                        width: double.infinity,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            for (final i in _peekDrawOrder(items.length))
                              _buildPeekSlide(
                                items[i],
                                i,
                                items.length,
                                cardWidth,
                                cardHeight,
                              ),
                          ],
                        ),
                      ),
                    ),
            ),
            // Harbor container gap-5 (20) + pips pt-1 (4).
            if (items.length > 1)
              Padding(
                padding: EdgeInsets.only(top: phone ? 14 : 24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: GestureDetector(
                          onTap: () => _peekSelect(i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 500),
                            curve: Curves.easeOutCubic,
                            width: i == _peekActive
                                ? (phone ? 18.0 : 32.0)
                                : (phone ? 4.0 : 6.0),
                            height: phone ? 4.0 : 6.0,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                phone ? 2 : 3,
                              ),
                              color: i == _peekActive
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: .55),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPeekSlide(
    MediaItem item,
    int index,
    int count,
    double cardWidth,
    double cardHeight,
  ) {
    // Harbor computeOffset: offset = index - active, cyclically wrapped.
    var offset = index - _peekActive;
    if (offset > count / 2) offset -= count;
    if (offset < -count / 2) offset += count;
    // Harbor renders only |offset| <= 1.
    if (offset.abs() > 1) return const SizedBox.shrink();
    final active = offset == 0;
    // Harbor translateX(offset*75% + dragShiftPct) of the card width, where
    // dragShiftPct = dragPx / trackWidth * 100 (track-relative coupling).
    final translatePct =
        offset * 75 + (_peekDragging ? _peekDragPx / _peekTrackWidth * 100 : 0);
    final translatePx = translatePct / 100 * cardWidth;
    final card = _buildHarborPeekCard(
      item,
      width: cardWidth,
      height: cardHeight,
      active: active,
      onTap: () {
        if (active) {
          _openMediaDetails(item);
        } else {
          _peekSelect(index);
        }
      },
    );
    // Harbor transition: 720ms cubic-bezier(0.32,0.72,0.24,1) on transform
    // and opacity; none while dragging.
    final duration = _peekDragging
        ? Duration.zero
        : const Duration(milliseconds: 720);
    const curve = Cubic(.32, .72, .24, 1);
    final slide = TweenAnimationBuilder<double>(
      tween: Tween(end: translatePx),
      duration: duration,
      curve: curve,
      builder: (context, dx, child) =>
          Transform.translate(offset: Offset(dx, 0), child: child),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: active ? 1.0 : .86),
        duration: duration,
        curve: curve,
        builder: (context, slideScale, child) =>
            Transform.scale(scale: slideScale, child: child),
        child: AnimatedOpacity(
          opacity: active ? 1 : .45,
          duration: duration,
          curve: curve,
          child: card,
        ),
      ),
    );
    // Harbor keys each slide by meta.id (key={m.id}), so the same DOM
    // node persists across rotations and its CSS transition animates
    // transform/opacity as the offset changes. Mirror that: key by item
    // id so the element follows the slide and the tweens animate.
    return KeyedSubtree(key: ValueKey<String>('peek-${item.id}'), child: slide);
  }

  Widget _buildHarborPeekCard(
    MediaItem item, {
    required double width,
    required double height,
    required bool active,
    required VoidCallback onTap,
  }) {
    final scale = tabletTvOrOptimizedMediaScale(context);
    final phone = !isTvLayoutActive(context);
    unawaited(_ensurePeekItemMeta(item));
    final logoUrl = _peekLogos[item.id];
    final background = item.backdrop.isNotEmpty ? item.backdrop : item.poster;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      // Harbor useHeroContext: a hold on the hero (never on its buttons)
      // opens the title's menu at the press point, without lifting the hero.
      onLongPressStart: (details) =>
          HeldOrigin.recordPointer(details.globalPosition),
      onLongPress: () => unawaited(showMediaContextMenu(context, item)),
      child: Container(
        width: width,
        height: height,
        // Harbor shadow-[0_28px_60px_-26px_rgba(0,0,0,0.7)]
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0xB3000000),
              offset: Offset(0, 28),
              blurRadius: 60,
              spreadRadius: -26,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (background.isNotEmpty)
                // Harbor brightness-95 on the backdrop.
                ColorFiltered(
                  colorFilter: const ColorFilter.matrix([
                    .95, 0, 0, 0, 0, //
                    0, .95, 0, 0, 0, //
                    0, 0, .95, 0, 0, //
                    0, 0, 0, 1, 0, //
                  ]),
                  child: CachedNetworkImage(
                    imageUrl: background,
                    fit: BoxFit.cover,
                    memCacheWidth: 1280,
                    fadeInDuration: const Duration(milliseconds: 360),
                    errorWidget: (_, _, _) =>
                        ColoredBox(color: backgroundColor),
                  ),
                )
              else
                ColoredBox(color: backgroundColor),
              // Harbor gradient: to-t from-black/85 via-black/35.
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Color(0x59000000),
                      Color(0xD9000000),
                    ],
                    stops: [0, .5, 1],
                  ),
                ),
              ),
              // Harbor content: inset-x-0 bottom-0 px-9 pb-9 gap-3.5.
              Positioned(
                left: phone ? 16 : 36,
                right: phone ? 16 : 36,
                bottom: phone ? 14 : 36,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Harbor logo block: min-h-[68px] items-end, logo
                    // max-h-[80px] max-w-[360px], fallback text title.
                    // Fixed-height slot: the logo and the fallback
                    // title share one box, so the meta row and the
                    // buttons below never shift when the logo loads.
                    SizedBox(
                      height: phone ? 30 : 68,
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: logoUrl != null && logoUrl.isNotEmpty
                            ? ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: phone ? 30 : 68,
                                  maxWidth: phone ? 160 : 360 * scale,
                                ),
                                child: Image.network(
                                  frameBuilder: harborImageFade(),

                                  logoUrl,
                                  fit: BoxFit.contain,
                                  alignment: Alignment.bottomLeft,
                                  errorBuilder: (_, _, _) =>
                                      _peekTitleText(item, scale),
                                ),
                              )
                            : _peekTitleText(item, scale),
                      ),
                    ),
                    if (active) ...[
                      SizedBox(height: phone ? 8 : 14),
                      // Harbor meta row: 12px uppercase tracking-[0.18em]
                      // white/70, gap-x-3.
                      Row(
                        children: [
                          if (item.releaseDate.isNotEmpty)
                            Text(
                              item.releaseDate.split('-')[0],
                              style: TextStyle(
                                fontSize: phone ? 8.5 : 12 * scale,
                                letterSpacing: phone ? 1.4 : 2.2,
                                color: Colors.white.withValues(alpha: .70),
                              ),
                            ),
                          if (item.releaseDate.isNotEmpty &&
                              item.voteAverage > 0)
                            SizedBox(width: phone ? 8 : 12),
                          if (item.voteAverage > 0) ...[
                            // Harbor meta row: ImdbIcon + imdbRating; the
                            // TMDB star stays only as fallback when the
                            // IMDb rating is unavailable.
                            if ((_peekImdbRating[item.id] ?? '')
                                .isNotEmpty) ...[
                              _harborImdbIcon(),
                              SizedBox(width: phone ? 4 : 6),
                              Text(
                                _peekImdbRating[item.id]!,
                                style: TextStyle(
                                  fontSize: phone ? 10 : 13 * scale,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ] else ...[
                              HarborIcon(
                                HarborIcons.star_rounded,
                                size: phone ? 11 : 14 * scale,
                                color: cyanColor,
                              ),
                              Text(
                                item.voteAverage.toStringAsFixed(1),
                                style: TextStyle(
                                  fontSize: phone ? 10 : 13 * scale,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ],
                          if ((_peekGenres[item.id] ?? const []).isNotEmpty)
                            SizedBox(width: phone ? 8 : 12),
                          if ((_peekGenres[item.id] ?? const []).isNotEmpty)
                            Flexible(
                              child: Text(
                                (_peekGenres[item.id] ?? const [])
                                    .take(2)
                                    .join(' \u00b7 ')
                                    .toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: phone ? 8.5 : 12 * scale,
                                  letterSpacing: phone ? 1.4 : 2.2,
                                  color: Colors.white.withValues(alpha: .70),
                                ),
                              ),
                            ),
                        ],
                      ),
                      // Restored from the pre-Harbor hero: 2-line overview.
                      if (item.overview.isNotEmpty) ...[
                        SizedBox(height: phone ? 6 : 10),
                        Text(
                          item.overview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: phone ? 9.5 : 13 * scale,
                            height: 1.34,
                            color: Colors.white.withValues(alpha: .75),
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      // Harbor buttons row: gap-2.5 pt-1 — Play + Episodes.
                      Padding(
                        padding: EdgeInsets.only(top: phone ? 3 : 4),
                        child: Wrap(
                          spacing: phone ? 7 : 10,
                          runSpacing: phone ? 7 : 10,
                          children: [
                            _harborHeroPill(
                              icon: HarborUiIcons.playFilled,
                              label: 'Play',
                              primary: true,
                              onTap: () => openLocalPlayer(context, item),
                            ),
                            _harborHeroPill(
                              icon: HarborIcons.play_circle_outline_rounded,
                              // Harbor label is "Episodes"; for movies show "Details".
                              label: item.isSeries ? 'Episodes' : 'Details',
                              onTap: () => _openMediaDetails(item),
                            ),
                            // Restored from the pre-Harbor hero: My Box toggle.
                            _harborHeroPill(
                              icon: HarborUiIcons.addTo,
                              label: 'My list',
                              onTap: () {
                                HapticFeedback.selectionClick();
                                MyBoxManager().toggleBox(item);
                                showAppToast(
                                  context,
                                  '${item.title} updated in My Box.',
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Harbor PeekHero action pill: h-10 rounded-full px-5 text-[13px];
  // primary bg-ink text-canvas, secondary bg-canvas/80 text-ink.
  Widget _harborHeroPill({
    required String icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    final phone = !isTvLayoutActive(context);
    return BouncyButton(
      onTap: onTap,
      child: Container(
        height: phone ? 26 : 40,
        padding: EdgeInsets.symmetric(horizontal: phone ? 12 : 20),
        decoration: BoxDecoration(
          color: primary ? Colors.white : backgroundColor.withValues(alpha: .8),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              icon,
              size: phone ? 10 : 16,
              color: primary ? Colors.black : Colors.white,
            ),
            SizedBox(width: phone ? 5 : 8),
            Text(
              label,
              style: TextStyle(
                fontSize: phone ? 10 : 13,
                fontWeight: primary ? FontWeight.w600 : FontWeight.w500,
                color: primary ? Colors.black : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Harbor shows.tsx PageMast: kicker / title / subtitle from bucket copy.
  Widget _buildSeriesPageMast(bool isTabletTv) {
    final scale = tabletTvOrOptimizedMediaScale(context);
    final copy = showBucketCopy();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // text-[11px] font-bold uppercase tracking-[0.42em] text-ink-subtle
        Text(
          copy.kicker.toUpperCase(),
          style: TextStyle(
            fontSize: 11 * scale,
            fontWeight: FontWeight.w700,
            letterSpacing: 4.6,
            color: Colors.white.withValues(alpha: .55),
          ),
        ),
        const SizedBox(height: 8),
        // font-display text-[44px] font-medium leading-[1.05] tracking-tight
        Text(
          copy.title,
          style: TextStyle(
            fontSize: 44 * scale,
            height: 1.05,
            fontWeight: FontWeight.w500,
            letterSpacing: -1.1,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        // max-w-2xl text-[15px] leading-relaxed text-ink-muted
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 672),
          child: Text(
            copy.subtitle,
            style: TextStyle(
              fontSize: 15 * scale,
              height: 1.6,
              color: Colors.white.withValues(alpha: .55),
            ),
          ),
        ),
      ],
    );
  }

  Widget _peekTitleText(MediaItem item, double scale) {
    final phone = !isTvLayoutActive(context);
    return Text(
      item.title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        // text-[40px] font-medium leading-[0.95] tracking-tight
        fontSize: phone ? 20 : 40 * scale,
        height: .95,
        fontWeight: FontWeight.w500,
        letterSpacing: phone ? -.5 : -1,
        color: Colors.white,
        shadows: const [
          Shadow(
            color: Color(0x99000000),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
    );
  }
}
