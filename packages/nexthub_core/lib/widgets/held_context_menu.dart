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

import '../addons/addons.dart';
import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';
import '../theme/held_menu_visuals.dart';
import '../theme/theme.dart';
import 'press_physics.dart';

Color get heldMenuLabel => appPaletteNotifier.value.ink;

/// Hairline separators inside the menu.
Color get heldMenuSeparator => Colors.white.withValues(alpha: .10);

/// Pressed-row fill.
Color get heldMenuPressed => Colors.white.withValues(alpha: .08);

/// Row icon color (the accent).
Color get heldMenuIcon => appPaletteNotifier.value.accent;

/// The held-menu panel recipe: rim border + drop shadow, ClipRRect frost at
/// sigma 24 and the translucent surfaceColor fill.
class HeldMenuSurface extends StatelessWidget {
  const HeldMenuSurface({super.key, required this.child, this.radius = 18});

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: heldMenuRim, width: .5),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .30),
          blurRadius: 48,
          offset: const Offset(0, 10),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: ColoredBox(
          color: heldMenuFill.withValues(alpha: .60),
          child: child,
        ),
      ),
    ),
  );
}

class HeldItem {
  HeldItem(this.bounds) : image = ValueNotifier<ui.Image?>(null);

  final Rect bounds;
  final ValueNotifier<ui.Image?> image;

  void dispose() {
    image.value?.dispose();
    image.dispose();
  }
}

/// The last hold, for a menu that wants to lift the held item out of its
/// list rather than hang off a plain rect. A single slot: only one item can
/// be held at a time, and the host reads it in the same call stack the hold
/// fired in (BitChord's LongPressOrigin).
class HeldOrigin {
  HeldOrigin._();

  static HeldItem? _held;
  static int _atMs = 0;

  // Harbor's page-background and hero right-clicks open the menu at the
  // cursor; on touch that becomes the long-press point. Recorded on the
  // press, consumed by the next menu open (BitChord's MenuAnchor slot).
  static Rect? _pointer;
  static int _pointerAtMs = 0;

  static void recordPointer(Offset globalPosition) {
    _pointer = Rect.fromCenter(center: globalPosition, width: 1, height: 1);
    _pointerAtMs = DateTime.now().millisecondsSinceEpoch;
  }

  static Rect? takePointer() {
    final rect = _pointer;
    _pointer = null;
    if (rect == null) return null;
    if (DateTime.now().millisecondsSinceEpoch - _pointerAtMs < 3000) {
      return rect;
    }
    return null;
  }

  static void record(HeldItem item) {
    _held?.dispose();
    _held = item;
    _atMs = DateTime.now().millisecondsSinceEpoch;
  }

  /// The held item if this opening was a hold, or null when it wasn't.
  static HeldItem? consume() {
    final item = _held;
    _held = null;
    if (item == null) return null;
    if (DateTime.now().millisecondsSinceEpoch - _atMs < 500) return item;
    item.dispose();
    return null;
  }
}

/// Records the hold: the boundary's bounds in the root overlay's space (the
/// space the menu host places everything in) and its own drawing, one frame
/// after the hold. [scaleCompensation] undoes a press scale applied above the
/// boundary, so the bounds are the item's resting ones.
Future<void> captureHeldOrigin(
  BuildContext context,
  RenderRepaintBoundary? boundary, {
  double scaleCompensation = 1,
}) async {
  try {
    if (boundary == null || !boundary.attached || boundary.size.width <= 4) {
      return;
    }
    final overlayBox =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()
            as RenderBox;
    var rect =
        boundary.localToGlobal(Offset.zero, ancestor: overlayBox) &
        boundary.size;
    if ((scaleCompensation - 1).abs() > 0.005) {
      rect = Rect.fromCenter(
        center: rect.center,
        width: rect.width / scaleCompensation,
        height: rect.height / scaleCompensation,
      );
    }
    final held = HeldItem(rect);
    HeldOrigin.record(held);
    final pixelRatio = math.min(MediaQuery.devicePixelRatioOf(context), 3.0);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        held.image.value = await boundary.toImage(pixelRatio: pixelRatio);
      } catch (_) {}
    });
  } catch (_) {}
}

/// The hold region for pressables that are not [BouncyButton]: a long-press
/// lands here, records the held item, and the menu lifts it out of its list.
class HeldPressRegion extends StatefulWidget {
  const HeldPressRegion({
    super.key,
    required this.child,
    this.onLongPress,
    // Harbor's page-background right-clicks open the menu at the cursor
    // without lifting the page — capture:false does the same for a hold.
    this.capture = true,
  });

  final Widget child;
  final VoidCallback? onLongPress;
  final bool capture;

  @override
  State<HeldPressRegion> createState() => _HeldPressRegionState();
}

class _HeldPressRegionState extends State<HeldPressRegion> {
  final GlobalKey _key = GlobalKey();

  Future<void> _handleLongPress() async {
    HapticFeedback.mediumImpact();
    if (widget.capture) {
      await captureHeldOrigin(
        context,
        _key.currentContext?.findRenderObject() as RenderRepaintBoundary?,
      );
    }
    widget.onLongPress?.call();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: _key,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onLongPress: widget.onLongPress == null
            ? null
            : () => unawaited(_handleLongPress()),
        onLongPressStart: widget.onLongPress == null || widget.capture
            ? null
            : (details) => HeldOrigin.recordPointer(details.globalPosition),
        child: widget.child,
      ),
    );
  }
}

/// Harbor's person right-click menu (kind "person"): one action, share the
/// profile. Long-press lifts the card; the share copies the TMDB profile
/// link, the app's share convention.
Future<void> showPersonContextMenu(
  BuildContext context, {
  required int tmdbId,
  required String name,
}) async {
  if (tmdbId <= 0) return;
  final action = await showHeldContextMenu<Object>(
    context,
    items: [
      const SpringMenuItem('share', 'Share as link', HarborIcons.share_rounded),
    ],
  );
  if (action == null || !context.mounted) return;
  final uri = Uri.https('www.themoviedb.org', '/person/$tmdbId');
  await Clipboard.setData(ClipboardData(text: uri.toString()));
  showAppToast(context, '$name link copied.');
}

/// Opens the held-item context menu. When the opening came from a hold
/// (HeldOrigin has a fresh item) the item lifts onto its plate; otherwise
/// the same menu hangs off the pressed widget's rect, like a ⋮ button's.
Future<T?> showHeldContextMenu<T>(
  BuildContext context, {
  List<SpringMenuItem>? items,
  /// Dropdown mode: the menu hangs below the anchor's bottom edge, like the
  /// pill dropdowns it replaces.
  bool belowAnchor = false,
  /// When set, sticky rows re-run this provider after every sticky tap and
  /// the menu stays open (genre checkboxes).
  List<SpringMenuItem> Function()? itemsProvider,
  void Function(SpringMenuItem item)? onStickyTap,
}) {
  final overlayBox =
      Overlay.of(context, rootOverlay: true).context.findRenderObject()
          as RenderBox;
  final box = context.findRenderObject() as RenderBox?;
  Rect? anchorRect;
  if (box != null && box.attached && box.hasSize) {
    try {
      anchorRect =
          box.localToGlobal(Offset.zero, ancestor: overlayBox) & box.size;
    } catch (_) {
      anchorRect = null;
    }
  }
  final held = HeldOrigin.consume();
  // A long-press point recorded by a no-lift surface (page background,
  // hero) positions the menu at the finger, like Harbor's cursor menus.
  anchorRect = HeldOrigin.takePointer() ?? anchorRect;
  final completer = Completer<T?>();
  _heldMenuCompleter = completer;
  unawaited(
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<T>(
        pageBuilder: (_, __, ___) => _HeldContextMenuCard<T>(
          items: items,
          held: held,
          anchor: anchorRect,
          belowAnchor: belowAnchor,
          itemsProvider: itemsProvider,
          onStickyTap: onStickyTap,
        ),
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    ),
  );
  return completer.future;
}

Completer<Object?>? _heldMenuCompleter;

class _HeldContextMenuCard<T> extends StatefulWidget {
  const _HeldContextMenuCard({
    required this.items,
    this.held,
    this.anchor,
    this.belowAnchor = false,
    this.itemsProvider,
    this.onStickyTap,
  });

  final List<SpringMenuItem>? items;
  final HeldItem? held;
  final Rect? anchor;
  final bool belowAnchor;
  final List<SpringMenuItem> Function()? itemsProvider;
  final void Function(SpringMenuItem item)? onStickyTap;

  List<SpringMenuItem> get rows => itemsProvider?.call() ?? items ?? const [];

  @override
  State<_HeldContextMenuCard<T>> createState() =>
      _HeldContextMenuCardState<T>();
}

class _HeldContextMenuCardState<T> extends State<_HeldContextMenuCard<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress = AnimationController.unbounded(
    vsync: this,
  )..value = 0;
  final GlobalKey _menuKey = GlobalKey();
  double? _menuH;
  bool _closing = false;

  // BitChord: the held lift is underdamped on purpose — the small overshoot
  // is the "pop" of the item coming off the page (spring 0.72 / 420). A ⋮
  // menu is critically damped: it settles without overshooting (600).
  static final SpringDescription _liftSpring = SpringDescription(
    mass: 1,
    stiffness: 420,
    damping: 2 * math.sqrt(420) * 0.72,
  );
  static final SpringDescription _anchorSpring = SpringDescription(
    mass: 1,
    stiffness: 600,
    damping: 2 * math.sqrt(600),
  );

  // BitChord IosMenuColors roles, expressed in the app's live palette
  // (elevated for the slab, edge for rims and hairlines, ink for labels,
  // accentSoft for the pressed fill, danger for destructive rows) so the
  // menu re-skins with the active theme.
  static Color get _menuFill => heldMenuFill;
  static Color get _plate => heldMenuFill;
  static Color get _rim => heldMenuRim;
  static Color get _label => heldMenuLabel;
  static Color get _separator => heldMenuSeparator;
  static Color get _pressed => heldMenuPressed;
  static Color get _destructive => appPaletteNotifier.value.danger;
  static Color get _rowIcon => heldMenuIcon;

  bool get _heldMode => widget.held != null;

  @override
  void initState() {
    super.initState();
    // BitChord: the opening frame is the heaviest the menu has — every row
    // composed and measured. The panel waits, unseen, for that frame before
    // the spring runs; the spring would otherwise jump across it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rb = _menuKey.currentContext?.findRenderObject() as RenderBox?;
      if (rb != null && rb.hasSize) {
        setState(() => _menuH = rb.size.height);
      }
      _progress.animateWith(
        SpringSimulation(_heldMode ? _liftSpring : _anchorSpring, 0, 1, 0),
      );
    });
  }

  void _close(T? result) {
    if (_closing) return;
    _closing = true;
    if (result != null) _finish(result);
    _progress
        .animateTo(
          0,
          duration: Duration(milliseconds: _heldMode ? 230 : 170),
          curve: Curves.fastOutSlowIn,
        )
        .whenComplete(() {
          _finish(null);
          if (mounted) Navigator.of(context).pop();
        });
  }

  void _finish(T? result) {
    final c = _heldMenuCompleter;
    _heldMenuCompleter = null;
    if (c != null && !c.isCompleted) {
      c.complete(result as FutureOr<void>);
    }
  }

  @override
  void dispose() {
    widget.held?.dispose();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _close(null);
      },
      child: AbsorbPointer(
        absorbing: _closing,
        child: AnimatedBuilder(
          animation: _progress,
          builder: (context, _) => _buildLayout(context),
        ),
      ),
    );
  }

  Widget _buildLayout(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final h = MediaQuery.sizeOf(context).height;
    final padding = MediaQuery.paddingOf(context);
    final p = _progress.value.clamp(0.0, 1.0);

    final top = padding.top + 8.0;
    // Held: 8dp bottom breathing room; ⋮: 12dp (BitChord's insets).
    final bottom = h - padding.bottom - (_heldMode ? 8.0 : 12.0);

    // ---- Placement, ported from HeldContextMenu's measure block ----
    double plateLeft = 0, plateTop = 0, plateW = 0, plateH = 0;
    double liftScale = 1, fromDx = 0, fromDy = 0;
    double visualCX = 0, visualCY = 0;
    bool menuBelow = true, alignEnd = false, hangsDown = true;
    double menuLeft = 0, menuTop = 0, menuW = 0;
    double menuMaxH = double.infinity;

    if (_heldMode) {
      const m = 12.0, gap = 10.0, pad = 8.0;
      final itemB = widget.held!.bounds;
      plateW = itemB.width + pad * 2;
      plateH = itemB.height + pad * 2;
      // The plate at the item's own size; a full-width item is scaled down
      // just enough for the plate to clear the screen edges.
      liftScale = math.min(1.0, (w - m * 2) / math.max(1.0, plateW));
      final visualW = plateW * liftScale;
      final visualH = plateH * liftScale;
      final cX = itemB.center.dx, cY = itemB.center.dy;
      final visualLeft = (cX - visualW / 2)
          .clamp(m, math.max(m, w - m - visualW))
          .toDouble();
      var visualTop = (cY - visualH / 2)
          .clamp(top, math.max(top, bottom - visualH))
          .toDouble();
      menuW = math.min(w - m * 2, 256.0);
      menuMaxH = (bottom - top - visualH - gap).clamp(0.0, double.infinity);
      final menuH = math.min(_menuH ?? 0, menuMaxH);
      // The menu goes below by preference and above when the item is low on
      // screen; only when neither fits does the item climb to make room.
      menuBelow = true;
      if (!(visualTop + visualH + gap + menuH <= bottom)) {
        if (visualTop - gap - menuH >= top) {
          menuBelow = false;
        } else {
          menuBelow = true;
          visualTop = math.max(top, bottom - menuH - gap - visualH);
        }
      }
      visualCX = visualLeft + visualW / 2;
      visualCY = visualTop + visualH / 2;
      // The menu hangs off the item's nearer edge.
      alignEnd = visualCX > w / 2;
      menuLeft = (alignEnd ? visualLeft + visualW - menuW : visualLeft)
          .clamp(m, math.max(m, w - m - menuW))
          .toDouble();
      menuTop = menuBelow ? visualTop + visualH + gap : visualTop - gap - menuH;
      // The card is placed at its natural size and scaled about its centre.
      plateLeft = visualCX - plateW / 2;
      plateTop = visualCY - plateH / 2;
      // How far the card travels back to sit over what was held. At rest in
      // the list it is unscaled, so the picture lands exactly on the item.
      fromDx = cX - visualCX;
      fromDy = cY - visualCY;
    } else {
      const m = 14.0;
      menuW = math.min(256.0, w - m * 2);
      menuMaxH = (bottom - top).clamp(0.0, double.infinity);
      final menuH = math.min(_menuH ?? 0, menuMaxH);
      final anchor = widget.anchor;
      final lowest = math.max(top, bottom - menuH);
      hangsDown = anchor == null ||
          widget.belowAnchor ||
          anchor.center.dy < h / 2;
      menuLeft = ((anchor?.right ?? w - m) - menuW)
          .clamp(m, math.max(m, w - m - menuW))
          .toDouble();
      menuTop = widget.belowAnchor && anchor != null
          ? (anchor.bottom + 6).clamp(top, lowest)
          : hangsDown
          ? (anchor?.top ?? top).clamp(top, lowest)
          : lowest;
    }

    final children = <Widget>[
      // The page, pushed back. One alpha fades the whole of it rather than a
      // blur radius being animated per frame (BitChord's backdrop spacer).
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _close(null),
          child: _heldMode
              ? ClipRect(
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(
                      sigmaX: math.max(0.001, 14 * p),
                      sigmaY: math.max(0.001, 14 * p),
                    ),
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: .30 * p),
                      child: const SizedBox.expand(),
                    ),
                  ),
                )
              : ColoredBox(
                  color: Colors.black.withValues(alpha: .30 * p),
                  child: const SizedBox.expand(),
                ),
        ),
      ),
    ];

    // The held item, on its plate. Sized to the item's own bounds plus the
    // plate's margin, so at rest the picture on it is pixel for pixel what
    // was held — only the plate and shadow arriving are new.
    if (_heldMode) {
      children.add(
        Positioned(
          left: plateLeft,
          top: plateTop,
          width: plateW,
          height: plateH,
          child: Opacity(
            opacity: (p * 3).clamp(0.0, 1.0),
            child: Transform.translate(
              offset: Offset(
                ui.lerpDouble(fromDx, 0, p)!,
                ui.lerpDouble(fromDy, 0, p)!,
              ),
              child: Transform.scale(
                scale: ui.lerpDouble(1, liftScale, p)!,
                alignment: Alignment.center,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _plate,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _rim, width: .5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .40),
                          blurRadius: 40,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: ValueListenableBuilder<ui.Image?>(
                      valueListenable: widget.held!.image,
                      builder: (context, img, _) => img == null
                          ? const SizedBox.expand()
                          : ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: RawImage(
                                image: img,
                                fit: BoxFit.fill,
                                width: double.infinity,
                                height: double.infinity,
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // The menu panel: the same frosted plate the held item sits on, so the
    // item and its menu read as one thing lifted off the page. Without a
    // hold it carries its own frost over the page.
    final panelAlpha = _heldMode
        ? ((p - 0.1) / 0.9).clamp(0.0, 1.0)
        : (p * 2.5).clamp(0.0, 1.0);
    final menuScale = _heldMode
        ? ui.lerpDouble(0.55, 1, p)!
        : ui.lerpDouble(0.3, 1, p)!;
    // Grows out of the corner nearest the item (or the anchor's bottom
    // corner for a ⋮-style menu).
    final originAlign = _heldMode
        ? Alignment(alignEnd ? 1 : -1, menuBelow ? -1 : 1)
        : Alignment(1, hangsDown ? -1 : 1);

    children.add(
      Positioned(
        left: menuLeft,
        top: menuTop,
        width: menuW,
        child: Opacity(
          opacity: panelAlpha,
          child: Transform.scale(
            scale: menuScale,
            alignment: originAlign,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: _rim, width: .5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .30),
                      blurRadius: 48,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                    child: ColoredBox(
                      color: _menuFill.withValues(alpha: .60),
                      child: _panelBody(menuMaxH),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return Stack(children: children);
  }

  Widget _panelBody(double maxHeight) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: maxHeight.isFinite ? math.max(0, maxHeight) : 2000,
      ),
      child: SingleChildScrollView(
        clipBehavior: Clip.none,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            key: _menuKey,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < widget.rows.length; i++) ...[
                if (i > 0) const _HeldMenuSeparator(),
                _HeldMenuRow(
                  item: widget.rows[i],
                  onTap: () {
                    final item = widget.rows[i];
                    if (widget.itemsProvider != null && item.sticky) {
                      // Sticky dropdown rows apply and stay open.
                      widget.onStickyTap?.call(item);
                      setState(() {});
                      return;
                    }
                    _close(item.value as T);
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A hairline between rows (thin, full-bleed — the app's menu dividers).
class _HeldMenuSeparator extends StatelessWidget {
  const _HeldMenuSeparator();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: .6,
      color: _HeldContextMenuCardState._separator,
    );
  }
}

/// One line of an iOS-style menu: the glyph leading in a fixed column, so
/// the labels line up whether a row has one or not. Pressing paints a
/// rounded fill under the row rather than a ripple (BitChord IosMenuRow).
class _HeldMenuRow extends StatefulWidget {
  const _HeldMenuRow({required this.item, required this.onTap});

  final SpringMenuItem item;
  final VoidCallback onTap;

  @override
  State<_HeldMenuRow> createState() => _HeldMenuRowState();
}

class _HeldMenuRowState extends State<_HeldMenuRow> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final red = widget.item.destructive ?? false;
    final hot = (widget.item.accent ?? false) && !red;
    final foreground = red
        ? _HeldContextMenuCardState._destructive
        : hot
        ? _HeldContextMenuCardState._rowIcon
        : _HeldContextMenuCardState._label;
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: _down
                ? _HeldContextMenuCardState._pressed
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              HarborIcon(
                widget.item.icon,
                size: 18,
                color: foreground,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    inherit: false,
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: foreground,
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