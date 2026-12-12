part of 'theme.dart';

final ValueNotifier<bool> tabletTvDetailsLayoutNotifier = ValueNotifier(true);
final ValueNotifier<bool> optimizedForTvNotifier = ValueNotifier(false);
final ValueNotifier<bool> enhancedHdrToSdrNotifier = ValueNotifier(false);

/// Harbor Big Picture: the dedicated TV mode, separate from the tablet/TV
/// layout. Loaded from preferences in main and toggled in settings. Enabled
/// by default: TVs and landscape tablets boot into Big Picture.
/// The TV flavor (TV_ONLY dart-define) has no off switch — it IS the app.
const bool kTvOnly = bool.fromEnvironment('TV_ONLY');
final ValueNotifier<bool> bpModeNotifier = ValueNotifier(false);

bool tabletTvDetailsLayoutApplies(BuildContext context, bool enabled) =>
    enabled &&
    MediaQuery.orientationOf(context) == Orientation.landscape &&
    MediaQuery.sizeOf(context).width * interfaceScaleNotifier.value >= 720;

bool tabletTvLayoutIsActive(BuildContext context) =>
    tabletTvDetailsLayoutApplies(context, tabletTvDetailsLayoutNotifier.value);

SliverGridDelegate responsivePosterGridDelegate(
  BuildContext context, {
  int phoneCrossAxisCount = 4,
  double crossAxisSpacing = 8,
  double mainAxisSpacing = 14,
  double childAspectRatio = .52,
}) {
  final cardScale = mediaDisplayPreferencesNotifier.value.size;
  if (tabletTvLayoutIsActive(context)) {
    return SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 185 * cardScale,
      crossAxisSpacing: crossAxisSpacing,
      mainAxisSpacing: mainAxisSpacing,
      childAspectRatio: childAspectRatio,
    );
  }
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: (phoneCrossAxisCount / cardScale)
        .round()
        .clamp(2, 6)
        .toInt(),
    crossAxisSpacing: crossAxisSpacing,
    mainAxisSpacing: mainAxisSpacing,
    childAspectRatio: childAspectRatio,
  );
}

double tabletTvMediaScale(BuildContext context) =>
    tabletTvLayoutIsActive(context)
    ? (MediaQuery.sizeOf(context).width / 960).clamp(1.08, 1.42).toDouble()
    : 1;

double tabletTvNavigationContentInset(BuildContext context) =>
    tabletTvLayoutIsActive(context) ? 72 : 0;

/// The content-edge inset rows use: the tablet/TV layout's 42dp, 64dp in
/// Big Picture mode (viewport-proportional), 16dp on phones.
double tvRailInset(BuildContext context, bool tabletTv) =>
    tabletTv
    ? (bpModeActive(context) ? bpContentInset(context) : 42.0)
    : 16.0;

bool isOptimizedForTv(BuildContext context) =>
    optimizedForTvNotifier.value &&
    MediaQuery.orientationOf(context) == Orientation.landscape &&
    MediaQuery.sizeOf(context).width >= 720;

/// Big Picture applies under the same conditions as the TV layout: a wide
/// landscape display. The BP shell swaps in on top of it.
bool bpModeActive(BuildContext context) =>
    (kTvOnly || bpModeNotifier.value) &&
    MediaQuery.orientationOf(context) == Orientation.landscape &&
    MediaQuery.sizeOf(context).width >= 720;

bool isTvLayoutActive(BuildContext context) =>
    tabletTvLayoutIsActive(context) ||
    isOptimizedForTv(context) ||
    bpModeActive(context);

double tabletTvOrOptimizedMediaScale(BuildContext context) =>
    isTvLayoutActive(context)
    ? (MediaQuery.sizeOf(context).width / 960).clamp(1.08, 1.42).toDouble()
    : 1.0;

double tabletTvOrOptimizedNavigationContentInset(BuildContext context) =>
    isTvLayoutActive(context) ? 72 : 0;

double tabletTvOrOptimizedRailContentEdge(BuildContext context) =>
    isTvLayoutActive(context) ? 72 : 0;

double tabletTvOrOptimizedRowTrailingInset(BuildContext context) =>
    isTvLayoutActive(context) ? 72 : 16;

double tabletTvOrOptimizedRowClipInset(BuildContext context) =>
    isTvLayoutActive(context) ? 0 : 16;

EdgeInsets tabletTvOrOptimizedContentPadding(
  BuildContext context,
  EdgeInsets padding, {
  double? wideBottom,
  bool railReserve = true,
}) {
  final wide = isTvLayoutActive(context);
  return padding.copyWith(
    right: wide && railReserve
        ? padding.right < 72
              ? 72
              : padding.right
        : padding.right,
    // wideBottom never SHRINKS the page's own bottom padding — see
    // tabletTvContentPadding.
    bottom: wide && wideBottom != null
        ? (wideBottom > padding.bottom ? wideBottom : padding.bottom)
        : padding.bottom,
  );
}

/// Where the page content's visible edge must sit, measured from the
/// screen's right edge: the rail's left edge (15 gutter + 62 rail design
/// box) plus the resting gap the rows use, so every page breathes
/// identically at the rail. SCALES with the interface scale — the rail is
/// 62 / scale wide, so a fixed 84.5 const let content slide under it at
/// smaller scales.
double get tabletTvRailContentEdge => 21 + 62 / interfaceScaleNotifier.value;

/// The trailing inset a content row keeps on the tablet/Tv layout: the
/// rail's content edge, so the vertical nav can never cover a row's
/// resting content — the phone's harborBottomInset rule, on the side.
/// The phone keeps its own 16.
double tabletTvRowTrailingInset(BuildContext context) =>
    tabletTvLayoutIsActive(context) ? tabletTvRailContentEdge : 16;

/// The trailing inset for rows that already live inside a page viewport
/// reserving the rail's width ([tabletTvRailContentEdge]): nothing extra
/// on the tablet — the viewport clips every row at the rail's edge, so
/// not even a scrolling card ever passes under the nav — and the page's
/// own 16 on the phone.
double tabletTvRowClipInset(BuildContext context) =>
    tabletTvLayoutIsActive(context) ? 0 : 16;

EdgeInsets tabletTvContentPadding(
  BuildContext context,
  EdgeInsets padding, {
  double? wideBottom,
  // Pages already sitting inside the home page's rail reserve (the four
  // tablet tabs) pass false so the edge isn't added twice.
  bool railReserve = true,
}) {
  final wide = tabletTvLayoutIsActive(context);
  return padding.copyWith(
    // The rail's content edge wins over the page's own right padding — a
    // page with a small inset can't creep into the rail's zone, and a page
    // with a large one keeps its own edge.
    right: wide && railReserve
        ? padding.right < tabletTvRailContentEdge
              ? tabletTvRailContentEdge
              : padding.right
        : padding.right,
    // wideBottom never SHRINKS the page's own bottom padding — pages pad
    // ~128-142px for the floating nav; a small wideBottom used to override
    // that and push content behind the bar.
    bottom: wide && wideBottom != null
        ? (wideBottom > padding.bottom ? wideBottom : padding.bottom)
        : padding.bottom,
  );
}

/// Depth of the nested nav stack: the BP top bar hides over pushed routes
/// exactly like a Harbor BP exit.
final ValueNotifier<int> bpRouteDepthNotifier = ValueNotifier(0);

/// The BP content edge: the mockup's 64dp at 1920 wide, proportional to the
/// viewport so it reads the same at every TV resolution and interface scale.
double bpContentInset(BuildContext context) =>
    (MediaQuery.sizeOf(context).width * (64 / 1920)).clamp(44.0, 132.0);
