part of 'settings.dart';

// ---------------------------------------------------------------------------
// Harbor settings shell, ported from views/settings/groups.ts +
// settings-sidebar.tsx + section-cards.tsx:
// - settings are organized into top groups, each with labeled sections
// - tablet/TV: Harbor-style sidebar (groups + section rows) with the active
//   section panel on the right
// - phone: section cards per group, opening into one scrollable panel
// ---------------------------------------------------------------------------

class HarborSettingsSection {
  const HarborSettingsSection({
    required this.id,
    required this.title,
    required this.sub,
    required this.icon,
    required this.builder,
  });
  final String id;
  final String title;
  final String sub;
  final String icon;
  final WidgetBuilder builder;
}

class HarborSettingsGroup {
  const HarborSettingsGroup({
    required this.section,
    required this.label,
    required this.sub,
    required this.icon,
    required this.sections,
  });
  final String section;
  final String label;
  final String sub;
  final String icon;
  final List<HarborSettingsSection> sections;
}

// Harbor's exact settings division, ported from views/settings/groups.ts
// and nav.tsx: the same top groups, in the same order, with this app's
// panels mapped into them. Sections without content on this build
// (relay, mpv tuning, shaders, controllers, webhooks, help) are omitted.
final List<HarborSettingsGroup> harborSettingsGroups = [
  HarborSettingsGroup(
    section: 'SETUP',
    label: 'Get started',
    sub: 'The handful of settings most people set once.',
    icon: HarborIcons.rocket_launch_rounded,
    sections: [
      HarborSettingsSection(
        id: 'basics',
        title: 'Get started',
        sub: 'Glass effects, interface scale and the tablet/TV layout.',
        icon: HarborIcons.rocket_launch_rounded,
        builder: _HarborBasicsPanel.builder,
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'SETUP',
    label: 'Account & sync',
    sub: 'Your sign-in, and the services that track what you watch.',
    icon: HarborIcons.person_rounded,
    sections: [
      HarborSettingsSection(
        id: 'stremioAccount',
        title: 'Account',
        sub: 'Sign in to sync the library, watch state and add-ons.',
        icon: HarborIcons.person_rounded,
        builder: (_) => const StremioAccountSection(),
      ),
      HarborSettingsSection(
        id: 'trakt',
        title: 'Trackers',
        sub: 'Keep your watch history and progress in sync.',
        icon: HarborIcons.timeline_rounded,
        builder: (_) => const TraktSyncSection(),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'WATCHING',
    label: 'Playback',
    sub: 'How video plays, how it looks, and what happens between episodes.',
    icon: HarborIcons.play_circle_rounded,
    sections: [
      HarborSettingsSection(
        id: 'player',
        title: 'Player & quality',
        sub: 'What Play does — instant or pick a source, resume prompt, auto-skips and the next-episode card.',
        icon: HarborIcons.play_circle_rounded,
        builder: (_) => const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PlayFlowSettings(),
            SizedBox(height: 18),
            SkipIntroSettings(),
          ],
        ),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'LANGUAGE',
    label: 'Languages & subtitles',
    sub: 'What language the app speaks, and how subtitles behave.',
    icon: HarborIcons.closed_caption_rounded,
    sections: [
      HarborSettingsSection(
        id: 'subtitles',
        title: 'Subtitles',
        sub: 'The order subtitles are searched and selected in.',
        icon: HarborIcons.closed_caption_rounded,
        builder: (_) => const SubtitleLanguageSettings(),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'CONTENT',
    label: 'Sources & library',
    sub: 'Where streams come from, how they are filtered, and the metadata behind them.',
    icon: HarborIcons.hub_rounded,
    sections: [
      HarborSettingsSection(
        id: 'streaming',
        title: 'Streaming sources',
        sub: 'Browse and manage connected Emby servers.',
        icon: HarborIcons.hub_rounded,
        builder: (_) => const _HarborSourcesPanel(embyOnly: true),
      ),
      HarborSettingsSection(
        id: 'streamFilters',
        title: 'Stream filters',
        sub: 'How strict the addon stream filter is, and how the source picker looks.',
        icon: HarborIcons.filter_alt_outlined,
        builder: (_) => const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StreamFilterLevelSettings(),
            SizedBox(height: 18),
            SourcePickerLayoutSettings(),
          ],
        ),
      ),
      HarborSettingsSection(
        id: 'library',
        title: 'Library & metadata',
        sub: 'Local videos, card presentation and metadata providers.',
        icon: HarborIcons.video_library_rounded,
        builder: (_) => const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HarborSourcesPanel(localOnly: true),
            SizedBox(height: 18),
            MediaPresentationSettings(),
            SizedBox(height: 18),
            ProviderKeysSettings(),
          ],
        ),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'PLUGINS',
    label: 'Plugins',
    sub: 'Add-ons that find streams from sources the app does not know about.',
    icon: HarborIcons.extension_rounded,
    sections: [
      HarborSettingsSection(
        id: 'plugins',
        title: 'Stremio add-ons',
        sub: 'Paste and save an add-on URL.',
        icon: HarborIcons.extension_rounded,
        builder: (_) => const _HarborSourcesPanel(addonsOnly: true),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'LOOK & FEEL',
    label: 'Appearance',
    sub: 'Theme, the player layout, and what the app shows on a card.',
    icon: HarborIcons.palette_rounded,
    sections: [
      HarborSettingsSection(
        id: 'theme',
        title: 'Theme & appearance',
        sub: 'Pick the palette for the whole app.',
        icon: HarborIcons.palette_rounded,
        builder: (_) => const ThemeSettings(),
      ),
      HarborSettingsSection(
        id: 'homeRows',
        title: 'Home rows',
        sub: 'Reorder, rename or hide the rows on the home screen.',
        icon: HarborIcons.view_day_rounded,
        builder: (_) => HomeRowsSettings(
          store: homeRowStore,
          loadEntries: loadHomeRowEntries,
          groupLabel: 'HOME ROWS',
        ),
      ),
      HarborSettingsSection(
        id: 'moviesRows',
        title: 'Movies rows',
        sub: 'Reorder, rename or hide the rows on the Movies tab.',
        icon: HarborIcons.local_movies_rounded,
        builder: (_) => HomeRowsSettings(
          store: moviesRowStore,
          loadEntries: loadMoviesRowEntries,
          groupLabel: 'MOVIES ROWS',
        ),
      ),
      HarborSettingsSection(
        id: 'seriesRows',
        title: 'Series rows',
        sub: 'Reorder, rename or hide the rows on the Series tab.',
        icon: HarborIcons.live_tv_rounded,
        builder: (_) => HomeRowsSettings(
          store: seriesRowStore,
          loadEntries: loadSeriesRowEntries,
          groupLabel: 'SERIES ROWS',
        ),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'SYSTEM',
    label: 'System',
    sub: 'Storage, cache and the settings most people never need.',
    icon: HarborIcons.tune_rounded,
    sections: [
      HarborSettingsSection(
        id: 'storage',
        title: 'Storage',
        sub: 'Space used by cached torrent data on this device.',
        icon: HarborIcons.storage_rounded,
        builder: (_) => const TorrentCacheCard(),
      ),
    ],
  ),
  HarborSettingsGroup(
    section: 'UPDATES',
    label: 'Updates & backup',
    sub: 'Install Nexthub updates from GitHub, or back up your setup.',
    icon: HarborIcons.arrow_upward_rounded,
    sections: [
      HarborSettingsSection(
        id: 'appUpdates',
        title: 'App updates',
        sub: 'Check GitHub releases and install a newer Nexthub version.',
        icon: HarborIcons.arrow_upward_rounded,
        builder: (_) => const AppUpdatesSettings(),
      ),
      HarborSettingsSection(
        id: 'updates',
        title: 'Backup & restore',
        sub: 'Export your settings and library to a file, or restore one.',
        icon: HarborIcons.backup_rounded,
        builder: (_) => const _HarborBackupPanel(),
      ),
    ],
  ),
];

/// The full settings experience: Harbor sidebar + active panel on tablet/TV,
/// Harbor section cards per group on phones.
/// Harbor appearance panel: theme presets as cards with name, blurb and a
/// three-dot swatch; the active theme is marked with a check.
class ThemeSettings extends StatelessWidget {
  const ThemeSettings();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppPalette>(
      valueListenable: appPaletteNotifier,
      builder: (context, active, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          settingsGroupLabel('THEME'),
          const SizedBox(height: 8),
          settingsSurface(
            child: Column(
              children: [
                for (final palette in AppPalette.presets) ...[
                  if (palette != AppPalette.presets.first)
                    const Divider(height: 16, color: Colors.white12),
                  _ThemeCard(
                    palette: palette,
                    selected: active.id == palette.id,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeCard extends StatelessWidget {
  const _ThemeCard({required this.palette, required this.selected});

  final AppPalette palette;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          HapticFeedback.selectionClick();
          await setAppPalette(palette);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              // Mini preview: canvas with a raised pill and the accent bar,
              // like Harbor's theme preview thumbnails.
              Container(
                width: 64,
                height: 44,
                decoration: BoxDecoration(
                  color: palette.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: palette.edge),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: palette.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: palette.inkMuted,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: palette.raised,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: palette.edge),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          palette.name,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(width: 8),
                        for (final color in palette.swatch) ...[
                          const SizedBox(width: 3),
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: .25),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      palette.blurb,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: .50),
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                HarborIcon(
                  HarborIcons.check_circle_rounded,
                  color: palette.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class HarborSettingsPage extends StatefulWidget {
  const HarborSettingsPage({super.key, this.initialSection});
  final String? initialSection;

  @override
  State<HarborSettingsPage> createState() => _HarborSettingsPageState();
}

class _HarborSettingsPageState extends State<HarborSettingsPage> {
  HarborSettingsSection? _selected;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSection;
    if (initial != null) {
      for (final group in harborSettingsGroups) {
        for (final section in group.sections) {
          if (section.id == initial) {
            _selected = section;
            break;
          }
        }
        if (_selected != null) break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = isTvLayoutActive(context);
    if (_selected != null && !wide) {
      // Navigating back from a phone section panel restores the cards.
      _selected = null;
    }
    if (wide) {
      if (_selected == null)
        _selected = harborSettingsGroups.first.sections.first;
      final sidebar = _buildSidebar(context);
      final section = _selected!;
      return Scaffold(
        backgroundColor: backgroundColor,
        appBar: AppBar(
          title: const Text('Settings'),
          backgroundColor: backgroundColor,
          surfaceTintColor: Colors.transparent,
        ),
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 316, child: sidebar),
            Container(width: 1, color: Colors.white.withValues(alpha: .07)),
            Expanded(child: _buildSectionPanel(context, section)),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text('Settings'),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView.builder(
        padding: tabletTvOrOptimizedContentPadding(
          context,
          EdgeInsets.fromLTRB(18, 9, 18, isTvLayoutActive(context) ? 200 : 128),
        ),
        itemCount: harborSettingsGroups.length,
        itemBuilder: (context, index) {
          final group = harborSettingsGroups[index];
          return Padding(
            padding: EdgeInsets.only(
              bottom: index == harborSettingsGroups.length - 1 ? 0 : 14,
            ),
            child: _HarborGroupCard(
              group: group,
              onTap: () {
                Navigator.of(context).push(
                  createSmoothRoute(_HarborSettingsGroupPage(group: group)),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildSidebar(BuildContext context) {
    final children = <Widget>[];
    for (final group in harborSettingsGroups) {
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                group.section,
                style: TextStyle(
                  color: cyanColor.withValues(alpha: .85),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 2.2,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                group.label,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                group.sub,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.35,
                  color: Colors.white.withValues(alpha: .45),
                ),
              ),
            ],
          ),
        ),
      );
      for (final section in group.sections) {
        final active = _selected?.id == section.id;
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
            child: BouncyButton(
              onTap: () => setState(() => _selected = section),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? cyanColor.withValues(alpha: .13)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: active
                        ? cyanColor.withValues(alpha: .35)
                        : Colors.transparent,
                  ),
                ),
                child: Row(
                  children: [
                    HarborIcon(
                      section.icon,
                      size: 18,
                      color: active
                          ? cyanColor
                          : Colors.white.withValues(alpha: .6),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        section.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: active
                              ? FontWeight.w800
                              : FontWeight.w600,
                          color: active
                              ? Colors.white
                              : Colors.white.withValues(alpha: .78),
                        ),
                      ),
                    ),
                    if (active)
                      HarborIcon(
                        HarborIcons.chevron_right_rounded,
                        size: 16,
                        color: cyanColor,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
    }
    return SingleChildScrollView(
      padding: tabletTvOrOptimizedContentPadding(
        context,
        EdgeInsets.fromLTRB(8, 4, 8, isTvLayoutActive(context) ? 200 : 40),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildSectionPanel(
    BuildContext context,
    HarborSettingsSection section,
  ) {
    return ListView(
      padding: tabletTvOrOptimizedContentPadding(
        context,
        EdgeInsets.fromLTRB(26, 20, 26, isTvLayoutActive(context) ? 200 : 140),
        wideBottom: 18,
      ),
      children: [
        Row(
          children: [
            Container(
              height: 42,
              width: 42,
              decoration: BoxDecoration(
                color: cyanColor.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(13),
              ),
              child: HarborIcon(section.icon, color: cyanColor, size: 21),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    section.sub,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: .5),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Builder(builder: section.builder),
      ],
    );
  }
}

/// Phone: Harbor section card for one top group (section-cards.tsx style).
class _HarborGroupCard extends StatelessWidget {
  const _HarborGroupCard({required this.group, required this.onTap});

  final HarborSettingsGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => BouncyButton(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .045),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
      ),
      child: Row(
        children: [
          Container(
            height: 46,
            width: 46,
            decoration: BoxDecoration(
              color: cyanColor.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: HarborIcon(group.icon, color: cyanColor),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.section,
                  style: TextStyle(
                    color: cyanColor.withValues(alpha: .85),
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  group.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  group.sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .5),
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${group.sections.length}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .35),
              fontWeight: FontWeight.w800,
              fontSize: 12,
            ),
          ),
          const HarborIcon(
            HarborIcons.chevron_right_rounded,
            color: Colors.white54,
          ),
        ],
      ),
    ),
  );
}

/// Phone: one group's sections stacked into a single scrollable panel.
class _HarborSettingsGroupPage extends StatelessWidget {
  const _HarborSettingsGroupPage({required this.group});

  final HarborSettingsGroup group;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: Text(group.label),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 9, 18, 128),
        children: [
          for (var i = 0; i < group.sections.length; i++) ...[
            HarborSettingsSectionBlock(section: group.sections[i]),
            if (i != group.sections.length - 1) const SizedBox(height: 22),
          ],
        ],
      ),
    );
  }
}

/// A section header + its panel content (shared by phone group pages).
class HarborSettingsSectionBlock extends StatelessWidget {
  const HarborSettingsSectionBlock({super.key, required this.section});

  final HarborSettingsSection section;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          HarborIcon(section.icon, size: 16, color: cyanColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              section.title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .6),
                letterSpacing: 1.5,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 3),
      Text(
        section.sub,
        style: TextStyle(
          color: Colors.white.withValues(alpha: .45),
          fontSize: 11,
          height: 1.35,
        ),
      ),
      const SizedBox(height: 10),
      Builder(builder: section.builder),
    ],
  );
}

/// Sources & library rows (Emby / add-ons / local library) as their own
/// Harbor section panels.
class _HarborSourcesPanel extends StatelessWidget {
  const _HarborSourcesPanel({
    this.embyOnly = false,
    this.addonsOnly = false,
    this.localOnly = false,
  });

  final bool embyOnly;
  final bool addonsOnly;
  final bool localOnly;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (embyOnly)
        _HarborSourceTile(
          icon: HarborIcons.dns_rounded,
          color: pinkColor,
          title: 'Emby servers',
          subtitle: 'Browse and manage connected servers',
          page: const LocalServerPage(),
          logo: ('emby.png', 'service-logos'),
        ),
      if (addonsOnly)
        _HarborSourceTile(
          icon: HarborIcons.extension_rounded,
          color: violetColor,
          title: 'Stremio add-ons',
          subtitle: 'Paste and save an add-on URL',
          page: const StremioAddonsPage(),
          logo: ('stremio.png', 'service-logos'),
        ),
      if (localOnly)
        _HarborSourceTile(
          icon: HarborIcons.folder_special_rounded,
          color: cyanColor,
          title: 'Local library',
          subtitle: 'Videos found on this device',
          page: const LocalLibraryPage(),
        ),
      const SizedBox(height: 18),
      Text(
        'Your device library works independently. Emby and add-on links are '
        'saved here for their source connections.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .5),
          height: 1.45,
          fontSize: 12,
        ),
      ),
    ],
  );
}

class _HarborSourceTile extends StatelessWidget {
  const _HarborSourceTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.page,
    this.logo,
  });

  final String icon;
  final Color color;
  final String title;
  final String subtitle;
  final Widget page;

  /// Harbor's own brand logo for the source; replaces the tinted glyph.
  final (String name, String folder)? logo;

  @override
  Widget build(BuildContext context) => BouncyButton(
    onTap: () => Navigator.of(context).push(createSmoothRoute(page)),
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .045),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .08)),
      ),
      child: Row(
        children: [
          Container(
            height: 44,
            width: 44,
            decoration: BoxDecoration(
              color: color.withValues(alpha: .13),
              borderRadius: BorderRadius.circular(14),
            ),
            child: logo == null
                ? Center(child: HarborIcon(icon, color: color))
                : Padding(
                    padding: const EdgeInsets.all(10),
                    child: HarborLogo(logo!.$1, folder: logo!.$2),
                  ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .55),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const HarborIcon(
            HarborIcons.chevron_right_rounded,
            color: Colors.white54,
          ),
        ],
      ),
    ),
  );
}

/// Appearance & performance panel (the old basics screen, Harbor section).
class _HarborBasicsPanel extends StatelessWidget {
  const _HarborBasicsPanel();

  static Widget builder(BuildContext context) => const _HarborBasicsPanel();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: ValueListenableBuilder<bool>(
          valueListenable: lightweightUiEffectsNotifier,
          builder: (context, lightweight, _) => Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<bool>(
                      value: false,
                      icon: HarborIcon(HarborIcons.blur_on_rounded),
                      label: Text('Glass blur'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: HarborIcon(HarborIcons.speed_rounded),
                      label: Text('Lightweight'),
                    ),
                  ],
                  selected: {lightweight},
                  onSelectionChanged: (selection) =>
                      unawaited(saveEffectsPreference(selection.first)),
                ),
                const SizedBox(height: 10),
                Text(
                  lightweight
                      ? 'Keeps a soft glass blur and translucent surfaces without the heavier refraction effects.'
                      : 'Uses the original blur, glass and refraction effects.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .55),
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: interfaceScaleNotifier,
          builder: (context, scale, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HarborIcon(HarborIcons.zoom_in_rounded, color: cyanColor),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Interface scale',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  Text(
                    '${(scale * 100).round()}%',
                    style: TextStyle(
                      color: cyanColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if ((scale - defaultInterfaceScale()).abs() > .001)
                    TextButton(
                      onPressed: () {
                        final fallback = defaultInterfaceScale();
                        interfaceScaleNotifier.value = fallback;
                        unawaited(saveInterfaceScalePreference(fallback));
                      },
                      child: const Text('Reset'),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                'Make pages, menus and popups bigger or smaller.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .55),
                  fontSize: 11,
                ),
              ),
              RemoteFocusSlider(
                builder: (focusNode) => Slider(
                  focusNode: focusNode,
                  min: .65,
                  max: 1.6,
                  divisions: 19,
                  value: scale.clamp(.65, 1.6),
                  activeColor: cyanColor,
                  label: '${(scale * 100).round()}%',
                  onChanged: (value) => interfaceScaleNotifier.value = value,
                  onChangeEnd: saveInterfaceScalePreference,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: ValueListenableBuilder<BitNavBarMaterial>(
          valueListenable: bitNavBarMaterialNotifier,
          builder: (context, material, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  HarborIcon(HarborIcons.layers_rounded, color: cyanColor),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Navigation bar glass',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                _bitMaterialBlurbs[material]!,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .55),
                  fontSize: 11,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<BitNavBarMaterial>(
                segments: const [
                  ButtonSegment(
                    value: BitNavBarMaterial.liquidGlass,
                    label: Text('Liquid'),
                    icon: HarborIcon(HarborIcons.blur_on_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: BitNavBarMaterial.lightweight,
                    label: Text('Light'),
                    icon: HarborIcon(HarborIcons.blur_linear_rounded, size: 16),
                  ),
                  ButtonSegment(
                    value: BitNavBarMaterial.solid,
                    label: Text('Solid'),
                    icon: HarborIcon(HarborIcons.square_rounded, size: 16),
                  ),
                ],
                selected: {material},
                showSelectedIcon: false,
                onSelectionChanged: (selection) =>
                    unawaited(saveBitNavBarMaterial(selection.first)),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 10),
      if (!kTvOnly)
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: ValueListenableBuilder<bool>(
            valueListenable: tabletTvDetailsLayoutNotifier,
            builder: (context, enabled, _) => SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              secondary: HarborIcon(
                HarborIcons.tablet_mac_rounded,
                color: cyanColor,
              ),
              title: const Text('Tablet / TV layout'),
              subtitle: const Text(
                'Show movie, series and episode details in a landscape layout on large screens.',
              ),
              value: enabled,
              activeTrackColor: cyanColor,
              onChanged: saveTabletTvLayoutPreference,
            ),
          ),
        ),
    ],
  );
}

class _PlayFlowSettings extends StatelessWidget {
  const _PlayFlowSettings();

  @override
  Widget build(BuildContext context) {
    Widget rowHeader(String title, String sub) => Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 3),
          Text(
            sub,
            style: const TextStyle(color: Colors.white54, fontSize: 11),
          ),
        ],
      ),
    );

    Widget toggleRow(
      String groupLabel,
      ValueListenable<bool> listenable,
      String title,
      String sub,
      ValueChanged<bool> onChanged,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            groupLabel,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.6,
              color: Colors.white.withValues(alpha: .38),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: ValueListenableBuilder<bool>(
            valueListenable: listenable,
            builder: (context, enabled, _) => SwitchListTile.adaptive(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(title),
              subtitle: Text(sub),
              value: enabled,
              activeTrackColor: cyanColor,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        rowHeader(
          'When you press Play',
          'Instant starts the best-ranked stream straight away. Pick a source opens the stream list every time, so you choose the release, quality and provider yourself.',
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: ValueListenableBuilder<String>(
            valueListenable: HarborPlayFlowSettings.instance.pressPlay,
            builder: (context, mode, _) => SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: cyanColor.withValues(alpha: .25),
                backgroundColor: Colors.white.withValues(alpha: .04),
                side: BorderSide.none,
              ),
              segments: const [
                ButtonSegment(value: true, label: Text('Instant')),
                ButtonSegment(value: false, label: Text('Pick a source')),
              ],
              selected: {mode == 'instant'},
              onSelectionChanged: (selection) => unawaited(
                HarborPlayFlowSettings.instance.setPressPlay(
                  selection.first ? 'instant' : 'pick_a_source',
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: ValueListenableBuilder<String>(
            valueListenable: HarborPlayFlowSettings.instance.pressPlay,
            builder: (context, mode, _) => Text(
              mode == 'pick_a_source'
                  ? 'Play opens the stream list so you pick the release yourself.'
                  : 'Play starts the best-ranked stream straight away.',
              style: const TextStyle(color: Colors.white38, fontSize: 11),
            ),
          ),
        ),
        const SizedBox(height: 14),
        rowHeader(
          'Where Play looks first',
          'Choose whether Play asks you, prefers this device, prefers online sources, or goes straight to one of your home servers.',
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<String>(
          valueListenable: HarborPlayFlowSettings.instance.wherePlayLooksFirst,
          builder: (context, first, _) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in HarborPlayFlowSettings.whereOptions)
                ChoiceChip(
                  label: Text(option.$2),
                  selected: first == option.$1,
                  onSelected: (_) => unawaited(
                    HarborPlayFlowSettings.instance.setWherePlayLooksFirst(
                      option.$1,
                    ),
                  ),
                  selectedColor: cyanColor.withValues(alpha: .25),
                  labelStyle: TextStyle(
                    color: first == option.$1 ? Colors.white : Colors.white70,
                    fontWeight: first == option.$1
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                  side: BorderSide(
                    color: first == option.$1
                        ? cyanColor.withValues(alpha: .5)
                        : Colors.white.withValues(alpha: .14),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        toggleRow(
          'RESUME',
          HarborPlayFlowSettings.instance.resumeWhereLeftOff,
          'Resume where you left off',
          'Pick up partly-watched episodes and movies at your saved spot. Anything watched past 80% always restarts. Turn this off to always start from the beginning.',
          (value) => unawaited(
            HarborPlayFlowSettings.instance.setResumeWhereLeftOff(value),
          ),
        ),
        const SizedBox(height: 10),
        toggleRow(
          'RESUME',
          HarborPlayFlowSettings.instance.askResumeStartOver,
          'Ask to resume or start over',
          'When you hit Play on something you\u2019ve partly watched, show a prompt to resume from where you left off or start over. Also covers items synced from Stremio or Trakt.',
          (value) => unawaited(
            HarborPlayFlowSettings.instance.setAskResumeStartOver(value),
          ),
        ),
        const SizedBox(height: 10),
        toggleRow(
          'MINI PLAYER',
          miniPlayerEnabledNotifier,
          'Background mini player',
          'Keep playback running in the mini player (dynamic island) when you leave the player, and reopen it from there. Turn off to stop playback completely when you close the player.',
          (value) => unawaited(saveMiniPlayerPreference(value)),
        ),
      ],
    );
  }
}

Future<void> saveEffectsPreference(bool lightweight) async {
  lightweightUiEffectsNotifier.value = lightweight;
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool('lightweight_ui_effects', lightweight);
}

Future<void> saveTabletTvLayoutPreference(bool enabled) async {
  tabletTvDetailsLayoutNotifier.value = enabled;
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool('tablet_tv_details_layout', enabled);
}

const Map<BitNavBarMaterial, String> _bitMaterialBlurbs = {
  BitNavBarMaterial.liquidGlass:
      'The full liquid glass — the bar samples the artwork behind it.',
  BitNavBarMaterial.lightweight:
      'The toned-down liquid glass — the same motion, no backdrop sampling.',
  BitNavBarMaterial.solid:
      'Reduce dynamic blur — solid surfaces, instant settles.',
};

Future<void> saveInterfaceScalePreference(double scale) async {
  interfaceScaleNotifier.value = scale.clamp(.65, 1.6).toDouble();
  final preferences = await SharedPreferences.getInstance();
  await preferences.setDouble('interface_scale', interfaceScaleNotifier.value);
}

// Harbor poster-card presets, ported from display/poster-options.tsx:
// sizes snap to the nearest named preset instead of a raw slider, and the
// corner radius offers the same five stops.
class _PosterCardSizePreset {
  const _PosterCardSizePreset(this.label, this.scale);
  final String label;
  final double scale;
}

const _posterCardSizePresets = <_PosterCardSizePreset>[
  _PosterCardSizePreset('Compact', .8),
  _PosterCardSizePreset('Dense', .9),
  _PosterCardSizePreset('Standard', 1),
  _PosterCardSizePreset('Balanced', 1.15),
  _PosterCardSizePreset('Comfort', 1.3),
  _PosterCardSizePreset('Large', 1.5),
];

class _PosterCardRadiusPreset {
  const _PosterCardRadiusPreset(this.label, this.radius);
  final String label;
  final double radius;
}

const _posterCardRadiusPresets = <_PosterCardRadiusPreset>[
  _PosterCardRadiusPreset('Sharp', 0),
  _PosterCardRadiusPreset('Subtle', 6),
  _PosterCardRadiusPreset('Classic', 12),
  _PosterCardRadiusPreset('Rounded', 18),
  _PosterCardRadiusPreset('Pill', 28),
];

double _nearestPosterCardSize(double scale) => _posterCardSizePresets
    .reduce(
      (best, preset) =>
          (preset.scale - scale).abs() < (best.scale - scale).abs()
          ? preset
          : best,
    )
    .scale;

double _nearestPosterCardRadius(double radius) => _posterCardRadiusPresets
    .reduce(
      (best, preset) =>
          (preset.radius - radius).abs() < (best.radius - radius).abs()
          ? preset
          : best,
    )
    .radius;

// ---------------------------------------------------------------------------
// Harbor home-row customization (HomeRowsMenu): reorder, rename, hide.
// ---------------------------------------------------------------------------

class HomeRowsSettings extends StatelessWidget {
  const HomeRowsSettings({
    required this.store,
    required this.loadEntries,
    required this.groupLabel,
  });

  final RowCustomStore store;
  final Future<List<(String, String)>> Function() loadEntries;
  final String groupLabel;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<HomeRowCustomization>(
      valueListenable: store.notifier,
      builder: (context, custom, _) => FutureBuilder<List<(String, String)>>(
        future: loadEntries(),
        builder: (context, snapshot) {
          final entries = snapshot.data ?? homeRowDefaultEntries;
          final keys = [for (final entry in entries) entry.$1];
          final titles = {for (final entry in entries) entry.$1: entry.$2};
          final order = rowsEffectiveOrder(keys, custom);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              settingsGroupLabel(groupLabel),
              const SizedBox(height: 8),
              settingsSurface(
                child: Column(
                  children: [
                    for (final (index, key) in order.indexed) ...[
                      if (index > 0)
                        const Divider(height: 12, color: Colors.white12),
                      _HomeRowSettingsTile(
                        key: ValueKey('home-row-$key'),
                        entryKey: key,
                        title: custom.renamed[key] ?? titles[key] ?? key,
                        visible: !custom.hidden.contains(key),
                        first: index == 0,
                        last: index == order.length - 1,
                        store: store,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => store.save(const HomeRowCustomization()),
                  icon: const HarborIcon(
                    HarborIcons.restart_alt_rounded,
                    size: 18,
                  ),
                  label: const Text('Reset rows'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HomeRowSettingsTile extends StatelessWidget {
  const _HomeRowSettingsTile({
    super.key,
    required this.entryKey,
    required this.title,
    required this.visible,
    required this.first,
    required this.last,
    required this.store,
  });

  final RowCustomStore store;
  final String entryKey;
  final String title;
  final bool visible;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: BouncyButton(
            scaleFactor: .985,
            pressDuration: const Duration(milliseconds: 170),
            pressCurve: Curves.easeOutCubic,
            onTap: () async {
              final label = await showDialog<String>(
                context: context,
                builder: (dialogContext) {
                  final controller = TextEditingController(text: title);
                  return AlertDialog(
                    backgroundColor: surfaceColor,
                    title: const Text('Rename row'),
                    content: BpTypedField(
                      controller: controller,
                      decoration: const InputDecoration(hintText: 'Title'),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogContext, title),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () =>
                            Navigator.pop(dialogContext, controller.text),
                        child: const Text('Save'),
                      ),
                    ],
                  );
                },
              );
              if (label == null || label == title) return;
              await store.rename(entryKey, label);
            },
            child: Row(
              children: [
                HarborIcon(
                  visible
                      ? HarborIcons.visibility_rounded
                      : HarborIcons.visibility_off_rounded,
                  size: 16,
                  color: cyanColor,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: visible
                          ? Colors.white
                          : Colors.white.withValues(alpha: .45),
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Move up',
          icon: const HarborIcon(HarborIcons.arrow_upward_rounded, size: 18),
          onPressed: first ? null : () => store.move(entryKey, -1),
        ),
        IconButton(
          tooltip: 'Move down',
          icon: const HarborIcon(HarborIcons.arrow_downward_rounded, size: 18),
          onPressed: last ? null : () => store.move(entryKey, 1),
        ),
        IconButton(
          tooltip: visible ? 'Hide row' : 'Show row',
          icon: HarborIcon(
            visible
                ? HarborIcons.visibility_rounded
                : HarborIcons.visibility_off_rounded,
            size: 18,
          ),
          onPressed: () => store.toggle(entryKey),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Harbor Provider keys (views/settings/library-panel/provider-keys.tsx):
// one row per key with a save flash and the same help copy.
// ---------------------------------------------------------------------------

class ProviderKeysSettings extends StatefulWidget {
  const ProviderKeysSettings({super.key});

  @override
  State<ProviderKeysSettings> createState() => ProviderKeysSettingsState();
}

class ProviderKeysSettingsState extends State<ProviderKeysSettings> {
  late final TextEditingController _tmdb = TextEditingController(
    text: tmdbApiKeyOverrideNotifier.value,
  );
  late final TextEditingController _omdb = TextEditingController(
    text: omdbApiKeyNotifier.value,
  );
  late final TextEditingController _mdblist = TextEditingController(
    text: mdblistApiKeyNotifier.value,
  );
  late final TextEditingController _tvdb = TextEditingController(
    text: tvdbApiKeyNotifier.value,
  );
  late final TextEditingController _fanart = TextEditingController(
    text: fanartApiKeyNotifier.value,
  );
  late final TextEditingController _rpdb = TextEditingController(
    text: rpdbApiKeyNotifier.value,
  );
  String? _saved;

  @override
  void dispose() {
    _tmdb.dispose();
    _omdb.dispose();
    _mdblist.dispose();
    _tvdb.dispose();
    _fanart.dispose();
    _rpdb.dispose();
    super.dispose();
  }

  Future<void> _save(String id) async {
    switch (id) {
      case 'tmdb':
        await updateTmdbApiKeyOverride(_tmdb.text);
      case 'omdb':
        await updateOmdbApiKey(_omdb.text);
      case 'mdblist':
        await updateMdblistApiKey(_mdblist.text);
      case 'tvdb':
        await updateTvdbApiKey(_tvdb.text);
      case 'fanart':
        await updateFanartApiKey(_fanart.text);
      case 'rpdb':
        await updateRpdbApiKey(_rpdb.text);
    }
    if (!mounted) return;
    setState(() => _saved = id);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted && _saved == id) setState(() => _saved = null);
  }

  Widget _field({
    required String id,
    required String name,
    required String desc,
    required String label,
    required Widget help,
    required TextEditingController controller,
  }) {
    final saved = _saved == id;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: .09)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              if (saved)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Saved',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            desc,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: .6),
            ),
          ),
          const SizedBox(height: 12),
          BpTypedField(
            controller: controller,
            style: const TextStyle(fontSize: 13, color: Colors.white),
            decoration: InputDecoration(
              isDense: true,
              labelText: label,
              labelStyle: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: .5),
              ),
              filled: true,
              fillColor: Colors.white.withValues(alpha: .06),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: .12),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: .12),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                  color: Colors.white.withValues(alpha: .35),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          help,
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: BouncyButton(
              scaleFactor: .97,
              onTap: () => unawaited(_save(id)),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Save',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        settingsGroupLabel('PROVIDER KEYS'),
        const SizedBox(height: 8),
        settingsSurface(
          child: Column(
            children: [
              _field(
                id: 'tmdb',
                name: 'TMDB',
                desc: 'Optional. Blank uses Cinemeta; a key adds TMDB discovery and richer metadata.',
                label: 'TMDB · v3 API key',
                controller: _tmdb,
                help: HelpLine([
                  const TextSpan(
                    text:
                        'Optional. Without it Nexthub uses Cinemeta for the '
                        'catalog. Add a key for Popular, Trending, In Theaters, '
                        'collections and per-service rails. Free at ',
                  ),
                  extLinkSpan(
                    'themoviedb.org/settings/api',
                    'https://www.themoviedb.org/settings/api',
                  ),
                  const TextSpan(
                    text: '. Use the v3 key, not the read access token.',
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              _field(
                id: 'omdb',
                name: 'OMDb',
                desc: 'Real IMDb and Rotten Tomatoes scores.',
                label: 'OMDb · Rotten Tomatoes scores',
                controller: _omdb,
                help: HelpLine([
                  const TextSpan(text: 'Free at '),
                  extLinkSpan(
                    'omdbapi.com/apikey.aspx',
                    'https://www.omdbapi.com/apikey.aspx',
                  ),
                  const TextSpan(
                    text:
                        '. They email an activation link the first time. '
                        'Click it, then come back and save.',
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              _field(
                id: 'tvdb',
                name: 'TheTVDB',
                desc: 'Optional series and episode metadata key.',
                label: 'TheTVDB · episode metadata',
                controller: _tvdb,
                help: HelpLine([
                  const TextSpan(text: 'Get an API key at '),
                  extLinkSpan(
                    'thetvdb.com/api-information',
                    'https://thetvdb.com/api-information',
                  ),
                  const TextSpan(text: '.'),
                ]),
              ),
              const SizedBox(height: 14),
              _field(
                id: 'mdblist',
                name: 'MDBList',
                desc: 'Letterboxd, Trakt, Metacritic and audience scores.',
                label: 'MDBList · Letterboxd and Trakt scores',
                controller: _mdblist,
                help: HelpLine([
                  const TextSpan(text: 'Free key at '),
                  extLinkSpan(
                    'mdblist.com',
                    'https://mdblist.com/preferences/',
                  ),
                  const TextSpan(
                    text:
                        '. The free tier is \$0 for personal use. Just pick '
                        'the first option, no payment needed.',
                  ),
                ]),
              ),
              const SizedBox(height: 14),
              _field(
                id: 'fanart',
                name: 'Fanart.tv',
                desc: 'Optional movie and series artwork key.',
                label: 'Fanart.tv · artwork',
                controller: _fanart,
                help: HelpLine([
                  const TextSpan(text: 'Get a personal key at '),
                  extLinkSpan(
                    'fanart.tv/get-an-api-key',
                    'https://fanart.tv/get-an-api-key/',
                  ),
                  const TextSpan(text: '.'),
                ]),
              ),
              const SizedBox(height: 14),
              _field(
                id: 'rpdb',
                name: 'RPDB',
                desc: 'Optional rating-poster key.',
                label: 'RPDB · rating posters',
                controller: _rpdb,
                help: HelpLine([
                  const TextSpan(text: 'Get a key at '),
                  extLinkSpan(
                    'ratingposterdb.com',
                    'https://ratingposterdb.com',
                  ),
                  const TextSpan(text: '.'),
                ]),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Keys are saved locally on this device. Leave an optional provider '
          'empty when you do not use it.',
          style: TextStyle(
            fontSize: 11,
            color: Colors.white.withValues(alpha: .4),
          ),
        ),
      ],
    );
  }
}
