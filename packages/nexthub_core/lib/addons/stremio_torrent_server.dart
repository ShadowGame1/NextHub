part of 'addons.dart';

// Local torrent playback bridge: playback source and torrent server lifecycle.

class StremioTorrentPlaybackSource {
  const StremioTorrentPlaybackSource({
    required this.url,
    required this.statsUrl,
    required this.fileName,
    required this.fileSize,
    this.videoHash,
    this.infoHash,
    this.fileIndex,
    this.trackers = const [],
  });

  final String url;
  final String statsUrl;
  final String fileName;
  final int fileSize;
  final String? videoHash;
  final String? infoHash;
  final int? fileIndex;
  final List<String> trackers;
}

class StremioTorrentServer {
  static const _videoExtensions = <String>{
    'mkv',
    'mp4',
    'm4v',
    'avi',
    'mov',
    'webm',
    'ts',
    'mts',
    'm2ts',
    'wmv',
    'flv',
    'mpg',
    'mpeg',
  };

  static String _validatedHash(StremioStreamOffer offer) {
    final hash = offer.infoHash?.trim().toLowerCase();
    if (hash == null || !RegExp(r'^[0-9a-f]{40}$').hasMatch(hash)) {
      throw const FormatException(
        'The add-on returned an invalid torrent hash.',
      );
    }
    return hash;
  }

  static Future<String> startServer() async {
    if (!Platform.isAndroid) {
      throw UnsupportedError(
        'Torrent streaming is currently available on Android.',
      );
    }
    final baseUrl = await torrentServerChannel
        .invokeMethod<String>('startServer')
        .timeout(const Duration(seconds: 20));
    if (baseUrl == null || baseUrl.isEmpty) {
      throw StateError('The local streaming service did not start.');
    }
    return baseUrl;
  }

  static Future<StremioTorrentPlaybackSource> restoreTorrentSource({
    required String infoHash,
    required int fileIndex,
    List<String> trackers = const [],
  }) async {
    final hash = infoHash.trim().toLowerCase();
    if (!RegExp(r'^[0-9a-f]{40}$').hasMatch(hash) || fileIndex < 0) {
      throw const FormatException('The saved torrent identity is invalid.');
    }
    final baseUrl = await startServer();
    Map decoded = const {};
    final timer = Stopwatch()..start();
    for (var attempt = 0; attempt < 16; attempt++) {
      final response = await http
          .post(
            Uri.parse(baseUrl).resolve('/$hash/create'),
            headers: const {'Content-Type': 'application/json'},
            body: json.encode({
              'stream': {'infoHash': hash},
              if (trackers.isNotEmpty) 'peerSearch': {'sources': trackers},
            }),
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'The torrent engine could not restore this source (HTTP ${response.statusCode}).',
        );
      }
      final value = json.decode(response.body);
      if (value is! Map || value['error'] != null) {
        throw StateError(
          value is Map ? '${value['error']}' : 'Invalid torrent response.',
        );
      }
      decoded = value;
      final files = decoded['files'];
      if (files is List && files.length > fileIndex) break;
      if (attempt == 15 || timer.elapsed >= const Duration(seconds: 45)) {
        throw TimeoutException(
          'The saved torrent is still loading its file list.',
        );
      }
      await Future<void>.delayed(Duration(milliseconds: 500 + attempt * 250));
    }
    final uri = Uri.parse(baseUrl).resolve('/$hash/$fileIndex');
    final url = trackers.isEmpty
        ? uri.toString()
        : uri.replace(queryParameters: {'tr': trackers}).toString();
    return StremioTorrentPlaybackSource(
      url: url,
      statsUrl: Uri.parse(baseUrl)
          .resolve('/$hash/$fileIndex/stats.json')
          .toString(),
      fileName: '',
      fileSize: 0,
      infoHash: hash,
      fileIndex: fileIndex,
      trackers: List.unmodifiable(trackers),
    );
  }

  static Future<void> stopServer() async {
    if (!Platform.isAndroid) return;
    try {
      await torrentServerChannel.invokeMethod<void>('stopServer');
    } catch (_) {
      // The service may already have stopped while the picker was closing.
    }
  }

  static void warmFirstPiece(String url) {
    if (!Platform.isAndroid) return;
    final client = http.Client();
    final request = http.Request('GET', Uri.parse(url))
      ..headers['Range'] = 'bytes=0-0';
    unawaited(() async {
      try {
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 60));
        await response.stream.drain<void>().timeout(
          const Duration(seconds: 90),
        );
      } catch (_) {
        // The player will make its own request; warming is only an optimization.
      } finally {
        client.close();
      }
    }());
  }

  static List<String> _trackers(StremioStreamOffer offer) =>
      offer.sources.where((source) => source.startsWith('tracker:')).toList();

  static Future<StremioTorrentFileCatalog> listFiles(
    StremioStreamOffer offer,
  ) async {
    final hash = _validatedHash(offer);
    final baseUrl = await startServer();
    final trackers = _trackers(offer);
    final requestUri = Uri.parse(baseUrl).resolve('/$hash/create');
    final requestBody = json.encode({
      'stream': {'infoHash': hash},
      if (trackers.isNotEmpty) 'peerSearch': {'sources': trackers},
    });
    final timer = Stopwatch()..start();
    const overallTimeout = Duration(seconds: 45);

    // A magnet may be accepted before its metadata arrives. Poll the same
    // engine briefly instead of showing an empty-file error immediately.
    for (var attempt = 0; attempt < 16; attempt++) {
      final remaining = overallTimeout - timer.elapsed;
      if (remaining <= Duration.zero) break;
      final requestTimeout = remaining < const Duration(seconds: 12)
          ? remaining
          : const Duration(seconds: 12);

      http.Response response;
      try {
        response = await http
            .post(
              requestUri,
              headers: const {'Content-Type': 'application/json'},
              body: requestBody,
            )
            .timeout(requestTimeout);
      } on TimeoutException {
        if (timer.elapsed >= overallTimeout) break;
        await Future.delayed(const Duration(milliseconds: 500));
        continue;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException(
          'The torrent service returned HTTP ${response.statusCode}.',
        );
      }
      final decoded = json.decode(response.body);
      if (decoded is! Map) {
        throw const FormatException(
          'The torrent service returned invalid data.',
        );
      }
      if (decoded['error'] != null) {
        throw StateError(decoded['error'].toString());
      }
      final rawFiles = decoded['files'];
      if (rawFiles is! List) {
        throw const FormatException('The torrent did not return a file list.');
      }
      if (rawFiles.isEmpty) {
        final delay = Duration(
          milliseconds: 500 + (attempt.clamp(0, 6) * 300).toInt(),
        );
        if (timer.elapsed + delay >= overallTimeout) break;
        await Future.delayed(delay);
        continue;
      }

      final files = <StremioTorrentFile>[];
      for (var index = 0; index < rawFiles.length; index++) {
        final rawFile = rawFiles[index];
        if (rawFile is! Map) continue;
        final name = rawFile['name']?.toString().trim() ?? '';
        final extension = name.contains('.')
            ? name.split('.').last.toLowerCase()
            : '';
        if (name.isEmpty || !_videoExtensions.contains(extension)) continue;
        final rawLength = rawFile['length'];
        final length = rawLength is num
            ? rawLength.toInt()
            : int.tryParse('$rawLength') ?? 0;
        files.add(StremioTorrentFile(index: index, name: name, length: length));
      }
      if (files.isEmpty) {
        throw const FormatException(
          'No playable video files were found in this torrent.',
        );
      }
      return StremioTorrentFileCatalog(
        baseUrl: baseUrl,
        files: files,
        connectedPeers: _readInt(decoded['peers']),
        swarmSize: _readInt(decoded['swarmSize']),
      );
    }

    throw TimeoutException(
      'The torrent is still loading its file list. Please wait and try again.',
    );
  }

  static int _readInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;

  static String streamUrl(
    StremioStreamOffer offer, {
    required String baseUrl,
    required int fileIndex,
  }) {
    final hash = _validatedHash(offer);
    if (fileIndex < 0) {
      throw const FormatException('Choose a video file before playing.');
    }
    final uri = Uri.parse(baseUrl).resolve('/$hash/$fileIndex');
    final trackers = _trackers(offer);
    final queryParameters = <String, dynamic>{
      if (trackers.isNotEmpty) 'tr': trackers,
    };
    return queryParameters.isEmpty
        ? uri.toString()
        : uri.replace(queryParameters: queryParameters).toString();
  }
}
