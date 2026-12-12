// Harbor lib/theme.ts ThemePreset → our Flutter token system.
// A palette is a set of design tokens (canvas/surface/elevated/raised/ink/
// accent…). Screens reference the token getters, never raw hexes, so the
// whole app re-skins when the palette changes — same idea as Harbor's
// --color-* CSS variables on :root.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPalette {
  const AppPalette({
    required this.id,
    required this.name,
    required this.blurb,
    required this.swatch,
    required this.canvas,
    required this.surface,
    required this.elevated,
    required this.raised,
    required this.ink,
    required this.inkMuted,
    required this.edge,
    required this.accent,
    required this.accentSoft,
    required this.accentSecondary,
    required this.accentTertiary,
    required this.danger,
    this.inkSubtle = const Color(0xFF555555),
    this.edgeSoft = const Color(0x14FFFFFF),
    this.layout,
    this.cardStyle,
    this.buttonStyle,
    this.fontPair,
    this.bokeh,
  });

  final String id;
  final String name;
  final String blurb;
  final List<Color> swatch; // 3 dots, like Harbor's theme swatch
  final Color canvas; // --color-canvas (scaffold background)
  final Color surface; // --color-surface (cards / sheets)
  final Color elevated; // --color-elevated
  final Color raised; // --color-raised (buttons / chips)
  final Color ink; // --color-ink
  final Color inkMuted; // --color-ink-muted
  final Color edge; // --color-edge (borders)
  final Color accent; // --color-accent
  final Color accentSoft; // --color-accent-soft
  final Color accentSecondary;
  final Color accentTertiary;
  final Color danger;
  final Color inkSubtle; // --color-ink-subtle
  final Color edgeSoft; // --color-edge-soft
  final String? layout;
  final String? cardStyle;
  final String? buttonStyle;
  final String? fontPair;
  final bool? bokeh;

  static const AppPalette nexthub = AppPalette(
    id: 'nexthub',
    name: 'Nexthub',
    blurb: 'Deep violet. Cyan glow.',
    swatch: [Color(0xFF080811), Color(0xFF25243A), Color(0xFF54E5FF)],
    canvas: Color(0xFF080811),
    surface: Color(0xFF141322),
    elevated: Color(0xFF343044),
    raised: Color(0xFF25243A),
    ink: Color(0xFFF5F5F5),
    inkMuted: Color(0xFF9A9A9A),
    inkSubtle: Color(0xFF555555),
    edge: Color(0x14FFFFFF),
    edgeSoft: Color(0x08FFFFFF),
    accent: Color(0xFF54E5FF),
    accentSoft: Color(0x2E54E5FF),
    accentSecondary: Color(0xFF9870FF),
    accentTertiary: Color(0xFFE66DCE),
    danger: Color(0xFFED1C24),
  );

  // Noir preset (Harbor Style): pure black canvas, gold accent.
  static const AppPalette noir = AppPalette(
    id: 'noir',
    name: 'Noir',
    blurb: 'Pure black. Clean.',
    swatch: [Color(0xFF000000), Color(0xFF070707), Color(0xFFD3B764)],
    canvas: Color(0xFF000000),
    surface: Color(0xFF070707),
    elevated: Color(0xFF0E0E0E),
    raised: Color(0xFF1A1A1A),
    ink: Color(0xFFF5F5F5),
    inkMuted: Color(0xFF9A9A9A),
    inkSubtle: Color(0xFF555555),
    edge: Color(0x8CD3B764),
    edgeSoft: Color(0x40D3B764),
    accent: Color(0xFFD3B764),
    accentSoft: Color(0x2ED3B764),
    accentSecondary: Color(0xFFD3B764),
    accentTertiary: Color(0xFFE5CF96),
    danger: Color(0xFFFF0000),
    layout: 'stremio',
    cardStyle: 'stremio',
    buttonStyle: 'minui',
    fontPair: 'general-sans',
    bokeh: false,
  );

  static const List<AppPalette> presets = [nexthub, noir];

  static AppPalette byId(String id) =>
      presets.firstWhere((p) => p.id == id, orElse: () => nexthub);
}

/// Global palette state (like Harbor's active theme id + token injection).
final ValueNotifier<AppPalette> appPaletteNotifier = ValueNotifier<AppPalette>(
  AppPalette.noir,
);

Future<void> loadAppPalette() async {
  final prefs = await SharedPreferences.getInstance();
  final id = prefs.getString('app_theme_id');
  if (id != null && id.isNotEmpty) {
    appPaletteNotifier.value = AppPalette.byId(id);
  }
}

Future<void> setAppPalette(AppPalette palette) async {
  appPaletteNotifier.value = palette;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('app_theme_id', palette.id);
}

// ---------------------------------------------------------------------------
// Token getters — the old const colors become live palette lookups so every
// existing usage in the app re-themes automatically.
// ---------------------------------------------------------------------------
Color get backgroundColor => appPaletteNotifier.value.canvas;
Color get cyanColor => appPaletteNotifier.value.accent;
Color get violetColor => appPaletteNotifier.value.accentSecondary;
Color get pinkColor => appPaletteNotifier.value.accentTertiary;

/// --color-surface: cards, sheets, snackbars.
Color get surfaceColor => appPaletteNotifier.value.surface;

/// --color-elevated: popovers, dropdowns.
Color get elevatedColor => appPaletteNotifier.value.elevated;

/// --color-raised: buttons, chips, inputs.
Color get raisedColor => appPaletteNotifier.value.raised;
