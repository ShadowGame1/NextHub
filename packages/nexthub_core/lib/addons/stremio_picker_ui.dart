part of 'addons.dart';

// Stream picker: sheet chrome, choose-where card and source picker UI.
extension _StreamPickerUi on StremioStreamPickerSheetState {
  /// Harbor bottom-sheet chrome: the same slide-up surface the episode
  /// details sheet uses — rounded top, frosted blur, grab handle.
  Widget _pickerSheetChrome(Widget child, {required bool expanded}) {
    final size = MediaQuery.sizeOf(context);
    // The long-press menu's frost recipe: sigma-24 black-tinted blur over
    // the surfaceColor fill, hairline edge rim and the big soft shadow.
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 48,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: AdaptiveBackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(maxHeight: size.height * .88),
            decoration: BoxDecoration(
              color: heldMenuFill.withValues(alpha: .60),
              // The border must carry the same top radius as the clip — a
              // square-cornered border inside the rounded clip shows as a
              // cut white line at the corners.
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border.all(color: heldMenuRim, width: .5),
            ),
            padding: EdgeInsets.fromLTRB(
              0,
              6,
              0,
              // Clear the floating nav — even expanded with the mini
              // player docked above it.
              harborBottomInset(context) + 8,
            ),
            child: Column(
              mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
              children: [
                // Grab handle, same as the episode details sheet.
                Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 10),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white30,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (expanded) Expanded(child: child) else child,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The compact card's header, on the full picker: art, eyebrow and
  /// title with Refresh and Close — replacing the old full-width nav row
  /// and the oversized headline.
  Widget _pickerCompactHeader() {
    final coords = _pickerCoords;
    final isTv = widget.videoType == 'series' || widget.item.isSeries;
    final eyebrow =
        _pickerEyebrow ??
        (isTv && coords.season != null
            ? '${widget.item.title} · Season ${coords.season} · '
                      'Episode ${(coords.episode ?? 0).toString().padLeft(2, '0')}'
                  .toUpperCase()
            : 'Choose where to watch');
    final headline = isTv
        ? (_pickerEpisodeName ??
              (coords.episode != null
                  ? 'Episode ${coords.episode}'
                  : widget.item.title))
        : widget.item.title;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 10),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 34,
              width: 34,
              child: widget.item.poster.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: widget.item.poster,
                      fit: BoxFit.cover,
                      memCacheWidth: 120,
                      errorWidget: (_, _, _) =>
                          ColoredBox(color: backgroundColor),
                    )
                  : ColoredBox(color: backgroundColor),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  eyebrow,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    color: Colors.white.withValues(alpha: .6),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          BouncyButton(
            onTap: _refreshPicker,
            child: Container(
              height: 34,
              width: 34,
              margin: const EdgeInsets.only(left: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .07),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: .09)),
              ),
              child: _loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white70,
                        ),
                      ),
                    )
                  : const HarborIcon(
                      HarborIcons.refresh_rounded,
                      color: Colors.white70,
                      size: 16,
                    ),
            ),
          ),
          BouncyButton(
            onTap: _closePicker,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: HarborIcon(
                HarborIcons.close_rounded,
                color: Colors.white.withValues(alpha: .75),
                size: 17,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Harbor's compact "Choose where to watch" card (play flow), in the
  // held-menu look: header with art + title, grouped THIS DEVICE / HOME
  // SERVERS / STREAMING SOURCES rows and a browse-into-addons row.
  // ---------------------------------------------------------------------------

  Widget _buildChooseWhereCard({required bool asSheet}) {
    final size = MediaQuery.sizeOf(context);
    final loadingSources =
        _loading && !_sourceOptionsLoaded && _embyMatches.isEmpty;
    final cardBody = Container(
      width: asSheet ? double.infinity : 460,
      constraints: BoxConstraints(
        maxHeight: size.height * (asSheet ? .86 : .78),
      ),
      padding: EdgeInsets.fromLTRB(asSheet ? 18 : 16, 12, 8, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 34,
                    width: 34,
                    child: widget.item.poster.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: widget.item.poster,
                            fit: BoxFit.cover,
                            memCacheWidth: 120,
                            errorWidget: (_, _, _) =>
                                ColoredBox(color: backgroundColor),
                          )
                        : ColoredBox(color: backgroundColor),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'ThmanyahSerifText',
                          decoration: TextDecoration.none,
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Choose where to watch',
                        style: TextStyle(
                          fontFamily: 'ThmanyahSerifText',
                          decoration: TextDecoration.none,
                          color: Colors.white.withValues(alpha: .6),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                BouncyButton(
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: HarborIcon(
                      HarborIcons.close_rounded,
                      color: Colors.white.withValues(alpha: .75),
                      size: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(height: .5, color: heldMenuSeparator),
          const SizedBox(height: 6),
          if (loadingSources)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 36),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2.4)),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.only(
                  top: 2,
                  bottom: 6,
                  left: 4,
                  right: tabletTvLayoutIsActive(context)
                      ? tabletTvRowTrailingInset(context)
                      : 0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_localVersions.isNotEmpty) ...[
                      _chooseGroupLabel('THIS DEVICE'),
                      for (final entry in _localVersions)
                        _chooseRow(
                          leading: Container(
                            height: 40,
                            width: 40,
                            decoration: BoxDecoration(
                              color: appPaletteNotifier.value.accent.withValues(
                                alpha: .20,
                              ),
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
                          title: entry.fileName,
                          badges: _chooseBadges(
                            (_localProbeBadges[entry.location] ?? '').isEmpty
                                ? _localDeviceBadgeText(entry)
                                : '${_localDeviceBadgeText(entry)} ${_localProbeBadges[entry.location]}',
                          ),
                          sizeBytes: entry.sizeBytes,
                          onTap: _loadingOffer == null
                              ? () => _playLocal(entry)
                              : null,
                        ),
                    ],
                    if (_embyMatches.isNotEmpty) ...[
                      _chooseGroupLabel('HOME SERVERS'),
                      for (final match in _embyMatches)
                        _chooseRow(
                          leading: SizedBox(
                            height: 40,
                            width: 40,
                            child: Padding(
                              padding: const EdgeInsets.all(5),
                              child: HarborLogo(
                                'emby.png',
                                folder: 'service-logos',
                              ),
                            ),
                          ),
                          title: match.item.name,
                          sub: match.server.name,
                          badges: _chooseBadges(_embyBadgeText(match)),
                          sizeBytes: _embySizeBytes(match),
                          offline:
                              MediaServerHealthStore().statusOf(match.server) !=
                              MediaServerHealthStatus.active,
                          onTap:
                              MediaServerHealthStore().statusOf(match.server) ==
                                      MediaServerHealthStatus.active &&
                                  _loadingOffer == null
                              ? () => _playEmbyMatch(match)
                              : null,
                        ),
                    ],
                    _chooseGroupLabel('STREAMING SOURCES'),
                    _chooseRow(
                      leading: SizedBox(
                        height: 40,
                        width: 40,
                        child: Padding(
                          padding: const EdgeInsets.all(5),
                          child: HarborLogo(
                            'stremio.png',
                            folder: 'service-logos',
                          ),
                        ),
                      ),
                      title: 'Browse addon sources',
                      onTap: () => setState(() => _compact = false),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (asSheet) {
      return _pickerSheetChrome(cardBody, expanded: false);
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: HeldMenuSurface(radius: 22, child: cardBody),
      ),
    );
  }

  Widget _chooseGroupLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 0, 6),
    child: Text(
      label,
      style: TextStyle(
        fontFamily: 'ThmanyahSerifText',
        decoration: TextDecoration.none,
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        letterSpacing: 2.2,
        color: Colors.white.withValues(alpha: .42),
      ),
    ),
  );

  Widget _chooseRow({
    required Widget leading,
    required String title,
    String? sub,
    List<String> badges = const [],
    int sizeBytes = 0,
    bool offline = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 7, 4, 7),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(14)),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'ThmanyahSerifText',
                      decoration: TextDecoration.none,
                      color: offline
                          ? Colors.white.withValues(alpha: .38)
                          : Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if ((sub ?? '').isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      sub!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'ThmanyahSerifText',
                        decoration: TextDecoration.none,
                        color: Colors.white.withValues(alpha: .55),
                        fontSize: 11,
                      ),
                    ),
                  ],
                  if (badges.isNotEmpty || sizeBytes > 0) ...[
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (final badge in badges)
                          Padding(
                            padding: const EdgeInsets.only(right: 5),
                            child: HarborFormatBadge(badge, size: 'xs'),
                          ),
                        if (sizeBytes > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .10),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              _harborFormatBytes(sizeBytes),
                              style: TextStyle(
                                fontFamily: 'ThmanyahSerifText',
                                decoration: TextDecoration.none,
                                color: Colors.white.withValues(alpha: .72),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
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
            HarborIcon(
              HarborIcons.play_arrow_rounded,
              size: 18,
              color: offline
                  ? Colors.white.withValues(alpha: .25)
                  : Colors.white.withValues(alpha: .85),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }

  // Harbor's compact card rows run the same streamBadges port every
  // other picker row uses — one badge set, no descriptor sweep.
  List<String> _chooseBadges(String descriptor) =>
      harborStreamBadgesFromText(descriptor);

  int _embySizeBytes(EmbyServerMatch match) {
    final raw = match.item.raw;
    if (raw is! Map) return 0;
    final sources = raw['MediaSources'];
    if (sources is! List || sources.isEmpty) return 0;
    final first = sources.first;
    if (first is! Map) return 0;
    final size = (first as Map)['Size'];
    if (size is num) return size.toInt();
    return int.tryParse(size?.toString() ?? '') ?? 0;
  }

  // ---------------------------------------------------------------------------
  // Harbor's compact "Choose where to watch" card (play flow), in the
  // held-menu look: header with art + title, grouped THIS DEVICE / HOME
  // SERVERS / STREAMING SOURCES rows and a browse-into-addons row.
  // ---------------------------------------------------------------------------

  Future<void> _downloadTorrentFile(StremioTorrentPlaybackSource source) async {
    try {
      await TorrentDownloadManager().add(
        item: widget.item,
        videoId: widget.videoId,
        source: source,
      );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      showAppToast(context, 'Added ${source.fileName} to Downloads.');
    } catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        'Could not start this download: $error',
        error: true,
      );
    }
  }

  Widget _buildSourcePicker() => Column(
    children: [
      Expanded(
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _pickerHeader()),
                SliverToBoxAdapter(child: _pickerLocalSources()),
                SliverToBoxAdapter(child: _pickerStatusBanners()),
                if (_loading && (_report == null || _report!.offers.isEmpty))
                  SliverToBoxAdapter(
                    child: HarborCinematicLoader(
                      item: widget.item,
                      logoUrl: _pickerLogoUrl,
                    ),
                  ),
                if (_pickerLayout == 'harbor') ...[
                  if (_currentPick != null)
                    SliverToBoxAdapter(
                      child: _harborPrimaryCard(_currentPick!),
                    ),
                  if (_populatedTiers.length > 1)
                    SliverToBoxAdapter(child: _harborTierStrip()),
                  SliverToBoxAdapter(child: _harborSourceDrawer()),
                  if (_drawerOpen)
                    SliverList.builder(
                      itemCount: _drawerOffers.take(80).length,
                      itemBuilder: (context, index) =>
                          _harborSourceRow(_drawerOffers[index], index),
                    ),
                ] else ...[
                  if (_pickerLayout == 'nexthub')
                    if (_currentPick != null)
                      SliverToBoxAdapter(
                        child: _harborPrimaryCard(
                          _nexthubSelectedOffer ?? _currentPick!,
                        ),
                      ),
                  ..._stremioLayoutSlivers(),
                ],
                if (!_loading &&
                    _visibleOffers.isEmpty &&
                    (widget.localEntry == null || widget.downloadMode) &&
                    _embyMatches.isEmpty &&
                    !_loadingEmbyMatches)
                  SliverToBoxAdapter(child: _emptyState()),
                const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
              ],
            ),
            if (_useStremioLayout && _loading && _visibleOffers.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: IgnorePointer(
                  child: Center(child: _stremioPendingPill()),
                ),
              ),
            if (_useStremioLayout && _directResolving && !_loading)
              Positioned(
                left: 0,
                right: 0,
                bottom: _loading ? 44 : 12,
                child: IgnorePointer(
                  child: Center(child: _directPendingPill()),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  /// Harbor FacetMenuRow: pill menus with cascading bucketed options, badge
  /// images in the menus, counts and a checkmark on the selected value.
  Widget _offerFilterBar() {
    final addonFiltered = _stremioAddonFiltered;
    final narrowed = _offerFilters.values.any(
      (value) => value != null && value != 'all',
    );
    final entries =
        <String, ({int total, List<({String key, int count})> options})>{};
    for (final dim in StremioStreamPickerSheetState._facetOrder.keys) {
      final base = addonFiltered
          .where((offer) => _matchesFacets(offer, _offerFilters, dim))
          .toList();
      final counts = <String, int>{};
      for (final offer in base) {
        final value = _facetValue(offer, dim);
        if (value == null) continue;
        counts[value] = (counts[value] ?? 0) + 1;
      }
      final options = StremioStreamPickerSheetState._facetOrder[dim]!
          .where(counts.containsKey)
          .map((key) => (key: key, count: counts[key]!))
          .toList();
      final selected = _offerFilters[dim];
      if (options.length >= 2 || (selected != null && selected != 'all')) {
        entries[dim] = (total: base.length, options: options);
      }
    }
    if (entries.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: SizedBox(
        height: 34,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.zero,
          itemCount: entries.length + (narrowed ? 1 : 0) + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, index) {
            if (index == entries.length) {
              return Center(
                child: Container(
                  width: 1,
                  height: 16,
                  color: Colors.white.withValues(alpha: .15),
                ),
              );
            }
            if (index == entries.length + 1) {
              return BouncyButton(
                onTap: () => setState(() => _offerFilters.clear()),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    'Reset',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white38,
                    ),
                  ),
                ),
              );
            }
            final dim = entries.keys.elementAt(index);
            return _facetChip(dim, entries[dim]!);
          },
        ),
      ),
    );
  }

  Widget _facetChip(
    String dim,
    ({int total, List<({String key, int count})> options}) entry,
  ) {
    final selected = _offerFilters[dim];
    final active = selected != null && selected != 'all';
    return PopupMenuButton<String>(
      tooltip: '$dim filter',
      color: raisedColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: .10)),
      ),
      onSelected: (value) => setState(() {
        _offerFilters[dim] = value.isEmpty ? null : value;
      }),
      itemBuilder: (context) => [
        PopupMenuItem<String>(
          value: '',
          height: 40,
          child: _facetMenuItem(
            label: 'All',
            count: entry.total,
            selected: !active,
            badge: null,
          ),
        ),
        for (final option in entry.options)
          PopupMenuItem<String>(
            value: option.key,
            height: 40,
            child: _facetMenuItem(
              label: option.key,
              count: option.count,
              selected: selected == option.key,
              badge: _facetBadge(dim, option.key),
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: active
              ? const Color(0xFFE9EAF2)
              : Colors.white.withValues(alpha: .06),
          borderRadius: BorderRadius.circular(999),
          border: active
              ? null
              : Border.all(color: Colors.white.withValues(alpha: .12)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              active ? selected : dim,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: active ? const Color(0xFF141420) : Colors.white70,
              ),
            ),
            const SizedBox(width: 4),
            HarborIcon(
              HarborIcons.expand_more_rounded,
              size: 13,
              color: active ? Colors.black54 : Colors.white38,
            ),
          ],
        ),
      ),
    );
  }

  /// Harbor MenuItem: badge slot, label, count, checkmark.
  Widget _facetMenuItem({
    required String label,
    required int count,
    required bool selected,
    required String? badge,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 38,
          height: 16,
          child: badge == null ? null : HarborFormatBadge(badge, size: 'xs'),
        ),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              color: selected ? Colors.white : Colors.white70,
            ),
          ),
        ),
        Text(
          '$count',
          style: const TextStyle(fontSize: 11.5, color: Colors.white38),
        ),
        const SizedBox(width: 6),
        HarborIcon(
          HarborIcons.check_rounded,
          size: 14,
          color: selected ? Colors.white : Colors.transparent,
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Harbor stream badges (FormatBadge port) + Stremio picker layout
  // ---------------------------------------------------------------------------

  /// Harbor sourceBadge / releaseSourceBadge / codecBadge / hdrBadge /
  /// audioBadge / editionBadge — composed exactly like streamBadges().

  /// Emby badge source text: media source name + stream codecs.
  String _embyBadgeText(EmbyServerMatch match) {
    final raw = match.item.raw;
    if (raw is! Map) return match.item.name;
    final sources = raw['MediaSources'];
    if (sources is! List || sources.isEmpty) {
      return match.item.name;
    }
    final first = sources.first;
    if (first is! Map) return match.item.name;
    final source = Map<String, dynamic>.from(first as Map);
    // Harbor MediaServerVersionBadges descriptor (filename + resolution /
    // codec / profiles / HDR / DV / Atmos / container) built by the index.
    final descriptor = source['HarborDescriptor']?.toString() ?? '';
    if (descriptor.trim().isNotEmpty) return descriptor;
    final parts = <String>[match.item.name, source['Name']?.toString() ?? ''];
    final streams = source['MediaStreams'];
    if (streams is List) {
      for (final stream in streams) {
        if (stream is! Map) continue;
        final type = stream['Type']?.toString().toLowerCase() ?? '';
        if (type != 'video' && type != 'audio') continue;
        final codec = stream['Codec']?.toString() ?? '';
        final display = stream['DisplayTitle']?.toString() ?? '';
        parts.add('$codec $display');
      }
    }
    return parts.join(' ');
  }

  /// Emby size chip from the first media source.
  String? _embySizeChip(EmbyServerMatch match) {
    final raw = match.item.raw;
    if (raw is! Map) return null;
    final sources = raw['MediaSources'];
    if (sources is! List || sources.isEmpty) {
      return null;
    }
    final firstSource = sources.first;
    if (firstSource is! Map) return null;
    final source = Map<String, dynamic>.from(firstSource as Map);
    final size = source['Size'];
    final bytes = size is int ? size : int.tryParse(size?.toString() ?? '');
    if (bytes == null || bytes <= 0) return null;
    return _harborFormatBytes(bytes);
  }

  /// Harbor formatBytes for the size chip on local rows.
  String _harborFormatBytes(int bytes) {
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  /// Harbor streamLeadBadge for the tier chip.
  String _harborTierLeadBadge(String tier, StremioStreamOffer? best) {
    if (best != null) {
      final badges = _harborStreamBadges(best);
      if (badges.contains('cam')) return 'cam';
      if (badges.contains('telesync') || badges.contains('hdts')) {
        return 'telesync';
      }
      if (badges.contains('telecine')) return 'telecine';
      if (badges.contains('no-label')) return 'no-label';
    }
    return switch (tier) {
      '4K_DV' || '4K_HDR' || '4K' => '4k-uhd',
      '1440p' => '2k-qhd',
      '1080p_HDR' || '1080p' => '1080p',
      '720p' => '720p',
      'SD' => 'sd',
      _ => 'telesync',
    };
  }
}
