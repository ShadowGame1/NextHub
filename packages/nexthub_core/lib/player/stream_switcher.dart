part of 'player.dart';

// ---------------------------------------------------------------------------
// Harbor stream switcher, ported from components/player/stream-switcher.tsx +
// switcher-row.tsx + use-stream-switcher.ts + lib/together/source-match.ts:
// - overlay opened from the player, never navigating away from playback
// - rows show the current stream ("NOW PLAYING"), quality badges, language
//   flags and Same file / Close match chips
// - picking a source swaps it in place through the player (_switchSource)
// ---------------------------------------------------------------------------

/// One picked source handed back to the player for an in-place swap.
class StremioSwitchChoice {
  StremioSwitchChoice({
    required this.url,
    this.headers = const {},
    this.sourceType = 'direct',
    this.infoHash,
    this.fileIndex,
    this.trackers = const [],
    this.fileName,
    this.fileSize,
    this.statsUrl,
    this.videoHash,
    this.addonName,
    this.title,
    this.onProgress,
    this.onStopped,
    this.embyServerUrl,
    this.embyItemId,
  });

  final String url;
  final Map<String, String> headers;
  final String sourceType;
  final String? infoHash;
  final int? fileIndex;
  final List<String> trackers;
  final String? fileName;
  final int? fileSize;
  final String? statsUrl;
  final String? videoHash;
  final String? addonName;
  final String? title;
  final Future<void> Function(Duration position, Duration duration, bool paused)?
  onProgress;
  final Future<void> Function(Duration position, Duration duration)? onStopped;
  final String? embyServerUrl;
  final String? embyItemId;
}

/// Harbor source-match.ts: similarity of a candidate against the source
/// currently playing (nexthub has no watch-together host, so the current
/// playback source plays the host role).
const _matchSameFile = 1000;
const _matchClose = 300;

Set<String> _matchTokens(String value) => RegExp(r'[a-z0-9]+')
    .allMatches(value.toLowerCase())
    .map((match) => match.group(0)!)
    .toSet();

String? _matchResolution(StremioStreamOffer offer) =>
    harborFactsForOffer(offer).resolution;

int _scoreSourceMatch(StremioStreamOffer offer, _PlaybackSource host) {
  var score = 0;
  final hostHash = host.infoHash?.toLowerCase();
  final offerHash = offer.infoHash?.toLowerCase();
  if (hostHash != null && hostHash.isNotEmpty && offerHash == hostHash) {
    score += 1000;
    if (host.fileIndex != null && offer.fileIdx != null) {
      if (offer.fileIdx == host.fileIndex) score += 50;
    }
  }
  final hostRes = _matchResolutionValue(host);
  final offerRes = _matchResolution(offer);
  if (hostRes != null && offerRes != null && hostRes == offerRes) score += 200;
  final hostSize = host.fileSize ?? 0;
  final offerSize = offer.videoSize ?? 0;
  if (hostSize > 0 && offerSize > 0) {
    final drift = (offerSize - hostSize).abs() / (hostSize * .35);
    score += (150 * (1 - drift).clamp(0, 1)).round();
  }
  final hostTitle = host.sourceTitle ?? host.fileName ?? '';
  if (hostTitle.isNotEmpty) {
    final hostTokens = _matchTokens(hostTitle);
    final offerTokens = _matchTokens(offer.name);
    if (hostTokens.isNotEmpty && offerTokens.isNotEmpty) {
      var shared = 0;
      for (final token in offerTokens) {
        if (hostTokens.contains(token)) shared++;
      }
      final union = hostTokens.length + offerTokens.length - shared;
      if (union > 0) score += (120 * shared / union).round();
    }
  }
  return score;
}

String? _matchResolutionValue(_PlaybackSource source) {
  final name = (source.sourceTitle ?? source.fileName ?? '').toLowerCase();
  if (name.contains('2160') || RegExp(r'4k|uhd').hasMatch(name)) return '4K';
  if (name.contains('1080')) return '1080p';
  if (name.contains('720')) return '720p';
  if (name.contains('480')) return '480p';
  return null;
}

/// Harbor matchBadge.
String? _matchBadge(int? score) {
  if (score == null) return null;
  if (score >= _matchSameFile) return 'same';
  if (score >= _matchClose) return 'close';
  return null;
}

/// Harbor streamKey / isCurrentStream.
String _switcherStreamKey(StremioStreamOffer offer) =>
    offer.infoHash ?? offer.url ?? '${offer.addonName}:${offer.name}';

bool _isCurrentStream(
  StremioStreamOffer offer,
  String currentUrl,
  String? currentInfoHash,
  int? currentFileIdx,
) {
  final hash = currentInfoHash?.toLowerCase();
  final offerHash = offer.infoHash?.toLowerCase();
  if (hash != null && hash.isNotEmpty && offerHash != null && offerHash == hash) {
    if (offer.fileIdx != null && currentFileIdx != null) {
      return offer.fileIdx == currentFileIdx;
    }
    return true;
  }
  return offer.url != null && offer.url == currentUrl;
}

final RegExp _flagEmojiStripRx = RegExp(
  '[\u{1F1E6}-\u{1F1FF}][\u{1F1E6}-\u{1F1FF}]',
  unicode: true,
);

String _stripFlagEmoji(String value) =>
    value.replaceAll(_flagEmojiStripRx, '').replaceAll(RegExp(r'\s{2,}'), ' ').trim();

/// Harbor stream-switcher/quality.ts qualityKey over nexthub offers.
String _switcherQualityKey(StremioStreamOffer offer) {
  final badges = harborStreamBadges(offer);
  final anchor = badges.isEmpty ? '' : badges.first;
  if (anchor.contains('cam')) return 'cam';
  if (anchor.contains('telesync') || anchor == 'hdts') return 'telesync';
  if (anchor.contains('telecine')) return 'telecine';
  if (anchor.contains('4k')) return '4K';
  if (anchor.contains('1080')) return '1080p';
  if (anchor.contains('720')) return '720p';
  if (anchor.contains('480')) return '480p';
  return 'SD';
}

const _switcherQualityOrder = ['4K', '1080p', '720p', '480p', 'SD', 'telecine', 'telesync', 'cam'];
const _switcherQualityLabels = {
  '4K': '4K UHD',
  '1080p': '1080p',
  '720p': '720p',
  '480p': '480p',
  'SD': 'SD',
  'telecine': 'Telecine',
  'telesync': 'Telesync',
  'cam': 'CAM',
};

class StreamSwitcherSheet extends StatefulWidget {
  const StreamSwitcherSheet({
    required this.item,
    required this.videoType,
    required this.videoId,
    required this.currentPosition,
    required this.current,
    required this.onSwitch,
    this.seriesTitle,
    this.seasonNumber,
    this.episodeNumber,
  });

  final MediaItem item;
  final String videoType;
  final String videoId;
  final Duration currentPosition;
  final _PlaybackSource current;
  final ValueChanged<StremioSwitchChoice> onSwitch;
  final String? seriesTitle;
  final int? seasonNumber;
  final int? episodeNumber;

  @override
  State<StreamSwitcherSheet> createState() => StreamSwitcherSheetState();
}

class StreamSwitcherSheetState extends State<StreamSwitcherSheet> {
  bool _loading = true;
  bool _refreshing = false;
  List<StremioStreamOffer> _offers = const [];
  List<EmbyServerMatch> _embyMatches = const [];
  String? _resolvingKey;
  bool _torrentPanelOpen = false;
  StremioStreamOffer? _torrentOffer;

  String _qualityFilter = 'all';
  String _addonFilter = 'all';
  bool _filtersOpen = false;

  ({int? season, int? episode}) get _coords {
    int? season = widget.seasonNumber;
    int? episode = widget.episodeNumber;
    final videoId = widget.videoId.trim();
    if (videoId.contains(':')) {
      final parts = videoId.split(':');
      if (parts.length >= 3) {
        season ??= int.tryParse(parts[parts.length - 2]);
        episode ??= int.tryParse(parts[parts.length - 1]);
      }
    }
    return (season: season, episode: episode);
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = _offers.isEmpty && _embyMatches.isEmpty;
      _refreshing = !_loading;
    });
    await Future.wait<void>([_loadStreams(), _loadEmbyMatches()]);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _refreshing = false;
    });
  }

  Future<void> _loadStreams() async {
    if (widget.videoId.isEmpty) return;
    try {
      final report = await StremioAddonClient.getStreams(
        type: widget.videoType,
        videoId: widget.videoId,
      );
      if (!mounted) return;
      setState(() => _offers = report.offers);
    } catch (_) {}
  }

  Future<void> _loadEmbyMatches() async {
    if (widget.videoType == 'series' && _coords.season == null) return;
    final servers = MediaSourceSettings()
        .servers
        .where((server) => server.isConnected)
        .toList(growable: false);
    if (servers.isEmpty) return;
    try {
      final identity = embyPickerIdentity(widget.item, widget.videoId);
      final coords = _coords;
      final indexed = await embyIndexItemsForServers(servers);
      if (!mounted) return;
      final byConnection = <String, List<EmbyIndexItem>>{};
      for (final entry in indexed) {
        byConnection.putIfAbsent(entry.connectionId, () => []).add(entry);
      }
      final matches = <EmbyServerMatch>[];
      final unsynced = <EmbyServerConfig>[];
      for (final server in servers) {
        final key = server.serverId.isEmpty ? server.url : server.serverId;
        final serverItems = byConnection[key] ?? const <EmbyIndexItem>[];
        final hasIdentities = serverItems.any(
          (entry) =>
              entry.identity.tmdbId != null ||
              (entry.identity.imdbId != null && entry.identity.imdbId!.isNotEmpty) ||
              entry.identity.tvdbId != null,
        );
        final matched = serverItems.isEmpty || !hasIdentities
            ? const <EmbyIndexItem>[]
            : matchingEmbyIndexItems(
                serverItems,
                identity,
                season: coords.season,
                episode: coords.episode,
              );
        if (matched.isEmpty) {
          unsynced.add(server);
          continue;
        }
        for (final item in matched) {
          matches.add(
            EmbyServerMatch(
              server: server,
              item: embyIndexItemToLibraryItem(item),
            ),
          );
        }
      }
      if (unsynced.isNotEmpty) unawaited(ensureEmbyIndexFresh());
      if (!mounted) return;
      final unique = <String, EmbyServerMatch>{};
      for (final match in matches) {
        unique['${match.server.url}:${match.item.id}'] = match;
      }
      setState(() => _embyMatches = unique.values.toList(growable: false));
    } catch (_) {}
  }

  List<StremioStreamOffer> get _qualityFiltered {
    var list = _offers;
    if (_addonFilter != 'all') {
      list = list.where((offer) => offer.addonName == _addonFilter).toList();
    }
    if (_qualityFilter != 'all') {
      list = list
          .where((offer) => _switcherQualityKey(offer) == _qualityFilter)
          .toList();
    }
    return list;
  }

  List<StremioStreamOffer> get _sorted {
    final list = _qualityFiltered;
    // Harbor: sort by host match when a current source exists.
    final current = widget.current;
    final hasIdentity = (current.infoHash?.isNotEmpty ?? false) ||
        (current.url?.isNotEmpty ?? false);
    final entries = list
        .map((offer) => (offer, _scoreSourceMatch(offer, current)))
        .toList(growable: false);
    entries.sort((a, b) => b.$2.compareTo(a.$2));
    if (hasIdentity) return [for (final entry in entries) entry.$1];
    return list;
  }

  List<StremioSwitchRowData> get _rows {
    final current = widget.current;
    final rows = <StremioSwitchRowData>[];
    // Current playing source row (Harbor SwitcherRow isCurrent).
    if (current.url?.isNotEmpty == true) {
      rows.add(
        StremioSwitchRowData(
          isCurrent: true,
          headline: _stripFlagEmoji(
            current.sourceTitle ?? current.fileName ?? widget.item.title,
          ),
          addonName: current.addonName ?? current.sourceType,
          badges: current.statsUrl != null
              ? const ['torrent']
              : const <String>[],
          languages: const [],
          match: null,
        ),
      );
    }
    for (final offer in _sorted) {
      final isCurrent = _isCurrentStream(
        offer,
        current.url ?? '',
        current.infoHash,
        current.fileIndex,
      );
      final badges = harborStreamBadges(offer);
      final match = isCurrent
          ? null
          : _matchBadge(_scoreSourceMatch(offer, current));
      rows.add(
        StremioSwitchRowData(
          offer: offer,
          isCurrent: isCurrent,
          headline: _stripFlagEmoji(
            offer.name.trim().isNotEmpty ? offer.name : offer.addonName,
          ),
          addonName: offer.addonName,
          description: _stripFlagEmoji(offer.description.trim()),
          badges: badges,
          languages: parseStreamLanguages('${offer.name} ${offer.description}'),
          match: match,
        ),
      );
    }
    // Emby server copies (Harbor home-server rows).
    for (final match in _embyMatches) {
      rows.add(
        StremioSwitchRowData(
          embyMatch: match,
          headline: match.item.name,
          addonName: match.server.name.isNotEmpty ? match.server.name : 'Local Server',
          badges: const <String>[],
          languages: const [],
          match: null,
        ),
      );
    }
    return rows;
  }

  Future<void> _pick(StremioSwitchRowData row) async {
    final current = widget.current;
    if (row.isCurrent) return;
    if (row.offer == null && row.embyMatch != null) {
      final match = row.embyMatch!;
      setState(() => _resolvingKey = 'emby');
      try {
        final client = EmbyClient(match.server);
        final playback = await client.beginPlayback(
          match.item,
          startPosition: widget.currentPosition,
        );
        try {
          await client.reportPlaybackStart(playback);
        } catch (_) {}
        if (!mounted) return;
        Navigator.of(context).pop();
        widget.onSwitch(
          StremioSwitchChoice(
            url: playback.streamUri.toString(),
            headers: client.headers,
            sourceType: 'emby',
            addonName: row.addonName,
            title: row.headline,
            embyServerUrl: match.server.url,
            embyItemId: match.item.id,
            onProgress: (position, duration, paused) =>
                client.reportPlaybackProgress(playback, position, paused: paused),
            onStopped: (position, duration) =>
                client.reportPlaybackStopped(playback, position),
          ),
        );
      } catch (error) {
        if (!mounted) return;
        setState(() => _resolvingKey = null);
        showAppToast(context, 'Could not start server playback: $error', error: true);
      }
      return;
    }
    final offer = row.offer!;
    final key = _switcherStreamKey(offer);
    if (offer.isTorrent) {
      // Torrent sources resolve through the torrent file panel, exactly
      // like the main picker does.
      setState(() {
        _torrentOffer = offer;
        _torrentPanelOpen = true;
        _resolvingKey = null;
      });
      return;
    }
    if (_isCurrentStream(offer, current.url ?? '', current.infoHash, current.fileIndex)) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _resolvingKey = key);
    // Harbor onSwitchStream: brief resolving state, then the player loads
    // the new url in place and seeks back to the current position.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!mounted) return;
    _resolveWith(
      StremioSwitchChoice(
        url: offer.url ?? '',
        headers: offer.headers,
        sourceType: 'direct',
        infoHash: offer.infoHash,
        fileIndex: offer.fileIdx,
        fileName: offer.filename,
        fileSize: offer.videoSize,
        videoHash: offer.videoHash,
        addonName: offer.addonName,
        title: offer.name,
      ),
      row: row,
    );
  }

  void _resolveWith(StremioSwitchChoice choice, {StremioSwitchRowData? row}) {
    if (choice.url.isEmpty) {
      setState(() => _resolvingKey = null);
      showAppToast(context, 'This copy needs its url resolved first.', error: true);
      return;
    }
    Navigator.of(context).pop();
    widget.onSwitch(choice);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: HeldMenuSurface(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildHeader(rows.length),
            const Divider(height: 1, color: Colors.white10),
            Flexible(child: _buildBody(rows)),
            const Divider(height: 1, color: Colors.white10),
            _buildFooter(),
          ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(int count) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 14, 10),
    child: Row(
      children: [
        IconButton(
          onPressed: _refreshing ? null : _load,
          icon: _refreshing
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white70),
                )
              : const HarborIcon(HarborIcons.refresh_rounded, size: 19, color: Colors.white60),
          tooltip: 'Refresh sources',
        ),
        Text(
          _refreshing
              ? 'Refreshing…'
              : _loading
                  ? 'Looking for sources…'
                  : '$count sources',
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        // Harbor FiltersMenu (quality / addon).
        _buildFiltersButton(),
        IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const HarborIcon(HarborIcons.close_rounded, size: 18, color: Colors.white60),
          tooltip: 'Close',
        ),
      ],
    ),
  );

  Widget _buildFiltersButton() {
    final qualityOptions = <String>{'all'};
    for (final offer in _offers) {
      qualityOptions.add(_switcherQualityKey(offer));
    }
    final addonOptions = <String>{'all', for (final offer in _offers) offer.addonName};
    return Builder(
      builder: (pillContext) => BouncyButton(
      scaleFactor: .95,
      onTap: () {
        unawaited(
          showHeldContextMenu<String>(
            pillContext,
            belowAnchor: true,
            items: [
              for (final option in _switcherQualityOrder.where(
                qualityOptions.contains,
              ))
                SpringMenuItem(
                  'q:$option',
                  _switcherQualityLabels[option] ?? option,
                  _qualityFilter == option
                      ? HarborIcons.check_rounded
                      : HarborIcons.high_quality_outlined,
                  accent: _qualityFilter == option,
                ),
              for (final option in addonOptions)
                SpringMenuItem(
                  'a:$option',
                  option == 'all' ? 'All add-ons' : option,
                  _addonFilter == option
                      ? HarborIcons.check_rounded
                      : HarborIcons.extension_outlined,
                  accent: _addonFilter == option,
                ),
            ],
          ).then((value) {
            if (value == null) return;
            if (value.startsWith('q:')) {
              setState(() => _qualityFilter = value.substring(2));
            } else if (value.startsWith('a:')) {
              setState(() => _addonFilter = value.substring(2));
            }
          }),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: HarborIcon(
          HarborIcons.tune_rounded,
          size: 19,
          color: _qualityFilter != 'all' || _addonFilter != 'all'
              ? cyanColor
              : Colors.white60,
        ),
      ),
      ),
    );
  }


  Widget _buildBody(List<StremioSwitchRowData> rows) {
    if (_torrentPanelOpen && _torrentOffer != null) {
      return StremioTorrentFilePickerPanel(
        offer: _torrentOffer!,
        downloadMode: false,
        onBack: () => setState(() {
          _torrentPanelOpen = false;
          _torrentOffer = null;
        }),
        onClose: () => Navigator.of(context).pop(),
        onSelected: (source) {
          Navigator.of(context).pop();
          widget.onSwitch(
            StremioSwitchChoice(
              url: source.url,
              sourceType: 'torrent',
              infoHash: source.infoHash,
              fileIndex: source.fileIndex,
              trackers: source.trackers,
              fileName: source.fileName,
              fileSize: source.fileSize,
              statsUrl: source.statsUrl,
              videoHash: source.videoHash,
              addonName: _torrentOffer?.addonName,
              title: _torrentOffer?.name,
            ),
          );
        },
      );
    }
    if (_loading && rows.length <= 1) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 56),
        child: Center(
          child: SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: cyanColor),
          ),
        ),
      );
    }
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Center(
          child: Text(
            'No sources loaded for this title yet.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .5),
              fontSize: 13.5,
            ),
          ),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(vertical: 6),
      itemCount: rows.length,
      separatorBuilder: (_, _) => Divider(
        height: 1,
        color: Colors.white.withValues(alpha: .05),
      ),
      itemBuilder: (context, index) {
        final row = rows[index];
        return _SwitcherRowTile(
          row: row,
          resolving: _resolvingKey != null &&
              row.offer != null &&
              _resolvingKey == _switcherStreamKey(row.offer!),
          onPick: () => unawaited(_pick(row)),
        );
      },
    );
  }

  Widget _buildFooter() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
    child: Row(
      children: [
        HarborIcon(HarborIcons.mouse_rounded, size: 14, color: Colors.white.withValues(alpha: .4)),
        const SizedBox(width: 8),
        Text(
          'Click any source to swap in place',
          style: TextStyle(
            color: Colors.white.withValues(alpha: .4),
            fontSize: 12,
          ),
        ),
      ],
    ),
  );
}

class StremioSwitchRowData {
  const StremioSwitchRowData({
    this.offer,
    this.embyMatch,
    this.isCurrent = false,
    required this.headline,
    required this.addonName,
    this.description = '',
    this.badges = const [],
    this.languages = const [],
    this.match,
  });

  final StremioStreamOffer? offer;
  final EmbyServerMatch? embyMatch;
  final bool isCurrent;
  final String headline;
  final String addonName;
  final String description;
  final List<String> badges;
  final List<String> languages;
  final String? match; // 'same' | 'close' | null
}

class _SwitcherRowTile extends StatelessWidget {
  const _SwitcherRowTile({
    required this.row,
    required this.resolving,
    required this.onPick,
  });

  final StremioSwitchRowData row;
  final bool resolving;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final interactive = !row.isCurrent && !resolving;
    final anchor = row.badges.isEmpty ? null : row.badges.first;
    final secondary = row.badges.skip(1).toList(growable: false);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: interactive ? onPick : null,
        child: Container(
          color: row.isCurrent ? cyanColor.withValues(alpha: .06) : Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (row.isCurrent)
                Container(
                  width: 3,
                  height: 38,
                  margin: const EdgeInsets.only(right: 14),
                  decoration: BoxDecoration(
                    color: cyanColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                )
              else
                const SizedBox(width: 17),
              // Harbor SwitcherRow: the add-on's brand logo leads every row
              // (local rows carry the local-files logo, server rows Emby's).
              HarborAddonLogo(
                addonId: row.offer?.sources.join(' ') ??
                    (row.embyMatch != null ? 'emby' : 'local-files'),
                addonName: row.addonName,
                size: 36,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.headline.isEmpty
                          ? (row.offer != null
                                ? (row.offer!.addonName.isNotEmpty
                                      ? row.offer!.addonName
                                      : 'Source')
                                : row.addonName)
                          : row.headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    if (row.description.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        row.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.25,
                          color: Colors.white.withValues(alpha: .55),
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      row.addonName.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .8,
                        color: Colors.white.withValues(alpha: .38),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Harbor HostMatchChip (match vs the playing source).
                      if (row.match != null)
                        Container(
                          margin: const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: row.match == 'same'
                                ? cyanColor.withValues(alpha: .15)
                                : Colors.white.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: row.match == 'same'
                                  ? cyanColor.withValues(alpha: .30)
                                  : Colors.white.withValues(alpha: .12),
                            ),
                          ),
                          child: Text(
                            row.match == 'same' ? 'SAME FILE' : 'CLOSE MATCH',
                            style: TextStyle(
                              color: row.match == 'same'
                                  ? cyanColor
                                  : Colors.white.withValues(alpha: .55),
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: .8,
                            ),
                          ),
                        ),
                      // Harbor switcher rows: flag stack beside the badges.
                      if (row.languages.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: HarborFlagStack(
                            languages: row.languages.take(3).toList(),
                            max: 3,
                            height: 12,
                          ),
                        ),
                      if (anchor != null && anchor != 'no-label')
                        HarborFormatBadge(anchor, size: 'sm'),
                      for (final badge in secondary)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Opacity(
                            opacity: .65,
                            child: HarborFormatBadge(badge, size: 'xs'),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (row.isCurrent)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: cyanColor.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _EqualizerBars(),
                          const SizedBox(width: 6),
                          Text(
                            'NOW PLAYING',
                            style: TextStyle(
                              color: cyanColor,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                    )
                  else if (resolving)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white54),
                    )
                  else
                    HarborIcon(
                      HarborIcons.play_arrow_rounded,
                      size: 16,
                      color: Colors.white.withValues(alpha: .4),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Harbor Equalizer: three pulsing bars for the "Now playing" chip.
class _EqualizerBars extends StatefulWidget {
  @override
  State<_EqualizerBars> createState() => _EqualizerBarsState();
}

class _EqualizerBarsState extends State<_EqualizerBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat();

  static const _heights = [6.0, 10.0, 8.0];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var index = 0; index < _heights.length; index++)
          Container(
            width: 2.5,
            margin: const EdgeInsets.only(right: 2),
            height: 1 +
                (_heights[index] - 1) *
                    (0.55 + 0.45 * (0.5 + 0.5 *
                        _wave(index, _controller.value))),
            decoration: BoxDecoration(
              color: cyanColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
      ],
    ),
  );

  double _wave(int index, double phase) {
    final shifted = (phase + index * .18) % 1.0;
    return 0.5 - 0.5 * math.cos(2 * math.pi * shifted);
  }
}
