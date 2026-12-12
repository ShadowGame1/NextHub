part of 'player.dart';

// Source switching and playback menus: stream switcher, server quality
// presets, audio options, the settings panel, screenshots and locks.
extension PlayerStateSources on PlayerPageState {
  /// Harbor use-stream-switcher: swap sources in place — the player is never
  /// unmounted, and playback resumes from the current position.
  Future<void> _switchSource(StremioSwitchChoice choice) async {
    if (choice.url.isEmpty) return;
    final resumeAt = _player.state.position > _lastObservedWatchPosition
        ? _player.state.position
        : _lastObservedWatchPosition;
    final subtitleTrack = _player.state.track.subtitle;
    setState(() {
      _source = _PlaybackSource(
        url: choice.url,
        headers: choice.headers,
        sourceType: choice.sourceType,
        infoHash: choice.infoHash,
        fileIndex: choice.fileIndex,
        trackers: choice.trackers,
        fileName: choice.fileName,
        fileSize: choice.fileSize,
        statsUrl: choice.statsUrl,
        addonName: choice.addonName,
        sourceTitle: choice.title,
        onProgress: choice.onProgress,
        onStopped: choice.onStopped,
        embyServerUrl: choice.embyServerUrl,
        embyItemId: choice.embyItemId,
      );
      _stubCheckedUrl = null;
      _playbackError = null;
      _pendingPlaybackError = null;
      _initialPositionRestored = false;
      _resumeTargetPosition = resumeAt > Duration.zero ? resumeAt : null;
      _resumeCorrectionCount = 0;
      _resumeCorrectionUntil = null;
    });
    _torrentStatsTimer?.cancel();
    _torrentStatsTimer = null;
    _torrentStats.value = null;
    if (choice.statsUrl case final statsUrl? when statsUrl.isNotEmpty) {
      _loadTorrentStats(statsUrl);
      _torrentStatsTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _loadTorrentStats(statsUrl),
      );
    }
    _showPreparingOverlay = true;
    await _openSource(choice.url, skipCompatibilityPrompt: true);
    if (!mounted) return;
    if (resumeAt > const Duration(seconds: 5)) {
      try {
        await _player.seek(resumeAt);
      } catch (_) {}
    }
    // Keep the viewer's subtitle selection across the swap.
    if (subtitleTrack.id != 'auto') {
      try {
        await _player.setSubtitleTrack(subtitleTrack);
      } catch (_) {}
    }
  }

  /// Harbor HomeServerQualityControl: quality presets popup.
  Future<void> _showServerQualityMenu() async {
    final current =
        MediaSourceSettings().servers
            .where((server) => server.url == _source.embyServerUrl)
            .map((server) => server.preferredQuality)
            .firstOrNull ??
        'original';
    final selected = await showDialog<String>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .54),
      builder: (dialogContext) => subtitlePopupSurface(
        context,
        heightFactor: .42,
        maxHeight: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  HarborIcon(HarborIcons.speed_rounded, color: cyanColor),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Home server quality',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const HarborIcon(HarborIcons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white12),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 6),
                children: [
                  for (final preset in embyQualityPresets)
                    ListTile(
                      dense: true,
                      title: Text(
                        preset.label,
                        style: TextStyle(
                          color: preset.id == current
                              ? cyanColor
                              : Colors.white,
                          fontWeight: preset.id == current
                              ? FontWeight.w800
                              : FontWeight.w500,
                        ),
                      ),
                      trailing: preset.id == current
                          ? HarborIcon(
                              HarborIcons.check_rounded,
                              color: cyanColor,
                            )
                          : null,
                      onTap: () => Navigator.pop(dialogContext, preset.id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (selected == null || selected == current) return;
    await _switchServerQuality(selected);
  }

  /// Harbor switchMediaServerQuality: re-open the same Emby item at the new
  /// quality preset, resuming from the current position, in place.
  Future<void> _switchServerQuality(String quality) async {
    if (_source.sourceType != 'emby') return;
    EmbyServerConfig? server;
    String? itemId;
    final contextUrl = _source.embyServerUrl;
    if (contextUrl != null && contextUrl.isNotEmpty) {
      itemId = _source.embyItemId;
      for (final candidate in MediaSourceSettings().servers) {
        if (candidate.url == contextUrl) {
          server = candidate;
          break;
        }
      }
    } else {
      // The emby watch key encodes which server/library item is playing.
      final videoId = widget.watchVideoId ?? '';
      final key = widget.watchKey ?? '';
      for (final candidate in MediaSourceSettings().servers) {
        final client = EmbyClient(candidate);
        if (key == 'emby:${client.progressServerKey}:$videoId') {
          server = candidate;
          itemId = videoId;
          break;
        }
      }
    }
    if (server == null || itemId == null) return;
    try {
      final client = EmbyClient(server);
      final item = await client.getJson(
        'Users/${Uri.encodeComponent(server.userId)}/Items/${Uri.encodeComponent(itemId)}',
      );
      final libraryItem = EmbyLibraryItem(
        id: itemId,
        name: item['Name']?.toString() ?? widget.item.title,
        type: item['Type']?.toString() ?? 'Movie',
        raw: item,
      );
      final playback = await client.beginPlayback(
        libraryItem,
        startPosition: _player.state.position,
        quality: quality,
      );
      try {
        await client.reportPlaybackStart(playback);
      } catch (_) {}
      if (!mounted) return;
      await _switchSource(
        StremioSwitchChoice(
          url: playback.streamUri.toString(),
          headers: client.headers,
          sourceType: 'emby',
          addonName: server.name,
          title: libraryItem.name,
          embyServerUrl: server.url,
          embyItemId: itemId,
          onProgress: (position, duration, paused) =>
              client.reportPlaybackProgress(playback, position, paused: paused),
          onStopped: (position, duration) =>
              client.reportPlaybackStopped(playback, position),
        ),
      );
      // Harbor updateMediaServerConnection: remember the preferred quality.
      final settings = MediaSourceSettings();
      final index = settings.servers.indexOf(server);
      if (index >= 0 && settings.servers[index].preferredQuality != quality) {
        final previous = settings.servers[index];
        settings.servers[index] = EmbyServerConfig(
          name: previous.name,
          url: previous.url,
          username: previous.username,
          userId: previous.userId,
          serverId: previous.serverId,
          accessToken: previous.accessToken,
          writeProgress: previous.writeProgress,
          fanOut: previous.fanOut,
          preferredQuality: quality,
        );
        await settings.saveServers();
      }
    } catch (error) {
      if (!mounted) return;
      showAppToast(context, 'Could not switch quality: $error', error: true);
    }
  }

  void _openStreamSwitcher() {
    // Harbor: the in-place switcher overlay. Never navigate to the full
    // picker from here — that unmounts the player and stops the movie.
    if (_source.url?.isNotEmpty != true) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .72),
      useSafeArea: true,
      builder: (_) => StreamSwitcherSheet(
        item: widget.item,
        videoType:
            widget.subtitleType ?? (widget.item.isSeries ? 'series' : 'movie'),
        videoId: widget.watchVideoId ?? widget.catalogVideoId ?? '',
        seriesTitle: widget.watchSeriesTitle,
        seasonNumber: widget.watchSeasonNumber,
        episodeNumber: widget.watchEpisodeNumber,
        currentPosition: _player.state.position > _lastObservedWatchPosition
            ? _player.state.position
            : _lastObservedWatchPosition,
        current: _source,
        onSwitch: _switchSource,
      ),
    );
  }

  Future<void> _showAudioOptions() async {
    final player = _player;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) => subtitlePopupSurface(
        context,
        heightFactor: .52,
        maxHeight: 420,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  HarborIcon(HarborIcons.audiotrack_rounded, color: cyanColor),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Audio tracks',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const HarborIcon(HarborIcons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white12),
            Expanded(
              child: ValueListenableBuilder<_PlaybackUiState>(
                valueListenable: _playback,
                builder: (context, state, _) => ListView(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  children: [
                    ListTile(
                      leading: HarborIcon(
                        HarborIcons.auto_awesome_rounded,
                        color: cyanColor,
                      ),
                      title: const Text('Automatic'),
                      trailing: player.state.track.audio.id == 'auto'
                          ? HarborIcon(
                              HarborIcons.check_rounded,
                              color: cyanColor,
                            )
                          : null,
                      onTap: () async {
                        await player.setAudioTrack(AudioTrack.auto());
                        _refreshMediaKitState();
                      },
                    ),
                    ListTile(
                      leading: HarborIcon(
                        HarborIcons.volume_off_rounded,
                        color: cyanColor,
                      ),
                      title: const Text('Off'),
                      trailing: player.state.track.audio.id == 'no'
                          ? HarborIcon(
                              HarborIcons.check_rounded,
                              color: cyanColor,
                            )
                          : null,
                      onTap: () async {
                        await player.setAudioTrack(AudioTrack.no());
                        _refreshMediaKitState();
                      },
                    ),
                    ...state.audioTracks.map((track) {
                      final selectedTrack = player.state.tracks.audio
                          .where((value) => value.id == track.id)
                          .firstOrNull;
                      return ListTile(
                        leading: HarborIcon(
                          HarborIcons.audiotrack_rounded,
                          color: cyanColor,
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: track.details.isEmpty
                            ? null
                            : Text(track.details),
                        trailing: track.selected
                            ? HarborIcon(
                                HarborIcons.check_rounded,
                                color: cyanColor,
                              )
                            : null,
                        onTap: () async {
                          if (selectedTrack != null) {
                            await player.setAudioTrack(selectedTrack);
                          }
                          _refreshMediaKitState();
                        },
                      );
                    }),
                    if (state.audioTracks.isEmpty)
                      const ListTile(
                        title: Text('No other audio tracks found.'),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPlayerSettingsPanel() async {
    final size = MediaQuery.of(context).size;
    final isLandscape = size.width > size.height;
    String? serverQualityLabel;
    if (_source.sourceType == 'emby') {
      final server = MediaSourceSettings().servers
          .where((server) => server.url == _source.embyServerUrl)
          .firstOrNull;
      serverQualityLabel = embyQualityPreset(server?.preferredQuality ?? '')
          .label;
    }
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) {
        // Harbor behavior: picking a row dismisses the panel, opens the
        // target, and the panel returns once the target is closed, so the
        // panel stays available for more changes until it is closed for good.
        VoidCallback panelTarget(Future<void> Function() target) => () async {
          Navigator.pop(dialogContext);
          try {
            await target();
          } catch (error) {
            if (mounted) {
              showAppToast(context, 'Could not open: $error', error: true);
            }
          }
          if (mounted) await _showPlayerSettingsPanel();
        };
        final panel = _PlayerSettingsPanel(
          onAudio: panelTarget(_showAudioOptions),
          onSubtitles: panelTarget(() => _showSubtitleOptions()),
          onDecoder: Platform.isAndroid
              ? panelTarget(_showDecoderOptions)
              : null,
          onPicture: panelTarget(_showPictureMenu),
          onServerQuality: _source.sourceType == 'emby'
              ? panelTarget(_showServerQualityMenu)
              : null,
          serverQualityLabel: serverQualityLabel,
          onScreenshot: _takeScreenshot,
          onClose: () => Navigator.pop(dialogContext),
          onChapters: _skipChapters.isNotEmpty
              ? panelTarget(_showChapterMenu)
              : null,
          onSubSync: () {
            Navigator.pop(dialogContext);
            _returnToSettingsPanelAfterSubSync = true;
            unawaited(_openSubSyncBar());
          },
          onStats: () {
            _toggleStatsOverlay();
            Navigator.pop(dialogContext);
            unawaited(_showPlayerSettingsPanel());
          },
          statsOn: _statsOverlayVisible,
        );
        if (isLandscape) {
          return Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: 300,
                height: size.height - 24,
                child: panel,
              ),
            ),
          );
        }
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 28, left: 14, right: 14),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: panel,
            ),
          ),
        );
      },
    );
  }

  Future<void> _takeScreenshot() async {
    try {
      Uint8List? bytes;
      if (Platform.isAndroid && _useNativeAndroidSurface) {
        try {
          bytes = await PlayerPageState._mpvSurfaceChannel.invokeMethod<Uint8List>(
            'captureSurface',
          );
        } catch (_) {}
      } else {
        final renderObject = _videoCaptureKey.currentContext
            ?.findRenderObject();
        if (renderObject is RenderRepaintBoundary) {
          final image = await renderObject.toImage(
            pixelRatio: MediaQuery.devicePixelRatioOf(context)
                .clamp(1.0, 2.0)
                .toDouble(),
          );
          try {
            final data = await image.toByteData(format: ImageByteFormat.png);
            if (data != null) {
              bytes = data.buffer.asUint8List(
                data.offsetInBytes,
                data.lengthInBytes,
              );
            }
          } finally {
            image.dispose();
          }
        }
      }
      bytes ??= await _player.screenshot(
        format: 'image/png',
        includeLibassSubtitles: true,
      );
      if (bytes == null || bytes.isEmpty) {
        throw StateError('No video frame is available yet.');
      }
      final now = DateTime.now();
      final fileName =
          'nexthub_${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
          '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}.png';
      String savedLocation;
      if (Platform.isAndroid) {
        final location =
            await const MethodChannel('com.example.nexthub/local_media')
                .invokeMethod<String>('saveScreenshot', {
                  'bytes': bytes,
                  'fileName': fileName,
                });
        savedLocation = location ?? 'Photos/Nexthub';
      } else {
        final home =
            Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
        if (home == null ||
            !(Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
          throw UnsupportedError(
            'Saving screenshots is not supported on this device.',
          );
        }
        final folder = Directory(
          '$home${Platform.pathSeparator}Pictures${Platform.pathSeparator}Nexthub',
        );
        await folder.create(recursive: true);
        final file = File('${folder.path}${Platform.pathSeparator}$fileName');
        await file.writeAsBytes(bytes, flush: true);
        savedLocation = file.path;
      }
      if (mounted) {
        showAppToast(
          context,
          Platform.isAndroid
              ? 'Screenshot saved to Photos/Nexthub.'
              : 'Screenshot saved: $savedLocation',
        );
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not save screenshot: $error', error: true);
      }
    }
  }

  void _toggleLock() {
    setState(() {
      _locked = !_locked;
      _unlockDrag = 0;
      _controlsVisible = !_locked;
    });
    if (!_locked) _scheduleHide();
  }

  Future<void> _toggleOrientation() async {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    await SystemChrome.setPreferredOrientations(
      isLandscape
          ? const [DeviceOrientation.portraitUp]
          : const [
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ],
    );
  }
}
