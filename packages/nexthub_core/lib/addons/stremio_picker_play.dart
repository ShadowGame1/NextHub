part of 'addons.dart';

// Stream picker: playback and resume actions.
extension _StreamPickerPlay on StremioStreamPickerSheetState {
  Future<void> _playOffer(StremioStreamOffer offer) async {
    if (offer.isTorrent) {
      setState(() {
        _activeTorrentOffer = offer;
        _loadingOffer = null;
      });
      return;
    }
    setState(() => _loadingOffer = offer.displayTitle);
    try {
      await _openPlayerForOffer(offer, offer.url!);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingOffer = null);
      showAppToast(context, 'تعذر تشغيل المصدر: $error', error: true);
    }
  }

  Future<void> _openPlayerForOffer(
    StremioStreamOffer offer,
    String url, {
    String? torrentStatsUrl,
    String? subtitleFileName,
    int? subtitleFileSize,
    String? subtitleVideoHash,
    StremioTorrentPlaybackSource? torrentSource,
  }) async {
    if (!mounted) return;
    final navigator = Navigator.of(context, rootNavigator: true);
      // Pop the picker off ITS navigator (the nested one when the
      // sheet is a bottom sheet/dialog), not the root: popping the
      // root pops the home page and a player back then lands on a
      // black, route-less screen.
      final sheetNavigator = Navigator.of(context);
    final playerRoute = createInstantPlayerRoute(
      PlayerPage(
        item: widget.item,
        mediaUrl: url,
        sourceHeaders: offer.headers,
        stopTorrentServerOnClose: false,
        torrentStatsUrl: torrentStatsUrl,
        subtitleType: widget.videoType,
        subtitleVideoId: widget.videoId,
        subtitleFileName:
            subtitleFileName ?? offer.filename ?? fileNameFromUrl(url),
        subtitleFileSize: subtitleFileSize ?? offer.videoSize,
        subtitleVideoHash: subtitleVideoHash ?? offer.videoHash,
        initialSubtitleTrackId: widget.subtitleTrackId,
        externalSubtitlePath: widget.externalSubtitlePath,
        externalSubtitleName: widget.externalSubtitleName,
        watchKey: watchProgressKey(widget.item, videoId: widget.videoId),
        watchVideoId: widget.videoId,
        catalogVideoId: widget.videoId,
        watchSeriesTitle: widget.serverSearchTitle,
        watchSeasonNumber: widget.serverSeasonNumber,
        watchEpisodeNumber: widget.serverEpisodeNumber,
        watchSourceType: offer.isTorrent ? 'torrent' : 'direct',
        watchInfoHash: torrentSource?.infoHash,
        watchFileIndex: torrentSource?.fileIndex,
        watchTrackers: torrentSource?.trackers ?? const [],
        watchFileName:
            subtitleFileName ?? offer.filename ?? fileNameFromUrl(url),
        watchFileSize: offer.videoSize,
        initialPosition: widget.initialPosition,
        initialPositionFraction: widget.resumeFraction,
      ),
    );
    sheetNavigator.pop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await navigator.push(playerRoute);
  }

  Future<void> _closePicker() async {
    if (_activeTorrentOffer != null) {
      await StremioTorrentServer.stopServer();
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _backToSources() {
    unawaited(StremioTorrentServer.stopServer());
    setState(() => _activeTorrentOffer = null);
  }

  Future<void> _resumeSavedTorrent() async {
    final progress = widget.resumeProgress;
    if (progress?.infoHash == null || progress?.fileIndex == null) return;
    setState(() => _loadingOffer = 'saved-torrent');
    try {
      final restored = await StremioTorrentServer.restoreTorrentSource(
        infoHash: progress!.infoHash!,
        fileIndex: progress.fileIndex!,
        trackers: progress.trackers,
      );
      if (!mounted) return;
      final navigator = Navigator.of(context, rootNavigator: true);
      // Pop the picker off ITS navigator (the nested one when the
      // sheet is a bottom sheet/dialog), not the root: popping the
      // root pops the home page and a player back then lands on a
      // black, route-less screen.
      final sheetNavigator = Navigator.of(context);
      final playerRoute = createInstantPlayerRoute(
        PlayerPage(
          item: progress.item,
          mediaUrl: restored.url,
          stopTorrentServerOnClose: false,
          torrentStatsUrl: restored.statsUrl,
          subtitleType: widget.videoType,
          subtitleVideoId: progress.catalogVideoId,
          subtitleFileName: progress.fileName,
          initialSubtitleTrackId: widget.subtitleTrackId,
          externalSubtitlePath: widget.externalSubtitlePath,
          externalSubtitleName: widget.externalSubtitleName,
          watchKey: progress.key,
          watchVideoId: progress.catalogVideoId ?? progress.videoId,
          catalogVideoId: progress.catalogVideoId,
          watchSeriesTitle: progress.seriesTitle,
          watchSeasonNumber: progress.seasonNumber,
          watchEpisodeNumber: progress.episodeNumber,
          watchSourceType: 'torrent',
          watchInfoHash: progress.infoHash,
          watchFileIndex: progress.fileIndex,
          watchTrackers: progress.trackers,
          watchFileName: progress.fileName,
          initialPosition: widget.initialPosition,
          initialPositionFraction: widget.resumeFraction,
        ),
      );
      sheetNavigator.pop();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await navigator.push(playerRoute);
    } catch (error) {
      if (mounted) {
        setState(() => _loadingOffer = null);
        showAppToast(context, 'Could not restore torrent: $error', error: true);
      }
    }
  }

  Future<void> _resumeSavedSource() async {
    final progress = widget.resumeProgress;
    if (progress == null || progress.sourceUrl.isEmpty) return;
    final navigator = Navigator.of(context, rootNavigator: true);
      // Pop the picker off ITS navigator (the nested one when the
      // sheet is a bottom sheet/dialog), not the root: popping the
      // root pops the home page and a player back then lands on a
      // black, route-less screen.
      final sheetNavigator = Navigator.of(context);
    final playerRoute = createInstantPlayerRoute(
      PlayerPage(
        item: progress.item,
        mediaUrl: progress.sourceUrl,
        sourceHeaders: progress.headers,
        torrentStatsUrl: progress.statsUrl,
        subtitleType: widget.videoType,
        subtitleVideoId: progress.catalogVideoId,
        subtitleFileName: progress.fileName,
        initialSubtitleTrackId: widget.subtitleTrackId,
        externalSubtitlePath: widget.externalSubtitlePath,
        externalSubtitleName: widget.externalSubtitleName,
        watchKey: progress.key,
        watchVideoId: progress.videoId,
        catalogVideoId: progress.catalogVideoId,
        watchSeriesTitle: progress.seriesTitle,
        watchSeasonNumber: progress.seasonNumber,
        watchEpisodeNumber: progress.episodeNumber,
        watchSourceType: progress.sourceType,
        watchInfoHash: progress.infoHash,
        watchFileIndex: progress.fileIndex,
        watchTrackers: progress.trackers,
        watchFileName: progress.fileName,
        initialPosition: widget.initialPosition,
        initialPositionFraction: widget.resumeFraction,
      ),
    );
    sheetNavigator.pop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await navigator.push(playerRoute);
  }

  Future<void> _playLocal([LocalVideoEntry? override]) async {
    final entry = override ?? widget.localEntry;
    if (entry == null) return;
    final navigator = Navigator.of(context, rootNavigator: true);
      // Pop the picker off ITS navigator (the nested one when the
      // sheet is a bottom sheet/dialog), not the root: popping the
      // root pops the home page and a player back then lands on a
      // black, route-less screen.
      final sheetNavigator = Navigator.of(context);
    final playerRoute = createInstantPlayerRoute(
      PlayerPage(
        item: widget.item,
        mediaUrl: entry.location,
        subtitleType: widget.videoType,
        subtitleVideoId: widget.videoId.isEmpty ? null : widget.videoId,
        subtitleFileName: entry.fileName,
        subtitleFileSize: entry.sizeBytes,
        initialSubtitleTrackId: widget.subtitleTrackId,
        externalSubtitlePath: widget.externalSubtitlePath,
        externalSubtitleName: widget.externalSubtitleName,
        watchKey: watchProgressKey(
          widget.item,
          videoId: widget.videoId.isEmpty ? null : widget.videoId,
        ),
        watchVideoId: widget.videoId.isEmpty ? null : widget.videoId,
        catalogVideoId: widget.videoId.isEmpty ? null : widget.videoId,
        watchSeriesTitle: widget.serverSearchTitle,
        watchSeasonNumber: widget.serverSeasonNumber,
        watchEpisodeNumber: widget.serverEpisodeNumber,
        watchSourceType: 'local',
        watchFileName: entry.fileName,
        initialPosition: widget.initialPosition,
        initialPositionFraction: widget.resumeFraction,
      ),
    );
    sheetNavigator.pop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    await navigator.push(playerRoute);
  }

  Future<void> _playEmbyMatch(EmbyServerMatch match) async {
    final client = EmbyClient(match.server);
    final navigator = Navigator.of(context, rootNavigator: true);
      // Pop the picker off ITS navigator (the nested one when the
      // sheet is a bottom sheet/dialog), not the root: popping the
      // root pops the home page and a player back then lands on a
      // black, route-less screen.
      final sheetNavigator = Navigator.of(context);
    setState(() => _loadingOffer = 'emby:${match.server.name}');
    try {
      final startPosition = widget.resumeFraction != null
          ? Duration.zero
          : widget.initialPosition > Duration.zero
          ? widget.initialPosition
          : match.item.playbackPosition;
      final playback = await client.beginPlayback(
        match.item,
        startPosition: startPosition,
      );
      try {
        await client.reportPlaybackStart(playback);
      } catch (_) {}
      if (!mounted) return;
      DateTime lastProgress = DateTime.fromMillisecondsSinceEpoch(0);
      final playerRoute = createInstantPlayerRoute(
        PlayerPage(
          item: widget.item,
          mediaUrl: playback.streamUri.toString(),
          sourceHeaders: client.headers,
          subtitleType: widget.videoType,
          subtitleVideoId: widget.videoId.isEmpty ? null : widget.videoId,
          externalSubtitlePath: widget.externalSubtitlePath,
          externalSubtitleName: widget.externalSubtitleName,
          subtitleFileName: match.item.name,
          watchKey: 'emby:${client.progressServerKey}:${match.item.id}',
          watchVideoId: match.item.id,
          catalogVideoId: widget.videoId.isEmpty ? null : widget.videoId,
          watchSeriesTitle: widget.serverSearchTitle,
          watchSeasonNumber: widget.serverSeasonNumber,
          watchEpisodeNumber: widget.serverEpisodeNumber,
          watchSourceType: 'emby',
          watchFileName: match.item.name,
          initialPosition: startPosition,
          initialPositionFraction: widget.resumeFraction,
          onPlaybackProgress: (position, duration, paused) async {
            final now = DateTime.now();
            if (now.difference(lastProgress) < const Duration(seconds: 15)) {
              return;
            }
            lastProgress = now;
            await client.reportPlaybackProgress(
              playback,
              position,
              paused: paused,
            );
          },
          onPlaybackStopped: (position, _) =>
              client.reportPlaybackStopped(playback, position),
        ),
      );
      sheetNavigator.pop();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await navigator.push(playerRoute);
    } catch (error) {
      if (mounted) {
        setState(() => _loadingOffer = null);
        showAppToast(
          context,
          'Could not start Emby playback: $error',
          error: true,
        );
      }
    }
  }

  void _playHarborOffer(StremioStreamOffer offer) {
    if (_loadingOffer != null) return;
    if (widget.downloadMode && offer.isTorrent) {
      setState(() => _activeTorrentOffer = offer);
    } else if (!widget.downloadMode) {
      _playOffer(offer);
    }
  }
}
