import 'dart:async';

import '../theme/harbor_icons.dart';

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../theme/app_palette.dart';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'bit_floating_nav.dart';
import '../focus/remote_action_focus.dart';

/// Shared by the profile setting and both glass surfaces.
final ValueNotifier<bool> lightweightUiEffectsNotifier = ValueNotifier(false);
final ValueNotifier<bool> isPocoDeviceNotifier = ValueNotifier(false);

/// The app-wide default scale. Harbor's accessibility setting starts at 80%;
/// keep the same baseline on phones, tablets and TVs. Used on first launch and
/// by the slider's reset action.
double defaultInterfaceScale() => 0.8;
final ValueNotifier<double> interfaceScaleNotifier = ValueNotifier(.8);

bool get useCompatibleAndroidGlassFallback =>
    defaultTargetPlatform == TargetPlatform.android &&
    !isPocoDeviceNotifier.value;

class _ResponsiveBottomNavFrame extends StatelessWidget {
  const _ResponsiveBottomNavFrame({required this.child, this.vertical = false});

  final Widget child;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    // InterfaceScaleViewport scales the complete canvas. Counter-scale the
    // navigation frame so its physical size stays fixed at the original 0.8
    // preference (the user's requested baseline).
    final navScale = .8 / interfaceScaleNotifier.value;
    final wideLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape &&
        size.width >= 720;
    if (vertical) {
      return SafeArea(
        minimum: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Transform.scale(
          scale: navScale,
          child: SizedBox(width: 74, child: Center(child: child)),
        ),
      );
    }

    final maxWidth = wideLandscape
        ? (size.width * .72).clamp(640.0, 1250.0).toDouble()
        : double.infinity;

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 7),
      child: Center(
        child: SizedBox(
          width: wideLandscape ? maxWidth : null,
          child: Transform.scale(
            scale: navScale,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Floating glass navigation with a selectable low-cost rendering mode.
class _LightweightBitChordBottomNav extends StatefulWidget {
  const _LightweightBitChordBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.onSearch,
    this.onProfile,
    required this.vertical,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final VoidCallback? onProfile;
  final bool vertical;

  @override
  State<_LightweightBitChordBottomNav> createState() =>
      LightweightBitChordBottomNavState();
}

class LightweightBitChordBottomNavState
    extends State<_LightweightBitChordBottomNav> {
  static const _labels = ['Home', 'Movies', 'Series', 'Library'];
  static const _icons = [
    HarborNavIcons.home,
    HarborNavIcons.movies,
    HarborNavIcons.tv,
    HarborNavIcons.library,
  ];

  late final List<FocusNode> _tabFocusNodes = List.generate(
    _labels.length,
    (index) => FocusNode(debugLabel: 'Navigation ${_labels[index]}'),
  );
  final FocusNode _profileFocusNode = FocusNode(debugLabel: 'Settings button');
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'Search button');

  double _tabWidth = 1;
  double _dragIndex = 0;
  bool _isDragging = false;
  bool _loadingShaders = false;
  ui.FragmentShader? _barShader;
  ui.FragmentShader? _pillShader;

  @override
  void initState() {
    super.initState();
    _dragIndex = widget.selectedIndex.toDouble();
    lightweightUiEffectsNotifier.addListener(_onEffectsChanged);
    if (!lightweightUiEffectsNotifier.value) _loadShaders();
  }

  @override
  void didUpdateWidget(covariant _LightweightBitChordBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedIndex != widget.selectedIndex && !_isDragging) {
      _dragIndex = widget.selectedIndex.toDouble();
    }
  }

  void _onEffectsChanged() {
    if (!lightweightUiEffectsNotifier.value) _loadShaders();
    if (mounted) setState(() {});
  }

  Future<void> _loadShaders() async {
    if (_loadingShaders || _barShader != null) return;
    _loadingShaders = true;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/bitchord_lens.frag',
      );
      if (!mounted) return;
      _barShader = program.fragmentShader();
      _pillShader = program.fragmentShader();
      setState(() {});
    } catch (_) {
      // Use the regular blur if shader filters are unavailable.
    } finally {
      _loadingShaders = false;
    }
  }

  void _startDrag(DragStartDetails details) {
    _isDragging = true;
    HapticFeedback.selectionClick();
  }

  void _updateDrag(DragUpdateDetails details) {
    setState(() {
      final dragDelta = widget.vertical ? details.delta.dy : details.delta.dx;
      _dragIndex = (_dragIndex + dragDelta / _tabWidth).clamp(
        0.0,
        (_labels.length - 1).toDouble(),
      );
    });
  }

  void _endDrag(DragEndDetails details) {
    final projected = _dragIndex + (details.primaryVelocity ?? 0) / 1100;
    final index = projected.round().clamp(0, _labels.length - 1);
    setState(() {
      _dragIndex = index.toDouble();
      _isDragging = false;
    });
    HapticFeedback.selectionClick();
    widget.onSelected(index);
  }

  void _cancelDrag() {
    if (!mounted) return;
    setState(() {
      _dragIndex = widget.selectedIndex.toDouble();
      _isDragging = false;
    });
  }

  void _selectTab(int index) {
    HapticFeedback.selectionClick();
    widget.onSelected(index);
  }

  void _registerRemoteNavigationFocus() {
    RemoteNavigationFocus.register(
      nodes: [..._tabFocusNodes, _profileFocusNode, _searchFocusNode],
      selectedTab: _tabFocusNodes[widget.selectedIndex],
    );
  }

  KeyEventResult _handleTabDirectionalKey(int index, KeyEvent event) {
    final key = event.logicalKey;
    if (widget.vertical) {
      if (key == LogicalKeyboardKey.arrowUp) {
        if (index > 0) {
          _tabFocusNodes[index - 1].requestFocus();
          return KeyEventResult.handled;
        }
        if (widget.onProfile != null) {
          _profileFocusNode.requestFocus();
          return KeyEventResult.handled;
        }
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (index < _labels.length - 1) {
          _tabFocusNodes[index + 1].requestFocus();
          return KeyEventResult.handled;
        }
        _searchFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
    } else {
      if (key == LogicalKeyboardKey.arrowLeft && index > 0) {
        _tabFocusNodes[index - 1].requestFocus();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft &&
          index == 0 &&
          widget.onProfile != null) {
        _profileFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        if (index < _labels.length - 1) {
          _tabFocusNodes[index + 1].requestFocus();
        } else {
          _searchFocusNode.requestFocus();
        }
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleProfileDirectionalKey(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _tabFocusNodes.first.requestFocus();
      return KeyEventResult.handled;
    }
    if (!widget.vertical && event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _tabFocusNodes.first.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleSearchDirectionalKey(KeyEvent event) {
    final key = event.logicalKey;
    if ((widget.vertical && key == LogicalKeyboardKey.arrowUp) ||
        (!widget.vertical && key == LogicalKeyboardKey.arrowLeft)) {
      _tabFocusNodes.last.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  ui.ImageFilter _glassFilter(
    ui.FragmentShader? shader, {
    required double devicePixelRatio,
    double refraction = 0,
    double refractionHeight = 0,
  }) {
    final blur = ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16);
    if (shader == null || !ui.ImageFilter.isShaderFilterSupported) return blur;
    shader.setFloat(2, refractionHeight * devicePixelRatio);
    shader.setFloat(3, refraction * devicePixelRatio);
    shader.setFloat(4, 0);
    shader.setFloat(5, 1);
    shader.setFloat(6, 1.5);
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: blur,
    );
  }

  @override
  void dispose() {
    lightweightUiEffectsNotifier.removeListener(_onEffectsChanged);
    _barShader?.dispose();
    _pillShader?.dispose();
    RemoteNavigationFocus.unregister([
      ..._tabFocusNodes,
      _profileFocusNode,
      _searchFocusNode,
    ]);
    for (final node in _tabFocusNodes) {
      node.dispose();
    }
    _profileFocusNode.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _registerRemoteNavigationFocus();
    final lightweight = lightweightUiEffectsNotifier.value;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final verticalDecoration = BoxDecoration(
      borderRadius: BorderRadius.circular(27),
      border: Border.all(
        color: lightweight
            ? Colors.white.withValues(alpha: .18)
            : Colors.white.withValues(alpha: .20),
        width: lightweight ? .5 : .8,
      ),
      color: lightweight ? Colors.white.withValues(alpha: .10) : null,
      gradient: lightweight
          ? null
          : const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xB34D4368), Color(0xA6322C47), Color(0xA6232035)],
            ),
      boxShadow: lightweight
          ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: .30),
                blurRadius: 48,
                offset: const Offset(0, 10),
              ),
            ]
          : [
              BoxShadow(
                color: const Color(0xFF9870FF).withValues(alpha: .095),
                blurRadius: 12,
                spreadRadius: -5,
                offset: const Offset(0, -2),
              ),
              const BoxShadow(
                color: Color(0x29000000),
                blurRadius: 12,
                offset: Offset(0, 5),
              ),
            ],
    );

    if (widget.vertical) {
      final verticalTabs = _buildVerticalTabs();
      final filter = lightweight
          ? ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24)
          : _glassFilter(
              _barShader,
              devicePixelRatio: pixelRatio,
              refraction: 0,
              refractionHeight: 0,
            );
      Widget verticalBar = DecoratedBox(
        decoration: verticalDecoration,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: verticalTabs,
        ),
      );
      verticalBar = BackdropFilter(filter: filter, child: verticalBar);
      return _ResponsiveBottomNavFrame(
        vertical: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.onProfile != null) ...[
              SearchGlassButton(
                size: 52,
                icon: HarborIcons.settings_outlined,
                onTap: widget.onProfile!,
                focusNode: _profileFocusNode,
                onDirectionalAction: (_, event) =>
                    _handleProfileDirectionalKey(event),
              ),
              const SizedBox(height: 7),
            ],
            SizedBox(
              width: 66,
              height: 286,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(33),
                child: verticalBar,
              ),
            ),
            const SizedBox(height: 7),
            SearchGlassButton(
              size: 52,
              onTap: widget.onSearch,
              focusNode: _searchFocusNode,
              onDirectionalAction: (_, event) =>
                  _handleSearchDirectionalKey(event),
            ),
          ],
        ),
      );
    }

    return _ResponsiveBottomNavFrame(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const searchSize = 58.0;
          const gap = 10.0;
          const profileSize = 58.0;
          final hasProfile = widget.onProfile != null;
          final capsuleWidth =
              constraints.maxWidth -
              searchSize -
              gap -
              (hasProfile ? profileSize + gap : 0);
          _tabWidth = capsuleWidth / _labels.length;

          final capsuleDecoration = BoxDecoration(
            borderRadius: BorderRadius.circular(40),
            border: Border.all(
              color: lightweight
                  ? Colors.white.withValues(alpha: .18)
                  : Colors.white.withValues(alpha: .20),
              width: lightweight ? .5 : .8,
            ),
            color: lightweight ? Colors.white.withValues(alpha: .10) : null,
            gradient: lightweight
                ? null
                : const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xB34D4368),
                      Color(0xA6322C47),
                      Color(0xA6232035),
                    ],
                  ),
            boxShadow: lightweight
                ? const []
                : [
                    BoxShadow(
                      color: const Color(0xFF9870FF).withValues(alpha: .095),
                      blurRadius: 12,
                      spreadRadius: -5,
                      offset: Offset(0, -2),
                    ),
                    BoxShadow(
                      color: Color(0x29000000),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ],
          );

          Widget capsule = DecoratedBox(
            decoration: capsuleDecoration,
            child: _buildTabs(lightweight, pixelRatio),
          );
          // Lightweight mode frosts with the held-menu's cheap blur
          // (sigma 24) instead of going blurless.
          capsule = ClipRRect(
            borderRadius: BorderRadius.circular(40),
            child: BackdropFilter(
              filter: lightweight
                  ? ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24)
                  : _glassFilter(
                      _barShader,
                      devicePixelRatio: pixelRatio,
                      refraction: 0,
                      refractionHeight: 0,
                    ),
              child: capsule,
            ),
          );

          return SizedBox(
            height: 70,
            child: Row(
              children: [
                if (hasProfile) ...[
                  SearchGlassButton(
                    size: profileSize,
                    icon: HarborIcons.settings_outlined,
                    onTap: widget.onProfile!,
                    focusNode: _profileFocusNode,
                    onDirectionalAction: (_, event) =>
                        _handleProfileDirectionalKey(event),
                  ),
                  const SizedBox(width: gap),
                ],
                SizedBox(width: capsuleWidth, height: 64, child: capsule),
                const SizedBox(width: gap),
                SearchGlassButton(
                  size: searchSize,
                  onTap: widget.onSearch,
                  focusNode: _searchFocusNode,
                  onDirectionalAction: (_, event) =>
                      _handleSearchDirectionalKey(event),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTabs(bool lightweight, double pixelRatio) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: _startDrag,
      onHorizontalDragUpdate: _updateDrag,
      onHorizontalDragEnd: _endDrag,
      onHorizontalDragCancel: _cancelDrag,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          AnimatedPositioned(
            duration: _isDragging
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: 4 + _dragIndex * _tabWidth,
            top: 4,
            bottom: 4,
            width: _tabWidth - 8,
            child: _selectedPill(lightweight, pixelRatio),
          ),
          Row(
            children: List.generate(_labels.length, (index) {
              final selected = widget.selectedIndex == index;
              return Expanded(
                child: Semantics(
                  button: true,
                  selected: selected,
                  label: _labels[index],
                  child: RemoteActionFocus(
                    onActivate: () => _selectTab(index),
                    borderRadius: BorderRadius.circular(30),
                    focusNode: _tabFocusNodes[index],
                    autofocus: index == widget.selectedIndex,
                    onDirectionalAction: (_, event) =>
                        _handleTabDirectionalKey(index, event),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _selectTab(index),
                      child: AnimatedScale(
                        scale: selected ? 1 : .97,
                        duration: const Duration(milliseconds: 160),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            HarborIcon(
                              _icons[index],
                              size: 21,
                              color: Colors.white.withValues(
                                alpha: selected ? 1 : .82,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _labels[index],
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: TextStyle(
                                color: Colors.white.withValues(
                                  alpha: selected ? 1 : .82,
                                ),
                                fontSize: 10.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                letterSpacing: .15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalTabs() => LayoutBuilder(
    builder: (context, constraints) {
      final tabHeight = constraints.maxHeight / _labels.length;
      _tabWidth = tabHeight;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: _startDrag,
        onVerticalDragUpdate: _updateDrag,
        onVerticalDragEnd: _endDrag,
        onVerticalDragCancel: _cancelDrag,
        child: Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            AnimatedPositioned(
              duration: _isDragging
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              left: 5,
              right: 5,
              top: 4 + _dragIndex * tabHeight,
              height: tabHeight - 8,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(31),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: .15),
                      Colors.white.withValues(alpha: .055),
                    ],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .22),
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: List.generate(_labels.length, (index) {
                final selected = _isDragging
                    ? _dragIndex.round() == index
                    : widget.selectedIndex == index;
                return Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected,
                    label: _labels[index],
                    child: RemoteActionFocus(
                      onActivate: () => _selectTab(index),
                      borderRadius: BorderRadius.circular(26),
                      focusNode: _tabFocusNodes[index],
                      autofocus: index == widget.selectedIndex,
                      onDirectionalAction: (_, event) =>
                          _handleTabDirectionalKey(index, event),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _selectTab(index),
                        child: AnimatedScale(
                          scale: selected ? 1 : .97,
                          duration: const Duration(milliseconds: 160),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              HarborIcon(
                                _icons[index],
                                size: 20,
                                color: Colors.white.withValues(
                                  alpha: selected ? 1 : .82,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _labels[index],
                                maxLines: 1,
                                overflow: TextOverflow.fade,
                                softWrap: false,
                                style: TextStyle(
                                  color: Colors.white.withValues(
                                    alpha: selected ? 1 : .82,
                                  ),
                                  fontSize: 9.5,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      );
    },
  );

  Widget _selectedPill(bool lightweight, double pixelRatio) {
    Widget pill = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(36),
        color: lightweight
            ? Colors.white.withValues(alpha: .10)
            : const Color(0xFF75649D).withValues(alpha: .15),
        gradient: lightweight
            ? null
            : const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x5E9D89C7), Color(0x50332D4D)],
              ),
        border: lightweight
            ? Border.all(color: Colors.white.withValues(alpha: .18), width: .5)
            : Border.all(color: Colors.white.withValues(alpha: .24)),
      ),
    );
    if (!lightweight) {
      pill = ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: BackdropFilter(
          filter: _glassFilter(
            _pillShader,
            devicePixelRatio: pixelRatio,
            refraction: 8,
            refractionHeight: 7,
          ),
          child: pill,
        ),
      );
    } else {
      // The held-menu frost: sigma 24 blur over the bar fill behind, so the
      // pill samples its own capsule exactly like the glass pill does.
      pill = ClipRRect(
        borderRadius: BorderRadius.circular(36),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: pill,
        ),
      );
    }
    return pill;
  }
}

/// The glass circle button, public so any page can hang it in a header.
typedef BitGlassCircleButton = SearchGlassButton;

class SearchGlassButton extends StatelessWidget {
  const SearchGlassButton({
    required this.size,
    required this.onTap,
    this.icon = HarborIcons.search_rounded,
    this.focusNode,
    this.onDirectionalAction,
  });

  final double size;
  final VoidCallback onTap;
  final String icon;
  final FocusNode? focusNode;
  final RemoteDirectionalAction? onDirectionalAction;

  @override
  Widget build(BuildContext context) {
    Widget button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          // The bar's own liquid glass recipe, on a circle: the same tint,
          // sheen, rim and contact shadows the capsule carries.
          decoration: BoxDecoration(
            shape: BoxShape.circle,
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
          child: HarborIcon(icon, color: Colors.white, size: size * .5),
        ),
      ),
    );
    // The standalone tab owns its own glass lens — one per surface, never
    // shared, exactly as BitChord's glassSurface factory does — and samples
    // the backdrop the same way the pill does when the full liquid tier is
    // on.
    // Lightweight mode frosts the circle with the held-menu's cheap blur
    // instead of leaving it blurless.
    Widget glassBase = lightweightUiEffectsNotifier.value
        ? ClipOval(
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: ColoredBox(
                color: Colors.white.withValues(alpha: .10),
                child: button,
              ),
            ),
          )
        : button;
    final glass = ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) => BitGlassLens(
        enabled:
            material == BitNavBarMaterial.liquidGlass &&
            !lightweightUiEffectsNotifier.value,
        builder: (context, filter) {
          if (filter == null) return glassBase;
          return ClipOval(
            child: BackdropFilter(filter: filter, child: glassBase),
          );
        },
      ),
    );
    return RemoteActionFocus(
      onActivate: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      focusNode: focusNode,
      onDirectionalAction: onDirectionalAction,
      child: glass,
    );
  }
}

/// Top glass with the original layered blur or a lightweight gradient mode.
class _LightweightBitChordTopGlass extends StatefulWidget {
  const _LightweightBitChordTopGlass({
    super.key,
    required this.height,
    required this.statusBarHeight,
  });

  final double height;
  final double statusBarHeight;

  @override
  State<_LightweightBitChordTopGlass> createState() =>
      _LightweightBitChordTopGlassState();
}

class _LightweightBitChordTopGlassState
    extends State<_LightweightBitChordTopGlass> {
  ui.FragmentShader? _shader;
  bool _loadingShader = false;

  @override
  void initState() {
    super.initState();
    lightweightUiEffectsNotifier.addListener(_onEffectsChanged);
    if (!lightweightUiEffectsNotifier.value) _loadShader();
  }

  void _onEffectsChanged() {
    if (!lightweightUiEffectsNotifier.value) _loadShader();
    if (mounted) setState(() {});
  }

  Future<void> _loadShader() async {
    if (_loadingShader || _shader != null) return;
    _loadingShader = true;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/bitchord_lens.frag',
      );
      if (!mounted) return;
      _shader = program.fragmentShader();
      setState(() {});
    } catch (_) {
      // Retain the blur when shader filters are unsupported.
    } finally {
      _loadingShader = false;
    }
  }

  @override
  void dispose() {
    lightweightUiEffectsNotifier.removeListener(_onEffectsChanged);
    _shader?.dispose();
    super.dispose();
  }

  ui.ImageFilter _topFilter(double pixelRatio) {
    final blur = ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8);
    if (_shader == null || !ui.ImageFilter.isShaderFilterSupported) return blur;
    _shader!.setFloat(2, 0);
    _shader!.setFloat(3, 0);
    _shader!.setFloat(4, 0);
    _shader!.setFloat(5, 0);
    _shader!.setFloat(6, 1.5);
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(_shader!),
      inner: blur,
    );
  }

  @override
  Widget build(BuildContext context) {
    final lightweight = lightweightUiEffectsNotifier.value;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final background = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: .12),
            Colors.white.withValues(alpha: .09),
            Colors.white.withValues(alpha: .038),
            Colors.white.withValues(alpha: .012),
            Colors.transparent,
          ],
          stops: const [0, .34, .62, .84, 1],
        ),
      ),
    );
    return SizedBox(
      height: widget.height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(child: background),
          if (lightweight)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: widget.statusBarHeight,
              child: ClipRect(child: const SizedBox.expand()),
            )
          else
            ...List.generate(18, (index) {
              final stripHeight = widget.statusBarHeight / 18;
              final opacity = 1 - ((index + 1) / 18);
              return Positioned(
                top: index * stripHeight,
                left: 0,
                right: 0,
                height: stripHeight,
                child: Opacity(
                  opacity: opacity,
                  child: ClipRect(
                    child: BackdropFilter(
                      filter: _topFilter(pixelRatio),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

/// Floating glass navigation adapted from BitChord's glass tab bar and lens motion.
class _OriginalGlassBottomNav extends StatefulWidget {
  const _OriginalGlassBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.onSearch,
    this.onProfile,
    required this.vertical,
    this.lightweight = false,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final VoidCallback? onProfile;
  final bool vertical;
  final bool lightweight;

  @override
  State<_OriginalGlassBottomNav> createState() => OriginalGlassBottomNavState();
}

class OriginalGlassBottomNavState extends State<_OriginalGlassBottomNav>
    with TickerProviderStateMixin {
  static const _barSpring = SpringDescription(
    mass: 1,
    stiffness: 280,
    damping: 31.4,
  );
  static const _liftXSpring = SpringDescription(
    mass: 1,
    stiffness: 250,
    damping: 19,
  );
  static const _liftYSpring = SpringDescription(
    mass: 1,
    stiffness: 250,
    damping: 22.1,
  );
  static const _materialSpring = SpringDescription(
    mass: 1,
    stiffness: 1000,
    damping: 63.3,
  );
  static const _handoverStart = .92;
  static const _squashWindow = .3;

  late final AnimationController _selection = AnimationController.unbounded(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );
  late final AnimationController _liftX = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _liftY = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _material = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _glassPresence = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  ui.FragmentShader? _barShader;
  ui.FragmentShader? _pillShader;
  double _tabWidth = 1;
  double _dragStartX = 0;
  double _dragStartIndex = 0;
  double _deformation = 0;
  double _previousMotionTime = 0;
  double _travelStart = 0;
  double _travelTarget = 0;
  double _travelSign = 0;
  int _animationTarget = -1;
  bool _releaseLiftAfterLanding = false;
  final List<(double, double)> _motionHistory = [];
  int _lastHapticIndex = 0;
  bool _isDragging = false;
  late final List<FocusNode> _tabFocusNodes = List.generate(
    4,
    (index) => FocusNode(
      debugLabel:
          'Navigation ${['Home', 'Movies', 'Series', 'Library'][index]}',
    ),
  );
  final FocusNode _profileFocusNode = FocusNode(debugLabel: 'Settings button');
  final FocusNode _searchFocusNode = FocusNode(debugLabel: 'Search button');

  @override
  void initState() {
    super.initState();
    _animationTarget = widget.selectedIndex;
    _selection.addListener(_onSelectionFrame);
    if (!widget.lightweight) _loadLensShader();
  }

  void _raisePill() {
    _liftX.animateWith(
      SpringSimulation(_liftXSpring, _liftX.value, 1, _liftX.velocity),
    );
    _liftY.animateWith(
      SpringSimulation(_liftYSpring, _liftY.value, 1, _liftY.velocity),
    );
    _material.animateWith(
      SpringSimulation(_materialSpring, _material.value, 1, _material.velocity),
    );
    _glassPresence.animateWith(
      SpringSimulation(
        _materialSpring,
        _glassPresence.value,
        1,
        _glassPresence.velocity,
      ),
    );
  }

  void _lowerPill() {
    _releaseLiftAfterLanding = false;
    _liftX.animateWith(
      SpringSimulation(_liftXSpring, _liftX.value, 0, _liftX.velocity),
    );
    _liftY.animateWith(
      SpringSimulation(_liftYSpring, _liftY.value, 0, _liftY.velocity),
    );
    _material.animateWith(
      SpringSimulation(_materialSpring, _material.value, 0, _material.velocity),
    );
    _glassPresence.animateWith(
      SpringSimulation(
        _materialSpring,
        _glassPresence.value,
        0,
        _glassPresence.velocity,
      ),
    );
  }

  void _onSelectionFrame() {
    final now = DateTime.now().microsecondsSinceEpoch / 1000000.0;
    final positionDp = _selection.value * _tabWidth;
    _motionHistory.add((positionDp, now));
    _motionHistory.removeWhere((sample) => sample.$2 < now - _squashWindow);

    var rawSquash = _averageAcceleration() * .00007;
    rawSquash = rawSquash.clamp(-.12, .12).toDouble();
    if (!_isDragging && _travelSign != 0) {
      rawSquash =
          rawSquash * (1 - _travelSign.abs()) - _travelSign * rawSquash.abs();
    }
    final dt = _previousMotionTime == 0 ? 0.0 : now - _previousMotionTime;
    _previousMotionTime = now;
    _deformation += (rawSquash - _deformation) * (dt / .18).clamp(0.0, 1.0);

    if (_releaseLiftAfterLanding && !_isDragging) {
      final span = (_travelTarget - _travelStart).abs();
      final progress = span < 1e-6
          ? 1.0
          : (1 - (_travelTarget - _selection.value).abs() / span).clamp(
              0.0,
              1.0,
            );
      if (progress >= _handoverStart) _lowerPill();
    }
  }

  double _averageAcceleration() {
    if (_motionHistory.length < 3) return 0;
    final velocities = <(double, double)>[];
    for (var i = 1; i < _motionHistory.length; i++) {
      final previous = _motionHistory[i - 1];
      final current = _motionHistory[i];
      final dt = current.$2 - previous.$2;
      if (dt <= 0) continue;
      velocities.add((
        (current.$1 - previous.$1) / dt,
        (current.$2 + previous.$2) / 2,
      ));
    }
    if (velocities.length < 2) return 0;
    var total = 0.0;
    var count = 0;
    for (var i = 1; i < velocities.length; i++) {
      final dt = velocities[i].$2 - velocities[i - 1].$2;
      if (dt <= 0) continue;
      total += (velocities[i].$1 - velocities[i - 1].$1) / dt;
      count++;
    }
    return count == 0 ? 0 : total / count;
  }

  Future<void> _loadLensShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/bitchord_lens.frag',
      );
      if (!mounted) return;
      _barShader = program.fragmentShader();
      _pillShader = program.fragmentShader();
      setState(() {});
    } catch (_) {
      // The blur and glass rims remain available on devices without shader filters.
    }
  }

  @override
  void didUpdateWidget(covariant _OriginalGlassBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lightweight != widget.lightweight) {
      if (widget.lightweight) {
        _barShader?.dispose();
        _pillShader?.dispose();
        _barShader = null;
        _pillShader = null;
      } else {
        _loadLensShader();
      }
    }
    if (widget.selectedIndex != oldWidget.selectedIndex &&
        !_isDragging &&
        _animationTarget != widget.selectedIndex) {
      _raisePill();
      _settleAt(widget.selectedIndex, _selection.velocity);
    }
  }

  Widget _searchButton({
    required double size,
    required VoidCallback onTap,
    String icon = HarborIcons.search_rounded,
    FocusNode? focusNode,
    RemoteDirectionalAction? onDirectionalAction,
  }) => widget.lightweight
      ? SearchGlassButton(
          size: size,
          icon: icon,
          onTap: onTap,
          focusNode: focusNode,
          onDirectionalAction: onDirectionalAction,
        )
      : OriginalGlassSearchButton(
          size: size,
          icon: icon,
          onTap: onTap,
          focusNode: focusNode,
          onDirectionalAction: onDirectionalAction,
        );

  void _settleAt(int index, double velocity) {
    _travelStart = _selection.value;
    _travelTarget = index.toDouble();
    _travelSign = _travelTarget == _travelStart
        ? 0
        : (_travelTarget > _travelStart ? 1 : -1);
    _animationTarget = index;
    _motionHistory.clear();
    _previousMotionTime = 0;
    _releaseLiftAfterLanding = true;
    _selection.animateWith(
      SpringSimulation(
        _barSpring,
        _selection.value,
        index.toDouble(),
        velocity,
      ),
    );
    _isDragging = false;
  }

  void _dragStart(DragStartDetails details) {
    _isDragging = true;
    _releaseLiftAfterLanding = false;
    _travelSign = 0;
    _dragStartX = widget.vertical
        ? details.localPosition.dy
        : details.localPosition.dx;
    _dragStartIndex = _selection.value;
    _lastHapticIndex = _selection.value.round();
    _motionHistory.clear();
    _previousMotionTime = 0;
    _selection.stop();
    _raisePill();
  }

  void _dragUpdate(DragUpdateDetails details) {
    final dragPosition = widget.vertical
        ? details.localPosition.dy
        : details.localPosition.dx;
    final next = _dragStartIndex + (dragPosition - _dragStartX) / _tabWidth;
    final bounded = next.clamp(0.0, 3.0).toDouble();
    final delta = bounded - _selection.value;
    _selection.value = bounded;
    _deformation = (delta * 0.34).clamp(-0.12, 0.12).toDouble();

    final crossedIndex = bounded.round();
    if (crossedIndex != _lastHapticIndex) {
      _lastHapticIndex = crossedIndex;
      HapticFeedback.selectionClick();
    }
  }

  void _dragEnd(DragEndDetails details) {
    final index = _selection.value.round().clamp(0, 3);
    _settleAt(
      index,
      details.primaryVelocity == null
          ? _selection.velocity
          : details.primaryVelocity! / _tabWidth,
    );
    widget.onSelected(index);
  }

  void _dragCancel() {
    if (!_isDragging) return;
    _settleAt(widget.selectedIndex, _selection.velocity);
  }

  Widget _buildGlassVerticalTabs(
    List<String> labels,
    List<String> icons,
    double pixelRatio,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      final tabHeight = constraints.maxHeight / labels.length;
      _tabWidth = tabHeight;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: _dragStart,
        onVerticalDragUpdate: _dragUpdate,
        onVerticalDragEnd: _dragEnd,
        onVerticalDragCancel: _dragCancel,
        child: AnimatedBuilder(
          animation: Listenable.merge([
            _selection,
            _liftX,
            _liftY,
            _material,
            _glassPresence,
          ]),
          builder: (context, _) {
            final liftX = _liftX.value.clamp(0.0, 1.25);
            final liftY = _liftY.value.clamp(0.0, 1.25);
            final material = _material.value.clamp(0.0, 1.25);
            final glass = _glassPresence.value.clamp(0.0, 1.0);
            final pillHeight = tabHeight - 8 + liftY * 4;
            final pillWidth = constraints.maxWidth - 10 + liftX * 4;
            final pillLeft = (constraints.maxWidth - pillWidth) / 2;
            final pillTop =
                _selection.value * tabHeight +
                (tabHeight - pillHeight) / 2 -
                liftY * 2;
            final activeIndex = _selection.value.round().clamp(
              0,
              labels.length - 1,
            );

            return Stack(
              clipBehavior: Clip.hardEdge,
              children: [
                Positioned(
                  left: pillLeft,
                  top: pillTop,
                  width: pillWidth,
                  height: pillHeight,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(27),
                    child: BackdropFilter(
                      filter: _glassFilter(
                        _pillShader,
                        devicePixelRatio: pixelRatio,
                        refraction: 4 + material * 10,
                        refractionHeight: 5 + material * 7,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(
                            alpha: .07 + material * .035,
                          ),
                          borderRadius: BorderRadius.circular(27),
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: .18 + glass * .16,
                            ),
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              Colors.white.withValues(alpha: .22 + glass * .04),
                              Colors.white.withValues(alpha: .08),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.white.withValues(
                                alpha: .035 + glass * .025,
                              ),
                              blurRadius: 12,
                              spreadRadius: -4,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: List.generate(labels.length, (index) {
                    final selected = activeIndex == index;
                    return Expanded(
                      child: Semantics(
                        button: true,
                        selected: selected,
                        label: labels[index],
                        child: RemoteActionFocus(
                          onActivate: () => _selectTab(index),
                          borderRadius: BorderRadius.circular(26),
                          focusNode: _tabFocusNodes[index],
                          autofocus: index == widget.selectedIndex,
                          onDirectionalAction: (_, event) =>
                              _handleTabDirectionalKey(index, event),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => _selectTab(index),
                            child: AnimatedScale(
                              scale: selected ? 1 : .97,
                              duration: const Duration(milliseconds: 160),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  HarborIcon(
                                    icons[index],
                                    size: 17,
                                    color: Colors.white.withValues(
                                      alpha: selected ? 1 : .78,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    labels[index],
                                    maxLines: 1,
                                    overflow: TextOverflow.fade,
                                    softWrap: false,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: selected ? 1 : .78,
                                      ),
                                      fontSize: 8,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            );
          },
        ),
      );
    },
  );

  void _registerRemoteNavigationFocus() {
    RemoteNavigationFocus.register(
      nodes: [..._tabFocusNodes, _profileFocusNode, _searchFocusNode],
      selectedTab: _tabFocusNodes[widget.selectedIndex],
    );
  }

  void _selectTab(int index) {
    HapticFeedback.selectionClick();
    if (index == widget.selectedIndex) {
      widget.onSelected(index);
      return;
    }
    _raisePill();
    _settleAt(index, _selection.velocity);
    widget.onSelected(index);
  }

  KeyEventResult _handleTabDirectionalKey(int index, KeyEvent event) {
    final key = event.logicalKey;
    if (widget.vertical) {
      if (key == LogicalKeyboardKey.arrowUp) {
        if (index > 0) {
          _tabFocusNodes[index - 1].requestFocus();
          return KeyEventResult.handled;
        }
        if (widget.onProfile != null) {
          _profileFocusNode.requestFocus();
          return KeyEventResult.handled;
        }
      }
      if (key == LogicalKeyboardKey.arrowDown) {
        if (index < _tabFocusNodes.length - 1) {
          _tabFocusNodes[index + 1].requestFocus();
          return KeyEventResult.handled;
        }
        _searchFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
    } else {
      if (key == LogicalKeyboardKey.arrowLeft && index > 0) {
        _tabFocusNodes[index - 1].requestFocus();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowLeft &&
          index == 0 &&
          widget.onProfile != null) {
        _profileFocusNode.requestFocus();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.arrowRight) {
        if (index < _tabFocusNodes.length - 1) {
          _tabFocusNodes[index + 1].requestFocus();
        } else {
          _searchFocusNode.requestFocus();
        }
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleProfileDirectionalKey(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      _tabFocusNodes.first.requestFocus();
      return KeyEventResult.handled;
    }
    if (!widget.vertical && event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _tabFocusNodes.first.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  KeyEventResult _handleSearchDirectionalKey(KeyEvent event) {
    final key = event.logicalKey;
    if ((widget.vertical && key == LogicalKeyboardKey.arrowUp) ||
        (!widget.vertical && key == LogicalKeyboardKey.arrowLeft)) {
      _tabFocusNodes.last.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  ui.ImageFilter _glassFilter(
    ui.FragmentShader? shader, {
    required double devicePixelRatio,
    double refraction = 0,
    double refractionHeight = 0,
    double saturation = 1.5,
    double blurSigma = 8,
  }) {
    if (widget.lightweight) {
      return ui.ImageFilter.blur(sigmaX: .5, sigmaY: .5);
    }
    final blur = ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma);
    if (useCompatibleAndroidGlassFallback ||
        shader == null ||
        !ui.ImageFilter.isShaderFilterSupported) {
      return blur;
    }

    // The first vec2 is filled by ImageFilter.shader with the backdrop bounds.
    shader.setFloat(2, refractionHeight * devicePixelRatio);
    shader.setFloat(3, refraction * devicePixelRatio);
    shader.setFloat(
      4,
      0,
    ); // BitChord's selection lens has no center-depth bias.
    shader.setFloat(5, 1); // Chromatic dispersion at the curved rim.
    shader.setFloat(6, saturation);

    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: blur,
    );
  }

  @override
  void dispose() {
    _selection.dispose();
    _liftX.dispose();
    _liftY.dispose();
    _material.dispose();
    _glassPresence.dispose();
    _barShader?.dispose();
    _pillShader?.dispose();
    RemoteNavigationFocus.unregister([
      ..._tabFocusNodes,
      _profileFocusNode,
      _searchFocusNode,
    ]);
    for (final node in _tabFocusNodes) {
      node.dispose();
    }
    _profileFocusNode.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _registerRemoteNavigationFocus();
    const labels = ['Home', 'Movies', 'Series', 'Library'];
    const icons = [
      HarborNavIcons.home,
      HarborNavIcons.movies,
      HarborNavIcons.tv,
      HarborNavIcons.library,
    ];
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final compatibleFallback = useCompatibleAndroidGlassFallback;

    if (widget.vertical) {
      return _ResponsiveBottomNavFrame(
        vertical: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.onProfile != null) ...[
              _searchButton(
                size: 44,
                icon: HarborIcons.settings_outlined,
                onTap: widget.onProfile!,
                focusNode: _profileFocusNode,
                onDirectionalAction: (_, event) =>
                    _handleProfileDirectionalKey(event),
              ),
              const SizedBox(height: 6),
            ],
            SizedBox(
              width: 54,
              height: 240,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(27),
                child: BackdropFilter(
                  filter: _glassFilter(
                    _barShader,
                    devicePixelRatio: pixelRatio,
                    blurSigma: 16,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: elevatedColor.withValues(
                        alpha: compatibleFallback ? .16 : .08,
                      ),
                      borderRadius: BorderRadius.circular(27),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .16),
                        width: .8,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(
                            alpha: compatibleFallback ? .22 : .15,
                          ),
                          Colors.white.withValues(
                            alpha: compatibleFallback ? .10 : .055,
                          ),
                          const Color(
                            0xFF181523,
                          ).withValues(alpha: compatibleFallback ? .12 : .07),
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
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: _buildGlassVerticalTabs(
                          labels,
                          icons,
                          pixelRatio,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _searchButton(
              size: 44,
              onTap: widget.onSearch,
              focusNode: _searchFocusNode,
              onDirectionalAction: (_, event) =>
                  _handleSearchDirectionalKey(event),
            ),
          ],
        ),
      );
    }

    return _ResponsiveBottomNavFrame(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const searchSize = 58.0;
          const gap = 10.0;
          const profileSize = 58.0;
          final hasProfile = widget.onProfile != null;
          final capsuleWidth =
              constraints.maxWidth -
              searchSize -
              gap -
              (hasProfile ? profileSize + gap : 0);
          _tabWidth = capsuleWidth / labels.length;

          return SizedBox(
            height: 70,
            child: Row(
              children: [
                if (hasProfile) ...[
                  _searchButton(
                    size: profileSize,
                    icon: HarborIcons.settings_outlined,
                    onTap: widget.onProfile!,
                    focusNode: _profileFocusNode,
                    onDirectionalAction: (_, event) =>
                        _handleProfileDirectionalKey(event),
                  ),
                  const SizedBox(width: gap),
                ],
                SizedBox(
                  width: capsuleWidth,
                  height: 64,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(40),
                    child: BackdropFilter(
                      filter: _glassFilter(
                        _barShader,
                        devicePixelRatio: pixelRatio,
                        blurSigma: 16,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: elevatedColor.withValues(
                            alpha: widget.lightweight
                                ? .035
                                : compatibleFallback
                                ? .16
                                : .08,
                          ),
                          borderRadius: BorderRadius.circular(40),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .16),
                            width: .8,
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: widget.lightweight
                                ? [
                                    Colors.white.withValues(alpha: .12),
                                    Colors.white.withValues(alpha: .045),
                                    const Color(0xFF181523)
                                        .withValues(alpha: .025),
                                  ]
                                : [
                                    Colors.white.withValues(
                                      alpha: compatibleFallback ? .22 : .15,
                                    ),
                                    Colors.white.withValues(
                                      alpha: compatibleFallback ? .10 : .055,
                                    ),
                                    const Color(0xFF181523).withValues(
                                      alpha: compatibleFallback ? .12 : .07,
                                    ),
                                  ],
                          ),
                          boxShadow: widget.lightweight
                              ? const []
                              : [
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
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onHorizontalDragStart: _dragStart,
                          onHorizontalDragUpdate: _dragUpdate,
                          onHorizontalDragEnd: _dragEnd,
                          onHorizontalDragCancel: _dragCancel,
                          child: AnimatedBuilder(
                            animation: Listenable.merge([
                              _selection,
                              _liftX,
                              _liftY,
                              _material,
                              _glassPresence,
                            ]),
                            builder: (context, _) {
                              final liftX = _liftX.value.clamp(0.0, 1.25);
                              final liftY = _liftY.value.clamp(0.0, 1.25);
                              final material = _material.value.clamp(0.0, 1.25);
                              final glass = _glassPresence.value.clamp(
                                0.0,
                                1.0,
                              );
                              final height = 56 + liftY * 9;
                              final width =
                                  (_tabWidth - 8 + liftX * 9) *
                                  (1 + _deformation);
                              final offsetForStretch =
                                  (_tabWidth - 8 - width) / 2;
                              final left =
                                  4 +
                                  _selection.value * _tabWidth +
                                  offsetForStretch;
                              final lensFilter = _glassFilter(
                                _pillShader,
                                devicePixelRatio: pixelRatio,
                                refraction: 4 + material * 10,
                                refractionHeight: 5 + material * 7,
                              );

                              return Stack(
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  Positioned(
                                    left: left,
                                    top: (64 - height) / 2 - liftY * 2,
                                    width: width,
                                    height: height,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(40),
                                      child: BackdropFilter(
                                        filter: lensFilter,
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: Colors.white.withValues(
                                              alpha: widget.lightweight
                                                  ? .04 + material * .02
                                                  : (compatibleFallback
                                                            ? .13
                                                            : .07) +
                                                        material * .035,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              40,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: .18 + glass * .20,
                                              ),
                                              width: .8,
                                            ),
                                            gradient: LinearGradient(
                                              begin: Alignment.topCenter,
                                              end: Alignment.bottomCenter,
                                              colors: widget.lightweight
                                                  ? [
                                                      Colors.white.withValues(
                                                        alpha:
                                                            .13 + glass * .04,
                                                      ),
                                                      Colors.white.withValues(
                                                        alpha: .055,
                                                      ),
                                                      Colors.white.withValues(
                                                        alpha: .025,
                                                      ),
                                                    ]
                                                  : [
                                                      Colors.white.withValues(
                                                        alpha:
                                                            (compatibleFallback
                                                                ? .28
                                                                : .23) +
                                                            glass * .06,
                                                      ),
                                                      Colors.white.withValues(
                                                        alpha:
                                                            compatibleFallback
                                                            ? .10
                                                            : .065,
                                                      ),
                                                      Colors.white.withValues(
                                                        alpha:
                                                            compatibleFallback
                                                            ? .05
                                                            : .025,
                                                      ),
                                                    ],
                                              stops: const [0, .55, 1],
                                            ),
                                            boxShadow: widget.lightweight
                                                ? const []
                                                : [
                                                    BoxShadow(
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha:
                                                                .035 +
                                                                glass * .035,
                                                          ),
                                                      blurRadius: 14,
                                                      spreadRadius: -4,
                                                      offset: const Offset(
                                                        0,
                                                        -2,
                                                      ),
                                                    ),
                                                    if (glass > .08)
                                                      BoxShadow(
                                                        color: Colors.black
                                                            .withValues(
                                                              alpha:
                                                                  .30 * glass,
                                                            ),
                                                        blurRadius: 12,
                                                        offset: Offset(
                                                          0,
                                                          2 + glass * 2,
                                                        ),
                                                      ),
                                                  ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Row(
                                    children: List.generate(labels.length, (
                                      index,
                                    ) {
                                      final selected =
                                          widget.selectedIndex == index;
                                      return Expanded(
                                        child: Semantics(
                                          button: true,
                                          selected: selected,
                                          label: labels[index],
                                          child: RemoteActionFocus(
                                            onActivate: () => _selectTab(index),
                                            borderRadius: BorderRadius.circular(
                                              30,
                                            ),
                                            focusNode: _tabFocusNodes[index],
                                            autofocus:
                                                index == widget.selectedIndex,
                                            onDirectionalAction: (_, event) =>
                                                _handleTabDirectionalKey(
                                                  index,
                                                  event,
                                                ),
                                            child: GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: () => _selectTab(index),
                                              child: AnimatedScale(
                                                scale: selected ? 1 : .97,
                                                duration: const Duration(
                                                  milliseconds: 180,
                                                ),
                                                child: Column(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.center,
                                                  children: [
                                                    HarborIcon(
                                                      icons[index],
                                                      size: 21,
                                                      color: Colors.white
                                                          .withValues(
                                                            alpha: selected
                                                                ? 1
                                                                : .78,
                                                          ),
                                                    ),
                                                    const SizedBox(height: 3),
                                                    Text(
                                                      labels[index],
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.fade,
                                                      softWrap: false,
                                                      style: TextStyle(
                                                        color: Colors.white
                                                            .withValues(
                                                              alpha: selected
                                                                  ? 1
                                                                  : .78,
                                                            ),
                                                        fontSize: 10.5,
                                                        fontWeight: selected
                                                            ? FontWeight.w700
                                                            : FontWeight.w500,
                                                        letterSpacing: .15,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    }),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: gap),
                _searchButton(
                  size: searchSize,
                  onTap: widget.onSearch,
                  focusNode: _searchFocusNode,
                  onDirectionalAction: (_, event) =>
                      _handleSearchDirectionalKey(event),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class OriginalGlassSearchButton extends StatelessWidget {
  const OriginalGlassSearchButton({
    required this.size,
    required this.onTap,
    this.icon = HarborIcons.search_rounded,
    this.focusNode,
    this.onDirectionalAction,
  });

  final double size;
  final VoidCallback onTap;
  final String icon;
  final FocusNode? focusNode;
  final RemoteDirectionalAction? onDirectionalAction;

  @override
  Widget build(BuildContext context) {
    return RemoteActionFocus(
      onActivate: onTap,
      borderRadius: BorderRadius.circular(size / 2),
      focusNode: focusNode,
      onDirectionalAction: onDirectionalAction,
      child: ClipOval(
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Material(
            color: elevatedColor.withValues(alpha: .08),
            child: InkWell(
              onTap: onTap,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .16),
                  ),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: .15),
                      Colors.white.withValues(alpha: .055),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.white.withValues(alpha: .045),
                      blurRadius: 14,
                      spreadRadius: -5,
                      offset: const Offset(0, -2),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: .18),
                      blurRadius: 17,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: HarborIcon(icon, color: Colors.white, size: size * .42),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Soft, seamless extension of the BitChord glass material behind the status
/// bar and the app's top controls.
class _OriginalGlassTopGlass extends StatefulWidget {
  const _OriginalGlassTopGlass({
    super.key,
    required this.height,
    required this.statusBarHeight,
  });

  final double height;
  final double statusBarHeight;

  @override
  State<_OriginalGlassTopGlass> createState() => _OriginalGlassTopGlassState();
}

class _OriginalGlassTopGlassState extends State<_OriginalGlassTopGlass> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/bitchord_lens.frag',
      );
      if (!mounted) return;
      _shader = program.fragmentShader();
      setState(() {});
    } catch (_) {
      // Keep the frosted gradient if runtime shader filters are unavailable.
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final height = widget.height;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: .12),
                    Colors.white.withValues(alpha: .09),
                    Colors.white.withValues(alpha: .038),
                    Colors.white.withValues(alpha: .012),
                    Colors.transparent,
                  ],
                  stops: const [0, .34, .62, .84, 1],
                ),
              ),
            ),
          ),
          ...List.generate(18, (index) {
            final stripHeight = widget.statusBarHeight / 18;
            final opacity = 1 - ((index + 1) / 18);
            return Positioned(
              top: index * stripHeight,
              left: 0,
              right: 0,
              height: stripHeight,
              child: Opacity(
                opacity: opacity,
                child: ClipRect(
                  child: BackdropFilter(
                    filter: _OriginalGlassTopGlassStateFilter.filter(
                      _shader,
                      devicePixelRatio: pixelRatio,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _OriginalGlassTopGlassStateFilter {
  static ui.ImageFilter filter(
    ui.FragmentShader? shader, {
    required double devicePixelRatio,
  }) {
    final blur = ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8);
    if (shader == null || !ui.ImageFilter.isShaderFilterSupported) return blur;
    shader.setFloat(2, 0);
    shader.setFloat(3, 0);
    shader.setFloat(4, 0);
    shader.setFloat(5, 0);
    shader.setFloat(6, 1.5);
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: blur,
    );
  }
}

/// Selects original liquid glass or the low-cost navigation rendering.
class BitChordBottomNav extends StatelessWidget {
  const BitChordBottomNav({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.onSearch,
    this.onProfile,
    this.vertical = false,
    // The tablet rail's docked now-playing accessory, stood up in the
    // rail's column between the capsule and the search circle.
    this.railMiniAccessory,
    // GlassNavBar's accessory: the now playing controls, docked into the
    // bar rather than riding above it. The builder hands back the player at
    // its two densities — full width over the expanded bar, narrowed into
    // the folded row's middle. Null when nothing is playing: the accessory
    // is simply absent and the fold still works.
    this.miniPlayer,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final VoidCallback? onProfile;
  final bool vertical;
  final Widget Function(double inlineT)? miniPlayer;
  final Widget? railMiniAccessory;

  @override
  Widget build(BuildContext context) {
    // The phone bar IS BitChord's FloatingBottomBar, ported 1:1 — geometry,
    // springs, stretch/squash, drag and haptics come from its source. The
    // tablet rail is the same port laid out vertically.
    if (!vertical) {
      return _BitPortHorizontalNav(
        selectedIndex: selectedIndex,
        onSelected: onSelected,
        onSearch: onSearch,
        miniPlayer: miniPlayer,
      );
    }
    return _BitPortVerticalNav(
      selectedIndex: selectedIndex,
      onSelected: onSelected,
      onSearch: onSearch,
      onProfile: onProfile,
      railMiniAccessory: railMiniAccessory,
    );
  }
}

/// The tablet rail: the new floating bar's pill, sizes and animations in a
/// vertical capsule, with the standalone search (and optional profile)
/// circles above and below it, true-scaled like the phone bar.
class _BitPortVerticalNav extends StatefulWidget {
  const _BitPortVerticalNav({
    required this.selectedIndex,
    required this.onSelected,
    required this.onSearch,
    this.onProfile,
    this.railMiniAccessory,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final VoidCallback? onProfile;
  final Widget? railMiniAccessory;

  @override
  State<_BitPortVerticalNav> createState() => _BitPortVerticalNavState();
}

class _BitPortVerticalNavState extends State<_BitPortVerticalNav> {
  static const _tabs = [
    BitNavTab('Home', HarborNavIcons.home),
    BitNavTab('Movies', HarborNavIcons.movies),
    BitNavTab('Series', HarborNavIcons.tv),
    BitNavTab('Library', HarborNavIcons.library),
  ];

  final BitNavLens _lens = BitNavLens();
  late final FocusNode _searchFocusNode = FocusNode(
    debugLabel: 'Search button',
  );
  late final FocusNode _profileFocusNode = FocusNode(
    debugLabel: 'Profile button',
  );

  @override
  void initState() {
    super.initState();
    if (bitNavBarMaterialNotifier.value == BitNavBarMaterial.liquidGlass) {
      unawaited(_lens.ensure());
    }
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    _profileFocusNode.dispose();
    super.dispose();
  }

  KeyEventResult _handleSearchDirectionalKey(KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      RemoteNavigationFocus.focusSelectedTab();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) {
        if (material == BitNavBarMaterial.liquidGlass) {
          unawaited(_lens.ensure());
        }
        // The rail capsule: the bar is rowHeight+2*inset wide and lays its
        // four cells down the travel axis; BitChord's componentSpacing (8)
        // between the standalone tabs and the capsule. Same spacing logic as
        // the phone bar: the 19dp gutter is the slot's job (home_page pins
        // the rail kNavBarGutter off the edge), and the rail floats at the
        // bar's own height, clear of the bottom safe area.
        return BitNavCounterScale(
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.onProfile != null) ...[
                SearchGlassButton(
                  size: 62,
                  icon: HarborIcons.settings_outlined,
                  onTap: widget.onProfile!,
                  focusNode: _profileFocusNode,
                  onDirectionalAction: (_, event) {
                    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                      RemoteNavigationFocus.focusSelectedTab();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                ),
                const SizedBox(height: 8),
              ],
              SizedBox(
                width: 62,
                height: 4 * 68.5 + 3 * kTabSpacing + 2 * kPillInset,
                child: BitVerticalFloatingBar(
                  tabs: _tabs,
                  selectedIndex: widget.selectedIndex,
                  onTabSelected: widget.onSelected,
                  searchFocusNode: _searchFocusNode,
                ),
              ),
              if (widget.railMiniAccessory != null) ...[
                const SizedBox(height: 8),
                widget.railMiniAccessory!,
              ],
              const SizedBox(height: 8),
              SearchGlassButton(
                size: 62,
                onTap: widget.onSearch,
                focusNode: _searchFocusNode,
                onDirectionalAction: (_, event) =>
                    _handleSearchDirectionalKey(event),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The horizontal bar: BitChord's FloatingBottomBar pill with the search
/// glass button beside it, as the standalone tab stands beside the pill.
class _BitPortHorizontalNav extends StatefulWidget {
  const _BitPortHorizontalNav({
    required this.selectedIndex,
    required this.onSelected,
    required this.onSearch,
    this.miniPlayer,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final Widget Function(double inlineT)? miniPlayer;

  @override
  State<_BitPortHorizontalNav> createState() => _BitPortHorizontalNavState();
}

class _BitPortHorizontalNavState extends State<_BitPortHorizontalNav> {
  static const _tabs = [
    BitNavTab('Home', HarborNavIcons.home),
    BitNavTab('Movies', HarborNavIcons.movies),
    BitNavTab('Series', HarborNavIcons.tv),
    BitNavTab('Library', HarborNavIcons.library),
  ];

  final BitNavLens _lens = BitNavLens();
  late final FocusNode _searchFocusNode = FocusNode(
    debugLabel: 'Search button',
  );

  @override
  void initState() {
    super.initState();
    if (bitNavBarMaterialNotifier.value == BitNavBarMaterial.liquidGlass) {
      unawaited(_lens.ensure());
    }
  }

  @override
  void dispose() {
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) {
        if (material == BitNavBarMaterial.liquidGlass) {
          unawaited(_lens.ensure());
        }
        return ValueListenableBuilder<bool>(
          valueListenable: bitNavBarInlineNotifier,
          builder: (context, inline, _) => BitNavCounterScale(
            child: _BitFoldCluster(
              tabs: _tabs,
              selectedIndex: widget.selectedIndex,
              onSelected: widget.onSelected,
              onSearch: widget.onSearch,
              searchFocusNode: _searchFocusNode,
              material: material,
              inline: inline,
              miniPlayer: widget.miniPlayer,
            ),
          ),
        );
      },
    );
  }
}

/// GlassNavBar's fold: the expanded bar — the now playing pill over the
/// tab pill and the standalone Search — collapses inline on the page's
/// scroll (FloatingTabBarScrollConnection), into a single row the width of
/// the screen: the selected tab alone in its own pill, the now playing
/// controls narrowed into the gap between it and Search. Scrolling back up
/// expands it; tapping the inline tab expands it too. No song means the
/// accessory is simply absent and the collapse still works.
/// GlassNavBar's fold, run the way Compose's SharedTransitionLayout runs
/// it: every piece that exists in both states is ONE element — the bar's
/// glass ("tabGroup"), the selected tab's glyph ("tab#<key>-icon"), the
/// standalone Search ("standaloneTab") and the now playing accessory
/// ("accessory") — flying between its two rects on the shared-element
/// bounds spring (Compose's default: no bounce, StiffnessMediumLow, 1500),
/// while what doesn't survive the fold — the other tabs, their labels, the
/// selection pill — dissolves through animateEnterExitTab's keyframes: a
/// linear 150ms fade with a 12dp self-blur rising behind it. Scrolling
/// back up runs the same flight in reverse. No song means the accessory
/// is simply absent and the flight still works.
class _BitFoldCluster extends StatefulWidget {
  const _BitFoldCluster({
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    required this.onSearch,
    required this.searchFocusNode,
    required this.material,
    required this.inline,
    required this.miniPlayer,
  });

  final List<BitNavTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final VoidCallback onSearch;
  final FocusNode searchFocusNode;
  final BitNavBarMaterial material;
  final bool inline;
  final Widget Function(double inlineT)? miniPlayer;

  @override
  State<_BitFoldCluster> createState() => BitFoldClusterState();
}

/// A bottom-anchored rect in the cluster's own space: insets from the
/// left and right edges, from the bottom, and the height.
class _FoldRect {
  const _FoldRect(this.left, this.right, this.bottom, this.height);

  final double left;
  final double right;
  final double bottom;
  final double height;
}

class BitFoldClusterState extends State<_BitFoldCluster>
    with SingleTickerProviderStateMixin {
  // The shared-element bounds spring: Compose's default for a
  // SharedTransitionScope — no bounce, StiffnessMediumLow (1500). The
  // glass flies on it; the content fades run their own 150ms windows on
  // top, keyed off the flight's progress.
  late final AnimationController _fold = AnimationController.unbounded(
    vsync: this,
  )..value = widget.inline ? 1 : 0;

  // animateEnterExitTab's exit: a linear 150ms fade, gone by half the
  // ~300ms flight.
  static const _exitWindow = 0.5;

  // The pill's glass lives above the dissolve: the bar leaves its pill
  // cell empty and reports the pill's live rect post-frame; the cluster
  // flies that rect from its rest spot into the inline circle and draws
  // the full glass there — the same liquid glass at every beat, never
  // under the dissolve's Opacity (a BackdropFilter there reads as black
  // material for a beat).
  final ValueNotifier<Rect?> _pillRestRect = ValueNotifier<Rect?>(null);
  final ValueNotifier<Rect?> _flightPillRect = ValueNotifier<Rect?>(null);

  /// The pill's glass rect at the flight's live progress.
  void _syncFlightPillRect() {
    final rest = _pillRestRect.value;
    if (rest == null) {
      if (_flightPillRect.value != null) _flightPillRect.value = null;
      return;
    }
    final side = bitPillOuterHeight(0);
    final circle = Rect.fromLTWH(0, 0, side, side);
    final t = _fold.value.clamp(0.0, 1.0);
    // The glass travels only while collapsing. Expanding back, it fades
    // in at the pill's rest spot — exactly where the backup's pill
    // faded in — and hands back to the bar's own pill at rest; a
    // glass blob travelling out of the circle was an extra material the
    // backup never drew. The fade is still near zero when the direction
    // flips, so the hand-off is invisible.
    final flown = _fold.velocity >= 0 ? Rect.lerp(rest, circle, t) : rest;
    if (_flightPillRect.value != flown) _flightPillRect.value = flown;
  }

  void _apply(bool inline, {bool animate = true}) {
    final target = inline ? 1.0 : 0.0;
    // "Reduce animation" snaps, as the glass settle does.
    if (widget.material == BitNavBarMaterial.solid || !animate) {
      _fold.value = target;
      return;
    }
    _fold.animateWith(
      SpringSimulation(
        SpringDescription.withDampingRatio(mass: 1, stiffness: 1500),
        _fold.value.clamp(0.0, 1.0),
        target,
        0,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _apply(widget.inline, animate: false);
    _pillRestRect.addListener(_syncFlightPillRect);
  }

  @override
  void didUpdateWidget(covariant _BitFoldCluster oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.inline != widget.inline) _apply(widget.inline);
  }

  @override
  void dispose() {
    _pillRestRect.removeListener(_syncFlightPillRect);
    _pillRestRect.dispose();
    _flightPillRect.dispose();
    _fold.dispose();
    super.dispose();
  }

  void _expandFromInlineTab() {
    HapticFeedback.mediumImpact();
    bitNavFoldExpand();
    widget.onSelected(widget.selectedIndex);
  }

  /// The bar's glass surface, at the flight's live shape.
  /// The flight glass surface, clipped to its own shape: a BackdropFilter
  /// is not bounded by its widget — unclipped it blurs the entire page
  /// behind it. Only this layer clips; the bar's contents stay free so
  /// the selection pill can lift past the edges.
  Widget _barSurface(BorderRadius shape) {
    final glass = bitBarSurfaceMaterial(
      material: widget.material,
      pillShape: shape,
    );
    return Positioned.fill(
      child: ClipRRect(
        borderRadius: shape,
        child: widget.material == BitNavBarMaterial.lightweight
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: glass,
              )
            : glass,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fold,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final t = _fold.value.clamp(0.0, 1.0);
          final lerp = ui.lerpDouble;
          // The inset must read the design box's corrected MediaQuery —
          // the enclosing builder's context sits above it, where the
          // viewport's divided insets are still virtual.
          final inset = bitNavBarBottomInset(context);
          final width = constraints.maxWidth;
          final hasMini = widget.miniPlayer != null;
          final expandedRowH = bitPillOuterHeight(1);
          final inlineRowH = bitPillOuterHeight(0);
          // The expanded accessory is its content's height: the 40dp play
          // slot over 4dp of padding (GlassNowPlaying, expanded).
          const miniExpandedH = kAccessorySlotExpanded + 4 * 2;
          const spacer = 8.0;

          // ---- The flight rects, bottom-anchored ----
          // Expanded: the bar's glass runs 19..W-89 with the standalone
          // Search one componentSpacing past it, and the accessory spans
          // the full width above; Inline: the tab pill 28..77, the
          // accessory the gap between it and the Search circle at 28,
          // the whole row lifted 7dp onto the bar's centre line.
          final eBar = _FoldRect(19, 89, inset, expandedRowH);
          final eMini = _FoldRect(
            19,
            19,
            inset + expandedRowH + spacer,
            miniExpandedH,
          );
          final eSearch = _FoldRect(19, 19, inset, expandedRowH);
          // The pill's right inset is measured off the live width — a
          // hardcoded one would leave the glass a full-width bar instead
          // of folding it into the 49dp circle.
          final iPill = _FoldRect(
            kInlineGutter,
            width - kInlineGutter - inlineRowH,
            inset + kInlineLift,
            inlineRowH,
          );
          final iMini = _FoldRect(
            kInlineGutter + inlineRowH + kInlineSpacing,
            kInlineGutter + inlineRowH + kInlineSpacing,
            inset + kInlineLift,
            inlineRowH,
          );
          final iSearch = _FoldRect(
            kInlineGutter,
            kInlineGutter,
            inset + kInlineLift,
            inlineRowH,
          );

          _FoldRect fly(_FoldRect a, _FoldRect b) => _FoldRect(
            lerp(a.left, b.left, t)!,
            lerp(a.right, b.right, t)!,
            lerp(a.bottom, b.bottom, t)!,
            lerp(a.height, b.height, t)!,
          );

          final barRect = fly(eBar, iPill);
          final searchRect = fly(eSearch, iSearch);
          // The slot rect exists even without a docked mini: the undock
          // animation plays inside a still-alive slot before it vanishes.
          final miniRect = fly(eMini, iMini);

          final expandedH =
              inset + expandedRowH + (hasMini ? spacer + miniExpandedH : 0);
          final inlineH = inset + kInlineLift + inlineRowH;
          final liveH = lerp(expandedH, inlineH, t)!;

          // The fold's exit: the bar's insides — the other tabs, their
          // labels, the selection pill — dissolve through a linear fade
          // with the 12dp self-blur rising, gone by half the flight.
          // The glass itself never fades: it is the one shared surface
          // flying from the bar into the folded pill, so no backdrop
          // sampling ever runs under an Opacity (that reads as a black
          // material for a beat).
          final exitP = (t / _exitWindow).clamp(0.0, 1.0);

          // ---- tabGroup: the bar's glass flying into the folded pill,
          // carrying its dissolving contents ----
          final barShape = BorderRadius.circular(barRect.height / 2);
          Widget barContent = BitFloatingBottomBar(
            tabs: widget.tabs,
            selectedIndex: widget.selectedIndex,
            onTabSelected: widget.onSelected,
            searchFocusNode: widget.searchFocusNode,
            bare: true,
            // The selected glyph is a shared element of its own; the bar
            // leaves its cell empty for the flight to land on. While the
            // fold runs the pill's cell is empty too — its glass never
            // runs under the dissolve's Opacity; it flies above it,
            // unfaded, fading out with the contents. At rest the pill is
            // the bar's own, exactly as the backup drew it.
            hideSelectedIcon: true,
            hidePillGlass: t > .001,
            pillRectNotifier: _pillRestRect,
          );
          _syncFlightPillRect();
          barContent = IgnorePointer(
            ignoring: t > .35,
            child: ImageFiltered(
              enabled: exitP > .01,
              imageFilter: ui.ImageFilter.blur(
                sigmaX: 12 * exitP,
                sigmaY: 12 * exitP,
              ),
              child: Opacity(opacity: 1 - exitP, child: barContent),
            ),
          );
          final tabGlass = Positioned(
            left: barRect.left,
            right: barRect.right,
            bottom: barRect.bottom,
            height: barRect.height,
            child: Container(
              decoration: BoxDecoration(borderRadius: barShape),
              // Unclipped, as the backup's bar is: the selection pill's
              // lift stands past the bar's top and its landing dip runs
              // under its rest size - clipping either reads as the icons
              // jumping vertically on press.
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _barSurface(barShape),
                  barContent,
                  // The selection pill's glass, above the dissolve: the
                  // unfaded liquid glass on its own lens, fading out with
                  // the contents' dissolve by fading its rim, sheen and
                  // shadow (an Opacity over the blur reads as black
                  // material). Gone by half the flight — nothing lands
                  // on the circle, exactly like the backup. The layer is
                  // always mounted so its lens stays warm across the whole
                  // fold cycle (a cold lens renders a rim-only ghost, then
                  // a hot first frame); it paints only while the fold
                  // runs, at the same epsilon as the pill cell's, so the
                  // spring's settle residue can't stack a second glass
                  // over the bar's own pill at rest.
                  ValueListenableBuilder<Rect?>(
                    valueListenable: _flightPillRect,
                    builder: (context, pillRect, _) {
                      final visible = t > .001 && exitP < 1 && pillRect != null;
                      return Positioned(
                        left: pillRect?.left ?? 0,
                        top: pillRect?.top ?? 0,
                        width: pillRect?.width ?? 0,
                        height: pillRect?.height ?? 0,
                        child: IgnorePointer(
                          child: BitSelectionPillGlass(
                            material: widget.material,
                            alpha: visible ? 1 - exitP : 0,
                          ),
                        ),
                      );
                    },
                  ),
                  // Inline, the pill itself is the control: tapping it
                  // expands the bar and selects the tab.
                  Positioned.fill(
                    child: IgnorePointer(
                      ignoring: t <= .5,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _expandFromInlineTab,
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );

          // ---- tab#<key>-icon: the selected glyph flying from its cell
          // to the folded pill's centre ----
          final n = widget.tabs.length;
          const gap = kTabSpacing;
          final eRowW = eBar.width(width) - kPillInset * 2;
          final cellW = (eRowW - gap * (n - 1)) / n;
          final eCx =
              19 +
              kPillInset +
              widget.selectedIndex * (eRowW + gap) / n +
              cellW / 2;
          // The glyph slot's centre inside the bar: pill inset + tab
          // padding + half the 28dp box — not the bar's middle line, which
          // is where the flight used to hang and why the glyph sat on its
          // label and shifted vertically between tabs.
          final eCy =
              inset +
              expandedRowH -
              (kPillInset + kTabVerticalPadding + kTabIconSize / 2);
          final iCx = kInlineGutter + inlineRowH / 2;
          final iCy = inset + kInlineLift + inlineRowH / 2;
          final iconCx = lerp(eCx, iCx, t)!;
          final iconCy = lerp(eCy, iCy, t)!;
          final flightIcon = Positioned(
            left: iconCx - kTabIconSize / 2,
            bottom: iconCy - kTabIconSize / 2,
            width: kTabIconSize,
            height: kTabIconSize,
            child: IgnorePointer(
              child: Transform.scale(
                // The selected glyph's pop: the bar draws it 1.08 up, and
                // the flight keeps that.
                scale: 1.08,
                child: SizedBox(
                  width: kTabIconSize,
                  height: kTabIconSize,
                  child: Center(
                    child: Transform.translate(
                      // The classic font's ink sits ~1.2dp right of the
                      // box centre (compensated in the bar's own cells).
                      // The compensation rides out over the flight: on
                      // the inline circle the glyph lands ink-centred, as
                      // BitChord's does — a lone circle is judged against
                      // its own axis, not a cell's.
                      offset: Offset(-1.2 * (1 - t), 0),
                      child: HarborIcon(
                        widget.tabs[widget.selectedIndex].icon,
                        size: kTabIconSize * 1.08,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );

          // ---- standaloneTab: the Search circle flying between its two
          // rects — one instance, its size interpolating ----
          final searchSize = searchRect.height;
          // The search is live in both rests and mid-flight — the old
          // `ignoring: t <= .5` gate silenced it exactly in the expanded
          // rest, where nothing else sits at its spot to take the tap.
          final search = Positioned(
            right: searchRect.right,
            bottom: searchRect.bottom,
            width: searchSize,
            height: searchSize,
            child: SearchGlassButton(
              size: searchSize,
              onTap: widget.onSearch,
              focusNode: widget.searchFocusNode,
              onDirectionalAction: (_, event) {
                if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                  if (_fold.value > .5) {
                    // The tab pill it would focus is folded; expand.
                    bitNavFoldExpand();
                  } else {
                    RemoteNavigationFocus.focusSelectedTab();
                  }
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
            ),
          );

          // ---- accessory: the now playing pill flying from its
          // full-width dock down into the row's middle, its densities
          // interpolating on the way (GlassNowPlaying's two states are one
          // row, so the shared element has one thing to interpolate) ----
          // Docking rises into place and undocking sinks back down, so
          // the hand-off to and from the player reads as one motion.
          final mini = Positioned(
            left: miniRect.left,
            right: miniRect.right,
            bottom: miniRect.bottom,
            height: miniRect.height,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              transitionBuilder: (child, anim) =>
                  FadeTransition(opacity: anim, child: child),
              // The mini is live at both rests and mid-flight — the
              // old `ignoring: t <= .5` gate silenced its taps in the
              // expanded rest, where it is the docked control.
              child: hasMini
                  ? KeyedSubtree(
                      key: ValueKey('docked'),
                      child: widget.miniPlayer!(t),
                    )
                  : const SizedBox.shrink(key: ValueKey('empty')),
            ),
          );

          // One flight, never faded: the glass, the glyph, the Search and
          // the accessory are the same elements at rest as folded — only
          // their rects travel. The resting bar keeps its interactions
          // until the folded row takes the touches over.
          final children = <Widget>[tabGlass, flightIcon, search];
          if (mini != null) children.add(mini);

          return SizedBox(
            height: liveH,
            child: Stack(clipBehavior: Clip.none, children: children),
          );
        },
      ),
    );
  }
}

extension on _FoldRect {
  double width(double totalWidth) => totalWidth - left - right;
}

/// Selects the matching original or low-cost top glass treatment.
class BitChordTopGlass extends StatelessWidget {
  const BitChordTopGlass({
    super.key,
    required this.height,
    required this.statusBarHeight,
  });

  final double height;
  final double statusBarHeight;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: lightweightUiEffectsNotifier,
    builder: (context, lightweight, _) => lightweight
        ? _LightweightBitChordTopGlass(
            height: height,
            statusBarHeight: statusBarHeight,
          )
        : _OriginalGlassTopGlass(
            height: height,
            statusBarHeight: statusBarHeight,
          ),
  );
}
