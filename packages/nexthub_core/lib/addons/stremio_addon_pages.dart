part of 'addons.dart';

const MethodChannel torrentServerChannel = MethodChannel(
  'com.example.nexthub/torrent_server',
);

/// Harbor settings.streamFilterLevel: "strict" | "balanced" | "off".
/// Strict (Harbor's default) runs every trust check; balanced keeps the
/// checks that are not strict-gated; off disables the filter entirely.
final ValueNotifier<String> streamFilterLevelNotifier = ValueNotifier('strict');


String? fileNameFromUrl(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || uri.pathSegments.isEmpty) return null;
  final name = uri.pathSegments.last.trim();
  return name.isEmpty ? null : name;
}


Future<void> openStremioStreamPicker(
  BuildContext context,
  MediaItem item, {
  required String videoType,
  required String? videoId,
  LocalVideoEntry? localEntry,
  String? subtitleTrackId,
  String? externalSubtitlePath,
  String? externalSubtitleName,
  String? serverSearchTitle,
  int? serverSeasonNumber,
  int? serverEpisodeNumber,
  Duration initialPosition = Duration.zero,
  double? resumeFraction,
  EmbyServerMatch? preferredEmbyMatch,
  WatchProgressEntry? resumeProgress,
  bool autoResumeSingleSource = false,
  bool downloadMode = false,
  bool compact = false,
}) async {
  final local =
      localEntry ??
      ((videoType == 'series' &&
              serverSeasonNumber != null &&
              serverEpisodeNumber != null)
          ? LocalLibraryManager().findEpisode(
              serverSearchTitle ?? item.title,
              serverSeasonNumber,
              serverEpisodeNumber,
            )
          : LocalLibraryManager().findFor(item));
  final hasConnectedEmby = MediaSourceSettings().servers.any(
    (server) => server.isConnected,
  );
  // The addon search keys on the IMDb id. Items without a TMDB id (watch
  // entries imported from a tracker, add-on metas) resolve their identity
  // first — Harbor never opens a picker without a meta identity.
  if (videoId == null || videoId!.trim().isEmpty) {
    if (item.id > 0) {
      try {
        final type = item.isSeries ? 'tv' : 'movie';
        final response = await http
            .get(
              Uri.https(
                'api.themoviedb.org',
                '/3/$type/${item.id}/external_ids',
                {'api_key': tmdbApiKey},
              ),
            )
            .timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final data = json.decode(response.body) as Map<String, dynamic>;
          final imdb = data['imdb_id']?.toString();
          if (imdb != null && imdb.isNotEmpty) videoId = imdb;
        }
      } catch (_) {}
    } else {
      final resolution = await TmdbIdentity.forItem(item);
      final imdb = resolution?.imdbId;
      if (imdb != null && imdb.isNotEmpty) videoId = imdb;
    }
  }
  // Harbor play flow. "Where Play looks first" + "When you press Play"
  // decide whether Play asks (the compact choose-where card) or goes
  // straight to a source kind; the resume settings decide how progress is
  // picked up. Callers that already carry progress (continue-watching,
  // menus) skip the prompt — those have already decided to resume.
  await HarborPlayFlowSettings.instance.ensureLoaded();
  final flow = HarborPlayFlowSettings.instance;
  final resumeEntry =
      resumeProgress ?? WatchProgressManager().findForItem(item);
  var resumeDecided = false;
  if (!downloadMode && resumeEntry != null) {
    final fraction = resumeEntry.progress.clamp(0.0, 1.0);
    if (fraction >= .8) {
      // Harbor: anything watched past 80% always restarts.
      initialPosition = Duration.zero;
      resumeFraction = null;
    } else if (fraction > .004) {
      if (!flow.resumeWhereLeftOff.value) {
        initialPosition = Duration.zero;
        resumeFraction = null;
      } else if (flow.askResumeStartOver.value) {
        final decision = await showHarborResumePrompt(
          context,
          item: item,
          entry: resumeEntry,
        );
        if (decision == null) return;
        resumeDecided = true;
        if (decision == HarborResumeDecision.resume) {
          if ((resumeEntry.remoteProgress ?? 0) > 0) {
            resumeFraction = resumeEntry.remoteProgress;
            initialPosition = Duration.zero;
          } else {
            initialPosition = Duration(seconds: resumeEntry.positionSeconds);
          }
        } else {
          initialPosition = Duration.zero;
          resumeFraction = null;
        }
      } else if (resumeProgress == null) {
        // No prompt wanted: pick up at the saved spot.
        if ((resumeEntry.remoteProgress ?? 0) > 0) {
          resumeFraction = resumeEntry.remoteProgress;
          initialPosition = Duration.zero;
        } else {
          initialPosition = Duration(seconds: resumeEntry.positionSeconds);
        }
      }
    }
  }
  // Where Play looks first: ask (the card) or go straight to a source kind.
  // After a Resume / Start Over decision the compact choose-where card
  // still comes up — the decision only fixed the position. The compact
  // card only shows when there is a device or home-server source to
  // choose; addon-only titles go straight to the full picker.
  var wantsCard =
      resumeDecided ||
      flow.pressPlay.value == 'pick_a_source' ||
      flow.wherePlayLooksFirst.value == 'ask_every_time';
  if (wantsCard && local == null && !hasConnectedEmby) wantsCard = false;
  if (!downloadMode && !wantsCard) {
    final first = flow.wherePlayLooksFirst.value;
    if (first == 'prefer_device' && local != null) {
      await _playPickedSource(
        context,
        item,
        local.location,
        subtitleTrackId: subtitleTrackId,
        externalSubtitlePath: externalSubtitlePath,
        externalSubtitleName: externalSubtitleName,
        subtitleType: videoType,
        subtitleVideoId: videoId,
        subtitleFileName: local.fileName,
        subtitleFileSize: local.sizeBytes,
        initialPosition: initialPosition,
        initialPositionFraction: resumeFraction,
      );
      return;
    }
    // Online streams and home servers need the picker's loaders to rank
    // their sources; fall back to the card when they are not available.
    if (first == 'prefer_home_server' &&
        !MediaSourceSettings().servers.any((server) => server.isConnected)) {
      wantsCard = true;
    }
  }
  if (downloadMode && MediaSourceSettings().stremioAddons.isEmpty) {
    showAppToast(
      context,
      'Add a Stremio add-on to choose a torrent download.',
      error: true,
    );
    return;
  }
  if (!downloadMode &&
      MediaSourceSettings().stremioAddons.isEmpty &&
      local != null &&
      !hasConnectedEmby) {
    await _playPickedSource(
      context,
      item,
      local.location,
      subtitleTrackId: subtitleTrackId,
      externalSubtitlePath: externalSubtitlePath,
      externalSubtitleName: externalSubtitleName,
      subtitleType: videoType,
      subtitleVideoId: videoId,
      subtitleFileName: local.fileName,
      subtitleFileSize: local.sizeBytes,
      initialPosition: initialPosition,
      initialPositionFraction: resumeFraction,
    );
    return;
  }
  if (MediaSourceSettings().stremioAddons.isEmpty &&
      local == null &&
      !hasConnectedEmby) {
    showAppToast(
      context,
      'Add a Stremio add-on to choose a torrent download.',
      error: true,
    );
    return;
  }
  if ((videoId == null || videoId.trim().isEmpty) && downloadMode) {
    showAppToast(
      context,
      '\u062a\u0639\u0630\u0631 \u062a\u062d\u062f\u064a\u062f IMDb ID \u0644\u0647\u0630\u0627 \u0627\u0644\u0639\u0646\u0648\u0627\u0646.',
      error: true,
    );
    return;
  }
  // Harbor presentation: phones open the picker as the slide-up bottom
  // sheet (same entrance as the episode details sheet); tablets/TV keep
  // the centered card, matching the episode sheet's wide layout.
  Future<void> Function() present = () async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      useSafeArea: true,
      builder: (_) => _StremioStreamPickerSheet(
        item: item,
        videoType: videoType,
        videoId: videoId ?? '',
        localEntry: local,
        serverSearchTitle: serverSearchTitle ?? item.title,
        serverSeasonNumber: serverSeasonNumber,
        serverEpisodeNumber: serverEpisodeNumber,
        initialPosition: initialPosition,
        resumeFraction: resumeFraction,
        preferredEmbyMatch: preferredEmbyMatch,
        resumeProgress: resumeProgress,
        subtitleTrackId: subtitleTrackId,
        externalSubtitlePath: externalSubtitlePath,
        externalSubtitleName: externalSubtitleName,
        downloadMode: downloadMode,
        compact: compact || (!downloadMode && wantsCard),
      ),
    );
  };
  if (!tabletTvLayoutIsActive(context)) {
    present = () async {
      await showModalBottomSheet<void>(
        // Present on the nested navigator: from the tab content (or a
        // root dialog) the context's nearest navigator is the root, and
        // a root-level sheet would cover the floating nav.
        context: nestedAppNavKey.currentContext ?? context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _StremioStreamPickerSheet(
          item: item,
          videoType: videoType,
          videoId: videoId ?? '',
          localEntry: local,
          serverSearchTitle: serverSearchTitle ?? item.title,
          serverSeasonNumber: serverSeasonNumber,
          serverEpisodeNumber: serverEpisodeNumber,
          initialPosition: initialPosition,
          resumeFraction: resumeFraction,
          preferredEmbyMatch: preferredEmbyMatch,
          resumeProgress: resumeProgress,
          subtitleTrackId: subtitleTrackId,
          externalSubtitlePath: externalSubtitlePath,
          externalSubtitleName: externalSubtitleName,
          downloadMode: downloadMode,
          compact: compact || (!downloadMode && wantsCard),
          asSheet: true,
        ),
      );
    };
  }
  await present();
}

Future<void> _playPickedSource(
  BuildContext context,
  MediaItem item,
  String url, {
  Map<String, String> headers = const {},
  bool stopTorrentServerOnClose = false,
  String? subtitleTrackId,
  String? externalSubtitlePath,
  String? externalSubtitleName,
  String? subtitleType,
  String? subtitleVideoId,
  String? subtitleFileName,
  int? subtitleFileSize,
  String? subtitleVideoHash,
  Duration initialPosition = Duration.zero,
  double? initialPositionFraction,
}) async {
  await Navigator.of(context, rootNavigator: true).push(
    createInstantPlayerRoute(
      PlayerPage(
        item: item,
        mediaUrl: url,
        sourceHeaders: headers,
        stopTorrentServerOnClose: stopTorrentServerOnClose,
        initialSubtitleTrackId: subtitleTrackId,
        externalSubtitlePath: externalSubtitlePath,
        externalSubtitleName: externalSubtitleName,
        subtitleType: subtitleType,
        subtitleVideoId: subtitleVideoId,
        subtitleFileName: subtitleFileName,
        subtitleFileSize: subtitleFileSize,
        subtitleVideoHash: subtitleVideoHash,
        initialPosition: initialPosition,
        initialPositionFraction: initialPositionFraction,
        watchKey: watchProgressKey(item, videoId: subtitleVideoId),
        watchVideoId: subtitleVideoId,
        watchSourceType: 'local',
        watchFileName: subtitleFileName,
      ),
    ),
  );
}

class _StremioStreamPickerSheet extends StatefulWidget {
  const _StremioStreamPickerSheet({
    required this.item,
    required this.videoType,
    required this.videoId,
    required this.localEntry,
    required this.serverSearchTitle,
    required this.serverSeasonNumber,
    required this.serverEpisodeNumber,
    required this.initialPosition,
    this.resumeFraction,
    required this.preferredEmbyMatch,
    required this.resumeProgress,
    required this.subtitleTrackId,
    required this.externalSubtitlePath,
    required this.externalSubtitleName,
    required this.downloadMode,
    this.compact = false,
    this.asSheet = false,
  });

  final MediaItem item;
  final String videoType;
  final String videoId;
  final LocalVideoEntry? localEntry;
  final String serverSearchTitle;
  final int? serverSeasonNumber;
  final int? serverEpisodeNumber;
  final Duration initialPosition;
  final double? resumeFraction;
  final EmbyServerMatch? preferredEmbyMatch;
  final WatchProgressEntry? resumeProgress;
  final String? subtitleTrackId;
  final String? externalSubtitlePath;
  final String? externalSubtitleName;
  final bool downloadMode;

  /// Harbor's compact "Choose where to watch" card: device, home servers
  /// and a browse-into-addons row, in the held-menu look.
  final bool compact;

  /// Present as the slide-up bottom sheet (phone) instead of the
  /// centered dialog card; matches the episode details sheet.
  final bool asSheet;

  @override
  State<_StremioStreamPickerSheet> createState() =>
      StremioStreamPickerSheetState();
}

class StremioStreamPickerSheetState extends State<_StremioStreamPickerSheet> {
  late bool _compact = widget.compact;
  StremioAddonLoadReport? _report;
  bool _loading = true;
  String? _loadingOffer;
  StremioStreamOffer? _activeTorrentOffer;
  List<EmbyServerMatch> _embyMatches = const [];
  bool _loadingEmbyMatches = false;
  bool _directResolving = false;
  // Compact picker top-level choice: 'all' | 'direct'.
  String _pickerSection = 'all';

  /// Harbor LocalStreamList: every local version of this title on disk.
  List<LocalVideoEntry> _localVersions = const [];
  bool _sourceOptionsLoaded = false;
  final Map<String, String?> _offerFilters = {};

  /// Cinemeta-style language-independent title for the trust pipeline.
  String? _trustEnglishTitle;

  /// The imdb id for this title, resolved from a tmdb-only video id
  /// (tmdb:movie:986056) through the identity cache. Add-ons and the direct
  /// servers speak imdb — a tmdb id queries nothing.
  String? _pickerImdbId;

  @override
  void initState() {
    super.initState();
    // The sheet is a modal with its own scrollable: its rows must not
    // fold the nav, and the bar reads in its expanded shape while open.
    bitNavFoldExpand();
    bitNavFoldSuspended.value++;
    unawaited(_loadInitialSourceOptions());
    unawaited(_loadPickerMeta());
    unawaited(_loadLocalVersions());
    // Server health flips rows between Checking…/Offline/available.
    MediaServerHealthStore().version.addListener(_onHealthChanged);
  }


  @override
  void dispose() {
    bitNavFoldSuspended.value--;
    MediaServerHealthStore().version.removeListener(_onHealthChanged);
    super.dispose();
  }


  /// Harbor FACET_DIMS option order.
  static const Map<String, List<String>> _facetOrder = {
    'Resolution': ['4K', '1080p', '720p', 'SD'],
    'Source': ['Remux', 'BluRay', 'WEB-DL', 'WEBRip', 'HDTV', 'CAM'],
    'Codec': ['HEVC', 'AV1', 'AVC'],
    'HDR': ['HDR', 'SDR'],
    'Audio': ['Atmos', 'TrueHD', 'DTS-HD', 'DTS', 'DD+'],
    'Availability': ['Direct', 'P2P'],
  };


  static const Set<String> _harborTrustedGroups = {
    'FRDS',
    'FRAMESTOR',
    'FORM',
    'EVO',
    'RARBG',
    'ETHEL',
    'FLUX',
    'QXR',
    'MEGUSTA',
    'ION10',
    'PSA',
    'AMIABLE',
    'GALAXYRG',
    'WEBDV',
    'RZEROX',
    'SIC',
    'TGX',
    'NTB',
    'NTG',
    'TEPES',
    'GECKOS',
    'SUCCESSFULCRAB',
    'SUBSPLEASE',
    'ERAI',
    'ERAIRAWS',
    'JUDAS',
    'ASW',
    'EMBER',
    'ANE',
    'CLEO',
    'BEATRICERAWS',
    'AKIHITO',
    'VODES',
    'NANDESUKA',
    'SMOL',
    'TENRAISENSEI',
    'GST',
    'ANIMEKAIZOKU',
    'REINFORCE',
    'RAWS',
    'OZR',
    'PURGATORY',
    'SHK',
    'KOTUWA',
    'KIRION',
    'COMMIE',
    'DAMEDESUYO',
    'MTBB',
    'GJM',
    'SOFCJ',
  };


  /// Harbor pipeline.ts buildPartial: merge+dedupe per addon, parse each
  /// stream, applyTrust, then rescue corroborated high-res leaks back into
  /// the ranked list. Ranking itself stays nexthub's rankAndPick port.
  // Lazy/memo layer: the picker's build reads _visibleOffers many times
  // per frame and the dedupe + trust-parse + rank pass is O(n); it only
  // reruns when the report, the download filter or the safety level
  // changes. Every layout (harbor, nexthub, stremio) shares this cache.
  int? _visibleOffersMemoKey;
  List<StremioStreamOffer> _visibleOffersMemo = const [];


  @override
  Widget build(BuildContext context) {
    final offer = _activeTorrentOffer;
    if (offer == null && _compact) {
      return _buildChooseWhereCard(asSheet: widget.asSheet);
    }
    final fullBody = Column(
      children: [
        // The torrent file panel carries its own back/close header; the
        // compact shell header only fronts the source list.
        if (offer == null) ...[
          _pickerCompactHeader(),
          Container(height: .5, color: heldMenuSeparator),
          const SizedBox(height: 4),
        ],
        Expanded(
          child: offer == null
              ? ValueListenableBuilder<String>(
                  valueListenable: _pickerLayoutNotifier,
                  builder: (context, _, _) => _buildSourcePicker(),
                )
              : StremioTorrentFilePickerPanel(
                  offer: offer,
                  downloadMode: widget.downloadMode,
                  onBack: _backToSources,
                  onClose: _closePicker,
                  onSelected: (source) {
                    if (widget.downloadMode) {
                      unawaited(_downloadTorrentFile(source));
                    } else {
                      _openPlayerForOffer(
                        offer,
                        source.url,
                        torrentStatsUrl: source.statsUrl,
                        subtitleFileName: source.fileName,
                        subtitleFileSize: source.fileSize,
                        subtitleVideoHash: source.videoHash,
                        torrentSource: source,
                      );
                    }
                  },
                ),
        ),
      ],
    );
    if (!widget.asSheet) {
      return subtitlePopupSurface(
        context,
        heightFactor: .8,
        maxHeight: 4000,
        width: 460,
        child: fullBody,
      );
    }
    return _pickerSheetChrome(fullBody, expanded: true);
  }


  // ---------------------------------------------------------------------------
  // Harbor-style source picker (ported from Harbor 1.0.3-beta play-picker):
  // nav + header → cinematic loader → local/emby rows → primary card →
  // "Switch quality" tier strip → "All sources" drawer.
  // ---------------------------------------------------------------------------

  static const List<String> _tierOrder = [
    '4K_DV',
    '4K_HDR',
    '4K',
    '1440p',
    '1080p_HDR',
    '1080p',
    '720p',
    'SD',
    'ROUGH',
  ];

  String? _selectedTier;
  bool _drawerOpen = false;
  String _drawerAddonFilter = 'all';
  bool _overviewExpanded = false;
  String? _pickerEpisodeName;
  String? _pickerEpisodeOverview;
  String? _pickerEpisodeStill;
  String? _pickerLogoUrl;
  String? _pickerEyebrow;
  bool _pickerMetaLoaded = false;


  /// Probed badge tokens per local file location (Harbor descriptor inputs).
  final Map<String, String> _localProbeBadges = {};


  List<String> get _populatedTiers {
    final tiers = <String>[];
    for (final offer in _visibleOffers) {
      final tier = _tierForOffer(offer);
      if (!tiers.contains(tier)) tiers.add(tier);
    }
    tiers.sort(
      (a, b) => _tierOrder.indexOf(a).compareTo(_tierOrder.indexOf(b)),
    );
    return tiers;
  }

  StremioStreamOffer? get _currentPick {
    final offers = _visibleOffers;
    if (offers.isEmpty) return null;
    final tier = _selectedTier;
    if (tier != null) {
      final match = offers
          .where((offer) => _tierForOffer(offer) == tier)
          .firstOrNull;
      if (match != null) return match;
    }
    return offers.first;
  }

  Map<String, int> get _drawerAddonOptions {
    final counts = <String, int>{};
    for (final offer in _visibleOffers) {
      counts[offer.addonName] = (counts[offer.addonName] ?? 0) + 1;
    }
    return counts;
  }

  List<StremioStreamOffer> get _drawerOffers {
    final offers = _visibleOffers;
    if (_drawerAddonFilter == 'all') return offers;
    return offers
        .where((offer) => offer.addonName == _drawerAddonFilter)
        .toList(growable: false);
  }


  String _stremioAddonFilter = 'all';

  /// Nexthub layout: the source picked from the list, shown in the hero card.
  StremioStreamOffer? _nexthubSelectedOffer;

  /// Active picker layout: harbor | stremio | nexthub.
  String get _pickerLayout {
    if (widget.downloadMode) return 'stremio';
    final value = _pickerLayoutNotifier.value;
    return value == 'stremio' || value == 'nexthub' ? value : 'harbor';
  }

  bool get _useStremioLayout => _pickerLayout != 'harbor';

  /// Harbor addonInstanceKey: offers grouped per add-on.
  List<StremioStreamOffer> get _stremioAddonFiltered =>
      _stremioAddonFilter == 'all'
      ? _visibleOffers
      : _visibleOffers
            .where((offer) => offer.addonName == _stremioAddonFilter)
            .toList(growable: false);

  /// Harbor StremioLayout visibleStreams: filtered rows in Harbor's order —
  /// instant offers first, then add-on order, then seeders.
  int? _stremioRowsMemoKey;
  List<StremioStreamOffer> _stremioRowsMemo = const [];

  List<StremioStreamOffer> get _stremioVisibleRows {
    final base = _stremioAddonFiltered;
    final filtersKey = _offerFilters.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final memoKey = Object.hash(
      identityHashCode(_visibleOffersMemo),
      _stremioAddonFilter,
      [for (final entry in filtersKey) '${entry.key}=${entry.value}'],
    );
    if (memoKey == _stremioRowsMemoKey) return _stremioRowsMemo;
    final addonOrder = MediaSourceSettings().stremioAddons;
    String hostOf(String url) =>
        RegExp(r'^(?:https?:\/\/)?([^\/\?]+)').firstMatch(url)?.group(1) ?? url;
    int addonRank(StremioStreamOffer offer) {
      final name = offer.addonName.toLowerCase();
      for (var i = 0; i < addonOrder.length; i++) {
        final host = hostOf(addonOrder[i]).toLowerCase();
        if (host.startsWith('www.')) {
          final stripped = host.substring(4);
          if (name.contains(stripped.split('.')[0])) return i;
        }
        if (name.contains(host.split('.')[0])) return i;
      }
      return 9999;
    }

    bool isInstant(StremioStreamOffer offer) {
      if (_isDirectServerOffer(offer)) return true;

      final haystack = '${offer.name} ${offer.description}'.toLowerCase();
      return RegExp(r'\binstant\b').hasMatch(haystack) ||
          haystack.contains('⚡');
    }

    final rows = base
        .where((offer) => _matchesFacets(offer, _offerFilters))
        .toList();
    if (rows.length > 1) {
      // Sort keys computed once per pass — no regex or scoring inside the
      // comparator (that was O(n log n) recomputations per build).
      final instant = {for (final offer in rows) offer: isInstant(offer)};
      final ranks = {for (final offer in rows) offer: addonRank(offer)};
      final scores = {for (final offer in rows) offer: _offerScore(offer)};
      final direct = {
        for (final offer in rows) offer: _isDirectServerOffer(offer),
      };
      rows.sort((a, b) {
        // Direct servers sit with the local/home-server group, above the
        // add-on and torrent rows.
        final directA = direct[a]! ? 1 : 0;
        final directB = direct[b]! ? 1 : 0;
        if (directA != directB) return directB - directA;
        final instantA = instant[a]! ? 1 : 0;
        final instantB = instant[b]! ? 1 : 0;
        if (instantA != instantB) return instantB - instantA;
        final rankA = ranks[a]!;
        final rankB = ranks[b]!;
        if (rankA != rankB) return rankA - rankB;
        return scores[b]!.compareTo(scores[a]!);
      });
    }
    _stremioRowsMemoKey = memoKey;
    _stremioRowsMemo = rows;
    mdblog(
      'DS rows base=${base.length} visible=${rows.length} '
      'addonFilter=$_stremioAddonFilter filters=$_offerFilters '
      'section=$_pickerSection',
    );
    return rows;
  }


}


// ---------------------------------------------------------------------------
// Harbor source picker layout preference: 'harbor' (default) or 'stremio'.
// ---------------------------------------------------------------------------

final ValueNotifier<String> _pickerLayoutNotifier = ValueNotifier('harbor');

Future<void> loadSourcePickerPreferences(SharedPreferences preferences) async {
  final stored = preferences.getString('source_picker_layout') ?? 'harbor';
  _pickerLayoutNotifier.value = switch (stored) {
    'stremio' || 'nexthub' => stored,
    _ => 'harbor',
  };
}

Future<void> setSourcePickerLayout(String layout) async {
  final next = switch (layout) {
    'stremio' || 'nexthub' => layout,
    _ => 'harbor',
  };
  _pickerLayoutNotifier.value = next;
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString('source_picker_layout', next);
}

/// Harbor badge mapping for plain text (top-level so other pages can reuse it).
/// Harbor badge mapping for plain text (local files / Emby items).

/// Harbor resolutionBadge (top-level so other pages can reuse it).
/// Harbor resolutionBadge.
/// Harbor streamBadges port over nexthub offers; shared by the picker and
/// the player stream switcher.
final Map<StremioStreamOffer, TorrentReleaseFacts> _harborOfferFactsMemo = {};

TorrentReleaseFacts harborFactsForOffer(StremioStreamOffer offer) =>
    _harborOfferFactsMemo.putIfAbsent(
      offer,
      () => TorrentReleaseFacts.fromText('${offer.name}\n${offer.description}'),
    );

// ---------------------------------------------------------------------------
// Harbor play flow settings: ask-where-to-watch + the resume prompt.
// ---------------------------------------------------------------------------


/// Harbor's "Pick up where you left off" card, in the held-menu look:
/// eyebrow, title, watched line, progress hairline and the two pills.
Future<HarborResumeDecision?> showHarborResumePrompt(
  BuildContext context, {
  required MediaItem item,
  required WatchProgressEntry entry,
}) {
  return showDialog<HarborResumeDecision>(
    context: nestedAppNavKey.currentContext ?? context,
    barrierColor: Colors.black54,
    // Nested navigator: the resume card — and the picker it opens —
    // must not cover the floating nav.
    useRootNavigator: false,
    useSafeArea: true,
    builder: (_) => _HarborResumeCard(item: item, entry: entry),
  );
}


/// Harbor FormatBadge: the release-quality badge images from Harbor's asset
/// set, with a small text chip as a loading/error fallback.
/// Harbor AddonLogo (components/addon-logo.tsx): every known add-on gets its
/// bundled brand logo from assets/harbor/addon-logos; unknown add-ons fall
/// back to Harbor's palette gradient with the add-on's initial.
const _harborBundledAddonLogos = <String, String>{
  'torrentio': 'torrentio.png',
  'torbox': 'torbox.png',
  'realdebrid': 'realdebrid.png',
  'real debrid': 'realdebrid.png',
  'alldebrid': 'alldebrid.webp',
  'premiumize': 'premiumize.png',
  'debridlink': 'debridlink.png',
  'debrid link': 'debridlink.png',
  'comet': 'comet.png',
  'mediafusion': 'mediafusion.png',
  'aiostreams': 'aiostreams.png',
  'opensubtitles': 'opensubtitles.png',
  'anime-kitsu': 'anime-kitsu.png',
  'anime kitsu': 'anime-kitsu.png',
  'streaming-catalogs': 'streaming-catalogs.png',
  'easynews': 'easynews.png',
  'local-files': 'local-files.png',
  'org.stremio.local': 'local-files.png',
};

const _harborAddonLogoPalette = <List<Color>>[
  [Color(0xFFF97373), Color(0xFFB53B3B)],
  [Color(0xFF7EB6FF), Color(0xFF3A6FB8)],
  [Color(0xFF9D7AF6), Color(0xFF5D3EC1)],
  [Color(0xFF5AD6A4), Color(0xFF2C8C66)],
  [Color(0xFFF4B85A), Color(0xFFA76F1F)],
  [Color(0xFFEC78C9), Color(0xFFA83A8A)],
  [Color(0xFF5AD0D6), Color(0xFF1F7A85)],
  [Color(0xFFC0C8D4), Color(0xFF5E6677)],
];

/// Harbor streamBadges over a picker offer: the release line and the
/// filename parse together; the behaviorHints size feeds the confidence
/// check like its videoSize.
List<String> harborStreamBadges(StremioStreamOffer offer) =>
    harborStreamBadgesFromText(
      '${offer.name} ${offer.description} ${offer.filename ?? ''}',
      videoSize: offer.videoSize,
    );

/// The picker's alias for the shared text-badge pipeline.
List<String> stremioTextBadges(String text) => harborTextBadges(text);

String? harborAddonLogoAsset(String addonId, String addonName) {
  final id = addonId.toLowerCase();
  final name = addonName.toLowerCase();
  for (final entry in _harborBundledAddonLogos.entries) {
    final key = entry.key.toLowerCase();
    if (id.contains(key) || name.contains(key)) return entry.value;
  }
  if (RegExp(r'torbox').hasMatch(name)) return 'torbox.png';
  return null;
}


Widget _harborTextChipFallback(String kind, {required double maxWidth}) {
  final label = kind
      .replaceAll('-', ' ')
      .replaceAll('4k uhd', '4K')
      .replaceAll('hdr10 plus', 'HDR10+')
      .toUpperCase();
  return Container(
    constraints: BoxConstraints(maxWidth: maxWidth * 1.8),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: Colors.white.withValues(alpha: .12)),
    ),
    child: Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 8,
        fontWeight: FontWeight.w800,
        letterSpacing: .3,
        color: Colors.white70,
      ),
    ),
  );
}


