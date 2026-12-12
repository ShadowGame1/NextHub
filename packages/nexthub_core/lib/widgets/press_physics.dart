import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' hide Image;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../focus/remote_action_focus.dart';
import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';
import 'held_context_menu.dart';

class SpringPressable extends StatefulWidget {
  const SpringPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.pressScale = 0.90,
    this.flexWhileDragging = true,
    this.maxFlexPx = 12,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Future<void> Function()? onLongPress;
  final double pressScale;
  final bool flexWhileDragging;
  final double maxFlexPx;

  @override
  State<SpringPressable> createState() => SpringPressableState();
}

/// The pressed element's screen rect, consumed by the spring context menu
/// so the menu grows out of it while the element itself stays put.
class _CardLift {
  _CardLift(this.rect);
  final Rect rect;
}

_CardLift? _pendingCardLift;

class SpringPressableState extends State<SpringPressable>
    // Two tickers live here (press scale + directional flex) — the regular
    // TickerProviderStateMixin is required, a Single one asserts on the
    // second controller in debug builds.
    with TickerProviderStateMixin {
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
  )..value = 1;
  late final AnimationController _flex = AnimationController.unbounded(
    vsync: this,
  )..value = 0;

  bool _pressed = false;
  double _flexTarget = 0;
  final GlobalKey _boundaryKey = GlobalKey();

  // Stiff, heavily damped spring: the fast, tight deform while pressing.
  static const SpringDescription _pressSpring = SpringDescription(
    mass: 1,
    stiffness: 700,
    damping: 42,
  );

  // Underdamped spring: the bouncy recovery on release.
  static const SpringDescription _recoverSpring = SpringDescription(
    mass: 1,
    stiffness: 380,
    damping: 17,
  );

  void _press() {
    HapticFeedback.lightImpact();
    _pressed = true;
    _flexTarget = 0;
    _scale.animateWith(
      SpringSimulation(_pressSpring, _scale.value, widget.pressScale, 0),
    );
  }

  void _release({bool fireTap = false}) {
    if (!_pressed && !fireTap) return;
    _pressed = false;
    _scale.animateWith(SpringSimulation(_recoverSpring, _scale.value, 1, 0));
    _flex.animateWith(SpringSimulation(_recoverSpring, _flex.value, 0, 0));
    _flexTarget = 0;
    if (fireTap) widget.onTap?.call();
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (!_pressed || !widget.flexWhileDragging) return;
    _flexTarget = (_flexTarget + event.delta.dx).clamp(
      -widget.maxFlexPx,
      widget.maxFlexPx,
    );
    _flex.animateWith(
      SpringSimulation(_pressSpring, _flex.value, _flexTarget, 0),
    );
  }

  Future<void> _handleLongPress() async {
    if (widget.onLongPress == null) return;
    HapticFeedback.mediumImpact();
    // BitChord's longPressMenuClickable: the item's own drawing is recorded
    // once, on the frame after the hold, into a bitmap. The menu opens
    // immediately and the picture lands on its plate when ready — a frame
    // later is exactly when it arrives, which is why it is state.
    HeldItem? held;
    try {
      final boundary =
          _boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      final overlayBox =
          Overlay.of(context, rootOverlay: true).context.findRenderObject()
              as RenderBox;
      if (boundary != null && boundary.size.width > 4) {
        // Bounds in the root overlay's coordinates, the same space the menu
        // host places everything in (safe under interface scaling).
        final rect =
            (boundary.localToGlobal(Offset.zero, ancestor: overlayBox) ??
                boundary.localToGlobal(Offset.zero)) &
            boundary.size;
        held = HeldItem(rect);
        HeldOrigin.record(held);
        final captured = held;
        final pixelRatio = math.min(
          MediaQuery.devicePixelRatioOf(context),
          3.0,
        );
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          try {
            final img = await boundary.toImage(pixelRatio: pixelRatio);
            captured.image.value = img;
          } catch (_) {}
        });
      }
    } catch (_) {
      held = null;
    }
    try {
      await widget.onLongPress!();
    } finally {
      _scale.animateWith(SpringSimulation(_recoverSpring, _scale.value, 1, 0));
      _flex.animateWith(SpringSimulation(_recoverSpring, _flex.value, 0, 0));
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    _flex.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RemoteActionFocus(
      onActivate: () {
        if (widget.onTap != null) widget.onTap!();
      },
      onLongActivate: widget.onLongPress == null
          ? null
          : () => unawaited(_handleLongPress()),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _press(),
        onTapUp: (_) => _release(fireTap: true),
        onTapCancel: () => _release(),
        onLongPress: () {
          unawaited(_handleLongPress());
        },
        child: Listener(
          onPointerMove: _onPointerMove,
          child: AnimatedBuilder(
            animation: Listenable.merge([_scale, _flex]),
            builder: (context, child) {
              final f = _flex.value;
              final s = _scale.value;
              // Jelly: stretch along the drag, squeeze across it.
              final sx = s * (1 + f * 0.0045);
              final sy = s * (1 - f.abs() * 0.0022);
              return Transform.translate(
                offset: Offset(f, 0),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.diagonal3Values(sx, sy, 1),
                  child: child,
                ),
              );
            },
            child: RepaintBoundary(key: _boundaryKey, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// One row of the spring context menu.
class SpringMenuItem {
  const SpringMenuItem(
    this.value,
    this.title,
    this.icon, {
    this.destructive,
    this.accent,
    this.sticky = false,
  });
  final Object value;
  final String title;
  final String icon;
  final bool? destructive;

  /// Dropdown rows that stay open (genre checkboxes): tapping applies the
  /// change and rebuilds the rows instead of closing the menu.
  final bool sticky;

  /// Harbor's data-active row: the toggled-off state (watchlisted, …)
  /// renders in the accent color.
  final bool? accent;
}

/// UIKit-style context menu: the screen dims AND blurs, the pressed card's
/// snapshot lifts (scales up on a spring), and the glass menu card pops from
/// under it. Without a lift (plain anchors) it still springs open.
Future<T?> showSpringContextMenu<T>(
  BuildContext context, {
  required List<SpringMenuItem> items,
  required Offset anchor,
  double width = 280,
}) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
  final source = _pendingCardLift?.rect;
  Offset useAnchor = source?.center ?? anchor;
  final menuWidth = math.min(width, overlay.size.width - 16);
  final menuHeight = items.length * 46.0 + 2;
  final maxLeft = math.max(8.0, overlay.size.width - menuWidth - 8);
  final left = (useAnchor.dx - menuWidth / 2).clamp(8.0, maxLeft).toDouble();
  double top;
  if (source != null &&
      source.bottom + menuHeight + 10 <= overlay.size.height) {
    top = source.bottom + 4;
  } else if (source != null && source.top - menuHeight - 10 >= 0) {
    top = source.top - menuHeight - 4;
  } else {
    top = useAnchor.dy
        .clamp(8.0, math.max(8.0, overlay.size.height - menuHeight - 16))
        .toDouble();
  }
  return showDialog<T>(
    context: context,
    barrierColor: Colors.transparent,
    barrierDismissible: true,
    useSafeArea: false,
    builder: (dialogContext) => _SpringContextMenuCard<T>(
      items: items,
      left: left,
      top: top,
      width: menuWidth,
      sourceRect: source,
    ),
  );
}

class _SpringContextMenuCard<T> extends StatefulWidget {
  const _SpringContextMenuCard({
    required this.items,
    required this.left,
    required this.top,
    required this.width,
    this.sourceRect,
  });

  final List<SpringMenuItem> items;
  final double left;
  final double top;
  final double width;
  final Rect? sourceRect;

  @override
  State<_SpringContextMenuCard<T>> createState() =>
      _SpringContextMenuCardState<T>();
}

class _SpringContextMenuCardState<T> extends State<_SpringContextMenuCard<T>>
    with TickerProviderStateMixin {
  // Constants measured frame-by-frame from the site's menu video:
  // opens to full size in ~200ms with ~1% overshoot (damping ratio ~0.85,
  // response ~0.25s); closes back into the source in ~230ms; the backdrop
  // dim + blur fade in, they never pop.
  late final AnimationController _scale = AnimationController.unbounded(
    vsync: this,
  )..value = 0.40;
  late final AnimationController _fade = AnimationController.unbounded(
    vsync: this,
  )..value = 0;
  late final AnimationController _blur = AnimationController.unbounded(
    vsync: this,
  )..value = 0;
  late final AnimationController _dim = AnimationController.unbounded(
    vsync: this,
  )..value = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    debugPrint(
      'SpringMenu open: left=${widget.left} top=${widget.top} '
      'w=${widget.width} source=${widget.sourceRect} '
      'items=${widget.items.length}',
    );
    _scale.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 620, damping: 42),
        0.40,
        1,
        0,
      ),
    );
    _fade.animateTo(1, duration: const Duration(milliseconds: 90));
    _blur.animateTo(1, duration: const Duration(milliseconds: 200));
    _dim.animateTo(1, duration: const Duration(milliseconds: 260));
  }

  /// Close: shrink + blur back into the source element, backdrop fades out,
  /// then pop.
  Future<void> _close([Object? result]) async {
    if (_closing) return;
    _closing = true;
    final ctx = context;
    _scale.animateWith(
      SpringSimulation(
        const SpringDescription(mass: 1, stiffness: 700, damping: 46),
        0.40,
        0.45,
        0,
      ),
    );
    _fade.animateTo(0, duration: const Duration(milliseconds: 150));
    _blur.animateTo(0, duration: const Duration(milliseconds: 150));
    _dim.animateTo(0, duration: const Duration(milliseconds: 190));
    await Future<void>.delayed(const Duration(milliseconds: 180));
    if (Navigator.of(ctx).canPop()) {
      Navigator.of(ctx).pop(result);
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    _fade.dispose();
    _blur.dispose();
    _dim.dispose();
    super.dispose();
  }

  bool get _belowSource {
    final source = widget.sourceRect;
    if (source == null) return true;
    return widget.top >= source.bottom;
  }

  Alignment get _growOrigin {
    final source = widget.sourceRect;
    if (source == null) return Alignment.center;
    if (widget.top >= source.bottom) return Alignment.topCenter;
    if (widget.top + 260 <= source.top) return Alignment.bottomCenter;
    return Alignment.center;
  }

  @override
  Widget build(BuildContext context) {
    final palette = appPaletteNotifier.value;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => unawaited(_close()),
      child: SizedBox.expand(
        child: Stack(
          children: [
            // Backdrop: dim + blur FADE in and out with the menu.
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _dim,
                builder: (context, child) {
                  final t = _dim.value.clamp(0.0, 1.0);
                  return BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: math.max(0.001, 14 * t),
                      sigmaY: math.max(0.001, 14 * t),
                    ),
                    child: Container(
                      color: Colors.black.withValues(alpha: .24 * t),
                    ),
                  );
                },
              ),
            ),
            Positioned(
              left: widget.left,
              top: widget.top,
              width: widget.width,
              child: AnimatedBuilder(
                animation: Listenable.merge([_scale, _fade, _blur]),
                builder: (context, child) => Opacity(
                  opacity: (0.45 + 0.55 * _fade.value).clamp(0.0, 1.0),
                  child: Transform.scale(
                    scale: _scale.value.clamp(0.05, 1.35),
                    alignment: _growOrigin,
                    child: child,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: math.max(
                        0.001,
                        10 * (1 - _blur.value.clamp(0.0, 1.0)),
                      ),
                      sigmaY: math.max(
                        0.001,
                        10 * (1 - _blur.value.clamp(0.0, 1.0)),
                      ),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: surfaceColor.withValues(alpha: .92),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: palette.edge),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: .55),
                            blurRadius: 42,
                            offset: const Offset(0, 18),
                            spreadRadius: -10,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < widget.items.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: .6,
                                color: Colors.white.withValues(alpha: .10),
                              ),
                            _SpringMenuRow<T>(
                              item: widget.items[i],
                              onTap: (value) => unawaited(_close(value)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpringMenuRow<T> extends StatelessWidget {
  const _SpringMenuRow({required this.item, required this.onTap});

  final SpringMenuItem item;
  final ValueChanged<Object> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = appPaletteNotifier.value;
    final color = (item.destructive ?? false) ? palette.danger : palette.accent;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap(item.value);
        },
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              HarborIcon(item.icon, size: 18, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}