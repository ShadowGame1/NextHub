part of 'addons.dart';

// Stream picker: Harbor accent rows, status banners, drawers and empty states.
extension _StreamPickerHarbor on StremioStreamPickerSheetState {
  Widget _harborAccentRow({
    required String eyebrow,
    required String title,
    required String icon,
    required Color accentColor,
    required VoidCallback? onTap,
    bool loading = false,
    String? badgesText,
    String? sizeChip,
    Widget? statusPill,
    // Harbor rows carry the source's brand logo; null keeps the glyph.
    Widget? leading,
  }) {
    final badges = badgesText == null
        ? const <String>[]
        : harborTextBadges(badgesText);
    return _harborAccentRowBody(
      eyebrow: eyebrow,
      title: title,
      icon: icon,
      accentColor: accentColor,
      onTap: onTap,
      loading: loading,
      badges: badges,
      sizeChip: sizeChip,
      statusPill: statusPill,
      leading: leading,
    );
  }

  Widget _harborAccentRowBody({
    required String eyebrow,
    required String title,
    required String icon,
    required Color accentColor,
    required VoidCallback? onTap,
    required bool loading,
    required List<String> badges,
    String? sizeChip,
    // Harbor's home-server rows: an Offline/Checking… pill while the server
    // is unreachable, with the row disabled and dimmed.
    Widget? statusPill,
    Widget? leading,
  }) {
    final enabled = onTap != null;
    return BouncyButton(
      onTap: onTap ?? () {},
      child: Opacity(
        opacity: enabled ? 1 : .45,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: enabled ? .10 : .04),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accentColor.withValues(alpha: .40)),
          ),
          child: Row(
            children: [
              leading ??
                  Container(
                    height: 40,
                    width: 40,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: .20),
                      shape: BoxShape.circle,
                    ),
                    child: HarborIcon(icon, size: 18, color: accentColor),
                  ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.8,
                        color: accentColor,
                      ),
                    ),
                    const SizedBox(height: 2),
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
                    if (badges.isNotEmpty || sizeChip != null) ...[
                      const SizedBox(height: 5),
                      Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Harbor streamBadges: unlabeled sources get the
                          // no-label badge.
                          for (final badge
                              in (badges.isEmpty ? const ['no-label'] : badges)
                                  .take(5))
                            HarborFormatBadge(badge, size: 'sm'),
                          if (sizeChip != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .08),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                sizeChip,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white.withValues(alpha: .55),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (statusPill != null) ...[statusPill, const SizedBox(width: 8)],
              if (loading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: appPaletteNotifier.value.accent,
                  ),
                )
              else
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: enabled
                        ? accentColor
                        : Colors.white.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HarborIcon(
                        HarborIcons.play_arrow_rounded,
                        size: 16,
                        color: Colors.black,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'Play',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// CinematicLoader while the pipeline runs, addon/debrid error banners.
  Widget _pickerStatusBanners() => _errorStatusBanner();

  Widget _errorStatusBanner() {
    final errors = _report?.errors ?? const <String>[];
    if (errors.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: .10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.amber.withValues(alpha: .30)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    errors.length == 1
                        ? "A source couldn't be reached"
                        : '${errors.length} sources couldn\'t be reached',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: Colors.amber,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    errors.take(3).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.amber.withValues(alpha: .85),
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: _loading ? null : _refreshPicker,
              child: const Text(
                'Recheck',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.amber,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Harbor PrimaryCard: best stream of the selected quality tier.
  Widget _harborPrimaryCard(StremioStreamOffer offer) {
    final facts = _factsForOffer(offer);
    final title = _offerDisplayTitle(offer);
    final filename = _offerFilename(offer);
    final summary = _offerSummaryParts(offer);
    final isResolving = _loadingOffer == offer.displayTitle;
    final isTv = widget.videoType == 'series' || widget.item.isSeries;
    final heroUrl = isTv
        ? (_pickerEpisodeStill?.isNotEmpty == true
              ? _pickerEpisodeStill
              : widget.item.backdrop.isNotEmpty
              ? widget.item.backdrop
              : widget.item.poster)
        : (widget.item.poster.isNotEmpty
              ? widget.item.poster
              : widget.item.backdrop);
    final isLandscape = isTv && _pickerEpisodeStill?.isNotEmpty == true;
    final heroHeight = isLandscape ? 150.0 : 158.0;
    final badgeTexts = _harborStreamBadges(offer);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .045),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: Colors.white.withValues(alpha: .09)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: isLandscape ? 132 : 100,
                    height: heroHeight,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        heroUrl?.isNotEmpty == true
                            ? Image.network(
                                heroUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: Colors.white.withValues(alpha: .06),
                                ),
                              )
                            : Container(
                                color: Colors.white.withValues(alpha: .06),
                              ),
                        if (badgeTexts.isNotEmpty)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                for (final badge in badgeTexts)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: HarborFormatBadge(badge, size: 'xs'),
                                  ),
                              ],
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
                      if (facts.languages?.isNotEmpty == true) ...[
                        Wrap(
                          spacing: 5,
                          children: [
                            for (final language in facts.languages!.split(
                              ' • ',
                            ))
                              if (language.isNotEmpty)
                                _harborBadgeChip(language.toUpperCase()),
                          ],
                        ),
                        const SizedBox(height: 6),
                      ],
                      Text(
                        title,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                          color: Colors.white,
                          fontFamily: 'monospace',
                        ),
                      ),
                      if (filename != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          filename,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontFamily: 'monospace',
                            height: 1.25,
                            color: Colors.white.withValues(alpha: .45),
                          ),
                        ),
                      ],
                      if (summary.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          summary.join('  ·  ').toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: .8,
                            color: Colors.white.withValues(alpha: .55),
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          HarborIcon(
                            HarborIcons.bolt_rounded,
                            size: 13,
                            color: offer.isTorrent
                                ? Colors.white38
                                : Colors.cyanAccent,
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              offer.isTorrent
                                  ? 'P2P torrent${facts.seeders != null ? ' · ${facts.seeders} seeds' : ''}'
                                  : 'Instant direct link',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: .55),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 48,
              child: BouncyButton(
                onTap: () {
                  if (!isResolving) _playHarborOffer(offer);
                },
                child: Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  decoration: BoxDecoration(
                    color: isResolving ? Colors.white24 : Colors.white,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isResolving)
                        const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.black,
                          ),
                        )
                      else
                        const HarborIcon(
                          HarborIcons.play_arrow_rounded,
                          size: 22,
                          color: Colors.black,
                        ),
                      const SizedBox(width: 8),
                      Text(
                        isResolving
                            ? 'Connecting'
                            : widget.downloadMode
                            ? 'Choose file'
                            : 'Play',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Harbor TierStrip — "Switch quality".
  Widget _harborTierStrip() {
    final tiers = _populatedTiers;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SWITCH QUALITY',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 3.2,
              color: Colors.white38,
            ),
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tier in tiers)
                _harborTierChip(
                  tier,
                  _currentPick != null && _tierForOffer(_currentPick!) == tier,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _harborTierChip(String tier, bool active) {
    final best = _visibleOffers
        .where((offer) => _tierForOffer(offer) == tier)
        .firstOrNull;
    final facts = best == null ? null : _factsForOffer(best);
    return BouncyButton(
      onTap: () => setState(() => _selectedTier = tier),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: active
              ? Colors.white.withValues(alpha: .10)
              : Colors.white.withValues(alpha: .03),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: active
                ? Colors.white.withValues(alpha: .35)
                : Colors.white.withValues(alpha: .10),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborFormatBadge(_harborTierLeadBadge(tier, best), size: 'lg'),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tierLeadLabel(tier),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.4,
                    color: active ? Colors.white : Colors.white70,
                  ),
                ),
                const SizedBox(height: 1),
                Row(
                  children: [
                    HarborIcon(
                      HarborIcons.bolt_rounded,
                      size: 10,
                      color: best != null && !best.isTorrent
                          ? Colors.cyanAccent
                          : Colors.white24,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${best != null && !best.isTorrent ? 'Instant' : 'P2P'}'
                      '${facts?.size != null ? ' · ${facts!.size}' : ''}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: .45),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Harbor SourceDrawer — "All sources" with addon pills + compact rows.
  Widget _harborSourceDrawer() {
    final offers = _visibleOffers;
    if (offers.isEmpty) return const SizedBox.shrink();
    final addonOptions = _drawerAddonOptions;
    final open = _drawerOpen || widget.downloadMode;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.downloadMode)
            BouncyButton(
              onTap: () => setState(() {
                _drawerOpen = !_drawerOpen;
                _drawerAddonFilter = 'all';
              }),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .04),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .10),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedRotation(
                      turns: open ? .5 : 0,
                      duration: const Duration(milliseconds: 300),
                      child: const HarborIcon(
                        HarborIcons.expand_more_rounded,
                        size: 15,
                        color: Colors.white54,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      open ? 'HIDE ALL SOURCES' : 'ALL SOURCES',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                        color: Colors.white54,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${offers.length}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: .4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      addonOptions.length == 1
                          ? '1 ADD-ON'
                          : '${addonOptions.length} ADD-ONS',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white.withValues(alpha: .4),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (open && addonOptions.length > 1) ...[
            const SizedBox(height: 9),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final entry in {
                  'all': offers.length,
                  ...addonOptions,
                }.entries)
                  BouncyButton(
                    onTap: () => setState(() => _drawerAddonFilter = entry.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _drawerAddonFilter == entry.key
                            ? Colors.white
                            : Colors.white.withValues(alpha: .05),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            entry.key == 'all' ? 'All' : entry.key,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: _drawerAddonFilter == entry.key
                                  ? Colors.black
                                  : Colors.white70,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${entry.value}',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: _drawerAddonFilter == entry.key
                                  ? Colors.black54
                                  : Colors.white38,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _harborSourceRow(StremioStreamOffer offer, int index) {
    final title = _offerDisplayTitle(offer);
    final filename = _offerFilename(offer);
    final summary = _offerSummaryParts(offer);
    final isResolving = _loadingOffer == offer.displayTitle;
    final badges = _harborStreamBadges(offer);
    // Harbor bp-stream-row: dub/sub pill + language flag stack after badges.
    final languages = parseStreamLanguages(
      '${offer.name} ${offer.description}',
    );
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isResolving ? null : () => _playHarborOffer(offer),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          decoration: BoxDecoration(
            color: index.isOdd
                ? Colors.white.withValues(alpha: .018)
                : Colors.transparent,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontFamily: 'monospace',
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (filename != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        filename,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          height: 1.25,
                          color: Colors.white.withValues(alpha: .40),
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      '${offer.addonName.toUpperCase()}'
                      '${summary.isNotEmpty ? '  ·  ${summary.join(' · ').toUpperCase()}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: .6,
                        color: Colors.white.withValues(alpha: .42),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (badges.isNotEmpty)
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        for (final badge in badges)
                          HarborFormatBadge(badge, size: 'sm'),
                      ],
                    ),
                  // Harbor bp-stream-row: dub/sub pill + language flags.
                  if (languages.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    HarborFlagStack(languages: languages),
                  ],
                  const SizedBox(height: 6),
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
                    HarborIcon(
                      HarborIcons.play_arrow_rounded,
                      size: 17,
                      color: Colors.white.withValues(alpha: .5),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _harborBadgeChip(String text, {bool large = false}) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: large ? 9 : 6,
      vertical: large ? 5 : 3,
    ),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(large ? 9 : 6),
      border: Border.all(color: Colors.white.withValues(alpha: .10)),
    ),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: large ? 11 : 8.5,
        fontWeight: FontWeight.w800,
        letterSpacing: .4,
        color: text == 'UNRATED' ? Colors.amber : Colors.white70,
      ),
    ),
  );

  /// Harbor NoSourcesState (play-picker/empty-states.tsx): the empty
  /// result reads as an explanation, not a dead end — what was queried,
  /// the id that was tried, and what to do about it.
  Widget _emptyState() {
    final queried = _report?.addonsQueried ?? 0;
    final errors = _report?.errors ?? const <String>[];
    final tip = widget.videoType == 'series'
        ? 'Episodes often have no release yet. Make sure Torrentio plus a '
              'debrid addon are installed, and check the season-pack search.'
        : 'Older or foreign titles often need Torrentio plus a debrid addon '
              'to find anything. Unreleased titles may have no source yet.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 34, 20, 10),
      child: Column(
        children: [
          if (errors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                errors.length == 1
                    ? '1 add-on could not be reached — check your connection.'
                    : '${errors.length} add-ons could not be reached — check '
                          'your connection.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.amberAccent,
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 30),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: heldMenuRim, width: .5),
            ),
            child: Column(
              children: [
                const Text(
                  'NO SOURCE RETURNED A STREAM',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 4.2,
                    color: Colors.white38,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  queried == 1
                      ? 'Queried 1 add-on and got nothing back'
                      : 'Queried $queried add-ons and got nothing back',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  tip,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Tried ID: ${widget.videoId}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 1.6,
                    color: Colors.white.withValues(alpha: .32),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          BouncyButton(
            onTap: _loading ? () {} : _refreshPicker,
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: .12)),
              ),
              alignment: Alignment.center,
              child: const Text(
                'Refresh sources',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
