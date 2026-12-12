part of 'player.dart';

// Skip intro/recap/credits pipeline and Up Next: segment providers,
// per-tick display computation and auto-play of the next episode.
extension PlayerStateSkip on PlayerPageState {
  // ---------------------------------------------------------------------------
  // Skip intro / recap / credits & Up Next (Harbor port)
  // ---------------------------------------------------------------------------

  bool get _skipIsSeries =>
      widget.item.isSeries ||
      widget.item.meta.toUpperCase().contains('EPISODE');

  /// Series / season / episode label shown in the bottom control bar for
  /// every source (Emby episode items, Stremio video ids, torrent release
  /// file names, or Trakt resume entries). Null when this is not an episode.
  ({int season, int episode, String? series})? _episodeIdentity() {
    final coords = _resolveSkipEpisodeCoords();
    if (coords != null) {
      final series = widget.watchSeriesTitle?.trim();
      return (
        season: coords.season,
        episode: coords.episode,
        series: (series == null || series.isEmpty) ? null : series,
      );
    }
    // Emby toMediaItem encodes 'EPISODE • SeriesName S01E01 • ...' in meta.
    final metaMatch = RegExp(
      r'EPISODE\s*•\s*(.*?)\s*•\s*S(\d{1,2})E(\d{1,3})',
      caseSensitive: false,
    ).firstMatch(widget.item.meta);
    if (metaMatch != null) {
      final series = metaMatch.group(1)?.trim();
      return (
        season: int.parse(metaMatch.group(2)!),
        episode: int.parse(metaMatch.group(3)!),
        series: (series == null || series.isEmpty) ? null : series,
      );
    }
    return null;
  }

  /// Best-effort episode title for sources that only expose the release file
  /// name (Stremio torrents / direct links): "Show.S01E01.Ep.Name.1080p".
  String? _episodeNameFromFileName(String? raw) {
    if (raw == null) return null;
    var base = raw.trim();
    final dot = base.lastIndexOf('.');
    if (dot > base.length - 6) base = base.substring(0, dot);
    base = base.replaceAll('_', ' ');
    final marker = RegExp(
      r'(?:s\d{1,2}\s*[._-]?\s*e\d{1,3}|\d{1,2}x\d{1,3})',
      caseSensitive: false,
    );
    final markerMatch = marker.firstMatch(base);
    var tail = markerMatch != null ? base.substring(markerMatch.end) : base;
    tail = tail.replaceFirst(RegExp(r'^[\s.\-]+'), '');
    const noise = {
      '2160p',
      '1080p',
      '1080i',
      '720p',
      '480p',
      '360p',
      'web',
      'webdl',
      'web-dl',
      'webrip',
      'bluray',
      'blu-ray',
      'bdrip',
      'brrip',
      'hdtv',
      'dvdrip',
      'x264',
      'x265',
      'h264',
      'h.264',
      'h265',
      'h.265',
      'hevc',
      'aac',
      'aac2',
      'eac3',
      'ac3',
      'dd5',
      'ddp5',
      '5',
      '1',
      '5.1',
      'dts',
      'truehd',
      'atmos',
      'hdr',
      'hdr10',
      'hdr10+',
      'dv',
      'dolby',
      'vision',
      'dvdo',
      'doivi',
      'amzn',
      'nf',
      'netflix',
      'hmax',
      'atvp',
      'dsnp',
      'max',
      'pal',
      'proper',
      'repack',
      'extended',
      'remastered',
      'mkv',
      'mp4',
      'avi',
      'yify',
      'rarbg',
      'ezi',
      'tact',
      'pizza',
      'oil',
      'top',
      'ganool',
      'iki',
      'eps',
      'of',
      'the',
      'and',
      'a',
      'part',
      'ita',
      'eng',
      'fre',
      'ger',
      'spa',
      'rus',
      'sub',
      'subs',
      'subtitle',
      'subtitles',
      'dual',
      'multi',
      'audio',
      'hindi',
      'arabic',
    };
    final kept = <String>[];
    for (final token in tail.split(RegExp(r'[.\s]+'))) {
      final t = token.trim();
      if (t.isEmpty) continue;
      if (noise.contains(t.toLowerCase())) break;
      if (RegExp(r'^\d+p$|^\d+x\d+$', caseSensitive: false).hasMatch(t)) break;
      kept.add(t);
    }
    final name = kept.join(' ').trim();
    if (name.length < 3) return null;
    return name;
  }

  /// The show title portion of a release name: whatever sits before the
  /// season/episode marker ("VisionQuest.S01E01.No.Strings..." ->
  /// "VisionQuest"). Used to filter out candidates that are not the
  /// episode's own name.
  String? _episodeShowNameFromFileName(String? raw) {
    if (raw == null) return null;
    var base = raw.trim();
    final dot = base.lastIndexOf('.');
    if (dot > base.length - 6) base = base.substring(0, dot);
    base = base.replaceAll('_', ' ');
    final marker = RegExp(
      r'(?:s\d{1,2}\s*[._-]?\s*e\d{1,3}|\d{1,2}x\d{1,3})',
      caseSensitive: false,
    );
    final markerMatch = marker.firstMatch(base);
    if (markerMatch == null) return null;
    final head = base.substring(0, markerMatch.start);
    final kept = <String>[];
    for (final token in head.split(RegExp(r'[.\s]+'))) {
      final t = token.trim();
      if (t.isEmpty) continue;
      kept.add(t);
    }
    final name = kept.join(' ').trim();
    if (name.length < 2) return null;
    return name;
  }

  /// Episode heading above the seek bar: "Episode Name · S01 · E01" for
  /// episodes, the plain title for movies. Candidates that are actually the
  /// show's title (Emby series-titled items, release show prefix) are
  /// filtered out so the episode's own name always wins.
  String get _playerBottomTitle {
    final identity = _episodeIdentity();
    if (identity == null) return widget.item.title;
    final season = identity.season.toString().padLeft(2, '0');
    final episode = identity.episode.toString().padLeft(2, '0');
    final coords = 'S$season · E$episode';
    final file = widget.watchFileName ?? widget.subtitleFileName;
    final showName = _episodeShowNameFromFileName(file);
    bool isShowTitle(String candidate) {
      final c = candidate.trim().toLowerCase();
      if (c.isEmpty) return true;
      final series = identity.series;
      if (series != null && series.isNotEmpty && c == series.toLowerCase()) {
        return true;
      }
      if (showName != null && c == showName.toLowerCase()) return true;
      return false;
    }

    final metaUpper = widget.item.meta.toUpperCase();
    final candidates = <String>[
      if (metaUpper.contains('EPISODE')) widget.item.title,
      ?_episodeNameFromFileName(file),
    ];
    for (final candidate in candidates) {
      if (isShowTitle(candidate)) continue;
      return '${candidate.trim()} · $coords';
    }
    return coords;
  }

  ({int season, int episode})? _resolveSkipEpisodeCoords() {
    int? season = widget.watchSeasonNumber;
    int? episode = widget.watchEpisodeNumber;
    final videoId = widget.watchVideoId?.trim() ?? '';
    if (videoId.contains(':')) {
      final parts = videoId.split(':');
      if (parts.length >= 3) {
        season ??= int.tryParse(parts[parts.length - 2]);
        episode ??= int.tryParse(parts[parts.length - 1]);
      }
    }
    if (season == null || episode == null) {
      // Harbor gets season/episode from its episode object; recover the same
      // signal from the file name when the caller could not provide it.
      final name = widget.watchFileName ?? widget.subtitleFileName;
      if (name != null) {
        final match = RegExp(
          r'(?:^|[^a-z0-9])s(\d{1,2})[ ._-]*e(\d{1,3})(?:[^a-z0-9]|$)|(?:^|[^a-z0-9])(\d{1,2})x(\d{1,3})(?:[^a-z0-9]|$)',
          caseSensitive: false,
        ).firstMatch(name);
        if (match != null) {
          season ??= int.tryParse(match.group(1) ?? match.group(3) ?? '');
          episode ??= int.tryParse(match.group(2) ?? match.group(4) ?? '');
        }
      }
    }
    if (season == null || episode == null || season < 0 || episode <= 0) {
      return null;
    }
    return (season: season, episode: episode);
  }

  Future<void> _resolveSkipIdentity() async {
    if (_skipIdentityResolved) return;
    _skipIdentityResolved = true;
    final coords = _resolveSkipEpisodeCoords();
    _skipCoords = coords == null
        ? null
        : _SkipEpisodeCoords(coords.season, coords.episode);
    String? imdb;
    final videoId = widget.watchVideoId?.trim() ?? '';
    if (videoId.startsWith('tt')) imdb = videoId.split(':').first;
    if (imdb == null && widget.item.id > 0) {
      try {
        final kind = widget.item.isSeries ? 'tv' : 'movie';
        final response = await http
            .get(
              Uri.https(
                'api.themoviedb.org',
                '/3/$kind/${widget.item.id}/external_ids',
                {'api_key': tmdbApiKey},
              ),
            )
            .timeout(const Duration(seconds: 8));
        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          if (data is Map) imdb = data['imdb_id']?.toString().trim();
          if (imdb != null && (imdb.isEmpty || !imdb.startsWith('tt'))) {
            imdb = null;
          }
        }
      } catch (_) {}
    }
    _skipImdbId = imdb;
  }

  Future<void> _loadSkipChapters() async {
    _skipChaptersLoaded = true;
    var chapters = await _readEmbeddedChapters();
    // mpv parses container chapters asynchronously — the first read can land
    // before the demuxer is done, so retry on the skip tick a few times.
    for (
      var attempt = 0;
      attempt < 3 && chapters.isEmpty && mounted;
      attempt++
    ) {
      await Future<void>.delayed(Duration(seconds: 6 * (attempt + 1)));
      if (!mounted || _skipChapters.isNotEmpty) {
        chapters = _skipChapters;
        break;
      }
      chapters = await _readEmbeddedChapters();
    }
    // Harbor parity: chapter marks come ONLY from the container's embedded
    // chapter list (mpv chapter-list). Web/HLS embeds carry none — no
    // server-side fallback fabricates them.
    if (!mounted) return;
    setState(() {
      _skipChapters = chapters;
      _skipChapterMarks.value = _chapterMarksEnabled
          ? chapters.map((chapter) => chapter.startSec).toList(growable: false)
          : const <double>[];
    });
    mdblog(
      'CHPT loaded n=${chapters.length} marks=${_skipChapterMarks.value.length} '
      'enabled=$_chapterMarksEnabled '
      'src=${_source.sourceType}',
    );
    _recomposeSkipSegments();
  }

  Future<List<SkipChapter>> _readEmbeddedChapters() async {
    try {
      // Harbor parity: read the whole chapter-list node in one shot — its
      // entries expose `time` (seconds), NOT `start`, which is why every
      // per-index read here parsed as null and markers never lit up.
      final raw = await _nativePlayer.getProperty('chapter-list');
      mdblog('CHPT node len=${raw.length}');
      final decoded = raw.trim().isEmpty ? null : jsonDecode(raw);
      final loaded = <SkipChapter>[];
      if (decoded is List) {
        for (final entry in decoded) {
          if (entry is! Map) continue;
          final time = (entry['time'] as num?)?.toDouble();
          if (time == null || time < 0) continue;
          loaded.add(
            SkipChapter(
              startSec: time,
              title: '${entry['title'] ?? ''}'.trim(),
            ),
          );
        }
      }
      if (loaded.isNotEmpty) return loaded;
      // Fallback: indexed sub-property reads for builds that don't
      // stringify the node list as JSON.
      final countRaw = await _nativePlayer.getProperty('chapter-list/count');
      final count = int.tryParse(countRaw.trim()) ?? 0;
      for (var i = 0; i < count && i < 400; i++) {
        final startRaw = await _nativePlayer.getProperty(
          'chapter-list/$i/time',
        );
        final start = double.tryParse(startRaw.trim());
        if (start == null) continue;
        var title = '';
        try {
          title = await _nativePlayer.getProperty('chapter-list/$i/title');
        } catch (_) {}
        loaded.add(SkipChapter(startSec: start, title: title.trim()));
      }
      return loaded;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _startSkipProviders(double durationSec) async {
    _skipProvidersStarted = true;
    await _resolveSkipIdentity();
    if (!mounted) return;
    final imdb = _skipImdbId;
    final coords = _skipCoords;
    final futures = <Future<void>>[
      // AniSkip — anime identity via AniZip (Harbor resolveAnimeIdentity path)
      () async {
        if (imdb == null || coords == null) return;
        final identity = await resolveSkipAnimeIdentity(
          imdb,
          coords.season,
          coords.episode,
        );
        if (identity == null) return;
        var malId = identity.malId;
        malId ??= identity.kitsuId == null
            ? null
            : await kitsuToMal(identity.kitsuId!);
        if (malId == null) return;
        final segments = await fetchAniSkipSegments(
          malId,
          identity.entryEpisodeNumber,
          durationSec,
        );
        if (!mounted) return;
        setState(() => _skipAniSkipSegments = segments);
        _recomposeSkipSegments();
      }(),
      // SkipDB
      () async {
        if (imdb == null) return;
        final segments = await fetchSkipDbSegments(imdb, coords, durationSec);
        if (!mounted) return;
        setState(() => _skipSkipDbSegments = segments);
        _recomposeSkipSegments();
      }(),
      // TheIntroDB
      () async {
        final segments = await fetchTheIntroDbSegments(
          imdbId: imdb,
          tmdbId: imdb == null && widget.item.id > 0
              ? '${widget.item.id}'
              : null,
          episode: coords,
          durationSec: durationSec,
        );
        if (!mounted) return;
        setState(() => _skipIntroDbSegments = segments);
        _recomposeSkipSegments();
      }(),
      // introdb.app (episode-only)
      () async {
        if (imdb == null || coords == null) return;
        final segments = await fetchIntroDbAppSegments(imdb, coords);
        if (!mounted) return;
        setState(() => _skipIntroDbAppSegments = segments);
        _recomposeSkipSegments();
      }(),
      // Harbor community injected-ad corpus
      () async {
        final content = imdb ?? (widget.item.id > 0 ? '${widget.item.id}' : '');
        final source = skipAdSourceKey(
          infoHash: _source.infoHash,
          fileIndex: _source.fileIndex,
          url: _source.url,
        );
        final segments = await fetchSkipAdCorpusSegments(content, source);
        if (!mounted) return;
        setState(() => _skipAdSegments = segments);
        _recomposeSkipSegments();
      }(),
    ];
    await Future.wait(futures);
    _recomposeSkipSegments();
  }

  void _recomposeSkipSegments() {
    final durationSec = _playback.value.duration.inMilliseconds / 1000.0;
    final chapterSegments = chaptersToSkipSegments(_skipChapters, durationSec);
    final segments = composeSkipSegments(
      sourcesInPriority: [
        _skipAdSegments,
        _skipAniSkipSegments,
        _skipSkipDbSegments,
        _skipIntroDbSegments,
        _skipIntroDbAppSegments,
        chapterSegments,
      ],
      durationSec: durationSec,
    );
    if (mounted) {
      setState(() => _skipSegments = segments);
    } else {
      _skipSegments = segments;
    }
  }

  Future<List<dynamic>?> _fetchSkipTmdbSeasonEpisodes(
    int seriesTmdbId,
    int season,
  ) async {
    try {
      final res = await http
          .get(
            Uri.parse(
              'https://api.themoviedb.org/3/tv/$seriesTmdbId/season/$season'
              '?api_key=$tmdbApiKey',
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map) return null;
      return (data['episodes'] as List?) ?? const [];
    } catch (_) {
      return null;
    }
  }

  /// Harbor's Up Next needs the next episode object; resolve it from TMDB so
  /// every entry point (details page, continue watching, resume) gets it.
  Future<void> _loadNextEpisodeData() async {
    _nextEpisodeLoadStarted = true;
    if (!_skipIsSeries && widget.watchVideoId?.contains(':') != true) return;
    final coords = _resolveSkipEpisodeCoords();
    if (coords == null) return;
    if (widget.item.id <= 0) return;
    try {
      Map<String, dynamic>? next;
      var nextSeason = coords.season;
      final episodes = await _fetchSkipTmdbSeasonEpisodes(
        widget.item.id,
        coords.season,
      );
      if (episodes != null) {
        final index = episodes.indexWhere(
          (episode) =>
              episode is Map &&
              ((episode['episode_number'] as num?)?.toInt() ?? 0) ==
                  coords.episode,
        );
        if (index >= 0 && index + 1 < episodes.length) {
          final candidate = episodes[index + 1];
          if (candidate is Map) next = candidate.cast<String, dynamic>();
        } else {
          // Season finished → first episode of the next season.
          final nextEpisodes = await _fetchSkipTmdbSeasonEpisodes(
            widget.item.id,
            coords.season + 1,
          );
          if (nextEpisodes != null && nextEpisodes.isNotEmpty) {
            final candidate = nextEpisodes.first;
            if (candidate is Map) {
              next = candidate.cast<String, dynamic>();
              nextSeason = coords.season + 1;
            }
          }
        }
      }
      if (next == null || !mounted) return;
      final episodeData = next;
      // Harbor isNextAired (non-anime): unaired episodes don't count as next.
      final airDate = episodeData['air_date']?.toString() ?? '';
      if (airDate.isNotEmpty) {
        final aired = DateTime.tryParse(airDate);
        if (aired != null && aired.isAfter(DateTime.now())) return;
      }
      final stillPath = episodeData['still_path']?.toString() ?? '';
      setState(() {
        _nextEpisodeData = {
          'season': nextSeason,
          'episode': (episodeData['episode_number'] as num?)?.toInt() ?? 1,
          'name': episodeData['name']?.toString().trim() ?? '',
          'overview': episodeData['overview']?.toString() ?? '',
          'stillUrl': stillPath.isNotEmpty
              ? 'https://image.tmdb.org/t/p/w780$stillPath'
              : '',
          'airDate': airDate,
        };
      });
    } catch (_) {}
  }

  void _handleSkipTick() {
    if (!mounted) return;
    final state = _playback.value;
    final posSec = state.position.inMilliseconds / 1000.0;
    final durSec = state.duration.inMilliseconds / 1000.0;
    if (durSec <= 0) return;
    // Re-read chapters whenever the stream's runtime changes — that's the
    // signature of a source switch, and the new file needs its own probe.
    final durMs = state.duration.inMilliseconds;
    if (!_skipChaptersLoaded || durMs != _chapterProbeDurationMs) {
      _chapterProbeDurationMs = durMs;
      unawaited(_loadSkipChapters());
    }
    if (!_skipProvidersStarted) unawaited(_startSkipProviders(durSec));
    if (!_nextEpisodeLoadStarted) unawaited(_loadNextEpisodeData());
    // Harbor useStartedNearEnd: remember whether playback began near the end
    // so resumes do not instantly chain into the next episode.
    if (!_startedNearEndCaptured && state.playing && posSec > 0) {
      _startedNearEndCaptured = true;
      _startedNearEnd = posSec / durSec >= 0.8;
    }

    final prefs = skipIntroPreferencesNotifier.value;
    final realActive = activeSkipSegment(_skipSegments, posSec);
    final realKey = realActive == null ? null : skipSegmentKey(realActive);

    // Auto-skip: once per segment instance, never while position is 0.
    if (realActive != null && posSec > 0) {
      final wantSkip = switch (realActive.kind) {
        SkipKind.intro => prefs.autoSkipIntro,
        SkipKind.recap => prefs.autoSkipRecap,
        SkipKind.outro => prefs.autoSkipOutro,
        SkipKind.ad => prefs.autoSkipAd,
      };
      if (wantSkip && !_autoSkippedSkipKeys.contains(realKey)) {
        _autoSkippedSkipKeys.add(realKey!);
        unawaited(
          _player.seek(
            Duration(milliseconds: (realActive.endSec * 1000).round()),
          ),
        );
      }
    }

    // Per-key auto-hide timer (Harbor skipButtonHideSec).
    if (realKey != _previousSkipKey) {
      _previousSkipKey = realKey;
      _skipHideTimer?.cancel();
      _skipAutoHiddenKey = null;
      if (realKey != null && prefs.skipButtonHideSec > 0) {
        final key = realKey;
        _skipHideTimer = Timer(Duration(seconds: prefs.skipButtonHideSec), () {
          if (!mounted || _activeSkipSegmentKey != key) return;
          setState(() => _skipAutoHiddenKey = key);
        });
      }
    }

    _maybeAutoPlayNextEpisode(durSec, posSec, prefs);

    // Active-segment change → single rebuild for the pill layer.
    if (realKey != _activeSkipSegmentKey) {
      _activeSkipSegmentKey = realKey;
      setState(() {});
    }

    // Rebuild only when what the overlay shows actually changed, so the 350ms
    // playback tick never churns the rest of the player UI.
    final display = _computeSkipDisplay(posSec, durSec);
    final upNextCardVisible =
        display != null && display.isOutroNext && display.inCountdownWindow;
    final remain = upNextCardVisible ? (durSec - posSec).ceil() : 0;
    final signature = display == null
        ? 'none'
        : '${skipSegmentKey(display.activeSkip)}'
              '|${display.isOutroNext && display.inCountdownWindow ? 'card' : 'pill'}'
              '|$remain';
    if (signature != _lastUiSkipSignature) {
      _lastUiSkipSignature = signature;
      setState(() {});
    }
  }

  _SkipDisplayState? _computeSkipDisplay(double posSec, double durSec) {
    final prefs = skipIntroPreferencesNotifier.value;
    final remainingSec = math.max(0.0, durSec - posSec);
    final realActive = activeSkipSegment(_skipSegments, posSec);
    final realKey = realActive == null ? null : skipSegmentKey(realActive);
    SkipSegment? displaySkip;
    if (realActive != null &&
        prefs.showSkipButton &&
        realKey != _skipAutoHiddenKey &&
        !_dismissedSkipKeys.contains(realKey)) {
      displaySkip = realActive;
    }
    final next = _upNextCancelled ? null : _nextEpisodeData;
    final leadSec = nextEpisodeLeadSec(prefs.nextEpisodeLeadSec, durSec);
    SkipSegment? syntheticOutro;
    if (displaySkip == null && next != null && leadSec > 0) {
      // Harbor syntheticOutro: only when the file carries no real outro at all.
      final hasRealOutro = _skipSegments.any((s) => s.kind == SkipKind.outro);
      if (!hasRealOutro && remainingSec <= leadSec && remainingSec >= 0.5) {
        syntheticOutro = SkipSegment(
          kind: SkipKind.outro,
          startSec: math.max(0.0, durSec - leadSec),
          endSec: durSec,
          source: SkipSource.chapters,
        );
      }
    }
    final activeSkip = displaySkip ?? syntheticOutro;
    if (activeSkip == null) return null;
    final isOutroNext = activeSkip.kind == SkipKind.outro && next != null;
    final finalLeadSec = leadSec > 0 ? leadSec.toDouble() : 15.0;
    final inCountdownWindow =
        isOutroNext && remainingSec > 0 && remainingSec <= finalLeadSec;
    return _SkipDisplayState(
      activeSkip: activeSkip,
      isOutroNext: isOutroNext,
      nextEp: next,
      leadSec: finalLeadSec,
      inCountdownWindow: inCountdownWindow,
      displayKey: displaySkip == null ? null : realKey,
    );
  }

  void _dismissSkipSegment(String key) {
    setState(() {
      _dismissedSkipKeys.add(key);
      _skipAutoHiddenKey = null;
    });
  }

  void _cancelAutoNext() {
    setState(() => _upNextCancelled = true);
  }

  Future<void> _onSkipSegmentPressed(SkipSegment segment) async {
    try {
      await _player.seek(
        Duration(milliseconds: (segment.endSec * 1000).round()),
      );
    } catch (_) {}
  }

  void _maybeAutoPlayNextEpisode(
    double durSec,
    double posSec,
    SkipIntroPreferences prefs,
  ) {
    if (_autoNextFired || _nextEpisodeLaunching) return;
    final next = _upNextCancelled ? null : _nextEpisodeData;
    if (next == null) return;
    if (!prefs.autoPlayNextEpisode) return;
    // Harbor STUB_MAX_SEC: never auto-advance stub/placeholder media.
    if (durSec < 150) return;
    if (_startedNearEnd) return;
    final completed = _player.state.completed;
    final naturalEnd = completed && (durSec <= 0 || posSec / durSec >= 0.85);
    final errorAtEnd = _playbackError != null && posSec >= durSec - 2;
    final reachedEnd = !_playback.value.playing && posSec >= durSec - 1;
    if (!naturalEnd && !errorAtEnd && !reachedEnd) return;
    _autoNextFired = true;
    unawaited(_playNextEpisode());
  }

  Future<void> _playNextEpisode() async {
    if (_nextEpisodeLaunching) return;
    final next = _nextEpisodeData;
    if (next == null) return;
    _nextEpisodeLaunching = true;
    final season = (next['season'] as num?)?.toInt() ?? 0;
    final episode = (next['episode'] as num?)?.toInt() ?? 0;
    if (season <= 0 || episode <= 0) return;
    final name = next['name']?.toString().trim() ?? '';
    final stillUrl = next['stillUrl']?.toString() ?? '';
    final seriesTitle = widget.watchSeriesTitle?.trim().isNotEmpty == true
        ? widget.watchSeriesTitle!.trim()
        : widget.item.title;
    final videoId = _skipImdbId != null && _skipImdbId!.startsWith('tt')
        ? '$_skipImdbId:$season:$episode'
        : 'tmdb:tv:${widget.item.id}:$season:$episode';
    final nextItem = MediaItem(
      id: widget.item.id,
      title: name.isNotEmpty ? name : 'Episode $episode',
      meta:
          'EPISODE • $seriesTitle '
          'S${season.toString().padLeft(2, '0')}'
          'E${episode.toString().padLeft(2, '0')}',
      poster: stillUrl.isNotEmpty ? stillUrl : widget.item.poster,
      backdrop: stillUrl.isNotEmpty ? stillUrl : widget.item.backdrop,
      isSeries: true,
      overview: next['overview']?.toString() ?? '',
      rating: widget.item.rating,
      releaseDate: next['airDate']?.toString() ?? '',
      voteAverage: widget.item.voteAverage,
    );
    try {
      await _player.pause();
    } catch (_) {}
    if (!mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    final pickerContext = navigator.context;
    navigator.pop();
    await Future<void>.delayed(const Duration(milliseconds: 240));
    await openStremioStreamPicker(
      pickerContext,
      nextItem,
      videoType: 'series',
      videoId: videoId,
      serverSearchTitle: seriesTitle,
      serverSeasonNumber: season,
      serverEpisodeNumber: episode,
      autoResumeSingleSource: true,
    );
  }

  Widget _buildSkipIntroOverlay() {
    if (!_hasRenderedFirstFrame) return const SizedBox.shrink();
    final state = _playback.value;
    final posSec = state.position.inMilliseconds / 1000.0;
    final durSec = state.duration.inMilliseconds / 1000.0;
    if (durSec <= 0) return const SizedBox.shrink();
    final display = _computeSkipDisplay(posSec, durSec);
    // Harbor anchors the pill at bottom-44 (176px) on the right. On short
    // landscape screens that fixed offset sits mid-screen, so clamp it to a
    // fraction of the viewport and, when the controls are visible, anchor just
    // above the real measured controls height instead of a guess.
    final screenH = MediaQuery.sizeOf(context).height;
    final controlsH = bottomControlsHeightNotifier.value;
    final visibleBottom = controlsH > 0
        ? controlsH + 26.0
        : math.min(262.0, screenH * 0.6);
    final hiddenBottom = math.max(24.0, math.min(176.0, screenH * 0.22));
    final bottom = _controlsVisible ? visibleBottom : hiddenBottom;
    return ValueListenableBuilder<double>(
      valueListenable: bottomControlsHeightNotifier,
      builder: (context, _, __) => AnimatedPositioned(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        right: 28,
        bottom: bottom,
        child: _SkipPillLayer(
          display: display,
          remainingSec: math.max(0.0, durSec - posSec),
          controlsVisible: _controlsVisible,
          onSkip: _onSkipSegmentPressed,
          onNextEpisode: () {
            _autoNextFired = true;
            unawaited(_playNextEpisode());
          },
          onCancelAutoNext: _cancelAutoNext,
          onDismiss: display?.displayKey == null
              ? null
              : (key) => _dismissSkipSegment(key!),
        ),
      ),
    );
  }
}
