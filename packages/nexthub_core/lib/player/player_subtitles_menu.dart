part of 'player.dart';

// Subtitle menus: the Harbor-style language rail, add-on search pane and
// the appearance editor.
extension PlayerStateSubtitleMenus on PlayerPageState {
  /// Harbor-style subtitle menu. Left language rail (wide) / top chips (narrow),
  /// filter tabs, ranked variant rows, and footer - matching Harbor's layout.
  Future<void> _showSubtitleOptions({bool openAppearance = false}) async {
    var styleMode = openAppearance;
    var appearanceSection = 'font';
    var activeLang = '__all__';
    var sourceFilter = 'all';
    var searchOpen = false;

    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final playback = _playback.value;
          final addonState = _addonSubtitleState.value;
          final size = MediaQuery.sizeOf(context);
          final isWide = size.width >= 720;
          final offSelected = playback.selectedSubtitleId == 'no';

          final variants = <_SubVariant>[
            for (final track in playback.subtitleTracks)
              _SubVariant(
                id: track.id,
                title: track.title,
                language: track.language.isEmpty ? 'Unknown' : track.language,
                source: 'Embedded',
                external: false,
                selected: playback.selectedSubtitleId == track.id,
                onPick: () async => _selectSubtitle(track.id),
              ),
            for (final subtitle in addonState.subtitles)
              _SubVariant(
                id: subtitle.selectionId,
                title: subtitle.label,
                language: subtitle.language.isEmpty
                    ? 'Unknown'
                    : subtitle.language,
                source: subtitle.addonName,
                external: true,
                selected: _selectedAddonSubtitleId == subtitle.selectionId,
                onPick: () async => _selectAddonSubtitle(subtitle),
              ),
          ];

          final groups = <String, int>{};
          for (final v in variants) {
            groups[v.language] = (groups[v.language] ?? 0) + 1;
          }

          final visible = [
            for (final v in variants)
              if ((sourceFilter == 'all' ||
                      (sourceFilter == 'embedded' && !v.external) ||
                      (sourceFilter == 'external' && v.external)) &&
                  (activeLang == '__all__' || v.language == activeLang))
                v,
          ];
          final totalEmbedded = variants.where((v) => !v.external).length;
          final totalExternal = variants.length - totalEmbedded;

          Widget langItem({
            required String label,
            required bool active,
            required VoidCallback onTap,
            Widget? leading,
            int? count,
            bool hasSelected = false,
          }) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              child: Material(
                color: active
                    ? cyanColor.withValues(alpha: .12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: active
                            ? cyanColor.withValues(alpha: .30)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (leading != null) ...[
                          leading,
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: active
                                  ? cyanColor
                                  : Colors.white.withValues(alpha: .72),
                            ),
                          ),
                        ),
                        if (hasSelected)
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: violetColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        if (count != null)
                          Text(
                            '$count',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white.withValues(alpha: .38),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          Widget filterTab(
            String label,
            bool active,
            VoidCallback onTap, {
            Widget? leading,
          }) {
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Material(
                color: active
                    ? cyanColor.withValues(alpha: .15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(99),
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: active
                            ? cyanColor.withValues(alpha: .30)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (leading != null) ...[
                          leading,
                          const SizedBox(width: 6),
                        ],
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? cyanColor
                                : Colors.white.withValues(alpha: .55),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          Widget variantRow(_SubVariant variant, int rank) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(6, 1, 6, 1),
              child: Material(
                color: variant.selected
                    ? Colors.white.withValues(alpha: .07)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: () async {
                    await variant.onPick();
                    if (dialogContext.mounted) setDialogState(() {});
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: variant.selected
                            ? Colors.white.withValues(alpha: .10)
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: variant.selected
                                ? violetColor
                                : Colors.white.withValues(alpha: .10),
                            shape: BoxShape.circle,
                          ),
                          child: variant.selected
                              ? const HarborIcon(
                                  HarborIcons.check_rounded,
                                  size: 10,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                variant.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Text(
                                    variant.language.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: .4,
                                      color: Colors.white.withValues(
                                        alpha: .55,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                    ),
                                    child: Text(
                                      '·',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.white.withValues(
                                          alpha: .25,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: Text(
                                      variant.source,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: variant.external
                                            ? cyanColor.withValues(alpha: .8)
                                            : Colors.white.withValues(
                                                alpha: .45,
                                              ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$rank',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: variant.selected
                                ? cyanColor
                                : Colors.white.withValues(alpha: .38),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          final header = Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
            child: Row(
              children: [
                const Text(
                  'Subtitles',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                if (!styleMode) ...[
                  const SizedBox(width: 6),
                  Text(
                    '${variants.length}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: .4),
                    ),
                  ),
                ],
                const Spacer(),
                IconButton(
                  tooltip: 'Subtitle appearance',
                  onPressed: () => setDialogState(() => styleMode = !styleMode),
                  icon: HarborIcon(
                    HarborIcons.text_fields_rounded,
                    size: 18,
                    color: styleMode
                        ? cyanColor
                        : Colors.white.withValues(alpha: .55),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(dialogContext),
                  icon: HarborIcon(
                    HarborIcons.close_rounded,
                    size: 18,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          );

          final divider = Divider(
            height: 1,
            thickness: 1,
            color: Colors.white.withValues(alpha: .07),
          );

          Widget tracksBody() {
            final sidebar = Container(
              width: 150,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .12),
                border: Border(
                  right: BorderSide(color: Colors.white.withValues(alpha: .06)),
                ),
              ),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  langItem(
                    label: offSelected ? 'Off' : 'On',
                    active: offSelected,
                    onTap: offSelected
                        ? () {}
                        : () async {
                            await _selectSubtitle('no');
                            if (dialogContext.mounted) setDialogState(() {});
                          },
                    leading: Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: offSelected ? cyanColor : violetColor,
                        shape: BoxShape.circle,
                      ),
                      child: offSelected
                          ? null
                          : const HarborIcon(
                              HarborIcons.check_rounded,
                              size: 9,
                              color: Colors.white,
                            ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 10, 4),
                    child: Text(
                      'LANGUAGES',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: Colors.white.withValues(alpha: .32),
                      ),
                    ),
                  ),
                  if (groups.length > 1)
                    langItem(
                      label: 'All languages',
                      active: activeLang == '__all__',
                      onTap: () => setDialogState(() => activeLang = '__all__'),
                      leading: HarborIcon(
                        HarborIcons.language_rounded,
                        size: 14,
                        color: Colors.white.withValues(alpha: .55),
                      ),
                      count: variants.length,
                    ),
                  for (final entry in groups.entries)
                    langItem(
                      label: entry.key,
                      active: activeLang == entry.key,
                      onTap: () => setDialogState(() => activeLang = entry.key),
                      // Harbor's subtitle menu: the language's flag leads
                      // each rail row.
                      leading: entry.key == 'Unknown'
                          ? null
                          : _HarborFlagChip(language: entry.key, height: 12),
                      count: entry.value,
                      hasSelected: variants.any(
                        (v) => v.language == entry.key && v.selected,
                      ),
                    ),
                ],
              ),
            );

            final listPane = Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: Colors.white.withValues(alpha: .06),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      filterTab(
                        'All ${variants.length}',
                        sourceFilter == 'all',
                        () => setDialogState(() => sourceFilter = 'all'),
                      ),
                      if (totalEmbedded > 0)
                        filterTab(
                          'Embedded $totalEmbedded',
                          sourceFilter == 'embedded',
                          () => setDialogState(() => sourceFilter = 'embedded'),
                        ),
                      if (totalExternal > 0)
                        filterTab(
                          'External $totalExternal',
                          sourceFilter == 'external',
                          () => setDialogState(() => sourceFilter = 'external'),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: searchOpen
                      ? _addonSearchPane(
                          addonState,
                          setDialogState,
                          dialogContext,
                        )
                      : visible.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'No tracks match these filters.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: .42),
                              ),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          itemCount: visible.length,
                          itemBuilder: (context, i) =>
                              variantRow(visible[i], i + 1),
                        ),
                ),
              ],
            );

            final narrowLangBar = SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                children: [
                  filterTab(
                    offSelected ? 'Off' : 'On',
                    offSelected,
                    offSelected
                        ? () {}
                        : () async {
                            await _selectSubtitle('no');
                            if (dialogContext.mounted) setDialogState(() {});
                          },
                  ),
                  for (final entry in groups.entries)
                    filterTab(
                      '${entry.key} ${entry.value}',
                      activeLang == entry.key,
                      () => setDialogState(() => activeLang = entry.key),
                      leading: entry.key == 'Unknown'
                          ? null
                          : _HarborFlagChip(language: entry.key, height: 12),
                    ),
                ],
              ),
            );

            final footer = Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: Colors.white.withValues(alpha: .07)),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () =>
                          setDialogState(() => searchOpen = !searchOpen),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            HarborIcon(
                              searchOpen
                                  ? HarborIcons.close_rounded
                                  : HarborIcons.search_rounded,
                              size: 14,
                              color: Colors.white.withValues(alpha: .55),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              searchOpen
                                  ? 'Hide search'
                                  : 'Find more subtitles',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: .55),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => unawaited(_chooseSubtitleFile()),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 11,
                      ),
                      child: Row(
                        children: [
                          HarborIcon(
                            HarborIcons.folder_open_rounded,
                            size: 14,
                            color: Colors.white.withValues(alpha: .55),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Load file',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: .55),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );

            if (isWide) {
              return Column(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        sidebar,
                        Expanded(child: listPane),
                      ],
                    ),
                  ),
                  footer,
                ],
              );
            }
            return Column(
              children: [
                narrowLangBar,
                divider,
                Expanded(child: listPane),
                footer,
              ],
            );
          }

          Widget appearanceBody() {
            Widget railItem(String label, String id, String icon) => langItem(
              label: label,
              active: appearanceSection == id,
              onTap: () => setDialogState(() => appearanceSection = id),
              leading: HarborIcon(
                icon,
                size: 14,
                color: Colors.white.withValues(alpha: .55),
              ),
            );
            final rail = Container(
              margin: const EdgeInsets.fromLTRB(10, 10, 0, 10),
              width: 150,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 10, 4),
                    child: Text(
                      'APPEARANCE',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                        color: Colors.white.withValues(alpha: .32),
                      ),
                    ),
                  ),
                  railItem('Font', 'font', HarborIcons.text_fields_rounded),
                  railItem(
                    'Effect',
                    'effect',
                    HarborIcons.auto_awesome_rounded,
                  ),
                  railItem(
                    'Position',
                    'position',
                    HarborIcons.vertical_align_bottom_rounded,
                  ),
                  railItem('Advanced', 'advanced', HarborIcons.tune_rounded),
                ],
              ),
            );
            final pane = _subtitleAppearancePane(
              setDialogState,
              dialogContext,
              appearanceSection,
            );
            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  rail,
                  Expanded(child: pane),
                ],
              );
            }
            Widget chip(String label, String id) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Material(
                color: appearanceSection == id
                    ? cyanColor.withValues(alpha: .15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(99),
                child: InkWell(
                  onTap: () => setDialogState(() => appearanceSection = id),
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: appearanceSection == id
                            ? cyanColor.withValues(alpha: .30)
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: appearanceSection == id
                            ? cyanColor
                            : Colors.white.withValues(alpha: .55),
                      ),
                    ),
                  ),
                ),
              ),
            );
            return Column(
              children: [
                SizedBox(
                  height: 42,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    children: [
                      chip('Font', 'font'),
                      chip('Effect', 'effect'),
                      chip('Position', 'position'),
                      chip('Advanced', 'advanced'),
                    ],
                  ),
                ),
                Expanded(child: pane),
              ],
            );
          }

          return subtitlePopupSurface(
            context,
            heightFactor: isWide ? .84 : .78,
            maxHeight: isWide ? 700 : 640,
            child: Column(
              children: [
                header,
                divider,
                Expanded(child: styleMode ? appearanceBody() : tracksBody()),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Compact add-on search pane, shown when "Find more subtitles" is open.
  Widget _addonSearchPane(
    _AddonSubtitleUiState addonState,
    StateSetter setDialogState,
    BuildContext dialogContext,
  ) {
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 7),
          child: Row(
            children: [
              HarborIcon(
                HarborIcons.cloud_download_outlined,
                size: 15,
                color: cyanColor,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  addonState.loading
                      ? 'Searching installed add-ons…'
                      : addonState.subtitles.isNotEmpty
                      ? 'Add-on subtitles · ${addonState.subtitles.length} available'
                      : addonState.message ?? 'Search add-on subtitles',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withValues(alpha: .62),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Search again',
                onPressed: addonState.loading
                    ? null
                    : () => unawaited(_loadAddonSubtitles(force: true)),
                icon: addonState.loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const HarborIcon(HarborIcons.refresh_rounded),
                iconSize: 18,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        for (final subtitle in addonState.subtitles)
          _subtitleTrackRow(
            title: subtitle.label,
            description: subtitle.addonName,
            badges: [subtitle.language],
            icon: HarborIcons.cloud_download_outlined,
            selected: _selectedAddonSubtitleId == subtitle.selectionId,
            onTap: () => _selectAddonSubtitle(subtitle),
            trailing: addonState.downloadingSubtitleId == subtitle.selectionId
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : _selectedAddonSubtitleId == subtitle.selectionId
                ? HarborIcon(
                    HarborIcons.check_rounded,
                    color: cyanColor,
                    size: 18,
                  )
                : null,
          ),
        if (addonState.subtitles.isEmpty && !addonState.loading)
          Padding(
            padding: const EdgeInsets.all(18),
            child: Text(
              'No add-on subtitles found for this title yet.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                color: Colors.white.withValues(alpha: .38),
              ),
            ),
          ),
      ],
    );
  }

  /// Harbor-style appearance pane (font, size, effects, preview).
  Widget _subtitleAppearancePane(
    StateSetter setDialogState,
    BuildContext dialogContext,
    String section,
  ) {
    final fontPane = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'FONT FAMILY',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: Colors.white.withValues(alpha: .32),
                ),
              ),
            ),
            Text(
              '${_subtitleFontSize.round()} px',
              style: TextStyle(color: cyanColor, fontSize: 12),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Builder(
                builder: (pillContext) => BouncyButton(
                  scaleFactor: .97,
                  onTap: () {
                    unawaited(
                      showHeldContextMenu<String>(
                        pillContext,
                        belowAnchor: true,
                        items: [
                          for (final font in const [
                            'ThmanyahSerifText',
                            'Default',
                            'Sans',
                            'Serif',
                            'Monospace',
                            'Device font',
                          ])
                            SpringMenuItem(
                              font,
                              font == 'ThmanyahSerifText'
                                  ? 'Thmanyah Serif Text'
                                  : font,
                              _subtitleFontFamily == font
                                  ? HarborIcons.check_rounded
                                  : HarborIcons.font_download_outlined,
                              accent: _subtitleFontFamily == font,
                            ),
                        ],
                      ).then((value) async {
                        if (value == null ||
                            (value == 'Device font' &&
                                _customFontPath == null)) {
                          return;
                        }
                        setState(() => _subtitleFontFamily = value);
                        setDialogState(() {});
                        unawaited(_applySubtitleStyle());
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString('subtitle_font_family', value);
                      }),
                    );
                  },
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .05),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _subtitleFontFamily == 'ThmanyahSerifText'
                                ? 'Thmanyah Serif Text'
                                : _subtitleFontFamily,
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        HarborIcon(
                          HarborIcons.keyboard_arrow_down_rounded,
                          size: 16,
                          color: Colors.white.withValues(alpha: .5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: _customFontName ?? 'Choose a font file from this device',
              onPressed: () async {
                await _chooseSubtitleFont();
                if (dialogContext.mounted) {
                  setDialogState(() {});
                }
              },
              icon: const HarborIcon(HarborIcons.folder_open_rounded),
            ),
          ],
        ),
        _subtitleSliderLabel('Size', '${_subtitleFontSize.round()} px'),
        RemoteFocusSlider(
          builder: (focusNode) => Slider(
            focusNode: focusNode,
            min: 18,
            max: 48,
            divisions: 15,
            value: _subtitleFontSize,
            activeColor: cyanColor,
            onChanged: (value) async {
              setState(() => _subtitleFontSize = value);
              setDialogState(() {});
              await _saveSubtitlePreference('subtitle_font_size', value);
            },
          ),
        ),
        if (_customFontName != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Device font: $_customFontName',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .54),
                fontSize: 11,
              ),
            ),
          ),
      ],
    );

    final effectPane = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      children: [
        const SizedBox(height: 8),
        Text(
          'TEXT EFFECT',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
            color: Colors.white.withValues(alpha: .32),
          ),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final effect in const ['Edge', 'Shadow', 'Outline', 'Box'])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Material(
                    color: _subtitleEffect == effect
                        ? Colors.white.withValues(alpha: .10)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(99),
                    child: InkWell(
                      onTap: () async {
                        setState(() => _subtitleEffect = effect);
                        setDialogState(() {});
                        await _saveSubtitlePreference(
                          'subtitle_effect',
                          effect,
                        );
                      },
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: _subtitleEffect == effect
                                ? Colors.white.withValues(alpha: .12)
                                : Colors.white.withValues(alpha: .10),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_subtitleEffect == effect)
                              const Padding(
                                padding: EdgeInsets.only(right: 5),
                                child: HarborIcon(
                                  HarborIcons.check_rounded,
                                  size: 11,
                                  color: Colors.white,
                                ),
                              ),
                            Text(
                              effect,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _subtitleEffect == effect
                                    ? Colors.white
                                    : Colors.white.withValues(alpha: .60),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_subtitleEffect == 'Box') ...[
          _subtitleSliderLabel(
            'Background opacity',
            '${(_subtitleBackgroundOpacity * 100).round()}%',
          ),
          RemoteFocusSlider(
            builder: (focusNode) => Slider(
              focusNode: focusNode,
              min: 0,
              max: 1,
              divisions: 20,
              value: _subtitleBackgroundOpacity,
              activeColor: cyanColor,
              onChanged: (value) {
                setState(() => _subtitleBackgroundOpacity = value);
                setDialogState(() {});
                unawaited(
                  _saveSubtitlePreference('subtitle_background_opacity', value),
                );
              },
            ),
          ),
          _subtitleSliderLabel(
            'Corner roundness',
            '${_subtitleCornerRadius.round()} px',
          ),
          RemoteFocusSlider(
            builder: (focusNode) => Slider(
              focusNode: focusNode,
              min: 0,
              max: 28,
              divisions: 14,
              value: _subtitleCornerRadius,
              activeColor: cyanColor,
              onChanged: (value) {
                setState(() => _subtitleCornerRadius = value);
                setDialogState(() {});
                unawaited(
                  _saveSubtitlePreference('subtitle_corner_radius', value),
                );
              },
            ),
          ),
        ] else ...[
          _subtitleSliderLabel(
            'Effect strength',
            '${_subtitleEffectStrength.toStringAsFixed(1)} px',
          ),
          RemoteFocusSlider(
            builder: (focusNode) => Slider(
              focusNode: focusNode,
              min: .5,
              max: 8,
              divisions: 15,
              value: _subtitleEffectStrength,
              activeColor: cyanColor,
              onChanged: (value) {
                setState(() => _subtitleEffectStrength = value);
                setDialogState(() {});
                unawaited(
                  _saveSubtitlePreference('subtitle_effect_strength', value),
                );
              },
            ),
          ),
        ],
      ],
    );

    final positionPane = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      children: [
        const SizedBox(height: 8),
        _subtitleSliderLabel('Position', '${_subtitlePosition.round()}%'),
        RemoteFocusSlider(
          builder: (focusNode) => Slider(
            focusNode: focusNode,
            min: 2,
            max: 20,
            divisions: 18,
            value: _subtitlePosition,
            activeColor: cyanColor,
            onChanged: (value) {
              setState(() => _subtitlePosition = value);
              setDialogState(() {});
              unawaited(_saveSubtitlePreference('subtitle_position', value));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'ALIGN',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: Colors.white.withValues(alpha: .32),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Left', label: Text('Left')),
            ButtonSegment(value: 'Center', label: Text('Center')),
            ButtonSegment(value: 'Right', label: Text('Right')),
          ],
          selected: {_subtitleAlignment},
          onSelectionChanged: (selection) async {
            final value = selection.first;
            setState(() => _subtitleAlignment = value);
            setDialogState(() {});
            await _saveSubtitlePreference('subtitle_alignment', value);
          },
        ),
        _subtitleSliderLabel(
          'Line spacing',
          _subtitleLineSpacing.toStringAsFixed(2),
        ),
        RemoteFocusSlider(
          builder: (focusNode) => Slider(
            focusNode: focusNode,
            min: .8,
            max: 2,
            divisions: 12,
            value: _subtitleLineSpacing,
            activeColor: cyanColor,
            onChanged: (value) {
              setState(() => _subtitleLineSpacing = value);
              setDialogState(() {});
              unawaited(
                _saveSubtitlePreference('subtitle_line_spacing', value),
              );
            },
          ),
        ),
      ],
    );

    final advancedPane = ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      children: [
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: const Text('Override embedded styles'),
          subtitle: const Text(
            'Use these font and appearance settings for subtitle tracks.',
          ),
          value: _overrideEmbeddedStyles,
          activeTrackColor: cyanColor,
          onChanged: (value) async {
            setState(() => _overrideEmbeddedStyles = value);
            setDialogState(() {});
            await _saveSubtitlePreference(
              'subtitle_override_embedded_styles',
              value,
            );
            await _applySubtitleStyle();
          },
        ),
        const SizedBox(height: 12),
        Center(
          child: Container(
            decoration: _subtitleBoxDecoration(),
            padding: _subtitleEffect == 'Box' && _overrideEmbeddedStyles
                ? const EdgeInsets.symmetric(horizontal: 12, vertical: 6)
                : EdgeInsets.zero,
            child: Text(
              'Preview — ترجمة',
              textAlign: _subtitleTextAlign,
              style: _subtitleTextStyle(),
            ),
          ),
        ),
      ],
    );

    return switch (section) {
      'effect' => effectPane,
      'position' => positionPane,
      'advanced' => advancedPane,
      _ => fontPane,
    };
  }

  /// Harbor-style subtitle row used in the add-on search pane.
  Widget _subtitleTrackRow({
    required String title,
    String? description,
    required bool selected,
    List<String> badges = const [],
    required VoidCallback onTap,
    Widget? trailing,
    String? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 5),
      child: Material(
        color: selected
            ? Colors.white.withValues(alpha: .07)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? Colors.white.withValues(alpha: .10)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: selected
                        ? violetColor
                        : Colors.white.withValues(alpha: .10),
                    shape: BoxShape.circle,
                  ),
                  child: selected
                      ? const HarborIcon(
                          HarborIcons.check_rounded,
                          size: 10,
                          color: Colors.white,
                        )
                      : HarborIcon(
                          icon ?? HarborIcons.closed_caption_rounded,
                          size: 9,
                          color: Colors.white.withValues(alpha: .45),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      if (description != null && description.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            if (badges.isNotEmpty) ...[
                              Text(
                                badges.first.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: .4,
                                  color: Colors.white.withValues(alpha: .55),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                child: Text(
                                  '·',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white.withValues(alpha: .25),
                                  ),
                                ),
                              ),
                            ],
                            Flexible(
                              child: Text(
                                description,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Colors.white.withValues(alpha: .45),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _subtitleSliderLabel(String label, String value) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        Text(value, style: TextStyle(color: cyanColor, fontSize: 12)),
      ],
    ),
  );

  Future<void> _loadCustomFont(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      final loader = FontLoader(PlayerPageState._customSubtitleFamily)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _chooseSubtitleFont() async {
    try {
      final file = await LocalLibraryManager().pickSubtitleFont();
      if (file == null) return;
      final path = file['path'] as String?;
      final name = file['fileName'] as String? ?? 'Font';
      if (path == null || path.isEmpty) {
        throw StateError('The selected font could not be opened.');
      }
      final bytes = await File(path).readAsBytes();
      final loader = FontLoader(PlayerPageState._customSubtitleFamily)
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
      if (!mounted) return;
      setState(() {
        _customFontPath = path;
        _customFontName = name;
        _subtitleFontFamily = 'Device font';
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('subtitle_custom_font_path', path);
      await prefs.setString('subtitle_custom_font_name', name);
      await prefs.setString('subtitle_font_family', 'Device font');
      await _applySubtitleStyle();
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not load font: $error', error: true);
      }
    }
  }

  Future<void> _chooseSubtitleFile() async {
    try {
      final file = await LocalLibraryManager().pickSubtitle();
      if (file == null) return;
      final path = file['path'] as String?;
      final name = file['fileName'] as String? ?? 'Subtitle';
      if (path == null || path.isEmpty) {
        throw StateError('The selected subtitle could not be opened.');
      }
      final subtitleUri = Uri.file(path).toString();
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(subtitleUri, title: name),
      );
      _preferredSubtitleApplied = true;
      _selectedAddonSubtitleId = null;
      final addonState = _addonSubtitleState.value;
      _addonSubtitleState.value = _AddonSubtitleUiState(
        loading: addonState.loading,
        subtitles: addonState.subtitles,
        addonsQueried: addonState.addonsQueried,
        errors: addonState.errors,
        message: addonState.message,
        downloadingSubtitleId: addonState.downloadingSubtitleId,
      );
      _refreshMediaKitState();
      _scheduleHide();
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not load subtitle: $error', error: true);
      }
    }
  }
}
