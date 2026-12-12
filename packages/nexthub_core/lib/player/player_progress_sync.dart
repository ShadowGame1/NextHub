part of 'player.dart';

// Watch-progress fan-out: Trakt scrobbling, Stremio library sync and
// media-server progress reports.
extension PlayerStateProgressSync on PlayerPageState {
  Future<void> _onTraktPlayingChanged(bool playing) async {
    // Keep the screen on while the video is actually playing.
    if (playing) {
      unawaited(WakelockPlus.enable().catchError((_) {}));
    } else {
      unawaited(WakelockPlus.disable().catchError((_) {}));
    }
    if (playing) {
      _startStremioProgressSync();
      unawaited(_syncStremioProgress(terminal: false));
    } else {
      _stremioProgressTimer?.cancel();
      _stremioProgressTimer = null;
      unawaited(_syncStremioProgress(terminal: false));
    }
    // Harbor useMediaServerProgress: report once on the playing→paused edge.
    if (!playing && _serverSyncTargets.isNotEmpty) {
      if (!_serverSyncPausedReported) {
        _serverSyncPausedReported = true;
        unawaited(_reportServerProgress(paused: true));
      }
    } else if (playing) {
      _serverSyncPausedReported = false;
    }
    if (!TraktService.instance.scrobblingActive) return;
    final state = _player.state;
    final duration = state.duration;
    final position = state.position;
    if (duration <= Duration.zero || position <= Duration.zero) return;
    // Harbor's STUB_MAX_SEC: content under 150s is a stub, never scrobbled.
    if (duration.inSeconds < 150) return;
    final pct = position.inMilliseconds / duration.inMilliseconds * 100;
    if (pct < 1) return;
    var tmdbId = widget.item.id;
    if (tmdbId <= 0) {
      // Plays started from an id-less entry (imported tracker card, add-on
      // meta) still scrobble: resolve the identity once, then reuse it for
      // every later write of this playback.
      _resolvedPlaybackTmdbId ??= (await TmdbIdentity.forItem(widget.item))
          ?.tmdbId;
      tmdbId = _resolvedPlaybackTmdbId ?? 0;
      if (tmdbId <= 0) return;
    }
    final season = widget.watchSeasonNumber;
    final episode = widget.watchEpisodeNumber;
    if (widget.item.isSeries && (season == null || episode == null)) return;
    if (playing) {
      if (_traktStopSent) {
        if (pct >= PlayerPageState.watchedMarkPct) return;
        _traktStopSent = false;
      }
      if (_traktStartSent) return;
      _traktStartSent = true;
      unawaited(
        TraktService.instance.commitPlaybackState(
          'start',
          tmdbId: tmdbId,
          isSeries: widget.item.isSeries,
          season: season,
          episode: episode,
          progressPct: pct,
        ),
      );
    } else if (_traktStartSent && !_traktStopSent && pct < PlayerPageState.watchedMarkPct) {
      unawaited(
        TraktService.instance.commitPlaybackState(
          'pause',
          tmdbId: tmdbId,
          isSeries: widget.item.isSeries,
          season: season,
          episode: episode,
          progressPct: pct,
        ),
      );
    }
  }

  /// Harbor useMediaServerProgress: resolve the fan-out targets once per
  /// playback (identity match against every enabled server's index).
  Future<void> _initServerProgressSync() async {
    if (_serverSyncTargetsReady) return;
    _serverSyncTargetsReady = true;
    final videoId = widget.watchVideoId ?? widget.catalogVideoId ?? '';
    final targets = await embyProgressSyncTargets(widget.item, videoId);
    if (!mounted || targets.isEmpty) return;
    _serverSyncTargets = targets;
    _serverSyncTimer ??= Timer.periodic(_progressSyncInterval, (_) {
      unawaited(_reportServerProgress(paused: false));
    });
  }

  /// Harbor report(): position/watched to all servers that hold this title.
  Future<void> _reportServerProgress({required bool paused}) async {
    if (_serverSyncTargets.isEmpty) return;
    final state = _player.state;
    final duration = state.duration;
    if (duration.inSeconds < _progressSyncMinDurationSec) return;
    final position = state.position > _lastObservedWatchPosition
        ? state.position
        : _lastObservedWatchPosition;
    if (position <= Duration.zero) return;
    final pct = duration.inMilliseconds > 0
        ? position.inMilliseconds / duration.inMilliseconds
        : 0.0;
    final watched = !_serverSyncWatchedSent && pct >= 0.9;
    if (watched) _serverSyncWatchedSent = true;
    await embyProgressSyncReportAll(
      targets: _serverSyncTargets,
      position: position,
      duration: duration,
      watched: watched,
      paused: paused,
    );
  }

  /// Harbor use-stremio-sync: the Stremio library item gets the playback
  /// position every 30s while playing, at the pause edge and on exit, so
  /// Stremio's own Continue Watching and resume stay truthful.
  void _startStremioProgressSync() {
    _stremioProgressTimer ??= Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_syncStremioProgress(terminal: false));
    });
  }

  Future<void> _syncStremioProgress({required bool terminal}) async {
    final state = _player.state;
    final duration = state.duration;
    final position = terminal ? _lastObservedWatchPosition : state.position;
    if (!terminal && position <= _lastStremioPosition) return;
    if (duration <= Duration.zero) return;
    if (position.inSeconds < 6 && !terminal) return;
    final ms = position.inMilliseconds;
    if (!terminal && (_lastStremioSyncMs - ms).abs() < 4000) return;
    _lastStremioSyncMs = ms;
    _lastStremioPosition = position;
    await StremioBridges.syncPlaybackProgress(
      widget.item,
      position: position,
      duration: duration,
      terminal: terminal,
      season: widget.watchSeasonNumber,
      episode: widget.watchEpisodeNumber,
    );
  }

  Future<void> _checkTraktStop(Duration position) async {
    if (!TraktService.instance.scrobblingActive || _traktStopSent) return;
    if (!_traktStartSent) return;
    final duration = _player.state.duration;
    if (duration <= Duration.zero || position <= Duration.zero) return;
    final pct = position.inMilliseconds / duration.inMilliseconds * 100;
    if (pct < PlayerPageState.watchedMarkPct) return;
    _traktStopSent = true;
    var tmdbId = widget.item.id;
    tmdbId = tmdbId > 0
        ? tmdbId
        : (await TmdbIdentity.forItem(widget.item))?.tmdbId ?? 0;
    if (tmdbId <= 0) return;
    unawaited(
      TraktService.instance.commitWatchedEpisode(
        tmdbId: tmdbId,
        isSeries: widget.item.isSeries,
        season: widget.watchSeasonNumber,
        episode: widget.watchEpisodeNumber,
        progressPct: 100,
      ),
    );
    unawaited(_syncStremioProgress(terminal: true));
  }

  Future<void> _sendTraktFinalScrobble() async {
    if (!TraktService.instance.scrobblingActive) return;
    if (!_traktStartSent || _traktStopSent) return;
    final duration = _player.state.duration;
    final position = _lastObservedWatchPosition;
    if (duration <= Duration.zero || position <= Duration.zero) return;
    var tmdbId = widget.item.id;
    if (tmdbId <= 0) {
      tmdbId =
          (await TmdbIdentity.forItem(widget.item))?.tmdbId ??
          _resolvedPlaybackTmdbId ??
          0;
      if (tmdbId <= 0) return;
    }
    final pct = position.inMilliseconds / duration.inMilliseconds * 100;
    // Harbor's WATCHED_MARK_PCT: at/above it the exit is a stop (watched),
    // below it a pause stays resumable on other devices.
    if (pct >= PlayerPageState.watchedMarkPct) {
      _traktStopSent = true;
      unawaited(
        TraktService.instance.commitWatchedEpisode(
          tmdbId: tmdbId,
          isSeries: widget.item.isSeries,
          season: widget.watchSeasonNumber,
          episode: widget.watchEpisodeNumber,
          progressPct: 100,
        ),
      );
      unawaited(_syncStremioProgress(terminal: true));
      return;
    }
    _traktStopSent = false;
    unawaited(_syncStremioProgress(terminal: true));
    unawaited(
      TraktService.instance.commitPlaybackState(
        'pause',
        tmdbId: tmdbId,
        isSeries: widget.item.isSeries,
        season: widget.watchSeasonNumber,
        episode: widget.watchEpisodeNumber,
        progressPct: pct,
      ),
    );
  }

  Future<void> _persistWatchProgress({Duration? positionOverride}) async {
    if ((widget.initialPosition > Duration.zero ||
            (widget.initialPositionFraction ?? 0) > 0) &&
        !_initialPositionRestored) {
      return;
    }
    final state = _player.state;
    final position =
        positionOverride ??
        (_lastObservedWatchPosition > Duration.zero
            ? _lastObservedWatchPosition
            : state.position);
    if (state.duration <= Duration.zero || position <= Duration.zero) {
      return;
    }
    if (kDebugMode) {
      debugPrint(
        'NextHub progress: ${position.inSeconds}s/${state.duration.inSeconds}s '
        'source=${_source.sourceType}',
      );
    }
    await WatchProgressManager().update(
      key:
          widget.watchKey ??
          watchProgressKey(widget.item, videoId: widget.watchVideoId),
      item: widget.item,
      sourceType: _source.sourceType,
      sourceUrl: _source.url ?? '',
      headers: _source.headers,
      videoId: widget.watchVideoId,
      catalogVideoId: widget.catalogVideoId ?? widget.subtitleVideoId,
      seriesTitle: widget.watchSeriesTitle,
      seasonNumber: widget.watchSeasonNumber,
      episodeNumber: widget.watchEpisodeNumber,
      infoHash: _source.infoHash,
      fileIndex: _source.fileIndex,
      trackers: _source.trackers,
      statsUrl: _source.statsUrl,
      fileName: _source.fileName ?? widget.subtitleFileName,
      position: position,
      duration: state.duration,
    );
    try {
      await widget.onPlaybackProgress?.call(
        position,
        state.duration,
        !state.playing,
      );
      await _source.onProgress?.call(position, state.duration, !state.playing);
    } catch (_) {}
  }
}
