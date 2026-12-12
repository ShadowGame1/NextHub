part of 'player.dart';

String? _subtitleTypeface(String family) => switch (family) {
  'ThmanyahSerifText' => 'ThmanyahSerifText',
  'Default' => null,
  'Sans' => 'sans-serif',
  'Serif' => 'serif',
  'Monospace' => 'monospace',
  'Device font' => 'NextHubDeviceSubtitle',
  _ => null,
};

Widget subtitlePopupSurface(
  BuildContext context, {
  required Widget child,
  double heightFactor = .72,
  double maxHeight = 560,
  double? width,
}) {
  final size = MediaQuery.sizeOf(context);
  final isTabletTv = tabletTvLayoutIsActive(context);
  // Harbor-style responsive surface: a comfortable centered card on phones
  // and a wider sheet-like panel on tablets/TV, always cleanly rounded.
  final resolvedWidth =
      width ??
      (size.width >= 720
          ? (size.width * (isTabletTv ? .58 : .5))
                .clamp(420.0, 660.0)
                .toDouble()
          : size.width - 32);
  final height = (size.height * heightFactor)
      .clamp(240.0, maxHeight)
      .toDouble();
  return Dialog(
    backgroundColor: Colors.transparent,
    insetPadding: EdgeInsets.symmetric(
      horizontal: size.width >= 720 ? 40 : 16,
      vertical: 24,
    ),
    child: SizedBox(
      width: resolvedWidth,
      height: height,
      child: HeldMenuSurface(child: child),
    ),
  );
}

final ValueNotifier<bool> playerOpenNotifier = ValueNotifier(false);

/// Player surface and responsive controls. A media source can be supplied later.
class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.item,
    this.mediaUrl,
    this.sourceHeaders = const {},
    this.stopTorrentServerOnClose = false,
    this.initialSubtitleTrackId,
    this.externalSubtitlePath,
    this.externalSubtitleName,
    this.torrentStatsUrl,
    this.subtitleType,
    this.subtitleVideoId,
    this.subtitleFileName,
    this.subtitleFileSize,
    this.subtitleVideoHash,
    this.watchKey,
    this.watchVideoId,
    this.catalogVideoId,
    this.watchSeriesTitle,
    this.watchSeasonNumber,
    this.watchEpisodeNumber,
    this.watchSourceType = 'direct',
    this.watchInfoHash,
    this.watchFileIndex,
    this.watchTrackers = const [],
    this.watchFileName,
    this.watchFileSize,
    this.initialPosition = Duration.zero,
    this.initialPositionFraction,
    this.onPlaybackProgress,
    this.onPlaybackStopped,
  });

  final MediaItem item;
  final String? mediaUrl;
  final Map<String, String> sourceHeaders;
  final bool stopTorrentServerOnClose;
  final String? initialSubtitleTrackId;
  final String? externalSubtitlePath;
  final String? externalSubtitleName;
  final String? torrentStatsUrl;
  final String? subtitleType;
  final String? subtitleVideoId;
  final String? subtitleFileName;
  final int? subtitleFileSize;
  final String? subtitleVideoHash;
  final String? watchKey;
  final String? watchVideoId;
  final String? catalogVideoId;
  final String? watchSeriesTitle;
  final int? watchSeasonNumber;
  final int? watchEpisodeNumber;
  final String watchSourceType;
  final String? watchInfoHash;
  final int? watchFileIndex;
  final List<String> watchTrackers;
  final String? watchFileName;

  /// Advertised bytes for dead-stream stub detection (Harbor streamRef.size).
  final int? watchFileSize;
  final Duration initialPosition;

  /// Resume point as a 0..1 fraction of the real runtime (used for remote
  /// entries like Trakt where only the percentage is known upfront).
  final double? initialPositionFraction;
  final Future<void> Function(
    Duration position,
    Duration duration,
    bool paused,
  )?
  onPlaybackProgress;
  final Future<void> Function(Duration position, Duration duration)?
  onPlaybackStopped;

  @override
  State<PlayerPage> createState() => PlayerPageState();
}

class PlayerPageState extends State<PlayerPage> {
  static const MethodChannel _mpvSurfaceChannel = MethodChannel(
    'com.example.nexthub/mpv_surface',
  );
  final GlobalKey _videoCaptureKey = GlobalKey();
  final Completer<void> _nativeSurfaceAvailable = Completer<void>();
  // The session seam: opening adopts a held mini session (same title)
  // instead of creating a player, and closing hands the live session to
  // the mini. The player object survives the page's dispose when it is
  // docked.
  bool _adoptedSession = false;
  bool _handedOffToMini = false;
  // Assigned in initState's first line: the adoption decides which path
  // the rest of initState takes.
  late Player _player;

  Player _adoptHeldPlayerOrNew() {
    final held = bitHeldPlayback;
    final sameItem =
        held != null &&
        held.item.id == widget.item.id &&
        held.item.title == widget.item.title;
    if (held != null && sameItem) {
      _adoptedSession = true;
      nexLog('ADOPT: resuming ${widget.item.title}');
      return held.player;
    }
    if (held != null) {
      // A different title superseded the held session: final reports for
      // it, undock, then tear the old player down.
      final end = held._onSessionEnd;
      final player = held.player;
      bitHeldPlayback = null;
      bitMiniPlayerMediaNotifier.value = null;
      unawaited(
        held.dispose().then(
          (_) => (end?.call() ?? Future<void>.value()).catchError((_) {}),
        ),
      );
    }
    return Player();
  }

  NativePlayer get _nativePlayer => _player.platform! as NativePlayer;
  late final VideoController _video = VideoController(
    _player,
    configuration: VideoControllerConfiguration(
      vo: Platform.isAndroid
          ? (!isPocoDeviceNotifier.value && enhancedHdrToSdrNotifier.value
                ? 'gpu-next'
                : 'gpu')
          : null,
      // The embedded Android SurfaceView is kept for Poco, where HDR output
      // was verified. Other devices use MediaKit's GPU texture output; that
      // path requires mediacodec-copy instead of direct Surface decoding.
      hwdec: Platform.isAndroid
          ? (!isPocoDeviceNotifier.value && enhancedHdrToSdrNotifier.value
                ? 'mediacodec-copy,no'
                : isPocoDeviceNotifier.value
                ? 'mediacodec,mediacodec-copy,no'
                : 'mediacodec-copy,no')
          : null,
      enableHardwareAcceleration: true,
    ),
  );
  final ValueNotifier<_PlaybackUiState> _playback = ValueNotifier(
    const _PlaybackUiState(),
  );
  final ValueNotifier<_AddonSubtitleUiState> _addonSubtitleState =
      ValueNotifier(const _AddonSubtitleUiState());
  final ValueNotifier<_TorrentPlaybackStats?> _torrentStats = ValueNotifier(
    null,
  );
  final ValueNotifier<DateTime> _clockNow = ValueNotifier(DateTime.now());
  Timer? _mediaKitStateTimer;
  Timer? _torrentStatsTimer;
  Timer? _clockTimer;
  Timer? _preparingOverlayTimer;
  Timer? _playbackErrorTimer;
  StreamSubscription<String>? _playerErrorSubscription;
  StreamSubscription<Duration>? _watchPositionSubscription;
  StreamSubscription<bool>? _traktPlayingSubscription;
  // Harbor scrobble-hook's WATCHED_MARK_PCT: at/above this the playback
  // counts as watched (stop), below it a pause stays resumable.
  static const double watchedMarkPct = 90;
  bool _traktStartSent = false;
  bool _traktStopSent = false;
  // Plays that started from an id-less entry resolve their TMDB id once per
  // playback; the start/pause/stop writes all reuse the answer.
  int? _resolvedPlaybackTmdbId;
  // Harbor use-stremio-sync's TICK_MS: playback progress lands on the
  // Stremio library item every 30s while playing, on pause and on exit.
  Timer? _stremioProgressTimer;
  int _lastStremioSyncMs = 0;
  Duration _lastStremioPosition = Duration.zero;

  // Harbor useMediaServerProgress: fan playback progress out to Emby servers.
  List<({EmbyServerConfig server, EmbyIndexItem item})> _serverSyncTargets =
      const [];
  bool _serverSyncTargetsReady = false;
  bool _serverSyncPausedReported = false;
  bool _serverSyncWatchedSent = false;
  Timer? _serverSyncTimer;
  bool _controlsVisible = true;
  bool _locked = false;
  bool _hasRenderedFirstFrame = false;
  bool _showPreparingOverlay = false;
  bool _compatibilityPromptActive = false;
  bool _useNativeAndroidSurface = false;
  bool _useAndroidTextureFallback =
      Platform.isAndroid && !isPocoDeviceNotifier.value;
  bool _statsRequestInFlight = false;
  int? _nativeSurfaceRef;
  Size _nativeSurfaceSize = Size.zero;
  double? _nativeVideoAspectRatio;
  // The mpv surface work queue is process-wide (see _queueNativeSurfaceWork).
  double _unlockDrag = 0;
  Timer? _hideTimer;
  String? _logoUrl;
  String? _certification;
  String? _playbackError;
  String? _pendingPlaybackError;
  _DecoderMode _decoderMode = _DecoderMode.automatic;
  String _activeDecoder = 'Checking';
  bool _decoderInfoRequested = false;
  DateTime _lastWatchProgressSaved = DateTime.fromMillisecondsSinceEpoch(0);

  /// Harbor use-stub-detection: checked once per source url.
  String? _stubCheckedUrl;

  /// Active playback source. Widget fields seed it; the stream switcher
  /// (Harbor use-stream-switcher) replaces it in place without leaving the
  /// player.
  _PlaybackSource _source = _PlaybackSource.empty();
  Duration _lastObservedWatchPosition = Duration.zero;
  Duration? _resumeTargetPosition;
  DateTime? _resumeCorrectionUntil;
  int _resumeCorrectionCount = 0;
  bool _resumeCorrectionInFlight = false;
  bool _initialPositionRestored = false;
  bool _preferredSubtitleApplied = false;
  // Remembered subtitle choice for this title waiting for the add-on
  // subtitle query to return a matching offer.
  String _pendingRememberedAddonSubtitleId = '';
  /// Identity used to remember the subtitle choice per title — a movie is
  /// keyed by its TMDB id, a series by the show (the choice carries over
  /// between episodes).
  String get _subtitleMemoryKey {
    if (widget.item.id > 0) {
      return '${widget.item.isSeries ? 'series' : 'movie'}:${widget.item.id}';
    }
    final videoId = widget.watchVideoId?.trim() ?? '';
    if (videoId.isNotEmpty) return 'video:$videoId';
    return '';
  }
  double _subtitleFontSize = 28;
  String _subtitleFontFamily = 'ThmanyahSerifText';
  String? _customFontPath;
  String? _customFontName;
  String? _selectedAddonSubtitleId;
  double _subtitleBackgroundOpacity = .65;
  double _subtitleCornerRadius = 8;
  double _subtitlePosition = 7;
  double _subtitleLineSpacing = 1.35;
  double _subtitleEffectStrength = 2;
  String _subtitleAlignment = 'Center';
  String _subtitleEffect = 'Box';
  bool _overrideEmbeddedStyles = true;

  // Harbor power-user tools (stats overlay, picture/crop, chapters, clock,
  // subtitle sync) — see _harbor_power_tools.dart.
  Map<String, String> _pictureTweaks = const {};
  String _cropMode = 'fit';
  bool _chapterMarksEnabled = true;
  bool _statsOverlayVisible = false;
  bool _subSyncOpen = false;
  bool _returnToSettingsPanelAfterSubSync = false;
  double _subtitleDelaySec = 0;
  double _subtitleDelayInitialSec = 0;
  int _subtitleSearchGeneration = 0;
  static const String _customSubtitleFamily = 'NextHubDeviceSubtitle';

  // --- Skip intro / recap / credits & Up Next (Harbor port) ---
  final ValueNotifier<List<double>> _skipChapterMarks = ValueNotifier(const []);
  List<SkipSegment> _skipSegments = const [];
  List<SkipChapter> _skipChapters = const [];
  List<SkipSegment> _skipAdSegments = const [];
  List<SkipSegment> _skipAniSkipSegments = const [];
  List<SkipSegment> _skipSkipDbSegments = const [];
  List<SkipSegment> _skipIntroDbSegments = const [];
  List<SkipSegment> _skipIntroDbAppSegments = const [];
  bool _skipChaptersLoaded = false;
  // Runtime of the stream the chapter read last ran against — switching
  // sources mid-session changes the duration and must re-read chapters.
  int _chapterProbeDurationMs = 0;
  bool _skipIdentityResolved = false;
  bool _skipProvidersStarted = false;
  bool _nextEpisodeLoadStarted = false;
  String? _skipImdbId;
  _SkipEpisodeCoords? _skipCoords;
  Map<String, dynamic>? _nextEpisodeData;
  bool _upNextCancelled = false;
  bool _autoNextFired = false;
  bool _nextEpisodeLaunching = false;
  bool _startedNearEndCaptured = false;
  bool _startedNearEnd = false;
  String? _activeSkipSegmentKey;
  String? _previousSkipKey;
  String? _skipAutoHiddenKey;
  final Set<String> _autoSkippedSkipKeys = <String>{};
  final Set<String> _dismissedSkipKeys = <String>{};
  Timer? _skipHideTimer;
  String _lastUiSkipSignature = '';

  /// One process-wide queue for every mpv surface command. Each attach
  /// chains onto the previous work so only one platform-channel call runs
  /// at a time.
  static Future<void> _globalSurfaceWork = Future<void>.value();

  @override
  void initState() {
    super.initState();
    // The adoption runs first: everything below branches on it.
    _player = _adoptHeldPlayerOrNew();
    unawaited(loadSeekBarPrefs());
    if (_adoptedSession) {
      // The session is already playing from the hand-off: no resolve, no
      // open — the source identity comes from the holder, and the video
      // surface re-attaches when this page's own surface arrives.
      final held = bitHeldPlayback!;
      _source = _PlaybackSource(
        url: held.source.url,
        headers: held.source.headers,
        sourceType: widget.watchSourceType ?? held.source.sourceType,
        infoHash: held.source.infoHash,
        fileIndex: held.source.fileIndex,
        trackers: held.source.trackers,
        fileName: held.source.fileName,
        fileSize: held.source.fileSize,
        statsUrl: held.source.statsUrl,
        addonName: held.source.addonName,
        sourceTitle: held.source.sourceTitle,
        onProgress: widget.onPlaybackProgress,
        onStopped: widget.onPlaybackStopped,
        embyServerUrl: held.source.embyServerUrl,
        embyItemId: held.source.embyItemId,
      );
      _initialPositionRestored = true;
      // The same surface path the hand-off used — the holder's flag is
      // the truth (the first session already proved which path this
      // device takes).
      _useNativeAndroidSurface = held.hadNativeSurface && Platform.isAndroid;
      // The texture fallback follows the same path the hand-off used.
      _useAndroidTextureFallback =
          Platform.isAndroid && !_useNativeAndroidSurface;
      // The letterbox is correct from the very first frame: the held
      // track already knows its dimensions, so the video area never
      // resizes itself after the page opens.
      final heldTrack = held.videoTrack;
      if (heldTrack != null &&
          (heldTrack.w ?? 0) > 0 &&
          (heldTrack.h ?? 0) > 0) {
        _nativeVideoAspectRatio =
            heldTrack.w! * (heldTrack.par ?? 1.0) / heldTrack.h!;
      }
      nexLog(
        'ADOPT-STATE: held=${held.hadNativeSurface} '
        'isPoco=${isPocoDeviceNotifier.value}',
      );
    } else {
      _source = _PlaybackSource.fromPlayer(widget);
    }
    _initialPositionRestored =
        widget.initialPosition <= Duration.zero &&
        (widget.initialPositionFraction ?? 0) <= 0;
    if (widget.initialPosition > Duration.zero) {
      _resumeTargetPosition = widget.initialPosition;
    }
    playerOpenNotifier.value = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _clockTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _clockNow.value = DateTime.now(),
    );
    _playerErrorSubscription = _player.stream.error.listen((error) {
      _showPlaybackError(error);
    });
    _watchPositionSubscription = _player.stream.position.listen((position) {
      _lastObservedWatchPosition = position;
      unawaited(_checkTraktStop(position));
      // Harbor use-stub-detection: playback that is playing but runs only a
      // couple of minutes is a fake source — mark it dead and return to the
      // picker. Checked once per source url, never for HLS streams.
      _checkStreamStub(position);
      final now = DateTime.now();
      final resumeTarget = _resumeTargetPosition;
      final correctionUntil = _resumeCorrectionUntil;
      if (resumeTarget != null &&
          correctionUntil != null &&
          now.isBefore(correctionUntil) &&
          _initialPositionRestored &&
          !_resumeCorrectionInFlight &&
          _resumeCorrectionCount < 2 &&
          position.inMilliseconds + 2500 < resumeTarget.inMilliseconds) {
        _initialPositionRestored = false;
        unawaited(_correctResumePosition(resumeTarget, position));
        return;
      }
      if (_initialPositionRestored &&
          now.difference(_lastWatchProgressSaved) >=
              const Duration(seconds: 4)) {
        _lastWatchProgressSaved = now;
        unawaited(_persistWatchProgress(positionOverride: position));
      }
    });
    _traktPlayingSubscription = _player.stream.playing.listen(
      _onTraktPlayingChanged,
    );
    if (Platform.isAndroid) {
      _mpvSurfaceChannel.setMethodCallHandler(_handleMpvSurfaceCall);
    }
    if (_adoptedSession) {
      // Reattach the adopted video: on the native path the surface rides
      // in with this page's platform view (surfaceCreated re-attaches);
      // the video track itself is re-selected explicitly, because a bare
      // vo=null hand-off never re-selects on its own.
      unawaited(_globalSurfaceWork.then((_) => _reattachAdoptedVideo()));
      // The UI state ticker the open flow would have started.
      _refreshMediaKitState();
      _mediaKitStateTimer?.cancel();
      _mediaKitStateTimer = Timer.periodic(
        const Duration(milliseconds: 350),
        (_) => _refreshMediaKitState(),
      );
    } else if (_source.url case final url? when url.isNotEmpty) {
      _startPreparingOverlayDelay();
      unawaited(_openSource(url));
    }
    // Harbor useMediaServerProgress: fan out to media servers regardless of
    // which source is playing.
    unawaited(_initServerProgressSync());
    if (_source.statsUrl case final statsUrl? when statsUrl.isNotEmpty) {
      _loadTorrentStats(statsUrl);
      _torrentStatsTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) => _loadTorrentStats(statsUrl),
      );
    }
    _loadPlayerMetadata();
    _loadSubtitlePreferences();
    unawaited(_loadPlayerToolPrefs());
    unawaited(_loadAddonSubtitles());
    // Keep the controls visible until libmpv has produced its first frame.
    _scheduleHide();
  }

  Future<void> _loadPlayerMetadata() async {
    if (widget.item.id <= 0) return;
    final type = widget.item.isSeries ? 'tv' : 'movie';
    try {
      final responses = await Future.wait([
        http.get(
          Uri.https('api.themoviedb.org', '/3/$type/${widget.item.id}/images', {
            'api_key': tmdbApiKey,
            'include_image_language': 'en,null',
          }),
        ),
        http.get(
          Uri.https(
            'api.themoviedb.org',
            widget.item.isSeries
                ? '/3/tv/${widget.item.id}/content_ratings'
                : '/3/movie/${widget.item.id}/release_dates',
            {'api_key': tmdbApiKey},
          ),
        ),
      ]);
      String? logo;
      String? certification;
      if (responses[0].statusCode == 200) {
        final images = json.decode(responses[0].body) as Map<String, dynamic>;
        final logos = (images['logos'] as List? ?? [])
            .cast<Map<String, dynamic>>();
        logos.sort(
          (a, b) => (a['iso_639_1'] == 'en' ? 0 : 1).compareTo(
            b['iso_639_1'] == 'en' ? 0 : 1,
          ),
        );
        if (logos.isNotEmpty) {
          logo =
              'https://image.tmdb.org/t/p/original${logos.first['file_path']}';
        }
      }
      if (responses[1].statusCode == 200) {
        final ratings = json.decode(responses[1].body) as Map<String, dynamic>;
        if (widget.item.isSeries) {
          final entries = (ratings['results'] as List? ?? [])
              .cast<Map<String, dynamic>>();
          final us = entries.where((entry) => entry['iso_3166_1'] == 'US');
          certification = us.isNotEmpty ? us.first['rating'] as String? : null;
        } else {
          final countries = (ratings['results'] as List? ?? [])
              .cast<Map<String, dynamic>>();
          final us = countries.where((entry) => entry['iso_3166_1'] == 'US');
          final country = us.isNotEmpty
              ? us.first
              : (countries.isNotEmpty ? countries.first : null);
          final releases = (country?['release_dates'] as List? ?? [])
              .cast<Map<String, dynamic>>();
          certification = releases
              .map((release) => release['certification'] as String? ?? '')
              .firstWhere((value) => value.isNotEmpty, orElse: () => '');
        }
      }
      if (mounted) {
        setState(() {
          _logoUrl = logo;
          _certification = certification;
        });
      }
    } catch (_) {}
  }

  Future<void> _openSource(
    String url, {
    bool skipCompatibilityPrompt = false,
  }) async {
    try {
      _preferredSubtitleApplied = false;
      final player = _player;
      if (Platform.isAndroid) {
        final useEmbeddedSurface = isPocoDeviceNotifier.value;
        if (useEmbeddedSurface) {
          await _nativeSurfaceAvailable.future.timeout(
            const Duration(seconds: 20),
          );
          await _nativePlayer.setProperty('vo', 'null');
          await _nativePlayer.setProperty('vid', 'auto');
        } else {
          // Honor/Samsung SurfaceViews can sit below Flutter's player layer:
          // subtitles and controls render, but the video itself stays black.
          // Use MediaKit's composited GPU output on those devices instead.
          await _video.platform.future.timeout(const Duration(seconds: 20));
        }
        final trackLoad = player.stream.tracks
            .firstWhere(_hasVideoTrack)
            .timeout(const Duration(seconds: 6));
        await player.open(
          Media(url, httpHeaders: _source.headers),
          play: false,
        );
        Tracks tracks;
        try {
          tracks = await trackLoad;
        } catch (_) {
          tracks = player.state.tracks;
        }
        final videoTrack = tracks.video
            .where((track) => track.id != 'auto' && track.id != 'no')
            .firstOrNull;
        final capability = await _checkVideoPlaybackCapability(videoTrack);
        final isPocoSurfaceReady =
            isPocoDeviceNotifier.value && _nativeSurfaceRef != null;
        final canContinue = skipCompatibilityPrompt || isPocoSurfaceReady
            ? true
            : await _confirm4kPlayback(videoTrack, capability);
        if (!mounted) return;
        if (!canContinue) {
          Navigator.of(context).pop();
          return;
        }

        // Android's generic codec capability list can under-report Dolby
        // Vision / HDR10+ profiles even when libmpv's MediaCodec path supports
        // them. On POCO, prefer the native SurfaceView HDR path whenever a
        // video track and Surface are available; let mpv select the codec.
        if (useEmbeddedSurface &&
            videoTrack != null &&
            _nativeSurfaceRef != null) {
          await _setNativeVideoAspectRatio(videoTrack);
          setState(() => _useNativeAndroidSurface = true);
          await _attachNativeAndroidSurface();
        } else {
          if (useEmbeddedSurface) {
            setState(() => _useAndroidTextureFallback = true);
            await _video.platform.future.timeout(const Duration(seconds: 20));
            await _nativePlayer.setProperty('profile', 'fast');
          }
          if (!useEmbeddedSurface) {
            await _nativePlayer.setProperty('hwdec', 'mediacodec-copy,no');
          }
          await _nativePlayer.setProperty('hwdec-codecs', 'all');
        }
        if (enhancedHdrToSdrNotifier.value && !isPocoDeviceNotifier.value) {
          await _nativePlayer.setProperty('tone-mapping', 'bt.2446a');
          await _nativePlayer.setProperty('vo', 'gpu-next');
        }
      } else {
        await _video.platform.future.timeout(const Duration(seconds: 20));
        await player.open(
          Media(url, httpHeaders: _source.headers),
          play: false,
        );
      }
      if (widget.externalSubtitlePath?.isNotEmpty == true) {
        _preferredSubtitleApplied = true;
        await player.setSubtitleTrack(
          SubtitleTrack.uri(
            Uri.file(widget.externalSubtitlePath!).toString(),
            title: widget.externalSubtitleName,
          ),
        );
      } else if (widget.initialSubtitleTrackId == 'no') {
        _preferredSubtitleApplied = true;
        await player.setSubtitleTrack(SubtitleTrack.no());
      } else if (widget.initialSubtitleTrackId != null &&
          widget.initialSubtitleTrackId != 'auto') {
        final track = player.state.tracks.subtitle
            .where((value) => value.id == widget.initialSubtitleTrackId)
            .firstOrNull;
        if (track != null) {
          _preferredSubtitleApplied = true;
          await player.setSubtitleTrack(track);
        }
      }
      // For known local positions, restore while paused to avoid a startup
      // reset. Trakt only provides a percentage, however, and streamed sources
      // may not report their real duration until playback starts; restore that
      // fractional position after play initializes the stream duration.
      final hasRemoteFraction =
          widget.initialPositionFraction != null &&
          widget.initialPositionFraction! > 0;
      if (!hasRemoteFraction) await _restoreInitialPosition();
      if (Platform.isAndroid) _startPreparingOverlayDelay();
      await player.play();
      if (hasRemoteFraction) {
        await _restoreInitialPosition();
      }
      _refreshMediaKitState();
      _mediaKitStateTimer?.cancel();
      _mediaKitStateTimer = Timer.periodic(
        const Duration(milliseconds: 350),
        (_) => _refreshMediaKitState(),
      );
      unawaited(_refreshActiveDecoder());
      _scheduleHide();
    } catch (error) {
      _showPlaybackError(error);
    }
  }

  Future<void> _restoreInitialPosition() async {
    var requestedPosition = widget.initialPosition;
    final fraction = widget.initialPositionFraction;
    // Remote trackers such as Trakt only know a progress fraction, not this
    // source's runtime. Apply it after opening any selected source (direct,
    // torrent, local or server) once the actual duration is available.
    if (fraction != null && fraction > 0) {
      var duration = _player.state.duration;
      if (duration <= Duration.zero) {
        try {
          duration = await _player.stream.duration
              .firstWhere((value) => value > Duration.zero)
              .timeout(const Duration(seconds: 8));
        } catch (_) {
          duration = _player.state.duration;
        }
      }
      requestedPosition = duration > Duration.zero
          ? Duration(
              milliseconds: (duration.inMilliseconds * fraction.clamp(0.0, 1.0))
                  .round(),
            )
          : Duration.zero;
    }
    if (requestedPosition <= Duration.zero) {
      _initialPositionRestored = true;
      return;
    }

    var duration = _player.state.duration;
    if (duration <= Duration.zero) {
      try {
        duration = await _player.stream.duration
            .firstWhere((value) => value > Duration.zero)
            .timeout(const Duration(seconds: 8));
      } catch (_) {
        duration = _player.state.duration;
      }
    }

    final target = duration > Duration.zero && requestedPosition >= duration
        ? Duration(
            milliseconds: duration.inMilliseconds > 1000
                ? duration.inMilliseconds - 1000
                : 0,
          )
        : requestedPosition;
    _resumeTargetPosition = target;

    Future<bool> waitForTarget() async {
      for (var attempt = 0; attempt < 20; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        final actual = _player.state.position;
        _lastObservedWatchPosition = actual;
        if ((actual.inMilliseconds - target.inMilliseconds).abs() <= 2500) {
          return true;
        }
      }
      return false;
    }

    await _player.seek(target);
    var restored = await waitForTarget();
    if (!restored) {
      await _player.seek(target);
      restored = await waitForTarget();
    }
    _initialPositionRestored = restored;
    if (restored) {
      _resumeCorrectionUntil = DateTime.now().add(const Duration(seconds: 12));
    }
    if (kDebugMode) {
      debugPrint(
        'NextHub resume: requested=${target.inSeconds}s '
        'actual=${_player.state.position.inSeconds}s restored=$restored',
      );
    }
  }

  Future<void> _correctResumePosition(
    Duration target,
    Duration regressedPosition,
  ) async {
    _resumeCorrectionInFlight = true;
    _resumeCorrectionCount++;
    if (kDebugMode) {
      debugPrint(
        'NextHub resume correction: ${regressedPosition.inSeconds}s '
        'fell below ${target.inSeconds}s; seeking again',
      );
    }
    var restored = false;
    try {
      await _player.seek(target);
      for (var attempt = 0; attempt < 20; attempt++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        final actual = _player.state.position;
        _lastObservedWatchPosition = actual;
        if ((actual.inMilliseconds - target.inMilliseconds).abs() <= 2500) {
          restored = true;
          break;
        }
      }
    } catch (_) {
      restored = false;
    } finally {
      _initialPositionRestored = restored;
      _resumeCorrectionInFlight = false;
      if (_resumeCorrectionCount >= 2 || !restored) {
        _resumeCorrectionUntil = null;
      }
      if (kDebugMode) {
        debugPrint(
          'NextHub resume correction result: '
          'actual=${_player.state.position.inSeconds}s restored=$restored',
        );
      }
    }
  }

  bool _hasVideoTrack(Tracks tracks) =>
      tracks.video.any((track) => track.id != 'auto' && track.id != 'no');

  Future<Map<String, dynamic>> _checkVideoPlaybackCapability(
    VideoTrack? track,
  ) async {
    final state = _player.state;
    final width = track?.w ?? state.videoParams.w ?? 0;
    final height = track?.h ?? state.videoParams.h ?? 0;
    if (track == null || width <= 0 || height <= 0) return const {};

    var pixelFormat = state.videoParams.pixelformat ?? '';
    if (pixelFormat.isEmpty) {
      try {
        pixelFormat = await _nativePlayer.getProperty(
          'video-params/pixelformat',
        );
      } catch (_) {}
    }
    final bitDepth = _pixelFormatBitDepth(pixelFormat);
    final codec = track.codec ?? '';
    try {
      final nativeCapability =
          await const MethodChannel(
            'com.example.nexthub/local_media',
          ).invokeMapMethod<String, dynamic>('checkVideoPlaybackCapability', {
            'codec': codec,
            'width': width,
            'height': height,
            'frameRate': track.fps ?? 30.0,
            'bitDepth': bitDepth,
          });
      return {...?nativeCapability, '_codec': codec, '_bitDepth': bitDepth};
    } catch (_) {
      return {'_codec': codec, '_bitDepth': bitDepth};
    }
  }

  Future<bool> _confirm4kPlayback(
    VideoTrack? track,
    Map<String, dynamic> capability,
  ) async {
    final state = _player.state;
    final width = track?.w ?? state.videoParams.w ?? 0;
    final height = track?.h ?? state.videoParams.h ?? 0;
    if (width < 3840 && height < 2160) return true;

    final codec = capability['_codec'] as String? ?? track?.codec ?? '';
    final bitDepth = capability['_bitDepth'] as int? ?? 8;
    final status = capability['status'] as String? ?? 'unknown';
    if (status == 'supported') return true;

    _preparingOverlayTimer?.cancel();
    if (mounted) {
      setState(() {
        _compatibilityPromptActive = true;
        _showPreparingOverlay = false;
      });
    }
    final codecLabel = codec.isEmpty
        ? 'video codec unknown'
        : codec.toUpperCase();
    final resolution = width >= 3800 || height >= 2100
        ? '2160p'
        : '${height.toString()}p';
    final reason =
        capability['reason'] as String? ??
        'Android could not confirm a suitable hardware decoder.';
    final decoder = capability['decoder'] as String?;
    final message = [
      '$resolution • $codecLabel${bitDepth >= 10 ? ' • $bitDepth-bit' : ''}',
      reason,
      if (decoder?.isNotEmpty == true) 'Detected decoder: $decoder',
      'Playback may stutter or fail. You can still try to play it.',
    ].join('\n\n');
    final shouldPlay = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: raisedColor,
        icon: HarborIcon(HarborIcons.warning_amber_rounded, color: cyanColor),
        title: Text(
          status == 'unsupported'
              ? 'This device may not support this 4K file'
              : '4K playback may stutter',
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          message,
          style: TextStyle(
            color: Colors.white.withValues(alpha: .70),
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Go back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Play anyway'),
          ),
        ],
      ),
    );
    if (mounted) {
      setState(() => _compatibilityPromptActive = false);
    }
    return shouldPlay == true;
  }

  void _startPreparingOverlayDelay() {
    _preparingOverlayTimer?.cancel();
    if (!mounted || _hasRenderedFirstFrame) return;
    setState(() => _showPreparingOverlay = false);
    _preparingOverlayTimer = Timer(const Duration(milliseconds: 1000), () {
      if (!mounted ||
          _hasRenderedFirstFrame ||
          _hasActiveVideoOutput(_player) ||
          _playbackError != null ||
          _compatibilityPromptActive) {
        return;
      }
      setState(() => _showPreparingOverlay = true);
    });
  }

  /// Harbor use-stub-detection: playback that is playing but would end far
  /// shorter than the content is a fake source — mark dead and go back to
  /// the picker. Once per source url, never for HLS streams.
  void _checkStreamStub(Duration position) {
    if (mounted == false || _playbackError != null) return;
    final url = _source.url ?? '';
    if (url.isEmpty || _stubCheckedUrl == url) return;
    if (RegExp(r'\.m3u8(\?|#|$)', caseSensitive: false).hasMatch(url)) return;
    final state = _player.state;
    if (!state.playing || position <= Duration.zero) return;
    final durationSec = state.duration.inSeconds;
    if (durationSec <= 0 || durationSec >= deadStreamsShortPlayback.inSeconds) {
      return;
    }
    _stubCheckedUrl = url;
    if (!shouldFlagAsStub(
      durationSec: durationSec,
      runtimeMinutes: null,
      bytesAdvertised: _source.fileSize,
    )) {
      return;
    }
    final reason = 'stub_${durationSec}s';
    unawaited(
      markStreamDead(
        infoHash: _source.infoHash,
        fileIdx: _source.fileIndex,
        url: url,
        addonId: '',
        reason: reason,
        ttl: deadStreamsStubTtl,
      ),
    );
    showAppToast(context, 'Source flagged as a stub — back to the picker.');
    if (Navigator.of(context, rootNavigator: true).canPop()) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  }

  void _showPlaybackError(Object error) {
    if (!mounted || _playbackError != null) return;
    // libmpv may report a decoder/codec error while trying another decoder.
    // Give fallback decoding a moment to start before showing a blocking error.
    if (_hasRenderedFirstFrame || _hasActiveVideoOutput(_player)) {
      _playbackErrorTimer?.cancel();
      _playbackErrorTimer = null;
      _pendingPlaybackError = null;
      return;
    }
    _pendingPlaybackError = error.toString();
    _playbackErrorTimer ??= Timer(const Duration(seconds: 4), () {
      _playbackErrorTimer = null;
      if (!mounted ||
          _hasRenderedFirstFrame ||
          _hasActiveVideoOutput(_player)) {
        _pendingPlaybackError = null;
        return;
      }
      setState(() {
        _playbackError = _pendingPlaybackError;
        _pendingPlaybackError = null;
        _showPreparingOverlay = false;
      });
      // Harbor player: a source that fails to load is remembered as dead so
      // auto-play stops trying it (short stub TTL).
      unawaited(
        markStreamDead(
          infoHash: _source.infoHash,
          fileIdx: _source.fileIndex,
          url: _source.url,
          reason: 'load-failed',
          ttl: deadStreamsStubTtl,
        ),
      );
    });
  }

  bool _hasActiveVideoOutput(Player player) {
    final state = player.state;
    if ((state.width ?? 0) > 0) return true;
    final hasVideoTrack = state.tracks.video.any(
      (track) => track.id != 'auto' && track.id != 'no',
    );
    return hasVideoTrack &&
        state.playing &&
        state.position >= const Duration(milliseconds: 750);
  }

  Future<void> _loadTorrentStats(String url) async {
    if (_statsRequestInFlight) return;
    _statsRequestInFlight = true;
    try {
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(milliseconds: 900));
      if (response.statusCode != 200) return;
      final decoded = json.decode(response.body);
      if (decoded is Map) {
        _torrentStats.value = _TorrentPlaybackStats.fromJson(
          Map<String, dynamic>.from(decoded),
        );
      }
    } catch (_) {
      // The stream can continue even if the optional stats endpoint is absent.
    } finally {
      _statsRequestInFlight = false;
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_locked) setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    if (_locked) return;
    setState(() => _controlsVisible = !_controlsVisible);
    if (_controlsVisible) _scheduleHide();
  }

  /// Harbor's 10-foot player keys. Up/Down summon or hide the controls;
  /// Left/Right seek (a held key autorepeats into faster small steps); OK
  /// toggles playback; Back stays with the route.
  KeyEventResult _handleTvPlayerKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final primary = FocusManager.instance.primaryFocus?.context?.widget;
    if (primary is EditableText || primary is TextField) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      _toggleControls();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(
        _seek(
          event is KeyRepeatEvent
              ? const Duration(seconds: 5)
              : const Duration(seconds: 10),
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(
        _seek(
          event is KeyRepeatEvent
              ? const Duration(seconds: 5)
              : const Duration(seconds: 10),
        ),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (event is KeyRepeatEvent) return KeyEventResult.handled;
      unawaited(_player.playOrPause());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _seek(Duration offset) async {
    final position = _playback.value.position + offset;
    await _seekTo(position < Duration.zero ? Duration.zero : position);
    _scheduleHide();
  }

  void _refreshMediaKitState() {
    final player = _player;
    if (!mounted) return;
    _playback.value = _PlaybackUiState.fromMediaKit(
      player,
      releaseMeta: [
        _source.sourceTitle,
        _source.fileName,
        widget.subtitleFileName,
      ].whereType<String>().where((part) => part.trim().isNotEmpty).join(' '),
    );
    _tryApplyPreferredSubtitle();
    _lastObservedWatchPosition = _playback.value.position;
    final now = DateTime.now();
    if (now.difference(_lastWatchProgressSaved) >= const Duration(seconds: 4)) {
      _lastWatchProgressSaved = now;
      unawaited(
        _persistWatchProgress(positionOverride: _lastObservedWatchPosition),
      );
    }
    if (!_hasRenderedFirstFrame && _hasActiveVideoOutput(player)) {
      _preparingOverlayTimer?.cancel();
      _playbackErrorTimer?.cancel();
      _playbackErrorTimer = null;
      _pendingPlaybackError = null;
      setState(() {
        _hasRenderedFirstFrame = true;
        _controlsVisible = true;
        _playbackError = null;
        _showPreparingOverlay = false;
      });
      _scheduleHide();
      // The island / media card lives from the first rendered frame —
      // the mini player only docks later, on hand-off.
      _ensureHeldSession();
    }
    if (!_decoderInfoRequested && (player.state.width ?? 0) > 0) {
      _decoderInfoRequested = true;
      unawaited(_refreshActiveDecoder());
      // One-shot probe of the actual output path — needed to reason about
      // HDR brightness behavior (SurfaceView passthrough vs GPU compositing).
      unawaited(() async {
        try {
          final vo = await _nativePlayer.getProperty('current-vo');
          final hwdec = await _nativePlayer.getProperty('hwdec-current');
          final gamma = await _nativePlayer.getProperty('video-params/gamma');
          final primaries = await _nativePlayer.getProperty(
            'video-params/primaries',
          );
          mdblog(
            'VO probe vo=$vo hwdec=$hwdec gamma=$gamma primaries=$primaries',
          );
        } catch (_) {}
      }());
    }
    _handleSkipTick();
  }

  void _tryApplyPreferredSubtitle() {
    if (_preferredSubtitleApplied ||
        widget.externalSubtitlePath?.isNotEmpty == true ||
        widget.initialSubtitleTrackId == 'no' ||
        (widget.initialSubtitleTrackId != null &&
            widget.initialSubtitleTrackId != 'auto')) {
      return;
    }
    // 1. What the user picked for THIS title last time wins — across
    //    restarts, updates, source changes.
    final remembered = titleSubtitleChoice(_subtitleMemoryKey);
    if (remembered != null) {
      _preferredSubtitleApplied = true;
      if (remembered.off) {
        unawaited(
          _player.setSubtitleTrack(SubtitleTrack.no()).then((_) {
            if (mounted) _refreshMediaKitState();
          }),
        );
        return;
      }
      if (remembered.addonId.isNotEmpty) {
        // The add-on query may still be running; it applies the match
        // when the remembered offer shows up.
        _pendingRememberedAddonSubtitleId = remembered.addonId;
        return;
      }
      if (remembered.language.isNotEmpty) {
        _applyRememberedSubtitleLanguage(remembered.language);
      }
      return;
    }
    // 2. Global “subtitles off” default from the last off pick.
    if (subtitleDefaultOffNotifier.value) {
      _preferredSubtitleApplied = true;
      unawaited(
        _player.setSubtitleTrack(SubtitleTrack.no()).then((_) {
          if (mounted) _refreshMediaKitState();
        }),
      );
      return;
    }
    final preferences = preferredSubtitleLanguagesNotifier.value;
    if (preferences.isEmpty) {
      _preferredSubtitleApplied = true;
      return;
    }
    final tracks = _player.state.tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList(growable: false);
    if (tracks.isEmpty) return;
    _preferredSubtitleApplied = true;
    for (final language in preferences) {
      final match = tracks
          .where(
            (track) => _subtitleLanguageMatches(
              track.language ?? track.title ?? '',
              language,
            ),
          )
          .firstOrNull;
      if (match == null) continue;
      if (_player.state.track.subtitle.id != match.id) {
        unawaited(
          _player.setSubtitleTrack(match).then((_) {
            if (mounted) _refreshMediaKitState();
          }),
        );
      }
      return;
    }
  }

  bool _subtitleLanguageMatches(String trackLanguage, String preferred) {
    const codes = <String, List<String>>{
      'arabic': ['ar', 'ara'],
      'english': ['en', 'eng'],
      'french': ['fr', 'fra', 'fre'],
      'spanish': ['es', 'spa'],
      'german': ['de', 'deu', 'ger'],
      'italian': ['it', 'ita'],
      'portuguese': ['pt', 'por'],
      'turkish': ['tr', 'tur'],
      'hindi': ['hi', 'hin'],
      'japanese': ['ja', 'jpn'],
      'korean': ['ko', 'kor'],
      'chinese': ['zh', 'zho', 'chi'],
      'russian': ['ru', 'rus'],
      'indonesian': ['id', 'ind'],
      'malay': ['ms', 'may', 'msa'],
      'thai': ['th', 'tha'],
      'urdu': ['ur', 'urd'],
      'persian': ['fa', 'fas', 'per'],
      'swahili': ['sw', 'swa'],
    };
    final raw = trackLanguage.trim().toLowerCase().replaceAll('_', '-');
    final wanted = preferred.trim().toLowerCase();
    if (raw.isEmpty || wanted.isEmpty) return false;
    if (raw == wanted || raw.startsWith('$wanted-')) return true;
    return (codes[wanted] ?? [wanted]).any(
      (code) => raw == code || raw.startsWith('$code-'),
    );
  }




  Future<void> _seekTo(Duration position) async {
    _resumeTargetPosition = null;
    _resumeCorrectionUntil = null;
    await _player.seek(position);
    _refreshMediaKitState();
  }

  Future<void> _playOrPause() async {
    await _player.playOrPause();
    _refreshMediaKitState();
    _scheduleHide();
  }

  Future<void> _selectSubtitle(String id) async {
    _preferredSubtitleApplied = true;
    _selectedAddonSubtitleId = null;
    final addonState = _addonSubtitleState.value;
    _addonSubtitleState.value = _AddonSubtitleUiState(
      loading: addonState.loading,
      subtitles: addonState.subtitles,
      addonsQueried: addonState.addonsQueried,
      errors: addonState.errors,
      message: addonState.message,
      downloadingSubtitleId: addonState.downloadingSubtitleId,
    );
    final player = _player;
    final track = id == 'auto'
        ? SubtitleTrack.auto()
        : id == 'no'
        ? SubtitleTrack.no()
        : player.state.tracks.subtitle
              .where((value) => value.id == id)
              .firstOrNull;
    if (track != null) await player.setSubtitleTrack(track);
    // Remember the pick: per title, plus the global default (off flag,
    // chosen language first) so every future playback starts the same way.
    unawaited(
      rememberTitleSubtitleChoice(
        _subtitleMemoryKey,
        off: id == 'no',
        language: id == 'no' || id == 'auto'
            ? ''
            : _canonicalSubtitleLanguage(
                track?.language ?? track?.title ?? '',
              ),
      ),
    );
    unawaited(
      rememberSubtitleChoice(
        off: id == 'no',
        auto: id == 'auto',
        language: id == 'no' || id == 'auto'
            ? ''
            : _canonicalSubtitleLanguage(
                track?.language ?? track?.title ?? '',
              ),
      ),
    );
    _refreshMediaKitState();
  }

  /// Maps a track's language/title onto an existing preferred-language
  /// entry when one matches, so the remembered pick bumps the same entry
  /// the user manages in settings.
  String _canonicalSubtitleLanguage(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    for (final entry in preferredSubtitleLanguagesNotifier.value) {
      if (_subtitleLanguageMatches(trimmed, entry)) return entry;
    }
    return trimmed;
  }

  void _applyRememberedSubtitleLanguage(String language) {
    final tracks = _player.state.tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList(growable: false);
    for (final track in tracks) {
      final candidate = track.language ?? track.title ?? '';
      if (_subtitleLanguageMatches(candidate, language)) {
        unawaited(
          _player.setSubtitleTrack(track).then((_) {
            if (mounted) _refreshMediaKitState();
          }),
        );
        return;
      }
    }
    // The current source has no track in that language — fall through to
    // the global preference order instead of leaving subs silently off.
    _preferredSubtitleApplied = true;
    _applyGlobalSubtitlePreference();
  }

  void _applyGlobalSubtitlePreference() {
    final preferences = preferredSubtitleLanguagesNotifier.value;
    final tracks = _player.state.tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList(growable: false);
    for (final language in preferences) {
      final match = tracks
          .where(
            (track) => _subtitleLanguageMatches(
              track.language ?? track.title ?? '',
              language,
            ),
          )
          .firstOrNull;
      if (match == null) continue;
      if (_player.state.track.subtitle.id != match.id) {
        unawaited(
          _player.setSubtitleTrack(match).then((_) {
            if (mounted) _refreshMediaKitState();
          }),
        );
      }
      return;
    }
  }





  @override
  void dispose() {
    if (_handedOffToMini) {
      // The session lives on under the mini: tear down only this page's
      // own wiring. The player, its holder subscriptions and the source
      // callbacks stay alive until the mini's session ends.
      _serverSyncTimer?.cancel();
      _hideTimer?.cancel();
      _preparingOverlayTimer?.cancel();
      _playbackErrorTimer?.cancel();
      _mediaKitStateTimer?.cancel();
      _torrentStatsTimer?.cancel();
      _skipHideTimer?.cancel();
      _skipChapterMarks.dispose();
      _playerErrorSubscription?.cancel();
      _watchPositionSubscription?.cancel();
      _traktPlayingSubscription?.cancel();
      // The shared mpv-surface handler stays registered: the next player
      // page overwrites it in its own initState, and nulling here could
      // swallow its surfaceCreated when dispose runs late.
      playerOpenNotifier.value = false;
      unawaited(WakelockPlus.disable().catchError((_) {}));
      // Reset to unrestricted so the app follows the system's rotation
      // setting again — pinning portraitUp here overrode the user's
      // auto-rotate/lock choice until the process restarted.
      SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      _playback.dispose();
      _addonSubtitleState.dispose();
      _torrentStats.dispose();
      _clockTimer?.cancel();
      _clockNow.dispose();
      super.dispose();
      return;
    }
    _sendTraktFinalScrobble();
    unawaited(
      _persistWatchProgress(positionOverride: _lastObservedWatchPosition),
    );
    // Harbor useMediaServerProgress: final report on teardown.
    unawaited(_reportServerProgress(paused: false));
    // The media-session holder (created at the first frame for the OEM
    // island) must not outlive the player: detach and drop it, or a stale
    // holder keeps pointing at a disposed session.
    if (bitHeldPlayback?.player == _player) {
      bitMediaSession.detachHolder(bitHeldPlayback!);
      bitHeldPlayback = null;
      bitMiniPlayerMediaNotifier.value = null;
    }
    _serverSyncTimer?.cancel();
    final onPlaybackStopped = _source.onStopped ?? widget.onPlaybackStopped;
    if (onPlaybackStopped != null) {
      unawaited(
        onPlaybackStopped(
          _lastObservedWatchPosition,
          _player.state.duration,
        ).catchError((_) {}),
      );
    }
    _hideTimer?.cancel();
    _preparingOverlayTimer?.cancel();
    _playbackErrorTimer?.cancel();
    if (Platform.isAndroid) {
      _mpvSurfaceChannel.setMethodCallHandler(null);
    }
    playerOpenNotifier.value = false;
    unawaited(WakelockPlus.disable().catchError((_) {}));
    unawaited(TraktService.instance.refreshPlayback());
    // Same reset as the early-teardown branch: follow the system rotation
    // setting instead of pinning the whole app to portrait.
    SystemChrome.setPreferredOrientations(const <DeviceOrientation>[]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _mediaKitStateTimer?.cancel();
    _torrentStatsTimer?.cancel();
    _skipHideTimer?.cancel();
    _skipChapterMarks.dispose();
    _playerErrorSubscription?.cancel();
    _watchPositionSubscription?.cancel();
    _traktPlayingSubscription?.cancel();
    _player.dispose();
    _playback.dispose();
    _addonSubtitleState.dispose();
    _torrentStats.dispose();
    _clockTimer?.cancel();
    _clockNow.dispose();
    if (Platform.isAndroid && widget.stopTorrentServerOnClose) {
      unawaited(
        torrentServerChannel
            .invokeMethod<void>('stopServer')
            .catchError((_) {}),
      );
    }
    super.dispose();
  }

  String _time(Duration value) {
    String two(int n) => n.toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0
        ? '$hours:${two(value.inMinutes.remainder(60))}:${two(value.inSeconds.remainder(60))}'
        : '${value.inMinutes}:${two(value.inSeconds.remainder(60))}';
  }

  Widget _buildMpvAndroidSurface() => PlatformViewLink(
    viewType: 'com.example.nexthub/mpv_surface',
    surfaceFactory: (context, controller) => AndroidViewSurface(
      controller: controller as AndroidViewController,
      gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
      hitTestBehavior: PlatformViewHitTestBehavior.transparent,
    ),
    onCreatePlatformView: (params) =>
        // SurfaceView via TLHC keeps direct HDR/DV passthrough to the display.
        // The player runs at a forced 1:1 interface scale (see
        // InterfaceScaleViewport), so the surface layout matches the screen
        // exactly and no uncovered band appears.
        PlatformViewsService.initSurfaceAndroidView(
            id: params.id,
            viewType: 'com.example.nexthub/mpv_surface',
            layoutDirection: TextDirection.ltr,
            onFocus: () => params.onFocusChanged(true),
          )
          ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
          ..create(),
  );

  Widget _buildNativeAndroidVideo() => LayoutBuilder(
    builder: (context, constraints) {
      final availableWidth = constraints.maxWidth;
      final availableHeight = constraints.maxHeight;
      final aspect = _nativeVideoAspectRatio;
      var videoWidth = availableWidth;
      var videoHeight = availableHeight;
      if (aspect != null &&
          aspect > 0 &&
          availableWidth > 0 &&
          availableHeight > 0) {
        if (availableWidth / availableHeight > aspect) {
          videoWidth = availableHeight * aspect;
        } else {
          videoHeight = availableWidth / aspect;
        }
      }
      return ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // The native container stays full-screen and paints the letterbox
            // areas black. Its inner SurfaceView is sized to the file aspect.
            Positioned.fill(child: _buildMpvAndroidSurface()),
            if (aspect != null)
              Align(
                alignment: Alignment.center,
                child: SizedBox(
                  width: videoWidth,
                  height: videoHeight,
                  child: Stack(children: [_buildSubtitleOverlay()]),
                ),
              )
            else
              _buildSubtitleOverlay(),
          ],
        ),
      );
    },
  );

  Widget _buildMediaKitVideo(VideoController controller) => Stack(
    fit: StackFit.expand,
    children: [
      Video(
        controller: controller,
        controls: NoVideoControls,
        subtitleViewConfiguration: SubtitleViewConfiguration(
          visible: !_overrideEmbeddedStyles,
        ),
      ),
      _buildSubtitleOverlay(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        // Closing docks the live session into the mini player: audio
        // keeps playing under the home page.
        if (didPop) _handOffToMini();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: false,
        body: FocusScope(
          onKeyEvent: (node, event) => _handleTvPlayerKey(node, event),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            onDoubleTapDown: (details) {
              if (_locked) return;
              final width = MediaQuery.sizeOf(context).width;
              _seek(
                details.localPosition.dx < width / 2
                    ? const Duration(seconds: -10)
                    : const Duration(seconds: 10),
              );
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // The adopted session's source lives on the holder, not the
                // widget — the widget's mediaUrl is null on a mini re-open.
                if (_source.url?.isNotEmpty != true)
                  const ColoredBox(color: Colors.black)
                else if (Platform.isAndroid && !_useAndroidTextureFallback)
                  _buildNativeAndroidVideo()
                else
                  RepaintBoundary(
                    key: _videoCaptureKey,
                    child: _buildMediaKitVideo(_video),
                  ),
                if (_source.url?.isNotEmpty != true)
                  Center(
                    child: Text(
                      'Video source will be connected later',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .54),
                        fontSize: 13,
                      ),
                    ),
                  ),
                if (_playbackError != null)
                  _PlaybackErrorOverlay(
                    error: _playbackError!,
                    onBack: () => Navigator.pop(context),
                  ),
                if (!_hasRenderedFirstFrame &&
                    _showPreparingOverlay &&
                    !_compatibilityPromptActive &&
                    _playbackError == null &&
                    widget.mediaUrl?.isNotEmpty == true)
                  _StreamPreparingOverlay(
                    item: widget.item,
                    logoUrl: _logoUrl,
                    playback: _playback,
                    torrentStats: _torrentStats,
                    torrentMode: _source.statsUrl != null,
                    onCancel: () => Navigator.pop(context),
                  ),
                AnimatedOpacity(
                  opacity: _controlsVisible && _hasRenderedFirstFrame ? 1 : 0,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeInOut,
                  child: IgnorePointer(
                    ignoring: !_controlsVisible || !_hasRenderedFirstFrame,
                    child: _PlayerControlsOverlay(
                      item: widget.item,
                      logoUrl: _logoUrl,
                      certification: _certification,
                      playback: _playback,
                      controlsVisible:
                          _controlsVisible && _hasRenderedFirstFrame,
                      clockNow: _clockNow,
                      torrentStats: _torrentStats,
                      landscape: landscape,
                      locked: _locked,
                      onPlayPause: _playOrPause,
                      onSeekBackward: () => _seek(const Duration(seconds: -10)),
                      onSeekForward: () => _seek(const Duration(seconds: 10)),
                      onSeekTo: _seekTo,
                      onSwitchSource: _openStreamSwitcher,
                      onSettings: _showPlayerSettingsPanel,
                      onOrientation: _toggleOrientation,
                      onBack: () => Navigator.pop(context),
                      bottomTitle: _playerBottomTitle,
                      timeLabel: _time,
                      chapterMarks: _skipChapterMarks,
                      showStats: _statsOverlayVisible,
                      subSyncOpen: _subSyncOpen,
                      subtitleDelaySec: _subtitleDelaySec,
                      subtitleDelayInitialSec: _subtitleDelayInitialSec,
                      onSubtitleDelay: _onSubtitleDelay,
                      onSubSyncClose: _closeSubSyncBar,
                      player: _player,
                    ),
                  ),
                ),
                _buildSkipIntroOverlay(),
              ],
            ),
          ),
        ),
      ),
    );
  }

}

/// replaced in place by the Harbor stream switcher.
