part of 'addons.dart';

// Stream picker: episode meta loading, tiers and offer summary text.
extension _StreamPickerMeta on StremioStreamPickerSheetState {
  ({int? season, int? episode}) get _pickerCoords {
    int? season = widget.serverSeasonNumber;
    int? episode = widget.serverEpisodeNumber;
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

  /// Harbor PickerHeader: fetches the episode name / overview / still and the
  /// show logo so the picker opens with the same header as Harbor's.
  Future<void> _loadPickerMeta() async {
    if (_pickerMetaLoaded || widget.item.id <= 0) {
      _pickerMetaLoaded = true;
      return;
    }
    _pickerMetaLoaded = true;
    final isTv = widget.videoType == 'series' || widget.item.isSeries;
    final coords = _pickerCoords;
    try {
      final requests = <Future<http.Response>>[
        http
            .get(
              Uri.https(
                'api.themoviedb.org',
                '/3/${isTv ? 'tv' : 'movie'}/${widget.item.id}',
                {'api_key': tmdbApiKey},
              ),
            )
            .timeout(const Duration(seconds: 8)),
        http
            .get(
              Uri.https(
                'api.themoviedb.org',
                '/3/${isTv ? 'tv' : 'movie'}/${widget.item.id}/images',
                {'api_key': tmdbApiKey, 'include_image_language': 'en,null'},
              ),
            )
            .timeout(const Duration(seconds: 8)),
        if (isTv && coords.season != null)
          http
              .get(
                Uri.https(
                  'api.themoviedb.org',
                  '/3/tv/${widget.item.id}/season/${coords.season}',
                  {'api_key': tmdbApiKey},
                ),
              )
              .timeout(const Duration(seconds: 8)),
      ];
      final responses = await Future.wait(requests);
      if (!mounted) return;
      String? logoUrl;
      String? eyebrow;
      String? episodeName;
      String? episodeOverview;
      String? episodeStill;
      if (responses[0].statusCode == 200) {
        final details = jsonDecode(responses[0].body);
        if (details is Map) {
          final genres = ((details['genres'] as List?) ?? const [])
              .whereType<Map>()
              .map((genre) => genre['name']?.toString() ?? '')
              .where((name) => name.isNotEmpty)
              .take(2)
              .toList();
          final date = isTv
              ? details['first_air_date']?.toString()
              : details['release_date']?.toString();
          final year = RegExp(r'^\d{4}').firstMatch(date ?? '')?.group(0);
          if (year != null) {
            eyebrow = [year, ...genres].join(' · ');
          }
        }
      }
      if (responses[1].statusCode == 200) {
        final images = jsonDecode(responses[1].body);
        if (images is Map) {
          final logos = ((images['logos'] as List?) ?? const [])
              .whereType<Map>()
              .toList();
          if (logos.isNotEmpty) {
            final path = logos.first['file_path']?.toString();
            if (path != null && path.isNotEmpty) {
              logoUrl = 'https://image.tmdb.org/t/p/original$path';
            }
          }
        }
      }
      if (responses.length > 2 && responses[2].statusCode == 200) {
        final seasonData = jsonDecode(responses[2].body);
        if (seasonData is Map) {
          final episodes = ((seasonData['episodes'] as List?) ?? const [])
              .whereType<Map>()
              .toList(growable: false);
          final index = episodes.indexWhere(
            (episode) =>
                ((episode['episode_number'] as num?)?.toInt() ?? 0) ==
                (coords.episode ?? -1),
          );
          if (index >= 0) {
            final episode = episodes[index];
            episodeName = episode['name']?.toString().trim();
            episodeOverview = episode['overview']?.toString().trim();
            final stillPath = episode['still_path']?.toString();
            if (stillPath != null && stillPath.isNotEmpty) {
              episodeStill = 'https://image.tmdb.org/t/p/w780$stillPath';
            }
          }
        }
      }
      if (isTv && coords.season != null && eyebrow != null) {
        // Harbor series eyebrow: SHOW · Season N · Episode NN (uppercase).
        eyebrow =
            '${widget.item.title} · Season ${coords.season} · '
            'Episode ${(coords.episode ?? 0).toString().padLeft(2, '0')}';
      }
      setState(() {
        _pickerLogoUrl = logoUrl;
        _pickerEyebrow = eyebrow?.toUpperCase();
        _pickerEpisodeName = (episodeName?.isNotEmpty ?? false)
            ? episodeName
            : null;
        _pickerEpisodeOverview = (episodeOverview?.isNotEmpty ?? false)
            ? episodeOverview
            : null;
        _pickerEpisodeStill = episodeStill;
      });
    } catch (_) {}
  }

  /// Harbor LocalStreamList: every local version of this title, best first.
  Future<void> _loadLocalVersions() async {
    if (widget.downloadMode) return;
    final manager = LocalLibraryManager();
    await manager.load();
    if (!mounted) return;
    final target = normalizeMediaTitle(widget.item.title);
    final isTv = widget.videoType == 'series' || widget.item.isSeries;
    final isEpisode =
        isTv &&
        widget.serverSeasonNumber != null &&
        widget.serverEpisodeNumber != null;
    List<LocalVideoEntry> versions;
    if (isEpisode) {
      versions = manager.entries
          .where(
            (entry) =>
                entry.isSeries &&
                normalizeMediaTitle(entry.title) == target &&
                matchesEmbyEpisode(
                  entry,
                  widget.serverSeasonNumber!,
                  widget.serverEpisodeNumber!,
                ),
          )
          .toList(growable: false);
    } else {
      versions = manager.entries
          .where((entry) {
            final entryTitle = normalizeMediaTitle(entry.title);
            if (entry.isSeries || entryTitle.isEmpty) return false;
            return entryTitle.startsWith(target) ||
                target.startsWith(entryTitle);
          })
          .toList(growable: false);
    }
    if (versions.isEmpty && widget.localEntry != null) {
      versions = [widget.localEntry!];
    }
    setState(() => _localVersions = versions);
    // Probe the actual streams so local rows carry the same badges the
    // server rows get (codec / HDR / audio), even when the filename is bare.
    _startLocalBadgeProbes();
  }

  void _startLocalBadgeProbes() {
    for (final entry in _localVersions) {
      if (_localProbeBadges.containsKey(entry.location)) continue;
      _localProbeBadges[entry.location] = '';
      unawaited(
        LocalLibraryManager().probeMediaInfo(entry.location).then((info) {
          if (!mounted) return;
          final descriptor = info == null
              ? ''
              : _localProbeDescriptor(entry, info);
          if (descriptor == _localProbeBadges[entry.location]) return;
          setState(() => _localProbeBadges[entry.location] = descriptor);
        }),
      );
    }
  }

  /// Harbor MediaServerVersionBadges inputs for a probed local file: video
  /// codec (HEVC/AV1), measured HDR (HDR10/HLG), audio codec and mono. Only
  /// tokens the filename does not already carry are returned.
  String _localProbeDescriptor(LocalVideoEntry entry, LocalMediaInfo info) {
    final stem = _localDeviceBadgeText(entry).toUpperCase();
    final tokens = <String>[];
    final videoCodec = info.videoCodec.toLowerCase();
    if (videoCodec == 'hevc' &&
        !RegExp(r'\bHEVC|\bX265|\bH\.?265').hasMatch(stem)) {
      tokens.add('HEVC');
    } else if (videoCodec == 'av1' && !RegExp(r'\bAV1').hasMatch(stem)) {
      tokens.add('AV1');
    }
    if (info.hdr.isNotEmpty &&
        !stem.contains('DOLBY VISION') &&
        !stem.contains('HDR10') &&
        !stem.contains('HDR10+') &&
        !stem.contains('HLG')) {
      tokens.add(info.hdr);
    }
    final audio = info.audioTracks.firstOrNull;
    final audioCodec = audio?.codec?.toLowerCase() ?? '';
    final hasAudioBadge = RegExp(r'ATMOS|TRUEHD|DTS|DD\+|EAC3|FLAC|AAC|MONO')
        .hasMatch(stem);
    if (!hasAudioBadge) {
      switch (audioCodec) {
        case 'aac':
          tokens.add('AAC');
        case 'eac3':
          tokens.add('EAC3');
        case 'dts' || 'dts_hd_ma' || 'dtshd':
          tokens.add('DTS');
        case 'truehd':
          tokens.add('TrueHD');
        case 'flac':
          tokens.add('FLAC');
      }
      final channels = audio?.channelscount ?? audio?.audiochannels;
      if (channels != null && channels == 1) tokens.add('MONO');
    }
    return tokens.join(' ');
  }

  Future<void> _refreshPicker() async {
    unawaited(_loadLocalVersions());
    if (_loading) return;
    setState(() {
      _loading = true;
      _drawerOpen = false;
      _drawerAddonFilter = 'all';
      _selectedTier = null;
      _harborOfferFactsMemo.clear();
    });
    await Future.wait([_loadStreams(), _loadEmbyMatches()]);
    if (!mounted) return;
    _settleCompactMode();
  }

  List<String> _harborStreamBadges(StremioStreamOffer offer) =>
      harborStreamBadges(offer);

  String _tierForOffer(StremioStreamOffer offer) {
    final facts = _factsForOffer(offer);
    final resolution = facts.resolution;
    final hdr = facts.hdr?.toUpperCase() ?? '';
    final isDv = hdr.contains('DOLBY VISION');
    final isHdr = hdr.isNotEmpty;
    switch (resolution) {
      case '4K' || '8K':
        return isDv
            ? '4K_DV'
            : isHdr
            ? '4K_HDR'
            : '4K';
      case '1440p':
        return '1440p';
      case '1080p':
        return isHdr ? '1080p_HDR' : '1080p';
      case '720p':
        return '720p';
      case null:
        return 'ROUGH';
      default:
        return 'SD';
    }
  }

  String _tierLeadLabel(String tier) => switch (tier) {
    '4K_DV' => 'Ultra HD · Dolby Vision',
    '4K_HDR' => 'Ultra HD · HDR',
    '4K' => 'Ultra HD',
    '1440p' => 'Quad HD',
    '1080p_HDR' => 'Full HD · HDR',
    '1080p' => 'Full HD',
    '720p' => 'HD',
    'SD' => 'Standard Def',
    _ => 'Theater Capture',
  };

  /// Harbor streamSummaryParts: size · audio · codec · HDR · seeds.
  List<String> _offerSummaryParts(StremioStreamOffer offer) {
    final facts = _factsForOffer(offer);
    return [
      if (facts.size != null) facts.size!,
      if (facts.audio != null) facts.audio!,
      if (facts.codec != null) facts.codec!,
      if (facts.hdr != null) facts.hdr!,
      if (facts.seeders != null) '${facts.seeders} seeds',
    ];
  }

  /// Harbor displayTitle: stream name, else filename / first description line.
  String _offerDisplayTitle(StremioStreamOffer offer) {
    final name = offer.name.trim();
    if (name.isNotEmpty) return name;
    final filename = offer.filename?.trim() ?? '';
    if (filename.isNotEmpty) return filename;
    final firstLine = offer.description
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => '');
    return firstLine.isNotEmpty ? firstLine : widget.item.title;
  }

  String? _offerFilename(StremioStreamOffer offer) {
    final filename = offer.filename?.trim() ?? '';
    if (filename.isEmpty) return null;
    return filename == _offerDisplayTitle(offer) ? null : filename;
  }
}
