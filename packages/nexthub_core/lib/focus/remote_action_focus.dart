import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../theme/held_menu_visuals.dart';
import 'tv_focus_engine.dart';

typedef RemoteDirectionalAction = KeyEventResult Function(
  FocusNode node,
  KeyEvent event,
);

/// Lets the app shell give the remote a predictable path back to global nav.
class RemoteNavigationFocus {
  static List<FocusNode> _nodes = const [];
  static FocusNode? _selectedTab;

  static void register({
    required List<FocusNode> nodes,
    required FocusNode selectedTab,
  }) {
    _nodes = List<FocusNode>.unmodifiable(nodes);
    _selectedTab = selectedTab;
  }

  static void unregister(List<FocusNode> nodes) {
    if (_nodes.any(nodes.contains)) {
      _nodes = const [];
      _selectedTab = null;
    }
  }

  static bool contains(FocusNode? node) =>
      node != null && _nodes.contains(node);

  static bool focusSelectedTab() {
    final node = _selectedTab;
    if (node == null || !node.canRequestFocus) return false;
    node.requestFocus();
    return true;
  }
}

/// Gives custom gesture-based controls D-pad focus, activation, and a visible
/// focus ring while preserving their existing touch behavior.
class RemoteActionFocus extends StatefulWidget {
  const RemoteActionFocus({
    super.key,
    required this.child,
    required this.onActivate,
    this.onLongActivate,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.focusNode,
    this.autofocus = false,
    this.onDirectionalAction,
    this.preferred = false,
    this.sheet,
  });

  final Widget child;
  final VoidCallback onActivate;

  /// Held OK on the TV ring: the long-press action.
  final VoidCallback? onLongActivate;
  final BorderRadius borderRadius;
  final FocusNode? focusNode;
  final bool autofocus;
  final RemoteDirectionalAction? onDirectionalAction;

  /// Harbor: a fresh DOWN lands the ring on the selected tab.
  final bool preferred;

  /// Harbor's data-bp-dialog scope identity; see TvFocusTarget.sheet.
  final Object? sheet;

  @override
  State<RemoteActionFocus> createState() => RemoteActionFocusState();
}

class RemoteActionFocusState extends State<RemoteActionFocus> {
  bool _hasFocus = false;

  /// The control paints its own ring only when the engine's overlay ring
  /// isn't hosting the visuals: on pushed Big Picture routes and layouts
  /// without the ring overlay.
  bool get _selfRingVisible =>
      _hasFocus && !TvFocusEngine.instance.overlayVisible.value;

  /// True while the Big Picture focus engine has its ring on this control:
  /// the control lifts itself (Harbor's focused-card scale) under the ring.
  bool _engineFocused = false;

  TvFocusTarget? _engineTarget;

  FocusNode? _internalNode;

  FocusNode get _effectiveNode =>
      widget.focusNode ?? (_internalNode ??= FocusNode());

  void _syncEngineTarget() {
    final target = TvFocusTarget(
      context,
      widget.onActivate,
      tvRowKeyOf(context),
      onLongActivate: widget.onLongActivate,
      preferred: widget.preferred,
      sheet: widget.sheet,
    );
    target.node = _effectiveNode;
    target.childType = widget.child.runtimeType.toString();
    TvFocusEngine.instance.register(target);
    _engineTarget = target;
    _handleEngineTargetChanged();
    // Autofocus can claim focus before registration: adopt the engine now
    // so the launch ring lands on the seeded control (the active tab).
    final node = widget.focusNode;
    if (node != null && node.hasFocus) {
      TvFocusEngine.instance.adoptFocus(target);
    }
  }

  void _handleEngineTargetChanged() {
    final focused = mounted && _engineTarget != null
        ? identical(
            TvFocusEngine.instance.currentTarget.value,
            _engineTarget,
          )
        : false;
    if (focused == _engineFocused || !mounted) return;
    // currentTarget can change while OTHER RemoteActionFocus widgets are
    // being built (a field's didUpdateWidget adopts the engine) — a
    // synchronous setState here throws "marked as needing to build during
    // build" and KILLS the notification dispatch, breaking ring seeding.
    void apply() {
      if (!mounted || focused == _engineFocused) return;
      setState(() => _engineFocused = focused);
    }

    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => apply());
    } else {
      apply();
    }
  }

  void _handleOverlayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    TvFocusEngine.instance.overlayVisible.addListener(_handleOverlayChanged);
    TvFocusEngine.instance.currentTarget.addListener(_handleEngineTargetChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncEngineTarget();
    });
  }

  @override
  void didUpdateWidget(covariant RemoteActionFocus old) {
    super.didUpdateWidget(old);
    if (old.onActivate != widget.onActivate && mounted) {
      _syncEngineTarget();
    }
  }

  @override
  void dispose() {
    if (widget.focusNode == null) _internalNode?.dispose();
    TvFocusEngine.instance.overlayVisible.removeListener(_handleOverlayChanged);
    TvFocusEngine.instance.currentTarget.removeListener(
      _handleEngineTargetChanged,
    );
    if (_engineTarget != null) {
      TvFocusEngine.instance.unregister(context);
      _engineTarget = null;
    }
    super.dispose();
  }

  static const _activateKeys = <LogicalKeyboardKey>[
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  ];

  void _onFocusChange(bool focused) {
    if (_hasFocus != focused && mounted) setState(() => _hasFocus = focused);
    if (!focused) return;
    // Nuvio-style: the ring follows real focus. The engine adopts the
    // focused control (ring position, OK activation target). The target is
    // read inside the callback: registration's own post-frame runs first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _engineTarget;
      if (target != null) TvFocusEngine.instance.adoptFocus(target);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Compose's bringIntoView: each enclosing scroller is adjusted on its
      // OWN axis, minimally. The stock ensureVisible scrolls every axis of
      // every ancestor scroller, which made the page jump while walking a
      // rail.
      final h = _scrollableOf(context, AxisDirection.right);
      final v = _scrollableOf(context, AxisDirection.down);
      if (h != null) _revealIn(h, horizontal: true);
      if (v != null) _revealIn(v, horizontal: false);
    });
  }

  ScrollableState? _scrollableOf(BuildContext context, AxisDirection dir) {
    ScrollableState? found;
    // Tab switches deactivate the previously focused control between the
    // focus move and this post-frame callback: an ancestor walk on a dead
    // element asserts (and takes the whole tree down in debug).
    if (!context.mounted) return null;
    try {
      context.visitAncestorElements((el) {
      final w = el.widget;
      if (w is Scrollable && w.axisDirection == dir) {
        // The Scrollable's own state.
          found = (el as StatefulElement).state as ScrollableState;
          return false;
        }
        return true;
      });
    } catch (_) {
      return null;
    }
    return found;
  }

  void _revealIn(ScrollableState state, {required bool horizontal}) {
    try {
      final box = context.findRenderObject() as RenderBox?;
      final vp = state.context.findRenderObject() as RenderBox?;
      if (box == null || vp == null || !box.attached || !vp.attached) return;
      final rel = box.localToGlobal(Offset.zero, ancestor: vp);
      final p = state.position;
      final double start, size;
      if (horizontal) {
        start = rel.dx + p.pixels;
        size = box.size.width;
      } else {
        start = rel.dy + p.pixels;
        size = box.size.height;
      }
      final viewStart = p.pixels;
      final viewEnd = p.pixels + p.viewportDimension;
      double? target;
      if (start < viewStart) {
        target = start;
      } else if (start + size > viewEnd) {
        target = start + size - p.viewportDimension;
      }
      if (target == null || (target - p.pixels).abs() < 1) return;
      p.animateTo(
        target.clamp(p.minScrollExtent, p.maxScrollExtent),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {}
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    // OK activation is owned by the engine's press/hold flow: the shell's
    // scope handles the key (down starts the 550ms hold timer, up
    // activates). An instant node-level activate would double-fire with
    // the scope's up-event activation and break hold-OK context menus.
    if (event is KeyDownEvent && widget.onDirectionalAction != null) {
      return widget.onDirectionalAction!(node, event);
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _effectiveNode,
    autofocus: widget.autofocus,
    descendantsAreFocusable: false,
    descendantsAreTraversable: false,
    onFocusChange: _onFocusChange,
    onKeyEvent: _onKeyEvent,
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        // Big Picture: the ringed control lifts (Harbor's card focus scale).
        AnimatedScale(
          scale: _engineFocused ? 1.045 : 1.0,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              decoration: BoxDecoration(
                borderRadius: widget.borderRadius,
                border: Border.all(
                  // Palette-driven so the ring re-themes with Noir/Nexthub.
                  // Inside the Big Picture shell the engine's overlay ring is
                  // the only ring — a stray Flutter focus (e.g. restored
                  // after the hero cycles) must not paint a second one.
                  color: _selfRingVisible ? heldMenuRim : Colors.transparent,
                  width: 2,
                ),
                boxShadow: _selfRingVisible
                    ? [
                        BoxShadow(
                          color: heldMenuRim.withValues(alpha: .24),
                          blurRadius: 14,
                          spreadRadius: 1,
                        ),
                      ]
                    : const [],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Keeps TV sliders as normal focus targets until the user activates them.
/// In directional navigation, arrows first move focus between controls. Press
/// OK to edit the focused slider; left/right then adjust it, while up/down
/// leave edit mode and continue moving focus.
class RemoteFocusSlider extends StatefulWidget {
  const RemoteFocusSlider({super.key, required this.builder});

  final Widget Function(FocusNode focusNode) builder;

  @override
  State<RemoteFocusSlider> createState() => _RemoteFocusSliderState();
}

class _RemoteFocusSliderState extends State<RemoteFocusSlider> {
  late final FocusNode _focusNode = FocusNode();
  bool _isEditing = false;

  static const _activateKeys = <LogicalKeyboardKey>[
    LogicalKeyboardKey.select,
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
    LogicalKeyboardKey.gameButtonA,
  ];

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChanged);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
  }

  void _handleFocusChanged() {
    if (!_focusNode.hasFocus && _isEditing && mounted) {
      setState(() => _isEditing = false);
    }
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (!mounted ||
        !identical(FocusManager.instance.primaryFocus, _focusNode)) {
      return false;
    }
    if (MediaQuery.maybeNavigationModeOf(context) !=
        NavigationMode.directional) {
      return false;
    }

    if (event is KeyDownEvent && _activateKeys.contains(event.logicalKey)) {
      setState(() => _isEditing = !_isEditing);
      return true;
    }

    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }

    final direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => TraversalDirection.up,
      LogicalKeyboardKey.arrowDown => TraversalDirection.down,
      LogicalKeyboardKey.arrowLeft => TraversalDirection.left,
      LogicalKeyboardKey.arrowRight => TraversalDirection.right,
      _ => null,
    };
    if (direction == null) return false;

    if (_isEditing &&
        (direction == TraversalDirection.left ||
            direction == TraversalDirection.right)) {
      // Leave horizontal adjustment to Slider after the user presses OK.
      return false;
    }

    if (_isEditing) setState(() => _isEditing = false);
    _focusNode.focusInDirection(direction);
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    _focusNode.removeListener(_handleFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_focusNode);
}
