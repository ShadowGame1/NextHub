part of 'theme.dart';

/// The home shell's nested navigator, as a library-global key: modal
/// sheets opened from the tab content itself (whose context's nearest
/// navigator is the root) must present on this navigator instead, so
/// the floating nav — a sibling above it — stays visible over them.
final GlobalKey<NavigatorState> nestedAppNavKey = GlobalKey<NavigatorState>();

/// Keeps the original glass blur in Glass mode and uses a low-cost tint in
/// Lightweight mode so weaker devices do not need to blur the whole backdrop.
/// The hero action circles use the exact same material as the info box
/// and every other glass surface: AdaptiveBackdropFilter (blur 16), the
/// same faint white fill and hairline rim.
class BitActionCircleGlass extends StatelessWidget {
  const BitActionCircleGlass({
    super.key,
    required this.child,
    this.active = false,
    this.activeColor,
    this.size = 46,
  });

  final Widget child;
  final bool active;
  final Color? activeColor;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: ClipOval(
      child: AdaptiveBackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: active ? .16 : .07),
            border: Border.all(
              color: Colors.white.withValues(alpha: active ? .3 : .16),
            ),
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// Android 12's stretch overscroll renders the scrollable through a shader
/// while stretching — every BackdropFilter blur pops off during the
/// stretch and snaps back after. Kills the indicator so glass stays live.
class NoStretchScrollBehavior extends MaterialScrollBehavior {
  const NoStretchScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}

/// Harbor's hint bar, bottom-left and tiny: what OK and Back do right now.
/// Lives only while a remote drives the UI (the ring is up).
class TvHintBar extends StatelessWidget {
  const TvHintBar({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Rect?>(
    valueListenable: TvFocusEngine.instance.ringRect,
    builder: (context, rect, _) {
      if (rect == null) return const SizedBox.shrink();
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: AdaptiveBackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .07),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: .15)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _hintChip('OK', 'Select · Hold for menu'),
                const SizedBox(width: 10),
                _hintChip('⌫', 'Back'),
              ],
            ),
          ),
        ),
      );
    },
  );

  Widget _hintChip(String key, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: Colors.white.withValues(alpha: .2)),
        ),
        child: Text(
          key,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: Colors.white70,
        ),
      ),
    ],
  );
}

class AdaptiveBackdropFilter extends StatelessWidget {
  const AdaptiveBackdropFilter({
    super.key,
    required this.filter,
    required this.child,
    this.blendMode = BlendMode.srcOver,
  });

  final ImageFilter filter;
  final Widget child;
  final BlendMode blendMode;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: lightweightUiEffectsNotifier,
    builder: (context, lightweight, _) => lightweight
        // The held-menu frost: the same cheap sigma-24 blur, surfaceColor
        // fill and hairline rim the long-press menu uses — every glass
        // surface keeps a real blur in Lightweight mode.
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: Colors.white.withValues(alpha: .18),
                width: .5,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: ColoredBox(
                  // Clear frost: a faint white wash only — no dark fill.
                  color: Colors.white.withValues(alpha: .10),
                  child: child,
                ),
              ),
            ),
          )
        : BackdropFilter(filter: filter, blendMode: blendMode, child: child),
  );
}

class TabletTvDetailsLayout extends StatelessWidget {
  const TabletTvDetailsLayout({
    super.key,
    required this.backdropUrl,
    required this.posterUrl,
    required this.logoUrl,
    required this.title,
    required this.infoCard,
    required this.playbackBar,
    required this.actionsBar,
    this.sourceBar,
    this.inlineCast,
    this.belowContent = const [],
    this.topActions,
    this.posterAspectRatio = 2 / 3,
  });

  final String backdropUrl;
  final String posterUrl;
  final String logoUrl;
  final String title;
  final Widget infoCard;
  final Widget playbackBar;
  final Widget actionsBar;

  /// The phone hero's glass source bar (meta pills + availability badges),
  /// shown above the info card on the tablet layout. Null keeps the
  /// column unchanged.
  final Widget? sourceBar;

  /// Cast & crew rendered in the column's dead space under the action
  /// row (the approved mockup) instead of below the main content.
  final Widget? inlineCast;
  final List<Widget> belowContent;
  final Widget? topActions;
  final double posterAspectRatio;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final posterWidth = (size.width * .23).clamp(220.0, 330.0).toDouble();
    final posterHeight = posterWidth / posterAspectRatio;
    final safeTop = MediaQuery.paddingOf(context).top;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (backdropUrl.isNotEmpty)
          Positioned.fill(
            child: CachedNetworkImage(
              imageUrl: backdropUrl,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => ColoredBox(color: backgroundColor),
            ),
          )
        else
          Positioned.fill(child: ColoredBox(color: backgroundColor)),
        const Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xA8132535),
                  Color(0xCC171626),
                  Color(0xF0080811),
                ],
                stops: [0, .56, 1],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: tabletTvOrOptimizedContentPadding(
                  context,
                  EdgeInsets.fromLTRB(44, safeTop + 66, 44, 22),
                ),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: posterWidth,
                        height: posterHeight,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .38),
                              blurRadius: 28,
                              offset: const Offset(0, 14),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: posterUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: posterUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      ColoredBox(color: surfaceColor),
                                )
                              : ColoredBox(color: surfaceColor),
                        ),
                      ),
                      const SizedBox(width: 30),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: 72,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: logoUrl.isNotEmpty
                                    ? CachedNetworkImage(
                                        imageUrl: logoUrl,
                                        height: 68,
                                        fit: BoxFit.contain,
                                        alignment: Alignment.centerLeft,
                                        errorWidget: (_, __, ___) => _title(),
                                      )
                                    : _title(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (sourceBar != null) ...[
                              sourceBar!,
                              const SizedBox(height: 12),
                            ],
                            infoCard,
                            const SizedBox(height: 12),
                            playbackBar,
                            if (actionsBar is! SizedBox &&
                                actionsBar is! Offstage) ...[
                              const SizedBox(height: 12),
                              actionsBar,
                            ],
                            if (inlineCast != null) ...[
                              const SizedBox(height: 18),
                              inlineCast!,
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (belowContent.isNotEmpty)
                SliverPadding(
                  padding: tabletTvOrOptimizedContentPadding(
                    context,
                    const EdgeInsets.fromLTRB(44, 4, 44, 200),
                    wideBottom: 24,
                  ),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate(belowContent),
                  ),
                ),
            ],
          ),
        ),
        if (topActions != null)
          Positioned(top: safeTop + 8, right: 28, child: topActions!),
      ],
    );
  }

  Widget _title() => Text(
    title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 34,
      fontWeight: FontWeight.w900,
    ),
  );
}

class LocalMediaPlaybackBar extends StatelessWidget {
  const LocalMediaPlaybackBar({
    super.key,
    required this.item,
    required this.onPlay,
    this.localEntry,
    this.useProvidedEntry = false,
    this.providedInfo,
    this.onSubtitleSelected,
    this.onExternalSubtitleSelected,
    this.playLabel = 'Play',
  });

  final MediaItem item;
  final VoidCallback onPlay;
  final LocalVideoEntry? localEntry;
  final bool useProvidedEntry;
  final LocalMediaInfo? providedInfo;
  final ValueChanged<String>? onSubtitleSelected;
  final ValueChanged<Map<String, dynamic>>? onExternalSubtitleSelected;

  /// Harbor smartPlay: the CTA reads "Resume S1 E2" when real progress
  /// exists on this title, "Play" otherwise.
  final String playLabel;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        flex: 6,
        child: LocalMediaInfoBar(
          item: item,
          localEntry: localEntry,
          useProvidedEntry: useProvidedEntry,
          providedInfo: providedInfo,
          onSubtitleSelected: onSubtitleSelected,
          onExternalSubtitleSelected: onExternalSubtitleSelected,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        flex: 4,
        child: BouncyButton(
          onTap: onPlay,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: .18),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const HarborIcon(
                  HarborIcons.play_arrow_rounded,
                  color: Colors.black,
                  size: 25,
                ),
                const SizedBox(width: 4),
                Text(
                  playLabel,
                  style: const TextStyle(
                    color: Colors.black,
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
