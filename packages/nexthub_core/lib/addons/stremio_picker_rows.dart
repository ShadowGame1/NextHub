part of 'addons.dart';

// Stream picker: section tabs, offer rows and source lists.
extension _StreamPickerRows on StremioStreamPickerSheetState {
  /// Harbor StremioLayout: addon dropdown + facet menus + StremioRow cards.
  /// Harbor StremioLayout: addon dropdown + facet menus + StremioRow cards.
  List<Widget> _stremioLayoutSlivers() {
    final rows = _stremioVisibleRows;
    final hiddenByFilter = _visibleOffers.isNotEmpty && rows.isEmpty;
    // Top-level choice: 'all' shows the Harbor add-on/torrent layout;
    // 'direct' opens a dedicated view with the direct-server streams and
    // Torrentio's rows — the two never mix.
    final directRows = rows.where(_isDirectServerOffer).toList();
    final otherAddonRows = rows
        .where((offer) => !_isDirectServerOffer(offer))
        .toList();
    if (_pickerSection == 'direct') {
      return [
        SliverToBoxAdapter(child: _pickerSectionTabs()),
        _sectionHeader('DIRECT STREAMS', resolving: _directResolving),
        SliverList.builder(
          itemCount: directRows.length,
          itemBuilder: (context, index) =>
              _stremioRow(directRows[index], index),
        ),
        if (directRows.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
              child: Text(
                _directResolving
                    ? 'Resolving servers… rows appear here when ready.'
                    : 'No direct server has this title right now.',
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ),
          ),
      ];
    }
    return [
      SliverToBoxAdapter(child: _pickerSectionTabs()),
      SliverToBoxAdapter(child: _stremioAddonDropdown()),
      SliverToBoxAdapter(child: _offerFilterBar()),
      SliverList.builder(
        itemCount: otherAddonRows.take(120).length,
        itemBuilder: (context, index) =>
            _stremioRow(otherAddonRows[index], index),
      ),
      if (hiddenByFilter) SliverToBoxAdapter(child: _stremioFilterEmptyState()),
    ];
  }

  Widget _pickerSectionTabs() {
    Widget tab(String id, String label, String icon) {
      final active = _pickerSection == id;
      return BouncyButton(
        scaleFactor: .97,
        onTap: () {
          if (active) return;
          setState(() => _pickerSection = id);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? appPaletteNotifier.value.accent.withValues(alpha: .2)
                : Colors.white.withValues(alpha: .05),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active
                  ? appPaletteNotifier.value.accent.withValues(alpha: .55)
                  : Colors.white.withValues(alpha: .1),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HarborIcon(
                icon,
                size: 14,
                color: active
                    ? appPaletteNotifier.value.accent
                    : Colors.white60,
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : Colors.white60,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 2),
      child: Row(
        children: [
          tab('all', 'All sources', HarborIcons.video_library_outlined),
          const SizedBox(width: 8),
          tab('direct', 'Direct sources', HarborIcons.bolt_rounded),
        ],
      ),
    );
  }

  Widget _sectionHeader(String label, {bool resolving = false}) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: .8,
                color: Colors.white.withValues(alpha: .55),
              ),
            ),
            const Spacer(),
            if (resolving)
              const SizedBox(
                height: 10,
                width: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.6,
                  color: Colors.white38,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Harbor empty-filter state: "All N sources are hidden by the active filter."
  Widget _stremioFilterEmptyState() {
    final n = _visibleOffers.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .04),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: Column(
          children: [
            Text(
              n == 1
                  ? 'All $n source is hidden by the active filter.'
                  : 'All $n sources are hidden by the active filter.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                color: Colors.white.withValues(alpha: .65),
              ),
            ),
            const SizedBox(height: 12),
            BouncyButton(
              onTap: () => setState(() {
                _offerFilters.clear();
                _stremioAddonFilter = 'all';
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: appPaletteNotifier.value.accent.withValues(alpha: .18),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .12),
                  ),
                ),
                child: const Text(
                  'Clear filters',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Harbor addon dropdown: full-width pill with a circle logo, the selected
  /// add-on name and a dropdown listing every add-on with counts.
  Widget _stremioAddonDropdown() {
    final offers = _visibleOffers;
    final counts = <String, int>{};
    for (final offer in offers) {
      counts[offer.addonName] = (counts[offer.addonName] ?? 0) + 1;
    }
    final addonOrder = MediaSourceSettings().stremioAddons;
    String hostOf(String url) =>
        RegExp(r'^(?:https?:\/\/)?([^\/\?]+)').firstMatch(url)?.group(1) ?? url;
    int rankOf(String name) {
      final lower = name.toLowerCase();
      for (var i = 0; i < addonOrder.length; i++) {
        final host = hostOf(addonOrder[i]).toLowerCase();
        final stem = host.startsWith('www.')
            ? host.substring(4).split('.')[0]
            : host.split('.')[0];
        if (stem.isNotEmpty && lower.contains(stem)) return i;
      }
      return 9999;
    }

    final options = counts.keys.toList()
      ..sort((a, b) => rankOf(a).compareTo(rankOf(b)));
    final label = _stremioAddonFilter == 'all'
        ? 'All sources'
        : _stremioAddonFilter;
    Widget circleLogo(String letter, Color color) => Container(
      height: 32,
      width: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: .10)),
      ),
      child: Text(
        letter,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: PopupMenuButton<String>(
        color: raisedColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: .10)),
        ),
        onSelected: (value) => setState(() => _stremioAddonFilter = value),
        itemBuilder: (context) => [
          PopupMenuItem<String>(
            value: 'all',
            height: 50,
            child: Row(
              children: [
                circleLogo('≡', Colors.white54),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'All sources',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: _stremioAddonFilter == 'all'
                          ? FontWeight.w700
                          : FontWeight.w400,
                      color: _stremioAddonFilter == 'all'
                          ? Colors.white
                          : Colors.white70,
                    ),
                  ),
                ),
                Text(
                  '${offers.length}',
                  style: const TextStyle(fontSize: 12, color: Colors.white38),
                ),
              ],
            ),
          ),
          for (final name in options)
            PopupMenuItem<String>(
              value: name,
              height: 50,
              child: Row(
                children: [
                  circleLogo(
                    name.isEmpty ? '?' : name[0].toUpperCase(),
                    violetColor,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: _stremioAddonFilter == name
                            ? FontWeight.w700
                            : FontWeight.w400,
                        color: _stremioAddonFilter == name
                            ? Colors.white
                            : Colors.white70,
                      ),
                    ),
                  ),
                  Text(
                    '${counts[name]}',
                    style: const TextStyle(fontSize: 12, color: Colors.white38),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: .12)),
          ),
          child: Row(
            children: [
              circleLogo(
                label.isEmpty ? '?' : label[0].toUpperCase(),
                _stremioAddonFilter == 'all' ? Colors.white54 : violetColor,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ),
              const HarborIcon(
                HarborIcons.expand_more_rounded,
                size: 19,
                color: Colors.white54,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Harbor StremioRow: wide card with the add-on tile, release headline,
  /// condensed description, badge strip and a big accent play circle.
  Widget _stremioRow(StremioStreamOffer offer, int index) {
    final title = offer.name.isNotEmpty ? offer.name : offer.addonName;
    final isResolving = _loadingOffer == offer.displayTitle;
    final selecting = _pickerLayout == 'nexthub';
    final selected = selecting && _nexthubSelectedOffer == offer;
    final badges = _harborStreamBadges(offer);
    final description = _harborCondenseDescription(offer.description);
    final link = offer.url;
    // Harbor stremio-row: language flags beside the badge strip.
    final languages = parseStreamLanguages(
      '${offer.name} ${offer.description}',
    );
    // Size + seeders chips: addon torrents carry the size in the release
    // text ("62 / 6.4 GB") rather than in behaviorHints.videoSize, so the
    // chips read the parsed release facts as fallback.
    final offerFacts = harborFactsForOffer(offer);
    final offerSizeText = (offer.videoSize ?? 0) > 0
        ? _harborFormatBytes(offer.videoSize!)
        : offerFacts.size;
    final offerSeedsText = offerFacts.seeders == null
        ? null
        : '${offerFacts.seeders} seeders';
    // 1:1 with the compact card's rows: 40px leading, 13px serif title,
    // 11px sub, xs badges, plain play arrow — and no duplicate meta line.
    final accent = appPaletteNotifier.value.accent;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, index == 0 ? 12 : 6, 20, 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isResolving
              ? null
              : selecting
              ? () => setState(() => _nexthubSelectedOffer = offer)
              : () => _playHarborOffer(offer),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 7, 4, 7),
            decoration: BoxDecoration(
              color: selected ? accent.withValues(alpha: .10) : null,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? accent.withValues(alpha: .55)
                    : Colors.transparent,
                width: .5,
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  height: 40,
                  width: 40,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: HarborAddonLogo(
                      addonId: offer.sources.join(' '),
                      addonName: offer.addonName,
                      size: 32,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'ThmanyahSerifText',
                          decoration: TextDecoration.none,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'ThmanyahSerifText',
                            decoration: TextDecoration.none,
                            fontSize: 11,
                            height: 1.25,
                            color: Colors.white.withValues(alpha: .55),
                          ),
                        ),
                      ],
                      // Harbor row layout: the badges on their own row,
                      // the size chip leading a second row with the
                      // language flags.
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final badge in badges)
                              HarborFormatBadge(badge, size: 'xs'),
                          ],
                        ),
                      ],
                      // Size + seeders chips, then the language flags.
                      if (languages.isNotEmpty ||
                          (offerSizeText ?? '').isNotEmpty ||
                          offerSeedsText != null) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if ((offerSizeText ?? '').isNotEmpty)
                              _offerFactChip(
                                HarborIcons.storage_rounded,
                                offerSizeText!,
                              ),
                            if (offerSeedsText != null)
                              _offerFactChip(
                                HarborIcons.people_alt_rounded,
                                offerSeedsText,
                              ),
                            if (languages.isNotEmpty)
                              HarborFlagStack(languages: languages),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (link != null && link.isNotEmpty)
                  BouncyButton(
                    onTap: () => Clipboard.setData(ClipboardData(text: link)),
                    child: const HarborIcon(
                      HarborIcons.copy_rounded,
                      size: 15,
                      color: Colors.white38,
                    ),
                  ),
                if (link != null && link.isNotEmpty) const SizedBox(width: 10),
                if (isResolving)
                  const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white70,
                    ),
                  )
                else
                  GestureDetector(
                    onTap: isResolving
                        ? null
                        : selecting
                        ? () => _playHarborOffer(offer)
                        : null,
                    child: HarborIcon(
                      HarborIcons.play_arrow_rounded,
                      size: 18,
                      color: Colors.white.withValues(alpha: .85),
                    ),
                  ),
                const SizedBox(width: 10),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The Choose-a-file fact chip recipe (icon + text on the raised pill),
  /// sized down for the compact row.
  Widget _offerFactChip(String icon, String value) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HarborIcon(icon, color: Colors.white38, size: 10),
        const SizedBox(width: 3),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'ThmanyahSerifText',
            decoration: TextDecoration.none,
            color: Colors.white.withValues(alpha: .72),
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  /// Harbor condenseDescription: head line capped at 90 chars, rest kept.
  String _harborCondenseDescription(String text) {
    if (text.trim().isEmpty) return '';
    final lines = text.trim().split('\n');
    final head = lines.first.trim();
    final rest = lines
        .skip(1)
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final capped = head.length > 90
        ? '${head.substring(0, 90).trimRight()}…'
        : head;
    return [capped, ...rest].join('\n');
  }

  /// Harbor PendingAddonsPill: floating bottom pill while sources load.
  Widget _directPendingPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: raisedColor.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .12)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            height: 12,
            width: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              color: Colors.white70,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Direct servers…',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: .8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stremioPendingPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: raisedColor.withValues(alpha: .96),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: .12)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x99000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            height: 12,
            width: 12,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              color: Colors.white70,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Loading more sources',
            style: TextStyle(
              fontSize: 12,
              color: Colors.white.withValues(alpha: .8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pickerNavRow() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
    child: Row(
      children: [
        BouncyButton(
          onTap: _closePicker,
          child: Row(
            children: [
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .07),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .09),
                  ),
                ),
                child: const HarborIcon(
                  HarborIcons.arrow_back_rounded,
                  color: Colors.white70,
                  size: 22,
                ),
              ),
              const SizedBox(width: 9),
              const Text(
                'Back',
                style: TextStyle(
                  color: Colors.white60,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        const Spacer(),
        BouncyButton(
          onTap: _refreshPicker,
          child: Row(
            children: [
              Container(
                height: 42,
                width: 42,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .07),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .09),
                  ),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 19,
                        height: 19,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.white70,
                        ),
                      )
                    : const HarborIcon(
                        HarborIcons.refresh_rounded,
                        color: Colors.white70,
                        size: 22,
                      ),
              ),
              const SizedBox(width: 9),
              Text(
                'Refresh',
                style: TextStyle(
                  color: _loading ? Colors.white38 : Colors.white60,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _pickerHeader() {
    final coords = _pickerCoords;
    final isTv = widget.videoType == 'series' || widget.item.isSeries;
    final eyebrow =
        _pickerEyebrow ??
        (isTv && coords.season != null
            ? '${widget.item.title} · Season ${coords.season} · '
                      'Episode ${(coords.episode ?? 0).toString().padLeft(2, '0')}'
                  .toUpperCase()
            : null);
    final headline = isTv
        ? (_pickerEpisodeName ??
              (coords.episode != null
                  ? 'Episode ${coords.episode}'
                  : widget.item.title))
        : widget.item.title;
    final overview = _pickerEpisodeOverview;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (overview != null && !widget.downloadMode) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () =>
                  setState(() => _overviewExpanded = !_overviewExpanded),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    overview,
                    maxLines: _overviewExpanded ? null : 2,
                    overflow: _overviewExpanded
                        ? TextOverflow.visible
                        : TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12.5,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _overviewExpanded ? 'Show less' : 'View more',
                    style: const TextStyle(
                      color: Colors.white38,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (widget.downloadMode) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .05),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withValues(alpha: .08)),
              ),
              child: const Text(
                'Choose a source to save offline. You can track progress on the Downloads page.',
                style: TextStyle(color: Colors.white54, fontSize: 12.5),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Harbor LocalStreamList / Emby rows: accent-outlined cards with a Play pill.
  /// Harbor LocalStreamList: "N versions on device" header plus a card per
  /// local file with the filename, the parsed badge stack and its size.
  List<Widget> _harborLocalStreamRows() {
    if (widget.downloadMode) return const [];
    final versions = _localVersions;
    if (versions.isEmpty) return const [];
    final rows = <Widget>[];
    if (versions.length > 1) {
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 2, 0, 0),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${versions.length} VERSIONS LOCAL',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.2,
                color: Colors.white.withValues(alpha: .40),
              ),
            ),
          ),
        ),
      );
    }
    for (final entry in versions) {
      final probe = _localProbeBadges[entry.location] ?? '';
      rows.add(
        _harborAccentRow(
          badgesText: probe.isEmpty
              ? _localDeviceBadgeText(entry)
              : '${_localDeviceBadgeText(entry)} $probe',
          sizeChip: entry.sizeBytes > 0
              ? _harborFormatBytes(entry.sizeBytes)
              : null,
          eyebrow: 'LOCAL',
          title: entry.fileName,
          icon: HarborIcons.storage_rounded,
          accentColor: appPaletteNotifier.value.accent,
          leading: Container(
            height: 40,
            width: 40,
            decoration: BoxDecoration(
              color: appPaletteNotifier.value.accent.withValues(alpha: .20),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HarborIcon(
                'hard-drive',
                size: 18,
                color: appPaletteNotifier.value.accent,
              ),
            ),
          ),
          loading: _loadingOffer == 'local:${entry.location}',
          onTap: _loadingOffer == null ? () => _playLocal(entry) : null,
        ),
      );
    }
    return rows;
  }

  /// Harbor resolutionLabel for on-device rows: prefer the resolution named
  /// in the filename, fall back to the MediaStore dimensions so local rows
  /// keep the resolution badge the server rows get.
  String _localDeviceBadgeText(LocalVideoEntry entry) {
    final stem = entry.fileName;
    if (entry.height <= 0 ||
        RegExp(
          r'\b(2160p|1440p|1080p|1080i|720p|576p|480p|360p|240p|4k|uhd)\b',
          caseSensitive: false,
        ).hasMatch(stem)) {
      return stem;
    }
    return '$stem ${entry.height}p';
  }

  Widget _pickerLocalSources() {
    final children = <Widget>[];
    children.addAll(_harborLocalStreamRows());
    if (!widget.downloadMode &&
        widget.localEntry == null &&
        widget.resumeProgress?.sourceType == 'local' &&
        (widget.resumeProgress?.sourceUrl.isNotEmpty ?? false)) {
      children.add(
        _harborAccentRow(
          badgesText:
              widget.resumeProgress!.fileName ??
              'Resume from the saved position',
          eyebrow: 'LOCAL FILE · CONTINUE',
          title:
              widget.resumeProgress!.fileName ??
              'Resume from the saved position',
          icon: HarborIcons.history_rounded,
          accentColor: Colors.greenAccent,
          leading: Container(
            height: 40,
            width: 40,
            decoration: BoxDecoration(
              color: Colors.greenAccent.withValues(alpha: .20),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: HarborIcon(
                'hard-drive',
                size: 18,
                color: Colors.greenAccent,
              ),
            ),
          ),
          loading: _loadingOffer == 'saved-source',
          onTap: _loadingOffer == null ? _resumeSavedSource : null,
        ),
      );
    }
    if (!widget.downloadMode &&
        widget.resumeProgress?.sourceType == 'torrent' &&
        widget.resumeProgress?.infoHash != null &&
        widget.resumeProgress?.fileIndex != null) {
      children.add(
        _harborAccentRow(
          eyebrow: 'TORRENT · CONTINUE',
          title:
              widget.resumeProgress!.fileName ??
              'Restore the previously selected file',
          icon: HarborIcons.bolt_rounded,
          accentColor: violetColor,
          loading: _loadingOffer == 'saved-torrent',
          onTap: _loadingOffer == null ? _resumeSavedTorrent : null,
        ),
      );
    }
    if (!widget.downloadMode &&
        (widget.resumeProgress?.sourceType == 'direct' ||
            widget.resumeProgress?.sourceType == 'download') &&
        (widget.resumeProgress?.sourceUrl.isNotEmpty ?? false)) {
      children.add(
        _harborAccentRow(
          eyebrow: 'PREVIOUS SOURCE · CONTINUE',
          title:
              widget.resumeProgress!.fileName ??
              'Resume from the saved position',
          icon: HarborIcons.history_rounded,
          accentColor: violetColor,
          loading: _loadingOffer == 'saved-source',
          onTap: _loadingOffer == null ? _resumeSavedSource : null,
        ),
      );
    }
    for (final match
        in widget.downloadMode ? const <EmbyServerMatch>[] : _embyMatches) {
      // Harbor's home-server rows: Offline/Checking… pill and a disabled
      // row while the server is unreachable.
      final health = MediaServerHealthStore().statusOf(match.server);
      final available = health == MediaServerHealthStatus.active;
      children.add(
        _harborAccentRow(
          badgesText: _embyBadgeText(match),
          sizeChip: _embySizeChip(match),
          eyebrow: '${match.server.name.toUpperCase()} · EMBY',
          title: match.item.name,
          icon: HarborIcons.dns_rounded,
          accentColor: appPaletteNotifier.value.accent,
          leading: SizedBox(
            height: 40,
            width: 40,
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: HarborLogo('emby.png', folder: 'service-logos'),
            ),
          ),
          loading: _loadingOffer == 'emby:${match.server.name}',
          onTap: available && _loadingOffer == null
              ? () => _playEmbyMatch(match)
              : null,
          statusPill: available ? null : MediaServerStatusPill(status: health),
        ),
      );
    }
    if (children.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}
