/// The held-menu visual system: the fill, rim and frost recipe the
/// long-press menu defines, importable by every surface that wants to
/// frost like it (the lightweight nav, floating surfaces).
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_palette.dart';

/// surfaceColor at .92 — the menu slab and plates.
Color get heldMenuFill => surfaceColor.withValues(alpha: .92);

/// --color-edge hairlines: rims, separators' neighbors.
Color get heldMenuRim => appPaletteNotifier.value.edge;

/// The held-menu frost recipe wrapped for any rounded rect: sigma 24 blur
/// over the backdrop, the surfaceColor fill at the menu's translucency, the
/// hairline rim and the big soft drop shadow. Lightweight glass surfaces
/// reuse it so they frost exactly like the long-press menu.
Widget heldMenuFrost(Widget child, BorderRadius radius) {
  return DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: radius,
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
      borderRadius: radius,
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
