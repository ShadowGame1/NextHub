import 'dart:math' as math;

import '../theme/harbor_icons.dart';

import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_palette.dart';
import 'bitchord_bottom_nav.dart';
import '../focus/remote_action_focus.dart';

// ---------------------------------------------------------------------------
// BitChord FloatingBottomBar + GlassSelectionPill, ported from
// app/src/main/java/com/music/bitchord/ui/components/FloatingBottomBar.kt
// and floatingtabbar/GlassSelectionPill.kt (BitChord 1.9.1). Constants,
// springs, integrators, haptics and comments follow the originals; only the
// Compose→Flutter plumbing is reimplemented.
// ---------------------------------------------------------------------------

/// The gap between the pill's glass edge and the tabs inside it.
///
/// Apple's selection sits about 4pt in from its tab bar's edge, measured off
/// the WWDC Liquid Glass frames; it was 8 here, then 6.
const double kPillInset = 4;

/// The tab bar's margin at either side of the screen: Apple's is 19pt, wider
/// than the page's own bar gutter.
const double kNavBarGutter = 19;

/// How far above the floating bar inset the bar sits: on a gesture inset of
/// 15dp this puts its foot 21dp off the screen's edge, where Apple's is.
const double kNavBarLift = 6;

/// The collapsed row's margin at either side of the screen, its items'
/// spacing, and the extra foot lift — GlassNavBar's INLINE_GUTTER,
/// INLINE_SPACING and INLINE_LIFT.
const double kInlineGutter = 28;
const double kInlineSpacing = 14;
const double kInlineLift = 7;

/// The mini player's measures (BitMiniPlayer.kt): the fold's accessory slots
/// are computed from these.
const double kMiniArtCorner = 8;
const double kMiniArtSize = 40;
const double kMiniGlyphSlot = 40;
const double kMiniGlyphSize = 32;
const double kMiniRowPaddingVertical = 8;
const double kMiniRowPaddingHorizontal = 12;
const double kMiniNextGlyphSize = 25;
const double kMiniTransportGap = 8;

/// GlassNowPlaying's measures (GlassNavBar.kt): the docked accessory's
/// artwork, corner and transport slots — the same at both densities where
/// the artwork is concerned, interpolating for the transport.
const double kAccessoryArtSize = 30.4;
const double kAccessoryArtCorner = 5.7;
const double kAccessoryGlyphExpanded = 29;
const double kAccessoryGlyphInline = 24;
const double kAccessorySlotExpanded = 40;
const double kAccessorySlotInline = 32;

/// A gesture bar's floor inset — 45px at the test phone's 3x density.
const double kGestureBarFloor = 15;

/// The bar's foot inset: BitChord's floatingBarInsets — the navigation bar
/// inset unioned with a 15dp gesture-bar floor — plus the lift. The nav row
/// no longer sits in a SafeArea, so this is the whole foot, not a remainder.
/// The standalone search tab rides the same line.
/// The bottom space the floating nav claims in its tallest shape — the
/// expanded bar with the mini player docked above it. Sheets and
/// scrollable footers pad this so nothing ever hides under the bar,
/// whatever state it is in.
double harborBottomInset(BuildContext context) =>
    bitNavBarBottomInset(context) +
    bitPillOuterHeight(1) + // the expanded bar row
    8 + // componentSpacing between the bar and the accessory
    kAccessorySlotExpanded +
    4 * 2; // the docked mini's expanded height

double bitNavBarBottomInset(BuildContext context) =>
    kNavBarLift +
    (MediaQuery.viewPaddingOf(context).bottom < kGestureBarFloor
        ? kGestureBarFloor
        : MediaQuery.viewPaddingOf(context).bottom);

/// Each tab's own vertical padding, and the counterweight to [kPillInset].
///
/// The pill has no height of its own — it is whatever its contents come to —
/// so taking 2dp off the inset above would have shortened the whole bar by 4.
/// The same 2dp is added back here instead, which leaves the bar's outer
/// height exactly where it was and moves the boundary rather than the bar.
const double kTabVerticalPadding = 6.5;

/// The gap between a tab's glyph and its label, in both bars.
const double kTabIconLabelGap = 1;

/// A tab's glyph box. Apple's glyphs stand 21 to 24pt in a bar 61pt tall.
const double kTabIconSize = 28;

/// The gap between the tabs inside the pill.
const double kTabSpacing = 6;

/// A tab's label: Apple's 10pt, letter-spaced as SF Pro Text sets it.
TextStyle bitTabLabelStyle(BuildContext context) =>
    Theme.of(context).textTheme.labelSmall!.copyWith(
      fontSize: 10,
      letterSpacing: .5,
      // BitChord's labelSmall carries no scaled line height, so its label
      // line is the font size itself — the bar measures 62dp with it.
      height: 1.2,
    );

/// The selection pill's outer height, from its contents.
double bitPillOuterHeight(double labelOpacity) =>
    kTabIconSize +
    kTabVerticalPadding * 2 +
    labelOpacity * (12 + kTabIconLabelGap) +
    kPillInset * 2;

/// The spring the selection indicator and the tab glyphs both travel on.
///
/// Damping 0.72 rather than the 0.5 it was: half-damped overshoots two or
/// three times, and a run of diminishing bounces is what makes a control read
/// as a spring rather than as a material. This settles on the second approach
/// — one soft pass beyond the mark and done — which is the difference between
/// bouncy and alive.
///
/// Stiffness 320 puts the whole movement at roughly a third of a second, quick
/// enough that the tap and the arrival feel like one event.
///
/// Compose's `spring(dampingRatio = 0.72f, stiffness = 320f)` maps onto a
/// mass-1 Flutter spring as damping = 2·dampingRatio·√stiffness.
final SpringDescription bitGlassSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 320,
  ratio: 0.72,
);

/// How far the indicator elongates along its travel, at full stride.
///
/// This is the part that reads as liquid rather than as a sliding rectangle. A
/// shape crossing a gap under its own momentum does not stay the shape it
/// was: it draws out along the direction it is going and gathers itself back
/// at the end.
///
/// Sixteen percent is enough to be felt and not enough to be caught at: past
/// about a fifth the pill starts reading as a stretched image of itself.
const double bitStretch = 0.16;

/// How much of the stretch is taken back out of the indicator's height.
///
/// Half, not all. Conserving area exactly is what a drop of water does, and it
/// is too much here — the indicator sits behind a glyph that is not deforming
/// with it, and a full counter-squash reads as the pill being crushed rather
/// than drawn. Half keeps the sense of something with a volume to
/// redistribute while leaving the glyph its ground.
const double bitSquash = 0.5;

// ---------------------------------------------------------------------------
// The scroll fold (FloatingTabBarScrollConnection): the bar folds between its
// inline and expanded shapes on the page's scroll.
// ---------------------------------------------------------------------------

/// The minimum scroll distance required to trigger a state change.
const double kNavBarScrollThreshold = 50;

/// Whether the bar may fold on scroll: it collapses only while a mini
/// player is docked — with nothing playing there is nothing to make
/// room for, so the bar stays expanded while scrolling. The mini player
/// syncs this from its mount/unmount (bit_mini_player.dart).
final ValueNotifier<bool> bitNavFoldAllowed = ValueNotifier(false);

/// The label fade inside the fold: BitChord's animateEnterExitTab runs the
/// alpha through these keyframes over 150ms.
const double kFoldEnterStartFraction = 0.5;
const double kFoldEnterEndFraction = 0.8;
const int kFoldDurationMs = 150;

/// Folds the bar to its inline (icons-only) shape past the threshold.
final ValueNotifier<bool> bitNavBarInlineNotifier = ValueNotifier(false);

/// External fold commands (the inline tab's tap expands the bar). The scroll
/// connection listens and resets its accumulator, like BitChord's
/// `scrollConnection.expand()` does.
final ValueNotifier<int> bitNavFoldCommand = ValueNotifier(0);

/// While a modal surface with its own scrollable is open over the
/// navigator, its internal scrolling must not fold the nav — the bar
/// stays put and visible above the sheet. Sheets set this in
/// initState/dispose.
final ValueNotifier<int> bitNavFoldSuspended = ValueNotifier(0);

/// Expands the folded bar from outside the scroll connection.
void bitNavFoldExpand() {
  if (!bitNavBarInlineNotifier.value) return;
  bitNavBarInlineNotifier.value = false;
  bitNavFoldCommand.value++;
}

/// A NotificationListener-driven accumulator mirroring BitChord's
/// NestedScrollConnection: scroll past the threshold in one direction to fold,
/// past it the other way to expand, and changing direction resets the count.
class BitNavBarScrollConnection extends StatefulWidget {
  const BitNavBarScrollConnection({super.key, required this.child});

  final Widget child;

  @override
  State<BitNavBarScrollConnection> createState() =>
      _BitNavBarScrollConnectionState();
}

class _BitNavBarScrollConnectionState extends State<BitNavBarScrollConnection> {
  // BitChord's accumulatedScroll lives on the connection for its whole life,
  // not on the build pass.
  double _accumulated = 0;

  @override
  void initState() {
    super.initState();
    bitNavFoldCommand.addListener(_onFoldCommand);
  }

  void _onFoldCommand() => _accumulated = 0;

  @override
  void dispose() {
    bitNavFoldCommand.removeListener(_onFoldCommand);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is! ScrollUpdateNotification) return false;
        // Compose's onPreScroll only sees the vertical axis; horizontal
        // carriers (the hero's page snaps) must not fold the bar.
        if (notification.metrics.axis != Axis.vertical) return false;
        final delta = notification.scrollDelta ?? 0;
        // Reset accumulated scroll if changing direction.
        if ((_accumulated > 0 && delta < 0) ||
            (_accumulated < 0 && delta > 0)) {
          _accumulated = 0;
        }
        _accumulated += delta;
        // OnScrollDown behavior: folding is what scrolling down does, and
        // scrolling that far back up expands it. Compose's available.y is
        // negative on a scroll down; Flutter's scrollDelta is positive, so
        // the thresholds read the other way round here.
        if (_accumulated >= kNavBarScrollThreshold &&
            !bitNavBarInlineNotifier.value) {
          // The bar folds only when a mini player is docked: with nothing
          // playing there is nothing to make room for, so the bar stays
          // expanded while scrolling.
          if (bitNavFoldAllowed.value && bitNavFoldSuspended.value == 0) {
            bitNavBarInlineNotifier.value = true;
          }
          _accumulated = 0;
        } else if (_accumulated <= -kNavBarScrollThreshold &&
            bitNavBarInlineNotifier.value) {
          bitNavBarInlineNotifier.value = false;
          _accumulated = 0;
        }
        return false;
      },
      child: widget.child,
    );
  }
}

class BitNavTab {
  const BitNavTab(this.label, this.icon);
  final String label;
  final String icon;
}

/// The navigation bar's glass material, straight from BitChord's settings.
/// The selection pill's full look — glass, sheen, rim and contact
/// shadow — shared by the bar's own pill and the fold's flying pill
/// glass, so the material never changes between collapsed and expanded.
class BitSelectionPillGlass extends StatelessWidget {
  const BitSelectionPillGlass({
    super.key,
    required this.material,
    this.alpha = 1,
  });

  final BitNavBarMaterial material;

  /// Fades the pill's look without an Opacity over the blur (that reads
  /// as black material): the rim, sheen and shadow alphas carry the fade
  /// while the blur region reads as plain bar glass.
  final double alpha;

  @override
  Widget build(BuildContext context) {
    final indicatorAlpha =
        (surfaceColor.computeLuminance() > 0.5 ? .5 : .14) * alpha;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      // GlassSelectionPill draws on its own lens — one per surface,
      // never shared — and samples the bar's glass beneath it. The
      // lens stays mounted while the glass is faded out: a cold lens
      // renders a rim-only ghost, then a hot first frame.
      child: BitGlassLens(
        enabled: material == BitNavBarMaterial.liquidGlass,
        builder: (context, lensFilter) {
          if (alpha <= 0) return const SizedBox.shrink();
          Widget body = DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              color: lensFilter != null
                  ? Colors.white.withValues(alpha: 0.0)
                  : material == BitNavBarMaterial.lightweight
                  ? Colors.white.withValues(alpha: .10 * alpha)
                  : Colors.white.withValues(alpha: indicatorAlpha),
              gradient: lensFilter != null
                  ? LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: .18 * alpha),
                        Colors.white.withValues(alpha: .02 * alpha),
                        Colors.black.withValues(alpha: .10 * alpha),
                      ],
                      stops: const [0, .55, 1],
                    )
                  : null,
              border: lensFilter != null
                  ? Border.all(
                      color: Colors.white.withValues(alpha: .38 * alpha),
                      width: .8,
                    )
                  : material == BitNavBarMaterial.lightweight
                  ? Border.all(
                      color: Colors.white.withValues(alpha: .18 * alpha),
                      width: .5,
                    )
                  : null,
              boxShadow: lensFilter != null
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .30 * alpha),
                        blurRadius: 12,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: const SizedBox.expand(),
          );
          if (lensFilter != null) {
            body = BackdropFilter(filter: lensFilter, child: body);
          } else if (material == BitNavBarMaterial.lightweight) {
            // The held-menu's cheap blur samples the bar fill behind,
            // exactly how the glass pill samples its bar.
            body = BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: body,
            );
          }
          return body;
        },
      ),
    );
  }
}

enum BitNavBarMaterial {
  /// The full liquid glass: the bar and pill sample the app backdrop through
  /// the lens shader.
  liquidGlass,

  /// The toned-down liquid glass (BitChord's "glass performance" tier): the
  /// pill makes the same moves with no lens, the fill stays on throughout,
  /// and the bar blurs without refraction.
  lightweight,

  /// BitChord's "reduce dynamic blur": surfaces fill solid and the glass
  /// settle snaps rather than easing.
  solid,
}

final ValueNotifier<BitNavBarMaterial> bitNavBarMaterialNotifier =
    ValueNotifier<BitNavBarMaterial>(BitNavBarMaterial.liquidGlass);

Future<void> loadBitNavBarMaterial() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('bit_nav_material');
  bitNavBarMaterialNotifier.value = switch (raw) {
    'lightweight' => BitNavBarMaterial.lightweight,
    'solid' => BitNavBarMaterial.solid,
    _ => BitNavBarMaterial.liquidGlass,
  };
}

Future<void> saveBitNavBarMaterial(BitNavBarMaterial material) async {
  bitNavBarMaterialNotifier.value = material;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('bit_nav_material', switch (material) {
    BitNavBarMaterial.liquidGlass => 'liquidGlass',
    BitNavBarMaterial.lightweight => 'lightweight',
    BitNavBarMaterial.solid => 'solid',
  });
}

// ---------------------------------------------------------------------------
// The per-surface lens. BitChord's own warning applies verbatim: a single
// glass modifier shared across surfaces "carries a shape-outline cache keyed
// on the size it last saw — so one shared instance is invalidated by
// whichever surface drew last". One FragmentProgram instance per surface.
// ---------------------------------------------------------------------------

class BitNavLens {
  ui.FragmentShader? _shader;
  bool _loading = false;

  /// Bumped once the lens finishes loading, so surfaces rebuild with it.
  final ValueNotifier<int> ready = ValueNotifier(0);

  Future<void> ensure() async {
    if (_shader != null || _loading) return;
    _loading = true;
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/bitchord_lens.frag',
      );
      _shader = program.fragmentShader();
    } catch (_) {}
    _loading = false;
    ready.value++;
  }

  /// The bar's glass filter: the lens shader over a 16 blur, refraction off —
  /// the recipe the original bar pill used for its flat glass.
  ui.ImageFilter? filter() {
    final shader = _shader;
    if (shader == null || !ui.ImageFilter.isShaderFilterSupported) return null;
    shader.setFloat(2, 0);
    shader.setFloat(3, 0);
    shader.setFloat(4, 0);
    shader.setFloat(5, 1);
    shader.setFloat(6, 1.5);
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(shader),
      inner: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
    );
  }
}

/// Gives a builder its own lens: every glass surface owns one, never shared.
class BitGlassLens extends StatefulWidget {
  const BitGlassLens({super.key, required this.builder, this.enabled = true});

  final Widget Function(BuildContext context, ui.ImageFilter? filter) builder;
  final bool enabled;

  @override
  State<BitGlassLens> createState() => _BitGlassLensState();
}

class _BitGlassLensState extends State<BitGlassLens> {
  final _lens = BitNavLens();

  @override
  void initState() {
    super.initState();
    if (widget.enabled) {
      _lens.ensure().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, widget.enabled ? _lens.filter() : null);
}

// ---------------------------------------------------------------------------
// GlassPillMotion — the selection pill's physics, ported 1:1 from
// GlassSelectionPill.kt (itself ported from liquid_glass_easy's
// LiquidGlassLensMotion). Positions are in tab steps: 0 is the first tab.
// ---------------------------------------------------------------------------

/// How much taller than the bar the pill stands while it is lifted.
const double kPillGrowHeight = 9;

/// The pill's physics, owned by the tab bar and handed to the indicator.
///
/// A tap lifts the pill at once — it inflates past the bar on two
/// under-damped springs, one per axis, so it overshoots its raised size and
/// rebounds — and it stays up for the whole journey. The travel is its own
/// spring. Only once the pill has landed ([handoverStart] of the way there)
/// is the lift released, so it deflates where it stands, dipping a little
/// under its resting size and coming back. A drag is the same lift held open
/// by a finger.
///
/// Along the way the pill's drawn position is sampled every frame and
/// differentiated twice: it stretches wide and flat as it launches, squashes
/// narrow and tall as it brakes, and is undeformed at constant speed. A travel
/// keeps one sense of that deformation for the whole trip, keyed to where it
/// is going; a finger keeps the raw force.
///
/// The glass is a third, much faster spring, so the pill reads as glass almost
/// as soon as it is touched, and sheds it from the landing while the size is
/// still settling. Once nothing is left to see, [isFlat] flips and the plain
/// pill takes over — two identical pictures, so there is nothing to
/// cross-fade.
class BitGlassPillMotion {
  BitGlassPillMotion(int initialIndex) {
    position = initialIndex.toDouble();
    travelPos = initialIndex.toDouble();
    travelTarget = travelPos;
    travelFrom = travelPos;
    index = initialIndex;
  }

  /// Where the pill is drawn, in tab steps.
  double position = 0;

  /// The width lift, 0 at rest and 1 at the raised size; overshoots both.
  double liftX = 0;

  /// The height lift; see [liftX].
  double liftY = 0;

  /// How much of the material is on, 0..1.
  double material = 0;

  /// Acceleration squash: width scales by 1 + this, height by 1 - this.
  double deviation = 0;

  /// True when there is nothing left in the pill but a flat fill at rest
  /// size, where the plain pill draws exactly the same picture.
  bool isFlat = true;

  /// The tab the pill is headed for.
  int index = 0;

  /// One tab step in px, which the squash model samples the pill's travel in.
  double stepPx = 0;

  /// "Reduce animation": every move lands at once, with no lift.
  bool reduceMotion = false;

  double travelPos = 0;
  double travelVel = 0;
  double travelTarget = 0;
  double travelFrom = 0;
  bool travelActive = false;

  bool lifted = false;
  double liftXPos = 0;
  double liftXVel = 0;
  double liftYPos = 0;
  double liftYVel = 0;
  double liftPos = 0;
  double liftVel = 0;

  bool dragging = false;
  double dragTarget = 0;
  double dragFollow = 0;

  double travelSign = 0;
  double travelSignEased = 0;
  double handover = 1;
  double squash = 0;
  final _squashModel = _PillSquashModel();

  /// A tab was chosen: travel there, lifted. Re-choosing the current tab is a
  /// no-op.
  void animateTo(int next) {
    if (next == index) return;
    if (reduceMotion) {
      snapTo(next);
      return;
    }
    index = next;
    travelActive = true;
    lifted = true;
    // Retarget from wherever the pill is; the spring keeps its velocity.
    travelFrom = travelPos;
    travelTarget = next.toDouble();
    travelSign = _signOfTravel(travelTarget - travelFrom);
    isFlat = false;
  }

  /// Place the pill on [target] at rest, with no travel and no lift.
  void snapTo(int target) {
    index = target;
    travelPos = target.toDouble();
    travelTarget = travelPos;
    travelFrom = travelPos;
    travelVel = 0;
    travelActive = false;
    dragging = false;
    lifted = false;
    liftXPos = 0;
    liftXVel = 0;
    liftYPos = 0;
    liftYVel = 0;
    liftPos = 0;
    liftVel = 0;
    handover = 1;
    squash = 0;
    _squashModel.stop();
    travelSign = 0;
    travelSignEased = 0;
    _publish();
    isFlat = true;
  }

  /// A finger has picked the pill up where it stands.
  void startDrag() {
    dragging = true;
    travelActive = false;
    lifted = !reduceMotion;
    // The hand takes the deformation back off the travel.
    travelSign = 0;
    dragFollow = travelPos;
    dragTarget = travelPos;
    travelVel = 0;
    isFlat = false;
  }

  /// The finger is over [positionSteps] tab steps.
  void dragTo(double positionSteps) {
    if (dragging) dragTarget = positionSteps;
  }

  /// The finger let go and the pill is to settle on [next]. It stays lifted
  /// through the snap and comes down on landing, exactly as a tap's does.
  void release(int next) {
    if (!dragging) return;
    final from = dragFollow;
    dragging = false;
    index = next;
    if (reduceMotion) {
      snapTo(next);
      return;
    }
    travelActive = true;
    travelPos = from;
    travelVel = 0;
    travelFrom = from;
    travelTarget = next.toDouble();
    travelSign = _signOfTravel(travelTarget - travelFrom);
  }

  /// One frame of everything, over the frame's own [dt]. False once all of
  /// it has settled.
  bool tick(double dt, double now) {
    // 1) Travel.
    var travelSettled = true;
    if (travelActive) {
      final r = _springStep(
        travelPos,
        travelVel,
        travelTarget,
        dt,
        travelStiffness,
        travelDamping,
      );
      travelPos = r.$1;
      travelVel = r.$2;
      travelSettled =
          (travelPos - travelTarget).abs() < 0.003 && travelVel.abs() < 0.05;
      if (travelSettled) {
        travelPos = travelTarget;
        travelVel = 0;
      }
    }

    // 2) Under a finger, chase it smoothly.
    if (dragging) {
      dragFollow += reduceMotion
          ? dragTarget - dragFollow
          : (dragTarget - dragFollow) * (1 - math.exp(-dt / followTau));
    }

    // 3) The lift, held for the journey and released on landing.
    if (!dragging && (travelSettled || _travelProgress() >= handoverStart)) {
      lifted = false;
    }
    final liftTarget = lifted ? 1.0 : 0.0;
    var r = _stepLift(
      liftXPos,
      liftXVel,
      liftTarget,
      dt,
      liftStiffness,
      liftDampingX,
    );
    liftXPos = r.$1;
    liftXVel = r.$2;
    r = _stepLift(
      liftYPos,
      liftYVel,
      liftTarget,
      dt,
      liftStiffness,
      liftDampingY,
    );
    liftYPos = r.$1;
    liftYVel = r.$2;
    r = _stepLift(
      liftPos,
      liftVel,
      liftTarget,
      dt,
      materialStiffness,
      materialDamping,
    );
    liftPos = r.$1;
    liftVel = r.$2;
    final liftSettled =
        !lifted && liftXPos == 0 && liftYPos == 0 && liftPos == 0;

    // 4) The deflation outlives the spring that carried the pill there.
    if (travelActive && travelSettled && liftSettled && !dragging) {
      travelActive = false;
    }

    // 5) Sample the pill where it is drawn this frame.
    final frac = dragging ? dragFollow : travelPos;
    if (stepPx > 0) {
      if (!_squashModel.isTracking) _squashModel.start();
      squash = _squashModel.track(frac * stepPx, now, dt);
      if (travelSignEased == 0) {
        travelSignEased = travelSign;
      } else if (travelSignEased != travelSign) {
        travelSignEased +=
            (travelSign - travelSignEased) * (1 - math.exp(-dt / signTau));
        if ((travelSign - travelSignEased).abs() < 0.01) {
          travelSignEased = travelSign;
        }
      }
      // Keep the force's magnitude and take its sign from the direction of
      // travel, so a trip deforms one way the whole way.
      final key = travelSignEased;
      if (key != 0) {
        squash = squash * (1 - key.abs()) - key * squash.abs();
      }
    }

    // 6) The hand-off rides the same landing as the deflation.
    final handoverTarget = lifted ? 0.0 : 1.0;
    final tau = handoverTarget > handover ? handoverTau : glassReturnTau;
    handover += (handoverTarget - handover) * (1 - math.exp(-dt / tau));
    if ((handoverTarget - handover).abs() < 0.002) handover = handoverTarget;

    final settled =
        !travelActive &&
        !dragging &&
        liftSettled &&
        squash.abs() < 0.0005 &&
        handover >= 1;
    if (settled) {
      _squashModel.stop();
      squash = 0;
      travelSign = 0;
      travelSignEased = 0;
    }
    _publish();
    isFlat = settled;
    return !settled;
  }

  void _publish() {
    position = dragging ? dragFollow : travelPos;
    liftX = liftXPos;
    liftY = liftYPos;
    material = liftPos.clamp(0.0, 1.0);
    deviation = squash;
  }

  double _travelProgress() {
    final span = (travelTarget - travelFrom).abs();
    if (span < 1e-6) return 1;
    return (1 - (travelTarget - travelPos).abs() / span).clamp(0.0, 1.0);
  }

  double _signOfTravel(double span) =>
      span.abs() < 1e-6 ? 0 : (span > 0 ? 1 : -1);

  /// The size the pill is drawn at this frame, between [rest] and [lifted].
  Size liveSize(Size rest, Size liftedSize) {
    final w = rest.width + (liftedSize.width - rest.width) * liftX;
    final h = rest.height + (liftedSize.height - rest.height) * liftY;
    return Size(w * (1 + deviation), h * (1 - deviation));
  }

  // Physics constants, 1:1 from GlassSelectionPill.kt.
  static const travelStiffness = 280.0;
  static const travelDamping = 31.4;

  /// Damping ratio 0.6 across, 0.7 down, so width overshoots a shade further.
  static const liftStiffness = 250.0;
  static const liftDampingX = 19.0;
  static const liftDampingY = 22.1;

  /// Critically damped and four times as stiff: the glass is on long before
  /// the size settles.
  static const materialStiffness = 1000.0;
  static const materialDamping = 63.3;

  static const handoverStart = 0.92;
  static const handoverTau = 0.09;
  static const glassReturnTau = 0.05;
  static const followTau = 0.05;
  static const signTau = 0.25;
}

/// Semi-implicit Euler in 1/240 s substeps, so a long frame cannot blow it up.
(double, double) _springStep(
  double x,
  double vel,
  double target,
  double dt,
  double stiffness,
  double damping,
) {
  var t = dt;
  var px = x;
  var pv = vel;
  while (t > 0) {
    final step = t > 1 / 240.0 ? 1 / 240.0 : t;
    final accel = -stiffness * (px - target) - damping * pv;
    pv += accel * step;
    px += pv * step;
    t -= step;
  }
  return (px, pv);
}

/// A spring step snapped to its target once it has nothing left to say.
(double, double) _stepLift(
  double x,
  double vel,
  double target,
  double dt,
  double stiffness,
  double damping,
) {
  final r = _springStep(x, vel, target, dt, stiffness, damping);
  if ((r.$1 - target).abs() < 0.0008 && r.$2.abs() < 0.01) {
    return (target, 0.0);
  }
  return r;
}

/// Acceleration to deformation: the pill's position over a short window,
/// differentiated twice and averaged, scaled and clamped, then eased so a
/// single noisy frame cannot flick it. Tuned in px/s².
class _PillSquashModel {
  final List<(double, double)> _history = [];
  bool _tracking = false;
  double _value = 0;

  bool get isTracking => _tracking;

  void start() {
    _history.clear();
    _value = 0;
    _tracking = true;
  }

  void stop() {
    _tracking = false;
    _history.clear();
    _value = 0;
  }

  double track(double x, double now, double dt) {
    if (!_tracking) return _value;
    _history.add((x, now));
    final cutoff = now - sampleWindow;
    _history.removeWhere((entry) => entry.$2 < cutoff);
    final raw = (_averageAcceleration() * sensitivity).clamp(
      -maxDeformation,
      maxDeformation,
    );
    final ease = (dt / responseTime).clamp(0.0, 1.0);
    _value += (raw - _value) * ease;
    return _value;
  }

  double _averageAcceleration() {
    if (_history.length < 3) return 0;
    final velocities = <(double, double)>[];
    for (var i = 1; i < _history.length; i++) {
      final dt = _history[i].$2 - _history[i - 1].$2;
      if (dt <= 0) continue;
      velocities.add((
        (_history[i].$1 - _history[i - 1].$1) / dt,
        (_history[i].$2 + _history[i - 1].$2) / 2,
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

  static const sampleWindow = 0.3;

  /// Sensitivity tuned for px (the Kotlin source was tuned in dp/s²).
  static const sensitivity = 0.00007;

  /// ±12 %: the pill travels inside the bar, and more would climb out of it.
  static const maxDeformation = 0.12;
  static const responseTime = 0.18;
}

/// The bar's material recipe, shared by the expanded bar and the fold's
/// inline tab pill so every glass surface wears the same look: the pristine
/// backup's liquid glass (lens shader over a 16 blur), the held-menu frost,
/// or the solid fill.
Widget bitBarSurfaceMaterial({
  required BitNavBarMaterial material,
  required BorderRadiusGeometry pillShape,
}) {
  if (material == BitNavBarMaterial.liquidGlass) {
    final compatibleFallback = useCompatibleAndroidGlassFallback;
    return BitGlassLens(
      builder: (context, filter) => BackdropFilter(
        filter: filter ?? ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: elevatedColor.withValues(
              alpha: compatibleFallback ? .16 : .08,
            ),
            borderRadius: pillShape,
            border: Border.all(
              color: Colors.white.withValues(alpha: .16),
              width: .8,
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: compatibleFallback ? .22 : .15),
                Colors.white.withValues(alpha: compatibleFallback ? .10 : .055),
                const Color(0xFF181523)
                    .withValues(alpha: compatibleFallback ? .12 : .07),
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
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
  // The held-menu frost: the cheap sigma-24 blur and the surfaceColor fill
  // the long-press menu uses, instead of a blurless fill.
  if (material == BitNavBarMaterial.lightweight) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: pillShape,
        color: Colors.white.withValues(alpha: .10),
        border: Border.all(
          color: Colors.white.withValues(alpha: .18),
          width: .5,
        ),
      ),
      child: const SizedBox.expand(),
    );
  }
  return DecoratedBox(
    decoration: BoxDecoration(borderRadius: pillShape, color: surfaceColor),
    child: const SizedBox.expand(),
  );
}

// ---------------------------------------------------------------------------
// The bar itself.
// ---------------------------------------------------------------------------

/// BitChord's FloatingBottomBar: a single glass pill whose selection pill
/// rides the [BitGlassPillMotion] physics.
class BitFloatingBottomBar extends StatefulWidget {
  const BitFloatingBottomBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
    required this.searchFocusNode,
    this.showLabels = true,
    // The fold's flight: bare renders only the selection pill and the tab
    // row — no gutter, foot, glass or clip; the flying container supplies
    // the surface and the rect. hideSelectedIcon lifts the selected tab's
    // glyph out of the row: it is a shared element of its own and flies
    // separately (FloatingTabBar.kt's sharedContentState("tab#<key>-icon")).
    this.bare = false,
    this.hideSelectedIcon = false,
    // The fold's dissolve runs the bar's contents under an Opacity, and a
    // BackdropFilter under an Opacity reads as black material for a beat.
    // With hidePillGlass the bar leaves its pill cell empty and reports
    // the pill's live rect (bar-box relative) through pillRectNotifier
    // post-frame, so the caller draws the pill's glass above the
    // dissolve, unfaded.
    this.hidePillGlass = false,
    this.pillRectNotifier,
  });

  final List<BitNavTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  final FocusNode searchFocusNode;

  /// False while the bar is folded inline: labels fade, the pill tightens.
  final bool showLabels;
  final bool bare;
  final bool hideSelectedIcon;
  final bool hidePillGlass;
  final ValueNotifier<Rect?>? pillRectNotifier;

  @override
  State<BitFloatingBottomBar> createState() => _BitFloatingBottomBarState();
}

class _BitFloatingBottomBarState extends State<BitFloatingBottomBar>
    with SingleTickerProviderStateMixin {
  late final List<FocusNode> _tabFocusNodes = List.generate(
    widget.tabs.length,
    (index) => FocusNode(debugLabel: 'Navigation ${widget.tabs[index].label}'),
  );

  late final BitGlassPillMotion _pill = BitGlassPillMotion(
    widget.selectedIndex,
  );
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  double _rowWidth = 0;
  int _lastHapticTab = 0;
  int _dragStartIndex = 0;
  double _totalDrag = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _lastHapticTab = widget.selectedIndex;
    _dragStartIndex = widget.selectedIndex;
    _registerRemoteNavigationFocus();
  }

  @override
  void didUpdateWidget(covariant BitFloatingBottomBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _select(widget.selectedIndex);
    _registerRemoteNavigationFocus();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 1 / 60
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    // tick returns true while the pill is still moving (false once it has
    // settled, as the Kotlin source's `while (!tick(dt, now)) break` runs it),
    // so the ticker stops when it comes back settled.
    final settled = !_pill.tick(
      dt.clamp(1 / 240, 1 / 20),
      elapsed.inMicroseconds / 1e6,
    );
    if (mounted) setState(() {});
    if (settled) _ticker.stop();
  }

  void _ensureTicker() {
    if (!_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _select(int index) {
    if (index == _pill.index && !_dragging) return;
    _pill.stepPx = _tabStepPx;
    _pill.reduceMotion =
        bitNavBarMaterialNotifier.value == BitNavBarMaterial.solid;
    _pill.animateTo(index);
    _ensureTicker();
    if (mounted) setState(() {});
  }

  void _selectTab(int index) {
    // BitChord fires the selection callback even for the already-selected
    // tab: a detail view sitting on top of that tab must return to its list
    // (home_page pops the nested route). Only the pill animation is skipped —
    // the pill is already there.
    HapticFeedback.mediumImpact();
    _lastHapticTab = index;
    widget.onTabSelected(index);
    if (index != widget.selectedIndex) _select(index);
  }

  void _onDragStart(DragStartDetails details) {
    _dragging = true;
    _totalDrag = 0;
    _dragStartIndex = widget.selectedIndex;
    _pill.stepPx = _tabStepPx;
    _pill.reduceMotion =
        bitNavBarMaterialNotifier.value == BitNavBarMaterial.solid;
    _pill.startDrag();
    _ensureTicker();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final step = _tabStepPx;
    if (step <= 0) return;
    _totalDrag += details.delta.dx;
    final absolute = (_dragStartIndex + _totalDrag / step).clamp(
      0.0,
      (widget.tabs.length - 1).toDouble(),
    );
    _pill.dragTo(absolute);
    _ensureTicker();
    if (mounted) setState(() {});
    // BitChord: one haptic tick as the pill crosses each tab boundary.
    final approx = absolute.round();
    if (approx != _lastHapticTab) {
      HapticFeedback.selectionClick();
      _lastHapticTab = approx;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    final step = _tabStepPx;
    if (step > 0) {
      final absolute = (_dragStartIndex + _totalDrag / step).clamp(
        0.0,
        (widget.tabs.length - 1).toDouble(),
      );
      final newIndex = absolute.round();
      _pill.release(newIndex);
      if (newIndex != widget.selectedIndex) {
        _lastHapticTab = newIndex;
        widget.onTabSelected(newIndex);
      }
      _ensureTicker();
      if (mounted) setState(() {});
      return;
    }
    _pill.release(widget.selectedIndex);
    _ensureTicker();
    if (mounted) setState(() {});
  }

  void _onDragCancel() {
    _dragging = false;
    _pill.release(widget.selectedIndex);
    _ensureTicker();
    if (mounted) setState(() {});
  }

  void _registerRemoteNavigationFocus() {
    RemoteNavigationFocus.register(
      nodes: [..._tabFocusNodes, widget.searchFocusNode],
      selectedTab: _tabFocusNodes[widget.selectedIndex],
    );
  }

  KeyEventResult _handleTabDirectionalKey(int index, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft && index > 0) {
      _tabFocusNodes[index - 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      if (index < widget.tabs.length - 1) {
        _tabFocusNodes[index + 1].requestFocus();
      } else {
        widget.searchFocusNode.requestFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    RemoteNavigationFocus.unregister([
      ..._tabFocusNodes,
      widget.searchFocusNode,
    ]);
    for (final node in _tabFocusNodes) {
      node.dispose();
    }
    _ticker.dispose();
    super.dispose();
  }

  double get _tabStepPx {
    final n = widget.tabs.length;
    return n > 0 && _rowWidth > 0 ? (_rowWidth + kTabSpacing) / n : 0.0;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) {
        // The fold: labels fade through BitChord's 0.5→0.8 keyframe
        // interval while the pill tightens onto its glyphs.
        return TweenAnimationBuilder<double>(
          tween: Tween(end: widget.showLabels ? 1.0 : 0.0),
          duration: material == BitNavBarMaterial.solid
              ? Duration.zero
              : const Duration(milliseconds: kFoldDurationMs),
          curve: const Interval(
            kFoldEnterStartFraction,
            kFoldEnterEndFraction,
            curve: Curves.easeOutCubic,
          ),
          builder: (context, labelOpacity, _) {
            final rowHeight =
                kTabIconSize +
                kTabVerticalPadding * 2 +
                labelOpacity * (12 + kTabIconLabelGap);
            final pillShape = BorderRadius.circular(999);
            // BitChord's glassIndicatorColor (LiquidGlass.kt): white in both
            // themes — a bright lift in light theme, a faint one in dark.
            final indicatorAlpha = surfaceColor.computeLuminance() > 0.5
                ? .5
                : .14;
            _pill.stepPx = _tabStepPx;

            final n = widget.tabs.length;
            const gap = kTabSpacing;
            final tabWidth = n > 0 && _rowWidth > 0
                ? (_rowWidth - gap * (n - 1)) / n
                : 0.0;

            final row = Row(
              children: [
                // Real kTabSpacing separators between the cells: the pill's
                // placement rides a (_rowWidth + gap) / n stride, so the
                // layout must stride the same or the pill drifts off the
                // icons toward the bar's far end (BitChord gets away with
                // contiguous cells only because its tabSpacing is 0).
                for (var index = 0; index < widget.tabs.length; index++) ...[
                  if (index > 0) const SizedBox(width: kTabSpacing),
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: index == widget.selectedIndex,
                      label: widget.tabs[index].label,
                      child: RemoteActionFocus(
                        onActivate: () => _selectTab(index),
                        borderRadius: BorderRadius.circular(999),
                        focusNode: _tabFocusNodes[index],
                        autofocus: index == widget.selectedIndex,
                        onDirectionalAction: (_, event) =>
                            _handleTabDirectionalKey(index, event),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _selectTab(index),
                          child: BitTabItem(
                            label: widget.tabs[index].label,
                            icon: widget.tabs[index].icon,
                            selected: index == widget.selectedIndex,
                            labelOpacity: labelOpacity,
                            onSelect: () => _selectTab(index),
                            hideIcon:
                                widget.hideSelectedIcon &&
                                index == widget.selectedIndex,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            );

            final gestureRow = GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: _onDragStart,
              onHorizontalDragUpdate: _onDragUpdate,
              onHorizontalDragEnd: _onDragEnd,
              onHorizontalDragCancel: _onDragCancel,
              child: row,
            );

            // Bare (the fold's flight): the caller's rect is the bar —
            // no gutter, no foot — so the LayoutBuilder reads the flight
            // rect's own constraints.
            Widget barBody = LayoutBuilder(
              builder: (context, constraints) {
                final innerWidth = constraints.maxWidth - kPillInset * 2;
                if (innerWidth != _rowWidth) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _rowWidth = innerWidth);
                  });
                }

                // The bar's own material — the pristine backup's liquid
                // glass: the lens shader over a 16 blur with the original
                // sheen, rim and contact shadows.
                final barMaterial = bitBarSurfaceMaterial(
                  material: material,
                  pillShape: pillShape,
                );

                // The selection pill is drawn above the bar and free to
                // stand past its edges — the glass pill's lift grows it
                // [kPillGrowHeight] taller than the whole bar, keeping the
                // tab cell's proportions as it grows (FloatingTabBar.kt's
                // restSize/liftedSize), and it dips under its rest size on
                // landing. The fill stays on throughout: with nothing
                // bending behind it, a clear pill would be a rim around
                // nothing (BitChord's glass-performance rule).
                final restSize = Size(tabWidth, rowHeight);
                final liftedHeight =
                    rowHeight + kPillInset * 2 + kPillGrowHeight;
                final liftedSize = rowHeight > 0
                    ? Size(liftedHeight * tabWidth / rowHeight, liftedHeight)
                    : restSize;
                final liveSize = _pill.liveSize(restSize, liftedSize);
                // GlassSelectionPill's material, keyed off the same
                // motion: the glass body and its thin white rim hold at
                // rest as well — one look, no material swap on landing.
                // Tab i's center: its left edge (inset + i * stride) plus
                // half a tab — the pill is centred on the tab, not on its
                // leading edge.
                final pillCenterX =
                    kPillInset +
                    _pill.position * (_rowWidth + gap) / n +
                    tabWidth / 2;
                final pillCenterY = (rowHeight + kPillInset * 2) / 2;

                final pillRect = Rect.fromLTWH(
                  pillCenterX - liveSize.width / 2,
                  pillCenterY - liveSize.height / 2,
                  liveSize.width,
                  liveSize.height,
                );
                // The fold's pill glass flies above the dissolve; the
                // bar reports the pill's live rect post-frame so the
                // cluster can draw it there. Never mid-build: a
                // notifier that a sibling overlay listens to is set
                // outside the build phase. Reported only at rest: while
                // the fold runs the bar's box shrinks, and a live report
                // would drag the flight's source rect with it — the
                // backup's pill held its spot while fading, so the
                // flight starts from the last expanded rect.
                if (widget.pillRectNotifier != null && !widget.hidePillGlass) {
                  final reported = pillRect;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    widget.pillRectNotifier?.value = reported;
                  });
                }
                final selectionPill = Positioned(
                  left: pillRect.left,
                  top: pillRect.top,
                  width: pillRect.width,
                  height: pillRect.height,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(liveSize.height / 2),
                    // GlassSelectionPill draws on its own lens — one per
                    // surface, never shared — and samples the bar's glass
                    // beneath it. The lens stays mounted while the fold
                    // empties the cell: a cold lens renders a rim-only
                    // ghost, then a hot first frame at the hand-back.
                    child: BitGlassLens(
                      enabled: material == BitNavBarMaterial.liquidGlass,
                      builder: (context, lensFilter) {
                        if (widget.hidePillGlass) {
                          return const SizedBox.shrink();
                        }
                        Widget body = DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(
                              liveSize.height / 2,
                            ),
                            color: lensFilter != null
                                ? Colors.white.withValues(alpha: 0.0)
                                : material == BitNavBarMaterial.lightweight
                                ? Colors.white.withValues(alpha: .10)
                                : Colors.white.withValues(
                                    alpha: indicatorAlpha,
                                  ),
                            gradient: lensFilter != null
                                ? LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.white.withValues(alpha: .18),
                                      Colors.white.withValues(alpha: .02),
                                      Colors.black.withValues(alpha: .10),
                                    ],
                                    stops: const [0, .55, 1],
                                  )
                                : null,
                            border: lensFilter != null
                                ? Border.all(
                                    color: Colors.white.withValues(alpha: .38),
                                    width: .8,
                                  )
                                : material == BitNavBarMaterial.lightweight
                                ? Border.all(
                                    color: Colors.white.withValues(alpha: .18),
                                    width: .5,
                                  )
                                : null,
                            boxShadow: lensFilter != null
                                ? [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: .30,
                                      ),
                                      blurRadius: 12,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: const SizedBox.expand(),
                        );
                        if (lensFilter != null) {
                          body = BackdropFilter(
                            filter: lensFilter,
                            child: body,
                          );
                        } else if (material == BitNavBarMaterial.lightweight) {
                          // The held-menu's cheap blur samples the bar
                          // fill behind, exactly how the glass pill
                          // samples its bar.
                          body = BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                            child: body,
                          );
                        }
                        return body;
                      },
                    ),
                  ),
                );

                final stack = Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (!widget.bare)
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: pillShape,
                          child: material == BitNavBarMaterial.lightweight
                              ? BackdropFilter(
                                  filter: ui.ImageFilter.blur(
                                    sigmaX: 24,
                                    sigmaY: 24,
                                  ),
                                  child: barMaterial,
                                )
                              : barMaterial,
                        ),
                      ),
                    selectionPill,
                    Positioned(
                      left: kPillInset,
                      top: kPillInset,
                      width: _rowWidth,
                      height: rowHeight,
                      child: gestureRow,
                    ),
                  ],
                );
                // Bare (the fold's flight): the caller's container is
                // the bar — its surface, clip and rect — so only the
                // pill and the row render here.
                if (widget.bare) return stack;
                return Container(
                  height: rowHeight + kPillInset * 2,
                  decoration: BoxDecoration(borderRadius: pillShape),
                  child: stack,
                );
              },
            );
            if (widget.bare) return barBody;
            return Padding(
              // Left gutter and foot only: the right gutter belongs to the
              // standalone search tab's column, so the pill runs 19..301 of
              // the row and the circle sits one componentSpacing (8) past it,
              // exactly as BitChord's expanded bar row does.
              padding: EdgeInsets.fromLTRB(
                kNavBarGutter,
                0,
                0,
                bitNavBarBottomInset(context),
              ),
              child: barBody,
            );
          },
        );
      },
    );
  }
}

/// The tablet rail's bar: the same [BitFloatingBottomBar] pill physics,
/// materials and animations laid out vertically — cells travel down the
/// capsule, the pill grows across it, and drag/haptics run on the vertical
/// axis. BitChord's vertical rail, built from the same port.
class BitVerticalFloatingBar extends StatefulWidget {
  const BitVerticalFloatingBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onTabSelected,
    required this.searchFocusNode,
  });

  final List<BitNavTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onTabSelected;

  final FocusNode searchFocusNode;

  @override
  State<BitVerticalFloatingBar> createState() => _BitVerticalFloatingBarState();
}

class _BitVerticalFloatingBarState extends State<BitVerticalFloatingBar>
    with SingleTickerProviderStateMixin {
  late final List<FocusNode> _tabFocusNodes = List.generate(
    widget.tabs.length,
    (index) => FocusNode(debugLabel: 'Navigation ${widget.tabs[index].label}'),
  );

  late final BitGlassPillMotion _pill = BitGlassPillMotion(
    widget.selectedIndex,
  );
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;
  double _travelHeight = 0;
  int _lastHapticTab = 0;
  int _dragStartIndex = 0;
  double _totalDrag = 0;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _lastHapticTab = widget.selectedIndex;
    _dragStartIndex = widget.selectedIndex;
    _registerRemoteNavigationFocus();
  }

  @override
  void didUpdateWidget(covariant BitVerticalFloatingBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _select(widget.selectedIndex);
    _registerRemoteNavigationFocus();
  }

  void _onTick(Duration elapsed) {
    final dt = _lastTick == Duration.zero
        ? 1 / 60
        : (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    final settled = !_pill.tick(
      dt.clamp(1 / 240, 1 / 20),
      elapsed.inMicroseconds / 1e6,
    );
    if (mounted) setState(() {});
    if (settled) _ticker.stop();
  }

  void _ensureTicker() {
    if (!_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _select(int index) {
    if (index == _pill.index && !_dragging) return;
    _pill.stepPx = _tabStepPx;
    _pill.reduceMotion =
        bitNavBarMaterialNotifier.value == BitNavBarMaterial.solid;
    _pill.animateTo(index);
    _ensureTicker();
    if (mounted) setState(() {});
  }

  void _selectTab(int index) {
    // Same as the horizontal bar: the callback always fires so a detail
    // view on top of this tab returns to its list.
    HapticFeedback.mediumImpact();
    _lastHapticTab = index;
    widget.onTabSelected(index);
    if (index != widget.selectedIndex) _select(index);
  }

  void _onDragStart(DragStartDetails details) {
    _dragging = true;
    _totalDrag = 0;
    _dragStartIndex = widget.selectedIndex;
    _pill.stepPx = _tabStepPx;
    _pill.reduceMotion =
        bitNavBarMaterialNotifier.value == BitNavBarMaterial.solid;
    _pill.startDrag();
    _ensureTicker();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final step = _tabStepPx;
    if (step <= 0) return;
    _totalDrag += details.delta.dy;
    final absolute = (_dragStartIndex + _totalDrag / step).clamp(
      0.0,
      (widget.tabs.length - 1).toDouble(),
    );
    _pill.dragTo(absolute);
    _ensureTicker();
    if (mounted) setState(() {});
    final approx = absolute.round();
    if (approx != _lastHapticTab) {
      HapticFeedback.selectionClick();
      _lastHapticTab = approx;
    }
  }

  void _onDragEnd(DragEndDetails details) {
    _dragging = false;
    final step = _tabStepPx;
    if (step > 0) {
      final absolute = (_dragStartIndex + _totalDrag / step).clamp(
        0.0,
        (widget.tabs.length - 1).toDouble(),
      );
      final newIndex = absolute.round();
      _pill.release(newIndex);
      if (newIndex != widget.selectedIndex) {
        _lastHapticTab = newIndex;
        widget.onTabSelected(newIndex);
      }
      _ensureTicker();
      if (mounted) setState(() {});
      return;
    }
    _pill.release(widget.selectedIndex);
    _ensureTicker();
    if (mounted) setState(() {});
  }

  void _onDragCancel() {
    _dragging = false;
    _pill.release(widget.selectedIndex);
    _ensureTicker();
    if (mounted) setState(() {});
  }

  void _registerRemoteNavigationFocus() {
    RemoteNavigationFocus.register(
      nodes: [..._tabFocusNodes, widget.searchFocusNode],
      selectedTab: _tabFocusNodes[widget.selectedIndex],
    );
  }

  KeyEventResult _handleTabDirectionalKey(int index, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp && index > 0) {
      _tabFocusNodes[index - 1].requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      if (index < widget.tabs.length - 1) {
        _tabFocusNodes[index + 1].requestFocus();
      } else {
        widget.searchFocusNode.requestFocus();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    RemoteNavigationFocus.unregister([
      ..._tabFocusNodes,
      widget.searchFocusNode,
    ]);
    for (final node in _tabFocusNodes) {
      node.dispose();
    }
    _ticker.dispose();
    super.dispose();
  }

  double get _tabStepPx {
    final n = widget.tabs.length;
    return n > 0 && _travelHeight > 0 ? (_travelHeight + kTabSpacing) / n : 0.0;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BitNavBarMaterial>(
      valueListenable: bitNavBarMaterialNotifier,
      builder: (context, material, _) {
        final rowHeight =
            kTabIconSize + kTabVerticalPadding * 2 + 12 + kTabIconLabelGap;
        final pillShape = BorderRadius.circular(999);
        final indicatorAlpha = surfaceColor.computeLuminance() > 0.5 ? .5 : .14;
        _pill.stepPx = _tabStepPx;

        final n = widget.tabs.length;
        const gap = kTabSpacing;
        final cellTravel = n > 0 && _travelHeight > 0
            ? (_travelHeight - gap * (n - 1)) / n
            : 0.0;

        final column = Column(
          children: [
            // Contiguous cells with the same kTabSpacing separators the
            // horizontal row uses, so the pill's stride matches the icons.
            for (var index = 0; index < widget.tabs.length; index++) ...[
              if (index > 0) const SizedBox(height: kTabSpacing),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: index == widget.selectedIndex,
                  label: widget.tabs[index].label,
                  child: RemoteActionFocus(
                    onActivate: () => _selectTab(index),
                    borderRadius: BorderRadius.circular(999),
                    focusNode: _tabFocusNodes[index],
                    autofocus: index == widget.selectedIndex,
                    onDirectionalAction: (_, event) =>
                        _handleTabDirectionalKey(index, event),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _selectTab(index),
                      child: Center(
                        child: BitTabItem(
                          label: widget.tabs[index].label,
                          icon: widget.tabs[index].icon,
                          selected: index == widget.selectedIndex,
                          labelOpacity: 1.0,
                          onSelect: () => _selectTab(index),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

        final gestureColumn = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: _onDragStart,
          onVerticalDragUpdate: _onDragUpdate,
          onVerticalDragEnd: _onDragEnd,
          onVerticalDragCancel: _onDragCancel,
          child: column,
        );

        return LayoutBuilder(
          builder: (context, constraints) {
            final innerHeight = constraints.maxHeight - kPillInset * 2;
            if ((innerHeight - _travelHeight).abs() > .01) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _travelHeight = innerHeight);
              });
            }

            Widget barMaterial;
            if (material == BitNavBarMaterial.liquidGlass) {
              final compatibleFallback = useCompatibleAndroidGlassFallback;
              barMaterial = BitGlassLens(
                builder: (context, filter) => BackdropFilter(
                  filter: filter ?? ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: elevatedColor.withValues(
                        alpha: compatibleFallback ? .16 : .08,
                      ),
                      borderRadius: pillShape,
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
                    child: const SizedBox.expand(),
                  ),
                ),
              );
            } else if (material == BitNavBarMaterial.lightweight) {
              // The held-menu frost, as the horizontal bar draws it.
              barMaterial = DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: pillShape,
                  color: Colors.white.withValues(alpha: .10),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .18),
                    width: .5,
                  ),
                ),
                child: const SizedBox.expand(),
              );
            } else {
              barMaterial = DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: pillShape,
                  color: surfaceColor,
                ),
                child: const SizedBox.expand(),
              );
            }

            // The pill's motion runs in travel-axis-as-width space (the
            // horizontal convention), so the vertical rail swaps the drawn
            // axes: the pill grows across the capsule and squashes along
            // the travel.
            final restSize = Size(cellTravel, rowHeight);
            final liftedCross = rowHeight + kPillInset * 2 + kPillGrowHeight;
            final liftedSize = rowHeight > 0
                ? Size(liftedCross * cellTravel / rowHeight, liftedCross)
                : restSize;
            final live = _pill.liveSize(restSize, liftedSize);
            final liveSize = Size(live.height, live.width);
            final liveRadius = math.min(liveSize.width, liveSize.height) / 2;

            final pillCenterX = (rowHeight + kPillInset * 2) / 2;
            final pillCenterY =
                kPillInset +
                _pill.position * (_travelHeight + gap) / n +
                cellTravel / 2;

            final selectionPill = Positioned(
              left: pillCenterX - liveSize.width / 2,
              top: pillCenterY - liveSize.height / 2,
              width: liveSize.width,
              height: liveSize.height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(liveRadius),
                child: BitGlassLens(
                  enabled: material == BitNavBarMaterial.liquidGlass,
                  builder: (context, lensFilter) {
                    Widget body = DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(liveRadius),
                        color: lensFilter != null
                            ? Colors.white.withValues(alpha: 0.0)
                            : material == BitNavBarMaterial.lightweight
                            ? Colors.white.withValues(alpha: .10)
                            : Colors.white.withValues(alpha: indicatorAlpha),
                        border: lensFilter != null
                            ? Border.all(
                                color: Colors.white.withValues(alpha: .38),
                                width: .8,
                              )
                            : material == BitNavBarMaterial.lightweight
                            ? Border.all(
                                color: Colors.white.withValues(alpha: .18),
                                width: .5,
                              )
                            : null,
                        boxShadow: lensFilter != null
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: .30),
                                  blurRadius: 12,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: const SizedBox.expand(),
                    );
                    if (lensFilter != null) {
                      body = BackdropFilter(filter: lensFilter, child: body);
                    } else if (material == BitNavBarMaterial.lightweight) {
                      body = BackdropFilter(
                        filter: ui.ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                        child: body,
                      );
                    }
                    return body;
                  },
                ),
              ),
            );

            return Container(
              width: rowHeight + kPillInset * 2,
              decoration: BoxDecoration(borderRadius: pillShape),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: pillShape,
                      child: material == BitNavBarMaterial.lightweight
                          ? BackdropFilter(
                              filter: ui.ImageFilter.blur(
                                sigmaX: 24,
                                sigmaY: 24,
                              ),
                              child: barMaterial,
                            )
                          : barMaterial,
                    ),
                  ),
                  selectionPill,
                  Positioned(
                    left: kPillInset,
                    top: kPillInset,
                    width: rowHeight,
                    height: _travelHeight > 0 ? _travelHeight : 0,
                    child: _travelHeight > 0
                        ? gestureColumn
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class BitTabItem extends StatelessWidget {
  const BitTabItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.labelOpacity,
    required this.onSelect,
    this.hideIcon = false,
  });

  final String label;
  final String icon;
  final bool selected;
  final double labelOpacity;
  final VoidCallback onSelect;

  /// The fold's flight lifts the selected glyph out of the cell: the
  /// slot stays empty for the flying element to land on.
  final bool hideIcon;

  @override
  Widget build(BuildContext context) {
    // The same spring the selection pill rides, so the glyph arriving and
    // the glass arriving are one movement rather than two that nearly agree.
    final scale = selected ? 1.08 : 1.0;
    final tint = selected ? Colors.white : Colors.white.withValues(alpha: .65);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onSelect,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: kTabVerticalPadding),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // A tap and the arrival are one event: the glyph pop rides the
            // same spring family as the pill. "Reduce animation" snaps it.
            TweenAnimationBuilder<double>(
              tween: Tween(end: scale),
              duration:
                  bitNavBarMaterialNotifier.value == BitNavBarMaterial.solid
                  ? Duration.zero
                  : const Duration(milliseconds: 320),
              curve: const _BitSpringCurve(),
              builder: (context, value, child) =>
                  Transform.scale(scale: value, child: child),
              child: SizedBox(
                // BitChord's glyph box is 28dp, but its Material Symbols ink
                // stands ~22pt in it; the classic font's ink is a touch
                // smaller at the same box, so the glyph draws a hair larger
                // to land on BitChord's ink size.
                width: kTabIconSize,
                height: kTabIconSize,
                child: Center(
                  child: hideIcon
                      ? const SizedBox.shrink()
                      : // The classic Material Icons font paints its ink ~1.2dp
                        // right of the box center (measured on-device, uniform
                        // across all four tab glyphs); BitChord's Material
                        // Symbols ink is dead centered. Compensate so the
                        // glyph lands on the pill's axis like BitChord's does.
                        Transform.translate(
                          offset: const Offset(-1.2, 0),
                          child: HarborIcon(
                            icon,
                            size: kTabIconSize * 1.08,
                            color: tint,
                          ),
                        ),
                ),
              ),
            ),
            // The fold's label: BitChord's animateEnterExitTab fades it
            // through the 0.5→0.8 keyframe interval while the bar tightens.
            Opacity(
              opacity: labelOpacity,
              child: SizedBox(
                height: 12 + kTabIconLabelGap,
                child: Align(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: bitTabLabelStyle(context).copyWith(color: tint),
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

/// One soft pass beyond the mark and done — the .72 damping curve as an
/// easing approximation for the glyph pop.
class _BitSpringCurve extends Curve {
  const _BitSpringCurve();

  @override
  double transformInternal(double t) {
    // Underdamped .72: overshoots ~4% once near the end.
    final base = Curves.easeOutCubic.transform(t);
    final overshoot = 0.04 * (t * (2 - t)) * (1 - Curves.easeOut.transform(t));
    return base + overshoot;
  }
}

/// Counter-scales a bar against [InterfaceScaleViewport] so its physical
/// size stays fixed at the .8 baseline: physical width always fills the
/// screen and the bar's height never changes with the interface scale.
class BitNavCounterScale extends StatelessWidget {
  const BitNavCounterScale({
    super.key,
    required this.child,
    this.alignment = Alignment.bottomCenter,
  });

  final Widget child;
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<double>(
      valueListenable: interfaceScaleNotifier,
      builder: (context, scale, _) {
        final f = scale <= 0 ? 1.0 : scale;
        if ((f - 1.0).abs() < .001) return child;
        return LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            if (!w.isFinite || w <= 0) return child;
            // The InterfaceScaleViewport lays the app out on a virtual canvas
            // (physical / f) and shrinks it back down. BitChord draws its
            // chrome at true device scale, so the nav lays out on a design
            // box the size of the physical screen and FittedBox scales it
            // back up by exactly the canvas factor: every metric renders 1:1
            // on screen, the way the Kotlin bar's do.
            final designWidth = w * f;
            final mq = MediaQuery.of(context);
            // The viewport pre-divides the system insets for the virtual
            // canvas; inside the design box they must be physical again so
            // the bar's foot measures BitChord's floatingBarInsets.
            final corrected = mq.copyWith(
              size: Size(designWidth, mq.size.height * f),
              padding: mq.padding * f,
              viewPadding: mq.viewPadding * f,
              viewInsets: mq.viewInsets * f,
              systemGestureInsets: mq.systemGestureInsets * f,
            );
            // FittedBox only ever scales DOWN under loose constraints — give
            // it the slot's tight width so the design box blows up to exactly
            // the physical screen.
            return SizedBox(
              width: w,
              child: FittedBox(
                fit: BoxFit.fitWidth,
                alignment: alignment,
                child: SizedBox(
                  width: designWidth,
                  child: MediaQuery(data: corrected, child: child),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
