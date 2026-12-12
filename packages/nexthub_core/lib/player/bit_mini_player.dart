part of 'player.dart';

// ---------------------------------------------------------------------------
// BitChord's GlassNavBar accessory, ported from GlassNavBar.kt (1.9.1):
// GlassNowPlaying — the now playing controls docked into the floating tab
// bar. Two densities of one row, not two components, so the shared element
// carrying it between the bar's states has one thing to interpolate:
// [inlineT] (0 = expanded, 1 = inline) drives everything continuously.
// The artwork (30.4dp) and the type (13pt over 12pt) are the same at both,
// as they are in Apple's accessory, which only changes width between its
// two placements.
/// The media the mini player is docked to. The player page sets it when
/// its session hands off to the mini; the bar's fold gate follows the
/// mini's mount state from here.
final ValueNotifier<MediaItem?> bitMiniPlayerMediaNotifier =
    ValueNotifier<MediaItem?>(null);

/// The mini player (dynamic island) dock: when off, backing out of the
/// player stops playback instead of docking the session, and no mini
/// appears in the nav bar. The docked-session teardown on disable mirrors
/// the mini's own X button.
final ValueNotifier<bool> miniPlayerEnabledNotifier = ValueNotifier<bool>(
  true,
);

Future<void> loadMiniPlayerPreference(SharedPreferences preferences) async {
  miniPlayerEnabledNotifier.value =
      preferences.getBool('mini_player_enabled') ?? true;
}

Future<void> saveMiniPlayerPreference(bool enabled) async {
  miniPlayerEnabledNotifier.value = enabled;
  if (!enabled) {
    // Turning the dock off mid-session: end any held playback exactly like
    // the mini's X — pause, final reports, undock, dispose.
    final held = bitHeldPlayback;
    if (held != null) held.closeSession();
  }
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool('mini_player_enabled', enabled);
}

/// A playback session held by the mini player: the player page hands its
/// live session over on close, audio keeps playing under the mini, and
/// opening the mini adopts the same player again — no re-resolve, no
/// reopen. The holder carries the state the mini's transport needs while
/// the page's own wiring is torn down.
class BitHeldPlayback {
  BitHeldPlayback({
    required this.player,
    required this.item,
    required this.source,
    this.hadNativeSurface = false,
    Future<void> Function()? onSessionEnd,
  }) : _onSessionEnd = onSessionEnd {
    playing.value = player.state.playing;
    position.value = player.state.position;
    duration.value = player.state.duration;
    _subscriptions = [
      player.stream.playing.listen((value) => playing.value = value),
      player.stream.position.listen((value) => position.value = value),
      player.stream.duration.listen((value) => duration.value = value),
      player.stream.completed.listen(_onCompleted),
    ];
  }

  final Player player;
  final MediaItem item;
  final _PlaybackSource source;

  /// Whether the session rendered on the Poco's native surface before the
  /// hand-off, so the re-adopt restores the same video path.
  final bool hadNativeSurface;

  final ValueNotifier<bool> playing = ValueNotifier(false);
  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> duration = ValueNotifier(Duration.zero);

  List<StreamSubscription<dynamic>> _subscriptions = const [];
  final Future<void> Function()? _onSessionEnd;

  /// The video track the session was playing — after the hand-off's
  /// `vo=null` only, re-selecting this exact track restores the video.
  VideoTrack? videoTrack;

  void togglePlay() {
    if (player.state.playing) {
      unawaited(player.pause());
    } else {
      unawaited(player.play());
    }
  }

  void skipForward() {
    final target = position.value + const Duration(seconds: 10);
    final limit = duration.value;
    unawaited(
      player.seek(limit > Duration.zero && target > limit ? limit : target),
    );
  }

  /// The X on the mini: the user dismissed it, so the playback stops and
  /// the session ends exactly like a natural completion — progress is
  /// persisted and the final reports fire before the player is disposed.
  void closeSession() {
    if (player.state.playing) unawaited(player.pause());
    playing.value = false;
    _endSession();
  }

  void _onCompleted(bool completed) {
    if (!completed) return;
    playing.value = false;
    _endSession();
  }

  // The session really ended: final reports, undock, teardown.
  void _endSession() {
    bitMediaSession.detachHolder(this);
    final end = _onSessionEnd;
    _subscriptions.forEach((s) => s.cancel());
    _subscriptions = const [];
    final player = this.player;
    bitHeldPlayback = null;
    bitMiniPlayerMediaNotifier.value = null;
    unawaited(
      (end?.call() ?? Future<void>.value())
          .catchError((_) {})
          .then((_) => player.dispose()),
    );
  }

  /// Tears the held session down (a different title superseded it).
  Future<void> dispose() async {
    bitMediaSession.detachHolder(this);
    _subscriptions.forEach((s) => s.cancel());
    _subscriptions = const [];
    await player.dispose();
  }
}

/// The session the mini is currently holding, if any.
BitHeldPlayback? bitHeldPlayback;

// ---------------------------------------------------------------------------

/// Track swipes wait until the finger lifts, so one long gesture never skips
/// more than one item (MiniPlayer.kt's gesture model, kept for the docked
/// accessory's swipes and pull).
const double kTrackSwipeThreshold = 72;

/// Vertical pulls must beat the horizontal axis by this bias to win.
const double kPullBias = 1.5;

/// The pull's bar lift eases out along this distance.
const double kPullLiftEase = 72;

/// How much of the pull the bar itself follows.
const double kPullLiftRate = 0.5;

/// The bar's own rise under a pull: less and less the further it goes.
double bitPullLift(double pulled, double ease) {
  if (pulled <= 0 || ease <= 0) return 0;
  return kPullLiftRate * 2 * ease * (math.sqrt(1 + pulled / ease) - 1);
}

/// BitChord's docked now playing pill: artwork, titles, transport glyphs —
/// the accessory that flies between the expanded bar's full-width dock and
/// the folded row's middle. [inlineT] interpolates the two densities; the
/// flight rect is the caller's — [bare] fills whatever box it is given.
class BitMiniPlayer extends StatefulWidget {
  const BitMiniPlayer({
    super.key,
    required this.item,
    required this.onOpen,
    // 0 = the expanded full-width dock, 1 = the folded row's middle. The
    // skip button leaves past the half-way mark, the transport glyphs and
    // row padding interpolate throughout.
    this.inlineT = 0,
    // When false the pill supplies its own horizontal 19dp gutter and its
    // natural 48dp height; when true it fills the flight rect it is given.
    this.bare = false,
  });

  final MediaItem item;
  final double inlineT;
  final bool bare;

  bool get isInline => inlineT > .5;

  /// Opening from the mini player goes back into the full player for the
  /// same item. The route resolution is the app's own; playback wiring
  /// lands later.
  final VoidCallback onOpen;

  @override
  State<BitMiniPlayer> createState() => _BitMiniPlayerState();
}

class _BitMiniPlayerState extends State<BitMiniPlayer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _settle;
  final _lift = ValueNotifier<double>(0);

  // GlassNowPlaying's press response, Echo's: the whole glass scales to
  // 1.04 on a no-bounce spring while pressed — a surface you can push on.
  late final AnimationController _press = AnimationController.unbounded(
    vsync: this,
  )..value = 1;
  double _swiped = 0;

  @override
  void initState() {
    super.initState();
    _settle = AnimationController(vsync: this)
      ..addListener(() => _lift.value = _settle.value);
    // A docked mini is what makes the bar fold on scroll; when this mini
    // unmounts the fold closes again.
    bitNavFoldAllowed.value = true;
  }

  @override
  void dispose() {
    bitNavFoldAllowed.value = false;
    _settle.dispose();
    _lift.dispose();
    _press.dispose();
    super.dispose();
  }

  void _settleHome() {
    // Let go, the bar springs home: under the player on its way up, or in
    // full view if the pull fell short and the player went back.
    _settle.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(
          mass: 1,
          // Compose's Spring.StiffnessMediumLow (1500).
          stiffness: 1500,
          ratio: 0.65,
        ),
        _lift.value,
        0,
        0,
      ),
    );
  }

  void _pressTo(double target) {
    // Compose's spring(stiffness = Spring.StiffnessMediumLow): no bounce,
    // 1500 — the same spec the press scale runs on.
    _press.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 1500),
        _press.value,
        target,
        0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) {
        final t = widget.inlineT.clamp(0.0, 1.0);
        final lerp = ui.lerpDouble;

        // The accessory's measures: art and type fixed at both densities,
        // the transport and the row's paddings interpolating.
        final artSize = kAccessoryArtSize;
        final artCorner = kAccessoryArtCorner;
        final rowPaddingVertical = 4.0;
        final rowPaddingEnd = lerp(12, 8, t)!;
        final artTextGap = lerp(9, 8, t)!;
        final glyphSlot = lerp(
          kAccessorySlotExpanded,
          kAccessorySlotInline,
          t,
        )!;
        final glyphSize = lerp(
          kAccessoryGlyphExpanded,
          kAccessoryGlyphInline,
          t,
        )!;
        final pillShape = BorderRadius.circular(999);
        // The bar's own material, one recipe for both surfaces — the mini
        // reads as the same glass tier the nav bar does, never a cheaper
        // one beside it.
        Widget pill = bitBarSurfaceMaterial(
          material: material,
          pillShape: pillShape,
        );
        if (material == BitNavBarMaterial.lightweight) {
          // The held-menu's cheap blur samples the page behind, exactly how
          // the bar's frost does.
          pill = BackdropFilter(
            filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: pill,
          );
        }

        final art = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onOpen,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(artCorner),
            child: SizedBox(
              width: artSize,
              height: artSize,
              child: DecoratedBox(
                decoration: BoxDecoration(color: raisedColor),
                child: widget.item.backdrop.isNotEmpty
                    ? Image.network(
                        frameBuilder: harborImageFade(),

                        widget.item.backdrop,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            widget.item.poster.isNotEmpty
                            ? Image.network(
                                frameBuilder: harborImageFade(),

                                widget.item.poster,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.expand(),
                              )
                            : const SizedBox.expand(),
                      )
                    : const SizedBox.expand(),
              ),
            ),
          ),
        );

        // Title and artist at both densities, as Apple Music has them, in
        // its small, openly spaced type. A long line fades out at its end
        // rather than clipping, at either density — Apple's FadingLine.
        Widget titleLine = Text(
          widget.item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: .15,
            color: Colors.white,
          ),
        );
        Widget artistLine = Text(
          widget.item.meta.isEmpty
              ? (widget.item.isSeries ? 'Series' : 'Movie')
              : widget.item.meta,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            letterSpacing: .35,
            color: Colors.white.withValues(alpha: .7),
          ),
        );
        ShaderMask endFade(Widget child) => ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [Colors.white, Colors.white, Colors.transparent],
            stops: [0, .78, 1],
          ).createShader(bounds),
          blendMode: BlendMode.dstIn,
          child: child,
        );
        // The title block is an open target of its own: RenderParagraph
        // absorbs hits, so without a recognizer here the tap dies at the
        // text and never reaches the bar's fill detector below.
        final titles = Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onOpen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [endFade(titleLine), endFade(artistLine)],
            ),
          ),
        );

        // The transport drives the real held session: the glyph reads
        // its playing state and the tap toggles it.
        final held = bitHeldPlayback;
        final playGlyph = SizedBox(
          width: glyphSlot,
          height: glyphSlot,
          // BitChord's transport is Icons.Rounded.PlayArrow — the filled
          // triangle, not the outline the nav glyphs use. Harbor's own
          // play-filled asset, drawn at its wrapper's .82 compensation.
          child: held == null
              ? HarborIcon(
                  HarborUiIcons.playFilled,
                  size: glyphSize,
                  color: Colors.white,
                )
              : ValueListenableBuilder<bool>(
                  valueListenable: held.playing,
                  builder: (context, isPlaying, _) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      held.togglePlay();
                    },
                    child: isPlaying
                        // BitChord's transport pause: Material's filled
                        // rounded bars — the lucide outline reads as "00"
                        // at this size.
                        ? Icon(
                            Icons.pause_rounded,
                            size: glyphSize,
                            color: Colors.white,
                          )
                        : HarborIcon(
                            HarborUiIcons.playFilled,
                            size: glyphSize,
                            color: Colors.white,
                          ),
                  ),
                ),
        );
        // Dropped inline: the collapsed row is sharing its width with the
        // tab pill and the Search circle, and the title is what has to
        // survive that, not a second transport button. It leaves on the
        // first half of the fold, the exit fade's own window.
        final skipOpacity = (1 - t * 2).clamp(0.0, 1.0);
        final nextGlyph = SizedBox(
          width: kAccessorySlotExpanded,
          height: kAccessorySlotExpanded,
          child: Opacity(
            opacity: skipOpacity,
            child: HarborIcon(
              HarborIcons.close_rounded,
              size: kMiniNextGlyphSize,
              color: Colors.white,
            ),
          ),
        );

        final body = Container(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(999)),
          ),
          child: ClipRRect(
            borderRadius: pillShape,
            child: Stack(
              children: [
                Positioned.fill(child: pill),
                // The whole bar is the target. It sits UNDER the transport
                // row: the glyphs' recognizers join the tap arena first and
                // win their taps, while every other tap still opens the
                // player.
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onOpen,
                    onVerticalDragStart: (_) {
                      HapticFeedback.selectionClick();
                    },
                    onVerticalDragUpdate: (details) {
                      if (details.delta.dy < 0) {
                        _lift.value = bitPullLift(
                          _lift.value - details.delta.dy,
                          kPullLiftEase,
                        );
                      } else if (_lift.value > 0) {
                        _settleHome();
                      }
                    },
                    onVerticalDragEnd: (details) {
                      final fast = (details.primaryVelocity ?? 0) < -1200;
                      if (fast || _lift.value > kPullLiftEase) {
                        _lift.value = 0;
                        _settle.stop();
                        widget.onOpen();
                      } else {
                        _settleHome();
                      }
                    },
                    onHorizontalDragUpdate: (details) {
                      _swiped += details.delta.dx;
                    },
                    onHorizontalDragEnd: (details) {
                      // Track swipes wait until the finger lifts, and
                      // the 72dp distance decides the direction — one
                      // long gesture never skips more than one item.
                      // There is no queue behind the pill yet, so the
                      // swipe haptics like BitChord's and wait for the
                      // wiring.
                      if (_swiped <= -kTrackSwipeThreshold) {
                        // A left swipe advances.
                        HapticFeedback.mediumImpact();
                      } else if (_swiped >= kTrackSwipeThreshold) {
                        // A right one goes back.
                        HapticFeedback.heavyImpact();
                      }
                      _swiped = 0;
                    },
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    rowPaddingVertical,
                    rowPaddingEnd,
                    rowPaddingVertical,
                  ),
                  child: Row(
                    children: [
                      art,
                      SizedBox(width: artTextGap),
                      titles,
                      playGlyph,
                      // Glyph centres 44dp apart, as Apple's are — the 4dp
                      // spacer plus the 40dp slot.
                      if (skipOpacity > 0) ...[
                        const SizedBox(width: kMiniTransportGap),
                        IgnorePointer(
                          ignoring: skipOpacity < 1,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: held == null
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    held.closeSession();
                                  },
                            child: nextGlyph,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

        return AnimatedBuilder(
          animation: Listenable.merge([_lift, _press]),
          builder: (context, _) {
            Widget pillWidget = Transform.translate(
              offset: Offset(0, -_lift.value),
              child: Transform.scale(scale: _press.value, child: body),
            );
            if (widget.bare) {
              // Bare: the flight rect is the caller's — fill it.
              return pillWidget;
            }
            // Standalone: the pill rides the page's 19dp gutter and wraps
            // its own 48dp of content.
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: kNavBarGutter),
              child: SizedBox(
                height: kAccessorySlotExpanded + rowPaddingVertical * 2,
                child: pillWidget,
              ),
            );
          },
        );
      },
    );
  }
}

/// The tablet rail's mini accessory — Option B: a vertical mini cell in
/// the rail's own width (62), shaped like the nav bar's cells: the
/// artwork tile on top, the title under it, the transport circle at the
/// bottom. Tapping the tile opens the player; the circle toggles
/// play/pause. Nothing plays, the cell is absent.
class BitRailMiniAccessory extends StatelessWidget {
  const BitRailMiniAccessory({
    super.key,
    required this.item,
    required this.onOpen,
  });

  final MediaItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    const width = 62.0;
    const radius = 22.0;
    final held = bitHeldPlayback;
    final artwork = item.backdrop.isNotEmpty ? item.backdrop : item.poster;

    Widget tile = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            color: elevatedColor.withValues(alpha: .08),
            border: Border.all(
              color: Colors.white.withValues(alpha: .16),
              width: .8,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: .15),
                Colors.white.withValues(alpha: .055),
                const Color(0xFF181523).withValues(alpha: .07),
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: .045),
                blurRadius: 16,
                spreadRadius: -8,
                offset: const Offset(0, -2),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: .18),
                blurRadius: 20,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The artwork tile: the cell's top, rounded like the cell.
              ClipRRect(
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(radius - 1),
                ),
                child: SizedBox(
                  width: width - 2,
                  height: 46,
                  child: artwork.isNotEmpty
                      ? Image.network(
                          frameBuilder: harborImageFade(),
                          artwork,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: HarborIcon(
                              HarborIcons.movie_outlined,
                              size: 20,
                              color: Colors.white54,
                            ),
                          ),
                        )
                      : Center(
                          child: HarborIcon(
                            HarborIcons.movie_outlined,
                            size: 20,
                            color: Colors.white54,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 5),
              // The title: one line, ellipsised, the rail's own type.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: .2,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              // The transport: the phone mini's glyph in a small glass
              // circle, with the X stacked right under it — dismiss stops
              // the playback and the cell leaves the rail.
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: held == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        held.togglePlay();
                      },
                child: ValueListenableBuilder<bool>(
                  valueListenable: held?.playing ?? ValueNotifier<bool>(false),
                  builder: (context, isPlaying, _) => Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: .10),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .25),
                        width: .8,
                      ),
                    ),
                    child: isPlaying
                        ? Icon(
                            Icons.pause_rounded,
                            size: 16,
                            color: Colors.white,
                          )
                        : HarborIcon(
                            HarborUiIcons.playFilled,
                            size: 16,
                            color: Colors.white,
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: held == null
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        held.closeSession();
                      },
                child: Container(
                  width: 30,
                  height: 30,
                  margin: const EdgeInsets.only(bottom: 7),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: .10),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .25),
                      width: .8,
                    ),
                  ),
                  child: HarborIcon(
                    HarborIcons.close_rounded,
                    size: 14,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // One glass lens per surface, as BitChord's glassSurface factory does;
    // lightweight mode frosts with the held-menu's cheap blur.
    final glass = ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) => BitGlassLens(
        enabled:
            material == BitNavBarMaterial.liquidGlass &&
            !lightweightUiEffectsNotifier.value,
        builder: (context, filter) {
          Widget base = lightweightUiEffectsNotifier.value
              ? ClipRRect(
                  borderRadius: BorderRadius.circular(radius),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: ColoredBox(
                      color: Colors.white.withValues(alpha: .10),
                      child: tile,
                    ),
                  ),
                )
              : tile;
          if (filter == null) return base;
          return ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: BackdropFilter(filter: filter, child: base),
          );
        },
      ),
    );
    return glass;
  }
}
