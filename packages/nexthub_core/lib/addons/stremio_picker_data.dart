part of 'addons.dart';

// Stream picker: data loading (streams, direct servers, Emby matches, facets).
extension _StreamPickerData on StremioStreamPickerSheetState {
  void _onHealthChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadInitialSourceOptions() async {
    await Future.wait<void>([_loadStreams(), _loadEmbyMatches()]);
    if (!mounted) return;
    _settleCompactMode();
  }

  /// Harbor: the compact choose-where card only fronts titles that have a
  /// device or home-server source. Once the local list and Emby matches
  /// have settled, an addon-only title drops out of compact mode into the
  /// full picker.
  void _settleCompactMode() {
    setState(() {
      _sourceOptionsLoaded = true;
      if (_compact && _localVersions.isEmpty && _embyMatches.isEmpty) {
        _compact = false;
      }
    });
  }

  Future<void> _loadStreams() async {
    if (widget.videoId.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    unawaited(_hydrateTrustTitle());
    // Add-ons and direct servers speak imdb: a tmdb-only video id
    // (tmdb:movie:986056) returns nothing from either. Resolve the imdb id
    // once (cached identity, instant for known titles) and query with it.
    var videoId = widget.videoId;
    if (!videoId.startsWith('tt')) {
      final resolution = await TmdbIdentity.forItem(
        widget.item,
        imdbHint: videoId,
      );
      final imdb = resolution?.imdbId;
      if (imdb != null && imdb.startsWith('tt')) {
        videoId = imdb;
        if (mounted) setState(() => _pickerImdbId = imdb);
      }
    }
    final report = await StremioAddonClient.getStreams(
      type: widget.videoType,
      videoId: videoId,
    );
    mdblog(
      'DS addon report offers=${report.offers.length} '
      'addonsQueried=${report.addonsQueried} errors=${report.errors.length}',
    );
    if (!mounted) return;
    setState(() {
      _report = report;
      _loading = false;
      final top = _visibleOffers.firstOrNull;
      _selectedTier = top == null ? null : _tierForOffer(top);
    });
    // The direct servers run after the add-on/torrent rows land so the
    // picker is never delayed by the resolver chain (7movies "servers" model:
    // each embed runs in a headless webview and yields a plain HLS/MP4 url).
    unawaited(_loadDirectServers());
  }

  /// Harbor 1:1: the stream pipeline's expected title is Cinemeta's meta.name
  /// (the original title), never the localized UI title. When the item title
  /// is Arabic (or any non-latin script), hydrate Cinemeta by imdb id (TMDB
  /// original_title as fallback) and let the rows recompute.
  Future<void> _hydrateTrustTitle() async {
    if (RegExp(r'[A-Za-z]').hasMatch(widget.item.title)) return;
    if (widget.videoId.startsWith('tt') && widget.videoId.length > 2) {
      try {
        final client = HttpClient();
        final uri = Uri.parse(
          'https://v3-cinemeta.strem.io/meta/${widget.videoType}/'
          '${widget.videoId}.json',
        );
        final request = await client.getUrl(uri);
        final response = await request.close();
        final body = await response.transform(utf8.decoder).join();
        final data = jsonDecode(body) as Map<String, dynamic>;
        client.close();
        final meta = (data['meta'] ?? const {}) as Map<String, dynamic>;
        final name = meta['name'] as String? ?? '';
        if (!mounted) return;
        if (RegExp(r'[A-Za-z]').hasMatch(name)) {
          setState(() {
            _trustEnglishTitle = name;
            _visibleOffersMemoKey = null;
            _stremioRowsMemoKey = null;
          });
          return;
        }
      } catch (_) {}
    }
    if (widget.item.id <= 0) return;
    try {
      final client = HttpClient();
      final kind = widget.item.isSeries ? 'tv' : 'movie';
      final uri = Uri.parse(
        'https://api.themoviedb.org/3/$kind/${widget.item.id}'
        '?api_key=$tmdbApiKey',
      );
      final request = await client.getUrl(uri);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      final data = jsonDecode(body) as Map<String, dynamic>;
      client.close();
      final original =
          (data['original_title'] ?? data['original_name']) as String? ?? '';
      if (!mounted || original.isEmpty) return;
      setState(() {
        _trustEnglishTitle = original;
        _visibleOffersMemoKey = null;
        _stremioRowsMemoKey = null;
      });
    } catch (_) {}
  }

  Future<void> _loadDirectServers() async {
    if (!directSourcesEnabledNotifier.value) return;
    if (widget.downloadMode) return;
    // Visible cue: the resolver chain (webview unwrap, in-page decrypt)
    // takes 10–40s per server — without a pill the picker looks "done" and
    // the direct rows arrive silently minutes later.
    if (mounted) setState(() => _directResolving = true);
    mdblog('DS direct begin enabled=${directSourcesEnabledNotifier.value}');
    // Rows surface LIVE: each server's captures merge into the report as
    // they land — no waiting for the whole 24-server chain to finish.
    final direct = <StremioStreamOffer>[];
    final mergedUrls = <String>{};
    void mergeRows() {
      if (!mounted) return;
      final current = _report;
      setState(() {
        _report = StremioAddonLoadReport(
          offers: direct.isEmpty
              ? (current?.offers ?? const [])
              : [...direct, ...?current?.offers],
          addonsQueried: current?.addonsQueried ?? 0,
          errors: current?.errors ?? const [],
        );
        _visibleOffersMemoKey = null;
        _stremioRowsMemoKey = null;
      });
    }

    Future<void> extendWith(List<DirectSourceOffer> batch) async {
      try {
        for (final offer in batch) {
          if (mergedUrls.add('${offer.server}|${offer.url}')) {
            final proxied = await DirectSourceProxy.instance.register(
              offer.url,
              offer.referer,
            );
            final variants = await DirectSourceProxy.variantRows(proxied);
            if (variants.isEmpty) {
              direct.add(
                StremioStreamOffer(
                  addonName: offer.server,
                  name: offer.server,
                  description: 'Direct stream (no torrent)',
                  url: proxied,
                ),
              );
            } else {
              for (final (variantUrl, label) in variants) {
                direct.add(
                  StremioStreamOffer(
                    addonName: offer.server,
                    name: offer.server,
                    description: 'Direct stream · $label',
                    url: variantUrl,
                  ),
                );
              }
            }
          }
        }
        mergeRows();
      } catch (_) {}
    }

    List<DirectSourceOffer> offers;
    try {
      offers = await DirectSourceResolver.instance.resolve(
        videoType: widget.videoType,
        imdbId:
            _pickerImdbId ??
            (widget.videoId.startsWith('tt') ? widget.videoId : ''),
        tmdbId: widget.item.id > 0 ? '${widget.item.id}' : '',
        season: widget.serverSeasonNumber,
        episode: widget.serverEpisodeNumber,
        onProgress: (batch) => unawaited(extendWith(batch)),
      );
    } finally {
      if (mounted) setState(() => _directResolving = false);
    }
    mdblog('DS direct offers=${offers.length}');
    await extendWith(offers);
    // Trailing per-resolution merge removed: extendWith covers it live.
  }

  Future<void> _loadEmbyMatches() async {
    if (widget.downloadMode) return;
    // Harbor probes server health on mount so rows can show Offline.
    MediaServerHealthStore().probeAll();
    final servers = MediaSourceSettings().servers
        .where((server) => server.isConnected)
        .toList(growable: false);
    if (servers.isEmpty && widget.preferredEmbyMatch == null) return;
    final isEpisode =
        widget.videoType == 'series' &&
        widget.serverSeasonNumber != null &&
        widget.serverEpisodeNumber != null;
    if (widget.videoType == 'series' && !isEpisode) {
      if (widget.preferredEmbyMatch != null && mounted) {
        setState(() => _embyMatches = [widget.preferredEmbyMatch!]);
      }
      return;
    }
    if (widget.videoType != 'movie' &&
        !isEpisode &&
        widget.preferredEmbyMatch == null)
      return;
    if (mounted) setState(() => _loadingEmbyMatches = true);
    try {
      // Harbor: match server copies from the persisted identity index
      // (tmdb/imdb/tvdb ids), never a live title search. The old live
      // lookup stays as a fallback for servers whose index is not synced
      // yet, and the results are deduped together.
      final identity = embyPickerIdentity(widget.item, widget.videoId);
      final coords = _pickerCoords;
      final indexed = await embyIndexItemsForServers(servers);
      final byConnection = <String, List<EmbyIndexItem>>{};
      for (final entry in indexed) {
        byConnection.putIfAbsent(entry.connectionId, () => []).add(entry);
      }
      final matches = <EmbyServerMatch>[];
      final fallbackServers = <EmbyServerConfig>[];
      for (final server in servers) {
        final key = server.serverId.isEmpty ? server.url : server.serverId;
        final serverItems = byConnection[key] ?? const <EmbyIndexItem>[];
        final hasIdentities = serverItems.any(
          (entry) =>
              entry.identity.tmdbId != null ||
              (entry.identity.imdbId != null &&
                  entry.identity.imdbId!.isNotEmpty) ||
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
          fallbackServers.add(server);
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
      if (fallbackServers.isNotEmpty) {
        unawaited(ensureEmbyIndexFresh());
        matches.addAll(await _loadEmbyMatchesLive(fallbackServers));
      }
      if (mounted) {
        final all = <EmbyServerMatch>[
          if (widget.preferredEmbyMatch != null) widget.preferredEmbyMatch!,
          ...matches,
        ];
        final unique = <String, EmbyServerMatch>{};
        for (final match in all) {
          unique['${match.server.url}:${match.item.id}'] = match;
        }
        setState(() => _embyMatches = unique.values.toList(growable: false));
      }
    } finally {
      if (mounted) setState(() => _loadingEmbyMatches = false);
    }
  }

  /// The pre-index live lookup, kept as fallback for servers whose index
  /// has not synced yet.
  Future<List<EmbyServerMatch>> _loadEmbyMatchesLive(
    List<EmbyServerConfig> servers,
  ) async {
    final isEpisode =
        widget.videoType == 'series' &&
        widget.serverSeasonNumber != null &&
        widget.serverEpisodeNumber != null;
    try {
      final matches = await Future.wait(
        servers.map((server) async {
          try {
            final client = EmbyClient(server);
            final item = isEpisode
                ? await client.findEpisode(
                    seriesTitle: widget.serverSearchTitle,
                    seasonNumber: widget.serverSeasonNumber!,
                    episodeNumber: widget.serverEpisodeNumber!,
                    seriesImdbId: widget.videoId,
                    episodeTitle: widget.item.title,
                  )
                : await client.findMovie(
                    title: widget.serverSearchTitle,
                    imdbId: widget.videoId,
                    year: widget.item.releaseDate.length >= 4
                        ? widget.item.releaseDate.substring(0, 4)
                        : null,
                  );
            return item == null
                ? null
                : EmbyServerMatch(server: server, item: item);
          } catch (_) {
            return null;
          }
        }),
      );
      return matches.whereType<EmbyServerMatch>().toList(growable: false);
    } catch (_) {
      return const <EmbyServerMatch>[];
    }
  }

  TorrentReleaseFacts _factsForOffer(StremioStreamOffer offer) =>
      harborFactsForOffer(offer);

  /// Harbor stream-facets.ts: bucketed facet dimensions in fixed order.
  String? _facetValue(StremioStreamOffer offer, String dimKey) {
    final facts = _factsForOffer(offer);
    switch (dimKey) {
      case 'Resolution': // qualityTier
        switch (facts.resolution) {
          case '4K':
            return '4K';
          case '1080p':
            return '1080p';
          case '720p':
            return '720p';
          default:
            return 'SD';
        }
      case 'Source': // sourceGroup
        final src = (facts.source ?? '').toUpperCase();
        if (src.contains('REMUX')) return 'Remux';
        if (src.contains('BLURAY') || src.contains('BDRIP')) return 'BluRay';
        if (src.contains('WEB-DL')) return 'WEB-DL';
        if (src.contains('WEBRIP') || src.contains('HDRIP')) return 'WEBRip';
        if (src.contains('HDTV') || src.contains('DVDRIP')) return 'HDTV';
        if (src.contains('CAM') ||
            src.contains('TELESYNC') ||
            src.contains('HDTS') ||
            src.contains('SCR') ||
            RegExp(r'\bTS\b|\bTC\b').hasMatch(src)) {
          return 'CAM';
        }
        return null;
      case 'Codec': // codecBucket
        final codec = (facts.codec ?? '').toUpperCase();
        if (codec.contains('HEVC') || codec.contains('265')) return 'HEVC';
        if (codec.contains('AV1')) return 'AV1';
        if (codec.contains('AVC') || codec.contains('264')) return 'AVC';
        return null;
      case 'HDR': // HDR / SDR split
        return facts.hdr != null && facts.hdr!.isNotEmpty ? 'HDR' : 'SDR';
      case 'Audio': // audioBucket
        final audio = (facts.audio ?? '').toUpperCase();
        if (audio.contains('ATMOS')) return 'Atmos';
        if (audio.contains('TRUEHD')) return 'TrueHD';
        if (audio.contains('DTS-HD')) return 'DTS-HD';
        if (audio.contains('DTS')) return 'DTS';
        if (audio.contains('DD+') || audio.contains('EAC3')) return 'DD+';
        return null;
      case 'Availability': // Nexthub streams P2P directly: Direct / P2P
        return offer.isTorrent ? 'P2P' : 'Direct';
      default:
        return null;
    }
  }
}
