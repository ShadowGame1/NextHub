// The TV focus engine — Harbor's Big Picture focus core, as an overlay
// layer on the existing tablet UI. Nothing in the layout changes: pressables
// (BouncyButton / SpringPressable / RemoteActionFocus) register themselves,
// and a D-pad moves a focus ring painted over the tree with the held-menu
// plate recipe. The first touch hides the ring — the tablet stays
// pixel-identical for touch use.
//
// Standalone library so the nav widgets (which import each other, not
// main.dart's part tree) can register.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:async';

import '../theme/app_palette.dart';
import '../theme/held_menu_visuals.dart';

/// Nuvio's remote model: real Flutter focus nodes + the framework's
/// directional search — but the policy ports Harbor's rules exactly:
///
/// - Horizontal moves stay inside the row band the focus is already in
///   (at a row's end the move refuses and the key simply does nothing).
/// - Vertical moves step band by band (rail row → rail row), landing on
///   the remembered column of that rail or its first card — never on a
class TvFocusTarget {
  TvFocusTarget(
    this.context,
    this.onActivate,
    this.rowKey, {
    this.onLongActivate,
    this.preferred = false,
    this.sheet,
  });

  final BuildContext context;
  final VoidCallback? onActivate;

  /// Held OK: the same menu a touch long-press opens.
  final VoidCallback? onLongActivate;

  /// Identity of the nearest horizontal scrollable — every card of one rail
  /// shares it, so the engine remembers the column per row automatically.
  final Object? rowKey;

  /// Harbor: a fresh DOWN lands the ring on the selected tab.
  final bool preferred;

  /// Harbor's data-bp-dialog: while a keyboard sheet (or similar overlay)
  /// is open, only targets sharing this identity are walkable.
  final Object? sheet;

  /// Debug: what the wrapped control is (the child widget's runtimeType).
  String childType = '?';

  /// The control's Flutter focus node (the Focus widget the
  /// RemoteActionFocus builds). The traversal policy hands nodes back.
  FocusNode? node;

  bool get mounted => context.mounted;
}

enum TvDir { up, down, left, right }

/// The Big Picture focus engine. The visual half: it owns the ring rect, the
/// current target (cards lift under it) and the OK short/long activation.
/// Movement itself is stock Flutter focus — see [BpFocusPolicy].
/// A pending keyboard-sheet session: which controller receives the keys,
/// which focus node gets the ring back on Done, and an optional live
/// change hook (search pages debounce off it).
class BpKeyboardRequest {
  const BpKeyboardRequest({
    required this.controller,
    this.restore,
    this.onChanged,
  });
  final TextEditingController controller;
  final FocusNode? restore;
  final ValueChanged<String>? onChanged;
}

/// Opens Harbor's keyboard sheet for [controller]. Every typing surface in
/// Big Picture funnels through this — the sheet is hosted once, at the app
/// level, so it covers pushed pages AND dialogs.
void openBpKeyboard(BpKeyboardRequest request) {
  TvFocusEngine.instance.keyboardRequest.value = request;
}

void closeBpKeyboard() {
  final request = TvFocusEngine.instance.keyboardRequest.value;
  TvFocusEngine.instance.keyboardRequest.value = null;
  final restore = request?.restore;
  if (restore != null && restore.context != null) {
    restore.requestFocus();
  }
}

class TvFocusEngine {
  TvFocusEngine._();

  static final TvFocusEngine instance = TvFocusEngine._();

  final List<TvFocusTarget> _targets = [];
  TvFocusTarget? _current;

  /// The ringed rect in the shell's coordinate space; the shell hosts the
  /// ring overlay.
  final ValueNotifier<Rect?> ringRect = ValueNotifier<Rect?>(null);

  /// The target the ring currently sits on. Big Picture cards listen to
  /// this to lift themselves (Harbor's focused-card scale) while the ring
  /// hugs their bounds.
  final ValueNotifier<TvFocusTarget?> currentTarget = ValueNotifier(null);

  /// Whether the hosted TvFocusRing overlay is painting right now. Controls
  /// draw their own fallback ring only when it is not (pushed routes,
  /// phone layout).
  final ValueNotifier<bool> overlayVisible = ValueNotifier(true);

  /// Harbor keyboard session (sheet is hosted at the app level; see
  /// BpKeyboardRequest/BpTypedField).
  final ValueNotifier<BpKeyboardRequest?> keyboardRequest =
      ValueNotifier<BpKeyboardRequest?>(null);

  /// Long-press Back: Nuvio jumps focus to the top nav. The shell registers
  /// a hook that focuses the active tab's node.
  VoidCallback? focusTopmostHook;

  /// Harbor's keyboard sheet: while non-null, focus pools narrow to the
  /// targets whose [TvFocusTarget.sheet] matches (data-bp-dialog).
  Object? activeSheet;

  /// True when the shell's hosted ring overlay may paint (no pushed route
  /// above the tab page, no root-navigator route). The shell registers it;
  /// the revalidate loop keeps the flag in step every frame.
  bool Function()? overlayGateHook;

  /// The coordinate space the shell paints the ring in. The app runs inside
  /// InterfaceScaleViewport's FittedBox, so global device pixels do NOT
  /// match the shell's local pixels — every rect must be measured against
  /// the shell's own render box or the ring lands skewed.
  BuildContext? spaceContext;

  RenderBox? get _spaceBox => spaceContext?.findRenderObject() as RenderBox?;

  Rect? _spaceRect() {
    final box = _spaceBox;
    try {
      if (box == null || !box.attached || !box.hasSize) return null;
      return box.localToGlobal(Offset.zero) & box.size;
    } catch (_) {
      return null;
    }
  }

  static Rect _screenRect() {
    final view = ui.PlatformDispatcher.instance.views.first;
    return Offset.zero & (view.physicalSize / view.devicePixelRatio);
  }

  /// The visible area in shell-space coordinates (the space every target
  /// rect is measured in).
  Rect get _visibleRect => _spaceRect() ?? _screenRect();

  /// Guest ring: measure whatever the framework focuses when it is not an
  /// engine target (Material buttons, sliders on shared pages). Returns
  /// null unless the control lives inside the shell's coordinate space —
  /// root routes (dialogs) measure nothing and get no ring.
  Rect? _guestRect() => _rectOfFocusNode(FocusManager.instance.primaryFocus);

  Rect? _rectOfFocusNode(FocusNode? focus) {
    final ctx = focus?.context;
    if (ctx is! Element) return null;
    try {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      final space = _spaceBox;
      if (space == null || !space.attached) return null;
      final rect = box.localToGlobal(Offset.zero, ancestor: space) & box.size;
      if (rect.width < 4 || rect.height < 4) return null;
      // A scope node (route/modal placeholder) covers the whole page — it
      // is never a control; skip it so the ring never lands there.
      if (rect.width > space.size.width * .8 &&
          rect.height > space.size.height * .8) {
        return null;
      }
      return rect;
    } catch (_) {
      return null;
    }
  }

  Size get _appSize {
    final box = _spaceBox;
    if (box != null && box.attached) {
      // The shell's box is the scaled virtual canvas; the app size is the
      // physical window it renders into.
      try {
        final app = box.localToGlobal(Offset.zero) & box.size;
        return app.size;
      } catch (_) {}
    }
    return const Size(1920, 1080);
  }

  /// App-global rect for [t]. The traversal pool must live in ONE space:
  /// the keyboard sheet's keys are outside the shell's scaled box, so
  /// shell-space rects would be null for them while page controls get
  /// scaled numbers — the band math then mixes spaces and oscillates.
  /// Relative geometry is preserved by the uniform interface scale, so
  /// app space is safe for every band/nearest-column comparison.
  Rect? _rectAppOf(TvFocusTarget t) {
    try {
      final box = t.context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      // box.size reports the LAYOUT size (virtual units), while
      // localToGlobal applies the interface-scale transform to the
      // origin only — mixing them made on-screen boxes ~1/0.65 wider
      // than reality and the horizontal walker skipped neighbours.
      // Measure both corners so the size carries the transform too.
      final rect = Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
      if (rect.width < 4 || rect.height < 4) return null;
      return rect;
    } catch (_) {
      return null;
    }
  }

  /// App-global rect for a focus node (same rules as [_rectAppOf]).
  Rect? _rectAppOfNode(FocusNode? focus) {
    final ctx = focus?.context;
    if (ctx is! Element) return null;
    try {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      final rect = Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
      if (rect.width < 4 || rect.height < 4) return null;
      return rect;
    } catch (_) {
      return null;
    }
  }

  Rect? _rectOf(TvFocusTarget t) {
    try {
      final box = t.context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      final space = _spaceBox;
      Rect rect;
      if (space != null && space.attached) {
        try {
          // Measure against the shell's own space so the ring and the
          // screen math share one coordinate system under the scale.
          rect = box.localToGlobal(Offset.zero, ancestor: space) & box.size;
        } catch (_) {
          // Outside the shell (app-level keyboard sheet, dialogs):
          // app-global space is consistent among those candidates.
          rect = box.localToGlobal(Offset.zero) & box.size;
        }
      } else {
        rect = box.localToGlobal(Offset.zero) & box.size;
      }
      // Empty/degenerate rects crash Rect.lerp inside the ring's tween.
      if (rect.width < 4 || rect.height < 4) return null;
      return rect;
    } catch (_) {
      return null;
    }
  }

  /// All live targets (BouncyButton-backed controls). The traversal policy
  /// walks this instead of scope.traversalDescendants, which misses nodes
  /// inside nested scopes (the top bar vs the page route).
  Iterable<TvFocusTarget> get registeredTargets => _targets;

  void register(TvFocusTarget target) {
    _targets.removeWhere((t) => identical(t.context, target.context));
    try {
      target.node ??= Focus.maybeOf(target.context);
    } catch (_) {}
    _targets.add(target);
  }

  void unregister(BuildContext context) {
    _targets.removeWhere((t) => identical(t.context, context));
    if (_current != null && !_current!.mounted) {
      _current = null;
      currentTarget.value = null;
      // The ringed control is gone (hero cycle, page change): drop the ring
      // instead of leaving it floating over stale geometry.
      ringRect.value = null;
      if (_targets.isEmpty) touchSeen();
    }
  }

  /// Touch took over — the ring goes away and the engine stands down until
  /// the next D-pad key.
  void touchSeen() {
    _current = null;
    currentTarget.value = null;
    ringRect.value = null;
  }

  /// Called by controls when Flutter focus lands on them (the same event
  /// the traversal policy drives). The engine adopts the focused control.
  void adoptFocus(TvFocusTarget target) {
    _current = target;
    currentTarget.value = target;
    _scheduleRevalidate();
  }

  /// Adopts the registered control behind [node] (keyboard sheet keys and
  /// other fresh mounts whose framework focus request can lose the race).
  /// Safe to call from post-frame callbacks.
  final BpFocusPolicy _fallbackPolicy = BpFocusPolicy();

  bool _sheetOk(TvFocusTarget t) {
    final sheet = activeSheet;
    if (sheet == null) return true;
    return identical(t.sheet, sheet);
  }

  void adoptNode(FocusNode node) {
    for (final t in _targets) {
      if (identical(t.node, node) && t.mounted) {
        adoptFocus(t);
        return;
      }
    }
  }

  bool _editing() {
    final focus = FocusManager.instance.primaryFocus;
    final widget = focus?.context?.widget;
    if (widget is EditableText) return !widget.readOnly;
    return widget is TextField;
  }

  /// A control whose render box has left the screen (the shell chrome
  /// slides up while a page is pushed) must never activate — its route
  /// still reports isCurrent, which fired stale top-bar targets.
  bool _targetOnScreen(TvFocusTarget t) {
    try {
      final box = t.context.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return false;
      final top = box.localToGlobal(Offset.zero).dy;
      final bottom = top + box.size.height;
      return bottom > 0;
    } catch (_) {
      return false;
    }
  }

  bool _rectOnScreen(Rect rect) {
    final space = _spaceBox;
    if (space == null || !space.attached) return true;
    final h = space.size.height;
    if (h <= 0) return true;
    return rect.top >= 0 && rect.bottom <= h;
  }

  bool _routeIsCurrent(TvFocusTarget t) {
    try {
      // App-level controls (the keyboard sheet host lives above every
      // route) have no ModalRoute — they are always on top and current.
      final route = ModalRoute.of(t.context);
      if (route == null) return true;
      return route.isCurrent;
    } catch (_) {
      return false;
    }
  }

  /// Move the ring one step. The framework's directional search does the
  /// walking under the shell's [BpFocusPolicy] — rect-exact, row-locked.
  bool move(TvDir dir) {
    if (_editing()) return false;
    var primary = FocusManager.instance.primaryFocus;
    if (primary == null || !primary.canRequestFocus) {
      // No framework focus (app-level sheet keys whose focus request
      // never landed): walk from the adopted ring target directly.
      final t = _current;
      if (t == null || !t.mounted) return false;
      final direction = switch (dir) {
        TvDir.up => TraversalDirection.up,
        TvDir.down => TraversalDirection.down,
        TvDir.left => TraversalDirection.left,
        TvDir.right => TraversalDirection.right,
      };
      final node = t.node;
      if (node == null) return false;
      final fromRect = _rectAppOfNode(node);
      if (fromRect == null) return false;
      final next = _fallbackPolicy._harborNext(
        node,
        fromRect,
        direction,
        [
          for (final c in registeredTargets)
            if (c.mounted &&
                c.node != null &&
                _sheetOk(c) &&
                (activeSheet != null ||
                    (_routeIsCurrent(c) && _targetOnScreen(c))) &&
                _rectAppOf(c) != null)
              _BpCand(c.node!, _rectAppOf(c)!, c.rowKey),
        ],
      );
      if (next == null) return false;
      next.requestFocus();
      return true;
    }
    bool known(FocusNode? n) =>
        n != null &&
        registeredTargets.any((t) => t.mounted && identical(t.node, n));
    // The framework focus can drift onto an unregistered node (page scope,
    // shell wrapper) whose rect covers the whole app — walking from it
    // strands the ring (every band merges, nothing leads). Walk from the
    // adopted ring target instead.
    if (!known(primary)) {
      final t = _current;
      if (t != null && t.mounted && t.node != null && _sheetOk(t)) {
        final curRect = _rectAppOf(t);
        final driftRect = _rectAppOfNode(primary);
        final drifted = driftRect == null ||
            (driftRect.width >= _appSize.width * .7 &&
                driftRect.height >= _appSize.height * .7);
        if (drifted && curRect != null) {
          primary = t.node!;
        }
      }
    }
    if (known(primary)) {
      // Registered control: walk with Harbor's rules via the shell policy.
      return primary.focusInDirection(switch (dir) {
        TvDir.up => TraversalDirection.up,
        TvDir.down => TraversalDirection.down,
        TvDir.left => TraversalDirection.left,
        TvDir.right => TraversalDirection.right,
      });
    }
    // Unregistered focus (search text field, native inputs): do NOT steal
    // focus back to the top bar. Let the framework's own traversal move —
    // the policy falls back to its stock directional search for unknown
    // origins. Re-seeding happens through the long-back hook and route
    // restores instead.
    return primary.focusInDirection(switch (dir) {
      TvDir.up => TraversalDirection.up,
      TvDir.down => TraversalDirection.down,
      TvDir.left => TraversalDirection.left,
      TvDir.right => TraversalDirection.right,
    });
  }

  bool focusTopmost() {
    final hook = focusTopmostHook;
    if (hook != null) {
      hook();
      return true;
    }
    return false;
  }

  /// A route pushed: land the ring on the pushed route's first control
  /// (topmost, then leftmost) — Harbor/Nuvio re-focus the new page so the
  /// remote works the moment it opens. The ModalScope grabs focus during
  /// the transition, so callers retry for a few frames until a target
  /// wins.
  bool focusRouteTopmost() {
    // Already on a registered control of the current route (e.g. the
    // search field's own autofocus): keep it.
    final primary = FocusManager.instance.primaryFocus;
    if (primary != null) {
      for (final t in registeredTargets) {
        // "Already focused" only counts when the control is actually
        // visible: a reveal overshoot can strand focus on a control that
        // slid above the viewport, and the later retries must re-land.
        if (t.mounted &&
            identical(t.node, primary) &&
            _routeIsCurrent(t) &&
            _targetOnScreen(t)) {
          return false;
        }
      }
    }
    FocusNode? best;
    Rect? bestRect;
    for (final t in registeredTargets) {
      if (!t.mounted || t.node == null || !t.node!.canRequestFocus) continue;
      if (!_routeIsCurrent(t)) continue;
      final rect = _rectOf(t);
      if (rect == null) continue;
      // Mid-slide pages put their top controls above the viewport;
      // focusing those strands the ring off-screen. Land on visible
      // controls only.
      if (!_rectOnScreen(rect)) continue;
      final better = bestRect == null ||
          rect.top < bestRect!.top - 1 ||
          ((rect.top - bestRect.top).abs() <= 1 &&
              rect.left < bestRect.left);
      if (better) {
        best = t.node;
        bestRect = rect;
      }
    }
    if (best == null) {
      // Pages built from plain Material controls (FilledButton,
      // IconButton — the server pages) have no engine targets: fall back
      // to the route scope's own focusables. When the route holds focus,
      // primaryFocus IS its scope node.
      var scope = primary is FocusScopeNode ? primary : primary?.enclosingScope;
      if (scope != null) {
        while (scope!.enclosingScope != null &&
            scope.enclosingScope!.context != null) {
          scope = scope.enclosingScope;
        }
        try {
          for (final n in scope.traversalDescendants) {
            if (n is FocusScopeNode || !n.canRequestFocus) continue;
            final rect = _rectOfFocusNode(n);
            if (rect == null) continue;
            if (!_rectOnScreen(rect)) continue;
            final better = bestRect == null ||
                rect.top < bestRect!.top - 1 ||
                ((rect.top - bestRect.top).abs() <= 1 &&
                    rect.left < bestRect.left);
            if (better) {
              best = n;
              bestRect = rect;
            }
          }
        } catch (_) {}
      }
    }
    if (best == null) return false;
    best.requestFocus();
    return true;
  }

  void _setCurrent(TvFocusTarget t) {
    _current = t;
    currentTarget.value = t;
    _scheduleRevalidate();
  }

  bool _revalidating = false;

  /// Keeps the ring glued to its target while rails auto-scroll it into
  /// view: every frame the current target's rect is re-measured and the
  /// ring follows. One localToGlobal per frame — negligible on TV.
  void _scheduleRevalidate() {
    if (_revalidating) return;
    _revalidating = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _revalidating = false;
      final gate = (overlayGateHook?.call() ?? true) &&
          keyboardRequest.value == null;
      final t = _current;
      final focused = identical(
        FocusManager.instance.primaryFocus,
        (t != null && t.mounted) ? t.node : null,
      );
      if (t == null || !t.mounted || !focused) {
        // Guest ring: the framework focused a non-engine control. The
        // overlay ring follows it on any depth (its self-ring machinery
        // only exists for registered controls); measurement fails outside
        // the shell space, so root routes (dialogs) stay ringless.
        final guest = _guestRect()?.inflate(6);
        if (ringRect.value != guest) ringRect.value = guest;
        if (!gate && overlayVisible.value) overlayVisible.value = false;
        _scheduleRevalidate();
        return;
      }
      final rect = _rectOf(t);
      if (rect == null) return;
      final inflated = rect.inflate(6);
      // On pushed routes the shell ring steps aside (controls self-ring);
      // the target stays registered so focus restores on return.
      if (!gate) {
        if (ringRect.value != null) ringRect.value = null;
      } else if (inflated != ringRect.value) {
        ringRect.value = inflated;
      }
      if (overlayVisible.value != gate) overlayVisible.value = gate;
      _scheduleRevalidate();
    });
  }

  Timer? _okTimer;
  bool _okHeld = false;

  /// OK/Enter pressed and released quickly → activate; held ≥ 550ms → the
  /// long-activate (the context menu a touch long-press opens).
  void onOkKey(KeyEvent event) {
    if (_editing()) return;
    if (event is KeyDownEvent) {
      _okTimer?.cancel();
      _okTimer = Timer(const Duration(milliseconds: 550), () {
        _okHeld = true;
        _activateLong();
      });
      return;
    }
    if (event is KeyUpEvent) {
      _okTimer?.cancel();
      if (!_okHeld) {
        _activate();
      }
      _okHeld = false;
    }
  }

  void _activate() {
    final primary = FocusManager.instance.primaryFocus;
    // 1) The focused control IS a registered target: activate it — the
    // real focus wins over the last adopted ring target (a stale _current
    // from an earlier screen must never fire).
    if (primary != null) {
      for (final t in registeredTargets) {
        if (t.mounted &&
            identical(t.node, primary) &&
            _routeIsCurrent(t) &&
            _targetOnScreen(t)) {
          t.onActivate?.call();
          return;
        }
      }
    }
    // 2) The ringed target: focus may sit on the route scope (resume,
    // dialog close) while the ring still points at a live control.
    final t = _current;
    if (t != null &&
        t.mounted &&
        _routeIsCurrent(t) &&
        _targetOnScreen(t)) {
      t.onActivate?.call();
      return;
    }
    // Guest focus (Material buttons, sliders, segmented controls on shared
    // pages): activate through the framework's intent system so OK still
    // selects whatever the traversal highlighted — never on an editable
    // (even readOnly: activation opens the system IME the remote cannot
    // drive; fields are sheet-driven in Big Picture).
    final focusedWidget = primary?.context?.widget;
    if (focusedWidget is EditableText || focusedWidget is TextField) return;
    final ctx = primary?.context;
    if (ctx == null) return;
    try {
      Actions.invoke(ctx, const ActivateIntent());
    } catch (_) {}
  }

  void _activateLong() {
    final t = _current;
    if (t == null || !t.mounted) return;
    t.onLongActivate?.call();
  }
}

///   half-cut card at the screen edge.
///
/// Everything else stays stock Flutter: focus restoration on route pop,
/// activation on the focused node, minimal scrolling to reveal, and rects
/// computed by the framework (transforms honoured for free).
class _BpCand {
  const _BpCand(this.node, this.rect, this.rowKey);

  String get sheetRect => '${rect.left.round()},${rect.top.round()} ${rect.width.round()}x${rect.height.round()}';
  final FocusNode node;
  final Rect rect;

  /// Engine row key (rails); framework extras have none.
  final Object? rowKey;
}

class BpFocusPolicy extends WidgetOrderTraversalPolicy {
  final Map<Object, double> rowAnchors = {};

  /// Rect for any focused node, in app-global space — the ONE space the
  /// whole traversal pool shares (sheet keys live outside the shell's
  /// scaled box; mixing spaces made the band math oscillate).
  Rect? _rectOfNode(FocusNode node) {
    final ctx = node.context;
    if (ctx is! Element) return null;
    try {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) return null;
      final rect = Rect.fromPoints(
        box.localToGlobal(Offset.zero),
        box.localToGlobal(box.size.bottomRight(Offset.zero)),
      );
      if (rect.width < 4 || rect.height < 4) return null;
      // A scope node covers the whole page — never a control.
      if (rect.width > TvFocusEngine.instance._appSize.width * .8 &&
          rect.height > TvFocusEngine.instance._appSize.height * .8) {
        return null;
      }
      return rect;
    } catch (_) {
      return null;
    }
  }

  bool _sheetOk(TvFocusTarget t) {
    final sheet = TvFocusEngine.instance.activeSheet;
    if (sheet == null) return true;
    return identical(t.sheet, sheet);
  }

  List<(TvFocusTarget, Rect)> _pool(TvFocusTarget from) {
    final out = <(TvFocusTarget, Rect)>[];
    for (final t in TvFocusEngine.instance.registeredTargets) {
      if (identical(t, from) || !t.mounted) continue;
      if (!_sheetOk(t)) continue;
      final rect = TvFocusEngine.instance._rectOf(t);
      if (rect == null) continue;
      if (!TvFocusEngine.instance._routeIsCurrent(t)) continue;
      out.add((t, rect));
    }
    return out;
  }

  bool _sameBand(Rect a, Rect b) {
    final overlap = math.max(
      0.0,
      math.min(a.bottom, b.bottom) - math.max(a.top, b.top),
    );
    return overlap >= .45 * math.min(a.height, b.height);
  }

  /// The framework's directional walk. Overridden so the whole D-pad move
  /// runs through the engine's registry (the scope-limited default pool
  /// misses the top bar — it lives outside the page route's scope) and so
  /// Harbor's row rules apply: horizontal never leaves its band, vertical
  /// steps band by band.
  @override
  bool inDirection(FocusNode currentNode, TraversalDirection direction) {
    final origin = FocusManager.instance.primaryFocus ?? currentNode;
    final dir = switch (direction) {
      TraversalDirection.up => TvDir.up,
      TraversalDirection.down => TvDir.down,
      TraversalDirection.left => TvDir.left,
      TraversalDirection.right => TvDir.right,
    };
    // The candidate pool: engine targets first (they carry row keys), then
    // the route scope's own framework focusables — Material buttons,
    // segmented controls and sliders on shared pages. Without the union
    // the remote can never leave the engine-registered column for the
    // page's plain controls (settings: sidebar → section panel).
    final pool = <_BpCand>[];
    final narrowed = TvFocusEngine.instance.activeSheet != null;
    for (final t in TvFocusEngine.instance.registeredTargets) {
      if (!t.mounted || t.node == null) continue;
      if (!_sheetOk(t)) continue;
      // App-level sheet keys live above every route (ModalRoute.of is
      // null) — while a sheet is open the route check is skipped.
      if (!narrowed && !TvFocusEngine.instance._routeIsCurrent(t)) continue;
      // The slid-away shell chrome is not walkable-onto either.
      if (!narrowed && !TvFocusEngine.instance._targetOnScreen(t)) continue;
      final rect = TvFocusEngine.instance._rectAppOf(t);
      if (rect == null) continue;
      pool.add(_BpCand(t.node!, rect, t.rowKey));
    }
    // A keyboard sheet narrows the pool to its own keys — no extras.
    if (TvFocusEngine.instance.activeSheet != null) {
      final fromRect = _rectOfNode(origin);
      if (fromRect == null) return false;
      final next = _harborNext(origin, fromRect, direction, pool);
      if (next == null) return false;
      next.requestFocus();
      return true;
    }

    // The route scope's framework focusables, collected by walking the
    // raw focus tree (scope.children). traversalDescendants sorts with
    // group comparators that can throw on a mid-change tree — one dead
    // node then poisoned the whole pool and froze movement. Per-node
    // guards keep one bad node from hurting the rest.
    try {
      final scope = FocusScope.of(origin.context!);
      void collect(FocusNode n) {
        if (n is FocusScopeNode) {
          for (final child in n.children) {
            collect(child);
          }
          return;
        }
        if (identical(n, origin) || !n.canRequestFocus) return;
        for (final c in pool) {
          if (identical(c.node, n)) return;
        }
        try {
          // Fields are sheet-driven in Big Picture: the remote never
          // walks onto them (landing on one pops the system IME).
          final w = n.context?.widget;
          if (w is EditableText || w is TextField) return;
        } catch (_) {
          return;
        }
        final rect = _rectOfNode(n);
        if (rect == null) return;
        // Page wrappers and the shell Focus cover (almost) the whole app:
        // in band clustering they overlap every candidate and collapse all
        // bands into one, which froze DOWN at the nav bar.
        final app = TvFocusEngine.instance._appSize;
        if (rect.width >= app.width * .7 && rect.height >= app.height * .7) {
          return;
        }
        pool.add(_BpCand(n, rect, null));
      }
      for (final child in scope.children) {
        collect(child);
      }
    } catch (_) {}
    final fromRect = _rectOfNode(origin);
    if (fromRect == null) {
      // Unregistered origin outside the shell space (dialog): stock walk.
      final fallback = findFirstFocusInDirection(currentNode, direction);
      if (fallback == null) return false;
      fallback.requestFocus();
      return true;
    }
    final next = _harborNext(origin, fromRect, direction, pool);
    if (next == null) return false;
    next.requestFocus();
    return true;
  }

  FocusNode? _harborNext(
    FocusNode from,
    Rect fromRect,
    TraversalDirection dir,
    List<_BpCand> pool,
  ) {
    final horizontal = dir == TraversalDirection.left ||
        dir == TraversalDirection.right;
    final cells = pool
        .where((c) => !identical(c.node, from))
        .toList(growable: false);
    if (cells.isEmpty) return null;

    // Row-locked horizontal: nearest lead-edge neighbour in the same band.
    if (horizontal) {
      final forward = dir == TraversalDirection.right;
      // All same-band candidates of the pressed direction (the neighbours
      // visible to the walker) — when the immediate neighbour is MISSING
      // (unregistered there / filtered out), the skip actually means a
      // jump; the between-check below turns it into an exact step or a
      // no-op.
      final same = cells
          .where((e) => _sameBand(fromRect, e.rect))
          .toList(growable: false);
      _BpCand? best;
      var bestD = double.infinity;
      for (final e in cells) {
        final r = e.rect;
        if (!_sameBand(fromRect, r)) continue;
        final leads = forward
            ? r.left >= fromRect.right - 1
            : r.right <= fromRect.left + 1;
        if (!leads) continue;
        final d = (forward ? r.left - fromRect.right : fromRect.left - r.right)
                .abs() +
            (r.center.dy - fromRect.center.dy).abs() * .55;
        if (d < bestD) {
          bestD = d;
          best = e;
        }
      }
      return best?.node;
    }

    // Vertical: cluster into bands, step one band, land per Harbor.
    // The origin joins the clustering so its own band can be found — it
    // is filtered back out when landing. Oversized containers (page
    // wrappers, tall side panels) overlap every real control and would
    // chain all bands into one, freezing vertical movement — cluster
    // only real controls.
    final down = dir == TraversalDirection.down;
    final app = TvFocusEngine.instance._appSize;
    final all = [
      ...cells.where((e) =>
          e.rect.height < app.height * .6 && e.rect.width < app.width * .85),
      _BpCand(from, fromRect, null),
    ]..sort((a, b) => a.rect.top.compareTo(b.rect.top));
    final bands = <List<_BpCand>>[];
    for (final e in all) {
      List<_BpCand>? home;
      for (final band in bands) {
        for (final m in band) {
          if (_sameBand(m.rect, e.rect)) {
            home = band;
            break;
          }
        }
        if (home != null) break;
      }
      if (home == null) {
        home = [e];
        bands.add(home);
      } else {
        home.add(e);
      }
    }
    // An oversized ORIGIN (the page scope of a freshly pushed route) sits
    // "above" every band: DOWN enters the topmost band, UP has nowhere.
    // Joining it into the clustering would merge all bands into one.
    final fromOversized = fromRect.width >= TvFocusEngine.instance._appSize.width * .7 &&
        fromRect.height >= TvFocusEngine.instance._appSize.height * .7;
    var fromBand = -1;
    for (var i = 0; i < bands.length; i++) {
      if (bands[i].any((m) => identical(m.node, from))) fromBand = i;
    }
    if (fromOversized) {
      fromBand = down ? -1 : bands.length;
    }
    if (fromBand < 0 && !down) return null;
    if (fromBand < 0 && bands.isEmpty) return null;
    final targetIdx = down ? fromBand + 1 : fromBand - 1;
    if (targetIdx < 0 || targetIdx >= bands.length) {
      return null;
    }
    final target = bands[targetIdx];

    // Leaving a rail: remember the column (Harbor's anchorX).
    final fromRow = cells
        .where((c) => identical(c.node, from))
        .fold<Object?>(null, (_, c) => c.rowKey);
    if (fromRow != null) {
      rowAnchors[fromRow] = fromRect.center.dx;
    }

    final railTargets = target
        .where((e) => e.rowKey != null && !identical(e.node, from))
        .toList();
    if (railTargets.isNotEmpty) {
      // A rail band: restore its remembered column, else the nearest
      // column (the keyboard sheet's rows are rails too — landing the
      // leftmost key there makes half the keys unreachable).
      final anchor = rowAnchors[railTargets.first.rowKey] ?? fromRect.center.dx;
      _BpCand? nearest;
      var nearestD = double.infinity;
      for (final e in railTargets) {
        final d = (e.rect.center.dx - anchor).abs();
        if (d < nearestD) {
          nearestD = d;
          nearest = e;
        }
      }
      if (nearest != null) return nearest.node;
      return railTargets
          .reduce((a, b) => a.rect.left <= b.rect.left ? a : b)
          .node;
    }
    // A plain band (hero actions, section panels): nearest column.
    _BpCand? nearest;
    var nearestD = double.infinity;
    for (final e in target) {
      if (identical(e.node, from)) continue;
      final d = (e.rect.center.dx - fromRect.center.dx).abs();
      if (d < nearestD) {
        nearestD = d;
        nearest = e;
      }
    }
    return nearest?.node;
  }
}

/// Convenience for the pressables: the nearest horizontal scrollable's
/// identity, so cards of one rail share a row key.
Object? tvRowKeyOf(BuildContext context) {
  Object? horizontalKey;
  try {
    context.visitAncestorElements((Element element) {
      final widget = element.widget;
      if (widget is Scrollable && widget.axisDirection == AxisDirection.right) {
        horizontalKey = identityHashCode(element);
        return false;
      }
      return true;
    });
  } catch (_) {}
  return horizontalKey;
}

/// The focus ring, styled exactly like the held-menu plate: the hairline
/// edge rim plus the big soft drop shadow and a faint glow. The shell hosts
/// it (an IgnorePointer layer) so no global overlay plumbing is needed.
class TvFocusRing extends StatelessWidget {
  const TvFocusRing({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ValueListenableBuilder<Rect?>(
      valueListenable: TvFocusEngine.instance.ringRect,
      builder: (context, rect, _) {
        if (rect == null || rect.width < 4 || rect.height < 4) {
          return const SizedBox.shrink();
        }
        return Stack(
          children: [
            Positioned(
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: TweenAnimationBuilder<Rect?>(
                // RectTween: the generic Tween<Rect> cannot lerp rects.
                tween: RectTween(end: rect),
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                builder: (context, r, child) {
                  if (r == null) return const SizedBox.shrink();
                  return DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      // Harbor's plate rim, a touch heavier so the ring
                      // reads clearly at 10ft, plus the accent glow.
                      border: Border.all(color: heldMenuRim, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: cyanColor.withValues(alpha: .30),
                          blurRadius: 26,
                          spreadRadius: 3,
                        ),
                        BoxShadow(
                          color: Colors.white.withValues(alpha: .14),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .30),
                          blurRadius: 48,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}
