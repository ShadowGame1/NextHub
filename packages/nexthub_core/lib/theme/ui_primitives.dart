part of 'theme.dart';

// === أداة الزر التفاعلي ===
class BouncyButton extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final double scaleFactor;
  final Duration pressDuration;
  final Curve pressCurve;

  /// Harbor: a fresh DOWN lands the TV ring on the selected tab.
  final bool preferredFocus;

  /// Optional externally-owned focus node (the BP top bar keeps tab nodes
  /// so long-press Back can jump focus back to the active tab).
  final FocusNode? focusNode;
  final bool autofocus;

  /// Harbor's data-bp-dialog scope identity; see TvFocusTarget.sheet.
  final Object? sheet;

  const BouncyButton({
    super.key,
    required this.child,
    required this.onTap,
    this.onLongPress,
    this.scaleFactor = 0.94,
    this.pressDuration = const Duration(milliseconds: 140),
    this.pressCurve = Curves.easeInOut,
    this.preferredFocus = false,
    this.focusNode,
    this.autofocus = false,
    this.sheet,
  });

  @override
  State<BouncyButton> createState() => _BouncyButtonState();
}

class _BouncyButtonState extends State<BouncyButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  final GlobalKey _boundaryKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.pressDuration,
    );
    _scaleAnimation = _createScaleAnimation();
  }

  Animation<double> _createScaleAnimation() => Tween<double>(
    begin: 1.0,
    end: widget.scaleFactor,
  ).animate(CurvedAnimation(parent: _controller, curve: widget.pressCurve));

  @override
  void didUpdateWidget(covariant BouncyButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pressDuration != widget.pressDuration) {
      _controller.duration = widget.pressDuration;
    }
    if (oldWidget.scaleFactor != widget.scaleFactor ||
        oldWidget.pressCurve != widget.pressCurve) {
      _scaleAnimation = _createScaleAnimation();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails details) {
    HapticFeedback.lightImpact();
    _controller.forward();
  }

  void _onTapUp(TapUpDetails details) {
    _controller.reverse();
    widget.onTap();
  }

  void _onTapCancel() {
    _controller.reverse();
  }

  // BitChord's combinedClickable hold: the item's own drawing is recorded
  // once, on the frame after the hold, so the context menu can lift it out
  // of its list. The boundary sits *inside* the press scale, so the picture
  // is of the resting item — never of the press highlight over it.
  Future<void> _handleLongPress() async {
    if (widget.onLongPress == null) return;
    HapticFeedback.mediumImpact();
    _controller.reverse();
    await captureHeldOrigin(
      context,
      _boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?,
      scaleCompensation: _scaleAnimation.value,
    );
    widget.onLongPress!();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onLongPress: widget.onLongPress == null
          ? null
          : () => unawaited(_handleLongPress()),
      behavior: HitTestBehavior.opaque,
      child: RemoteActionFocus(
        onActivate: widget.onTap,
        preferred: widget.preferredFocus,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
        sheet: widget.sheet,
        // Held OK lifts the item exactly like a touch long-press.
        onLongActivate: widget.onLongPress == null
            ? null
            : () => unawaited(_handleLongPress()),
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: RepaintBoundary(key: _boundaryKey, child: widget.child),
        ),
      ),
    );
  }
}

// === دالة التنقل السلس بين الصفحات ===
/// Harbor mounts the player as an instant fixed layer (fixed inset-0 z-[100])
/// with no route transition — the video/loading appears immediately over the
/// previous view, and closing reveals it again just as instantly.
/// A fade-in frameBuilder for raw network images: artwork appears
/// smoothly once its first frame is decoded, so nothing pops into its
/// slot and no late image ever re-lays-out its neighbours.
Widget Function(BuildContext, Widget, int?, bool) harborImageFade() =>
    (context, child, frame, wasSync) => wasSync
    ? child
    : AnimatedOpacity(
        opacity: frame == null ? 0.0 : 1.0,
        duration: const Duration(milliseconds: 260),
        child: child,
      );

Route createInstantPlayerRoute(Widget page) {
  return PageRouteBuilder(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    opaque: true,
    barrierColor: Colors.black,
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        child,
  );
}

Route createSmoothRoute(Widget page) {
  return PageRouteBuilder(
    transitionDuration: const Duration(milliseconds: 260),
    reverseTransitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (context, animation, secondaryAnimation) => page,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final curve = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );

      final fade = Tween<double>(begin: 0.0, end: 1.0).animate(curve);
      final slide = Tween<Offset>(
        begin: const Offset(0.0, 0.025),
        end: Offset.zero,
      ).animate(curve);

      return FadeTransition(
        opacity: fade,
        child: SlideTransition(position: slide, child: child),
      );
    },
  );
}

/// Scales the whole app canvas while letting pages lay themselves out at the
/// corresponding virtual size. This also covers Navigator routes and dialogs.
class InterfaceScaleViewport extends StatelessWidget {
  const InterfaceScaleViewport({
    super.key,
    required this.scale,
    required this.child,
  });

  final ValueListenable<double> scale;
  final Widget child;

  EdgeInsets _scaleInsets(EdgeInsets insets, double factor) =>
      EdgeInsets.fromLTRB(
        insets.left / factor,
        insets.top / factor,
        insets.right / factor,
        insets.bottom / factor,
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: playerOpenNotifier,
    builder: (context, playerOpen, _) => ValueListenableBuilder<double>(
      valueListenable: scale,
      builder: (context, userScale, _) => LayoutBuilder(
        builder: (context, constraints) {
          // Platform SurfaceViews bypass the FittedBox transform. Keep the
          // player's native video surface at the physical display size, while
          // ordinary app pages continue using the user's interface scale.
          final factor = playerOpen ? 1.0 : userScale;
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          if (!width.isFinite ||
              !height.isFinite ||
              width <= 0 ||
              height <= 0) {
            return child;
          }

          final virtualSize = Size(width / factor, height / factor);
          final media = MediaQuery.of(context);
          final virtualMedia = media.copyWith(
            size: virtualSize,
            padding: _scaleInsets(media.padding, factor),
            viewPadding: _scaleInsets(media.viewPadding, factor),
            viewInsets: _scaleInsets(media.viewInsets, factor),
            systemGestureInsets: _scaleInsets(
              media.systemGestureInsets,
              factor,
            ),
          );

          return SizedBox(
            width: width,
            height: height,
            child: ColoredBox(
              color: Colors.black,
              child: FittedBox(
                alignment: Alignment.topLeft,
                fit: BoxFit.fill,
                child: SizedBox.fromSize(
                  size: virtualSize,
                  child: MediaQuery(data: virtualMedia, child: child),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}

Widget _sortTile(
  BuildContext context,
  String title,
  SortOption option,
  SortOption currentSort,
  Function(SortOption) onSelected,
) {
  final isSelected = currentSort == option;
  return ListTile(
    title: Text(
      title,
      style: TextStyle(
        color: isSelected ? cyanColor : Colors.white,
        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
        fontSize: 14,
      ),
    ),
    trailing: isSelected
        ? HarborIcon(HarborIcons.check_circle_rounded, color: cyanColor)
        : null,
    onTap: () {
      HapticFeedback.selectionClick();
      onSelected(option);
      Navigator.pop(context);
    },
  );
}

Widget buildTopBlurHeader(BuildContext context) {
  final double topPadding = MediaQuery.of(context).padding.top;
  return IgnorePointer(
    child: BitChordTopGlass(
      height: topPadding + 104,
      statusBarHeight: topPadding,
    ),
  );
}
