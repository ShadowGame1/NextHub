part of 'player.dart';

// Playback data models: subtitle/audio options, decoder modes,
// torrent stats, playback UI state and the resolved playback source.

class _SubtitleOption {
  const _SubtitleOption({
    required this.id,
    required this.title,
    required this.language,
    required this.selected,
  });

  final String id;
  final String title;
  final String language;
  final bool selected;
}

class _AudioOption {
  const _AudioOption({
    required this.id,
    required this.title,
    required this.language,
    required this.details,
    required this.selected,
  });

  final String id;
  final String title;
  final String language;
  final String details;
  final bool selected;
}

enum _DecoderMode {
  automatic(
    'Automatic',
    'mediacodec,mediacodec-copy,no',
    'Try direct hardware decoding, then compatible hardware, then software.',
  ),
  hardwarePlus(
    'Hardware+',
    'mediacodec',
    'Use direct MediaCodec output for the lowest copy overhead.',
  ),
  hardware(
    'Hardware copy',
    'mediacodec-copy',
    'Decode on MediaCodec and copy frames for GPU rendering.',
  ),
  software(
    'Software',
    'no',
    'Decode on the CPU. Use this for troubleshooting compatibility.',
  );

  const _DecoderMode(this.label, this.value, this.description);

  final String label;
  final String value;
  final String description;
}

class _TorrentPlaybackStats {
  const _TorrentPlaybackStats({
    this.peers = 0,
    this.downloadSpeed = 0,
    this.progress,
  });

  final int peers;
  final double downloadSpeed;
  final double? progress;

  factory _TorrentPlaybackStats.fromJson(Map<String, dynamic> json) {
    double? number(String key) {
      final value = json[key];
      if (value is num) return value.toDouble();
      return double.tryParse(value?.toString() ?? '');
    }

    final rawProgress = number('streamProgress');
    final streamLength = number('streamLen');
    final downloaded = number('downloaded');
    final normalizedProgress = rawProgress == null
        ? (streamLength != null && streamLength > 0 && downloaded != null
              ? (downloaded / streamLength).clamp(0.0, 1.0)
              : null)
        : (rawProgress > 1
              ? (rawProgress / 100).clamp(0.0, 1.0)
              : rawProgress.clamp(0.0, 1.0));

    final rawPeers = json['peers'];
    return _TorrentPlaybackStats(
      peers: rawPeers is num
          ? rawPeers.toInt()
          : int.tryParse(rawPeers?.toString() ?? '') ?? 0,
      downloadSpeed: number('downloadSpeed') ?? 0,
      progress: normalizedProgress,
    );
  }

  String get speedLabel {
    if (downloadSpeed >= 1024 * 1024) {
      return '${(downloadSpeed / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (downloadSpeed >= 1024) {
      return '${(downloadSpeed / 1024).toStringAsFixed(0)} KB/s';
    }
    return '${downloadSpeed.toStringAsFixed(0)} B/s';
  }
}

class _PlaybackUiState {
  const _PlaybackUiState({
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.playing = false,
    this.subtitleTracks = const [],
    this.audioTracks = const [],
    this.selectedSubtitleId = 'auto',
    this.videoBadge = '',
    this.buffering = false,
    this.bufferingPercentage = 0,
    this.bufferedFraction = 0,
  });

  final Duration position;
  final Duration duration;
  final bool playing;
  final List<_SubtitleOption> subtitleTracks;
  final List<_AudioOption> audioTracks;
  final String selectedSubtitleId;
  final String videoBadge;
  final bool buffering;
  final double bufferingPercentage;

  /// The demuxer cache edge as a 0..1 fraction of the runtime (mpv's
  /// demuxer-cache-time over the duration). This is what the seek bar's
  /// buffered fill draws: cache-buffering-state (bufferingPercentage) is
  /// only non-zero while the player is starved and rebuffering, so it can't
  /// light the fill during normal playback.
  final double bufferedFraction;

  /// Harbor stream-badges logic: the dynamic-range label comes from the
  /// release metadata (source title / file name) first — HDR10+ and Dolby
  /// Vision are invisible to the live stream params — then from mpv's video
  /// params, falling back to SDR (Harbor badge kinds: hdr, hdr10, hdr10+,
  /// dv, hlg, sdr).
  static String dynamicRangeLabel({
    required String videoParamsGamma,
    required String videoParamsPrimaries,
    String? releaseMeta,
  }) {
    final meta = (releaseMeta ?? '').toLowerCase().replaceAll(
      RegExp(r'[._\-\[\]()|,+]'),
      ' ',
    );
    final plusMeta = (releaseMeta ?? '').toLowerCase();
    bool hasWord(String token) =>
        RegExp(r'(?:^|\s)${RegExp.escape(token)}(?:\s|$)').hasMatch(meta);
    // Most specific first: HDR10+ > Dolby Vision > HDR10 > HDR > HLG.
    if (plusMeta.contains('hdr10+') ||
        RegExp(r'hdr10\s*plus|hdr10plus').hasMatch(meta)) {
      return 'HDR10+';
    }
    if (meta.contains('dolby vision') ||
        (hasWord('dv') &&
            (hasWord('hdr') || hasWord('2160p') || hasWord('4k')))) {
      return 'DOLBY VISION';
    }
    if (meta.contains('dovi')) return 'DOLBY VISION';
    if (meta.contains('hdr10plus')) return 'HDR10+';
    if (hasWord('hdr10')) return 'HDR10';
    if (hasWord('hdr') && !meta.contains('hdr10')) return 'HDR';
    if (hasWord('hlg')) return 'HLG';

    // Live stream params (mpv): PQ gamma = ST 2084 (HDR family).
    final gamma = videoParamsGamma.toLowerCase();
    final primaries = videoParamsPrimaries.toLowerCase();
    if (gamma.contains('pq') || gamma.contains('2084')) {
      return primaries.contains('bt2020') ? 'HDR10' : 'HDR';
    }
    if (gamma.contains('hlg')) return 'HLG';
    return 'SDR';
  }

  factory _PlaybackUiState.fromMediaKit(Player player, {String? releaseMeta}) {
    final state = player.state;
    final videoWidth = state.width ?? state.videoParams.w ?? 0;
    final videoHeight = state.height ?? state.videoParams.h ?? 0;
    final resolution = videoHeight >= 2100 || videoWidth >= 3800
        ? '2160p'
        : videoHeight >= 1000 || videoWidth >= 1900
        ? '1080p'
        : videoHeight >= 700 || videoWidth >= 1200
        ? '720p'
        : '';
    final tracks = state.tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .map(
          (track) => _SubtitleOption(
            id: track.id,
            title: track.title?.isNotEmpty == true
                ? track.title!
                : (track.language?.isNotEmpty == true
                      ? track.language!
                      : 'Subtitle'),
            language: track.language ?? '',
            selected: state.track.subtitle.id == track.id,
          ),
        )
        .toList(growable: false);
    final audioTracks = state.tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .map(
          (track) => _AudioOption(
            id: track.id,
            title: track.title?.isNotEmpty == true
                ? track.title!
                : (track.language?.isNotEmpty == true
                      ? track.language!
                      : 'Audio track'),
            language: track.language ?? '',
            details: [
              track.codec,
              track.channels,
              track.samplerate == null
                  ? null
                  : '${(track.samplerate! / 1000).round()} kHz',
            ].whereType<String>().where((part) => part.isNotEmpty).join(' • '),
            selected: state.track.audio.id == track.id,
          ),
        )
        .toList(growable: false);
    final durationMs = state.duration.inMilliseconds;
    final cacheEndMs = state.buffer.inMilliseconds;
    // Only a real, meaningful cache window lights the fill: a fully-cached
    // source (local file, torrent over the local server) reports the cache
    // edge at — or a hair under — the stream end, and drawing that frosted
    // the whole bar. 2% of the runtime is the smallest window worth showing.
    final bufferedFraction =
        durationMs > 0 &&
            cacheEndMs > 0 &&
            cacheEndMs < durationMs * 0.98
        ? (cacheEndMs / durationMs).clamp(0.0, 1.0)
        : 0.0;
    return _PlaybackUiState(
      position: state.position,
      duration: state.duration,
      playing: state.playing,
      subtitleTracks: tracks,
      audioTracks: audioTracks,
      selectedSubtitleId: state.track.subtitle.id,
      videoBadge: [
        resolution,
        dynamicRangeLabel(
          videoParamsGamma: state.videoParams.gamma ?? '',
          videoParamsPrimaries: state.videoParams.primaries ?? '',
          releaseMeta: releaseMeta,
        ),
      ].where((part) => part.isNotEmpty).join(' • '),
      buffering: state.buffering,
      bufferingPercentage: state.bufferingPercentage,
      bufferedFraction: bufferedFraction,
    );
  }
}

class _AddonSubtitleUiState {
  const _AddonSubtitleUiState({
    this.loading = false,
    this.subtitles = const [],
    this.addonsQueried = 0,
    this.errors = const [],
    this.message,
    this.downloadingSubtitleId,
  });

  final bool loading;
  final List<StremioSubtitleOffer> subtitles;
  final int addonsQueried;
  final List<String> errors;
  final String? message;
  final String? downloadingSubtitleId;
}

class _SubVariant {
  const _SubVariant({
    required this.id,
    required this.title,
    required this.language,
    required this.source,
    required this.external,
    required this.selected,
    required this.onPick,
  });
  final String id;
  final String title;
  final String language;
  final String source;
  final bool external;
  final bool selected;
  final Future<void> Function() onPick;
}

class _PlaybackSource {
  const _PlaybackSource({
    required this.url,
    required this.headers,
    required this.sourceType,
    required this.infoHash,
    required this.fileIndex,
    required this.trackers,
    required this.fileName,
    required this.fileSize,
    required this.statsUrl,
    required this.addonName,
    required this.sourceTitle,
    this.onProgress,
    this.onStopped,
    this.embyServerUrl,
    this.embyItemId,
  });

  factory _PlaybackSource.empty() => const _PlaybackSource(
    url: null,
    headers: {},
    sourceType: 'direct',
    infoHash: null,
    fileIndex: null,
    trackers: [],
    fileName: null,
    fileSize: null,
    statsUrl: null,
    addonName: null,
    sourceTitle: null,
  );

  factory _PlaybackSource.fromPlayer(PlayerPage widget) => _PlaybackSource(
    url: widget.mediaUrl,
    headers: widget.sourceHeaders ?? const {},
    sourceType: widget.watchSourceType,
    infoHash: widget.watchInfoHash,
    fileIndex: widget.watchFileIndex,
    trackers: widget.watchTrackers ?? const [],
    fileName: widget.watchFileName ?? widget.subtitleFileName,
    fileSize: widget.watchFileSize,
    statsUrl: widget.torrentStatsUrl,
    addonName: null,
    sourceTitle: null,
    onProgress: widget.onPlaybackProgress,
    onStopped: widget.onPlaybackStopped,
  );

  final String? url;
  final Map<String, String> headers;
  final String sourceType;
  final String? infoHash;
  final int? fileIndex;
  final List<String> trackers;
  final String? fileName;
  final int? fileSize;
  final String? statsUrl;
  final String? addonName;
  final String? sourceTitle;
  final Future<void> Function(
    Duration position,
    Duration duration,
    bool paused,
  )?
  onProgress;
  final Future<void> Function(Duration position, Duration duration)? onStopped;

  /// Emby playback context for Harbor's home-server quality control.
  final String? embyServerUrl;
  final String? embyItemId;
}
