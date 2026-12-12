part of 'addons.dart';

// StremioAddonClient: manifest, streams and subtitle HTTP client.

class StremioAddonClient {
  static final http.Client _httpClient = http.Client();

  static Uri manifestUri(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty) {
      throw const FormatException('Enter an http or https add-on URL.');
    }
    if (uri.pathSegments.isNotEmpty &&
        uri.pathSegments.last.toLowerCase() == 'manifest.json') {
      return uri;
    }
    final pathSegments = [...uri.pathSegments, 'manifest.json'];
    return uri.replace(pathSegments: pathSegments);
  }

  /// The raw manifest node the last loadManifest decoded — the addon
  /// collection write needs it (Harbor's setUserAddons carries the full
  /// manifest).
  static Map<String, dynamic>? lastRawManifest;

  static Future<StremioAddonManifest> loadManifest(String rawUrl) async {
    final uri = manifestUri(rawUrl);
    final response = await _httpClient
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw FormatException('Add-on returned HTTP ${response.statusCode}.');
    }
    final decoded = json.decode(response.body);
    if (decoded is! Map) {
      throw const FormatException('The add-on manifest is not a JSON object.');
    }
    final data = Map<String, dynamic>.from(decoded);
    lastRawManifest = data;
    final id = data['id']?.toString().trim() ?? '';
    final name = data['name']?.toString().trim() ?? '';
    final resources = data['resources'] is List
        ? List<dynamic>.from(data['resources'] as List)
        : const <dynamic>[];
    if (id.isEmpty || name.isEmpty || resources.isEmpty) {
      throw const FormatException(
        'The add-on manifest is missing required fields.',
      );
    }
    final types = data['types'] is List
        ? (data['types'] as List).map((value) => value.toString()).toList()
        : const <String>[];
    return StremioAddonManifest(
      manifestUrl: uri,
      id: id,
      name: name,
      types: types,
      resources: resources,
    );
  }

  static Uri _streamUri(Uri manifest, String type, String videoId) {
    final prefix = [...manifest.pathSegments];
    if (prefix.isNotEmpty && prefix.last.toLowerCase() == 'manifest.json') {
      prefix.removeLast();
    }
    return manifest.replace(
      pathSegments: [...prefix, 'stream', type, '$videoId.json'],
    );
  }

  static Uri _subtitlesUri(
    Uri manifest,
    String type,
    String videoId,
    Map<String, String> extra,
  ) {
    final prefix = [...manifest.pathSegments];
    if (prefix.isNotEmpty && prefix.last.toLowerCase() == 'manifest.json') {
      prefix.removeLast();
    }
    final route = manifest.replace(
      pathSegments: [...prefix, 'subtitles', type, videoId],
    );
    if (extra.isEmpty) {
      return manifest.replace(
        pathSegments: [...prefix, 'subtitles', type, '$videoId.json'],
      );
    }
    final extraArgs = extra.entries
        .map((entry) => '${entry.key}=${Uri.encodeQueryComponent(entry.value)}')
        .join('&');
    final routeText = route.toString();
    final suffixStart = [routeText.indexOf('?'), routeText.indexOf('#')]
        .where((index) => index >= 0)
        .fold<int>(
          routeText.length,
          (earliest, index) => index < earliest ? index : earliest,
        );
    return Uri.parse(
      '${routeText.substring(0, suffixStart)}/$extraArgs.json'
      '${routeText.substring(suffixStart)}',
    );
  }

  static Future<StremioAddonLoadReport> getStreams({
    required String type,
    required String videoId,
  }) async {
    final addonUrls = List<String>.from(MediaSourceSettings().stremioAddons);
    final results = await Future.wait(
      addonUrls.map((url) => _getAddonStreams(url, type, videoId)),
    );
    return StremioAddonLoadReport(
      offers: results.expand((result) => result.offers).toList(),
      addonsQueried: results.where((result) => result.queried).length,
      errors: results
          .where((result) => result.error != null)
          .map((result) => result.error!)
          .toList(),
    );
  }

  static Future<StremioSubtitleLoadReport> getSubtitles({
    required String type,
    required String videoId,
    String? videoHash,
    int? videoSize,
    String? filename,
  }) async {
    final addonUrls = List<String>.from(MediaSourceSettings().stremioAddons);
    final results = await Future.wait(
      addonUrls.map(
        (url) => _getAddonSubtitles(
          url,
          type,
          videoId,
          videoHash: videoHash,
          videoSize: videoSize,
          filename: filename,
        ),
      ),
    );
    final unique = <String, StremioSubtitleOffer>{};
    for (final result in results) {
      for (final subtitle in result.subtitles) {
        final key = subtitle.selectionId;
        unique.putIfAbsent(key, () => subtitle);
      }
    }
    return StremioSubtitleLoadReport(
      subtitles: unique.values.toList(growable: false),
      addonsQueried: results.where((result) => result.queried).length,
      errors: results
          .where((result) => result.error != null)
          .map((result) => result.error!)
          .toList(),
    );
  }

  static Future<_AddonSubtitleResult> _getAddonSubtitles(
    String addonUrl,
    String type,
    String videoId, {
    String? videoHash,
    int? videoSize,
    String? filename,
  }) async {
    try {
      final manifest = await loadManifest(addonUrl);
      if (!manifest.supportsSubtitles(type, videoId)) {
        return const _AddonSubtitleResult(subtitles: [], queried: false);
      }
      final response = await _httpClient
          .get(
            _subtitlesUri(manifest.manifestUrl, type, videoId, {
              if (videoHash?.trim().isNotEmpty == true)
                'videoHash': videoHash!.trim(),
              if (videoSize != null && videoSize > 0) 'videoSize': '$videoSize',
              if (filename?.trim().isNotEmpty == true)
                'filename': filename!.trim(),
            }),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 12));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _AddonSubtitleResult(
          subtitles: const [],
          queried: true,
          error: '${manifest.name}: HTTP ${response.statusCode}',
        );
      }
      final decoded = json.decode(response.body);
      if (decoded is! Map || decoded['subtitles'] is! List) {
        return _AddonSubtitleResult(
          subtitles: const [],
          queried: true,
          error: '${manifest.name}: invalid subtitles response',
        );
      }
      final subtitles = <StremioSubtitleOffer>[];
      for (final raw in decoded['subtitles'] as List) {
        if (raw is! Map) continue;
        final data = Map<String, dynamic>.from(raw);
        final rawUrl = data['url']?.toString().trim() ?? '';
        final uri = Uri.tryParse(rawUrl);
        if (uri == null ||
            !const {'http', 'https'}.contains(uri.scheme.toLowerCase()) ||
            uri.host.isEmpty) {
          continue;
        }
        final language = (data['lang'] ?? 'Unknown language').toString().trim();
        final label = data['label']?.toString().trim();
        subtitles.add(
          StremioSubtitleOffer(
            id: data['id']?.toString().trim().isNotEmpty == true
                ? data['id'].toString().trim()
                : rawUrl,
            url: uri.toString(),
            language: language.isEmpty ? 'Unknown language' : language,
            label: label?.isNotEmpty == true ? label! : language,
            addonName: manifest.name,
          ),
        );
      }
      return _AddonSubtitleResult(subtitles: subtitles, queried: true);
    } catch (error) {
      return _AddonSubtitleResult(
        subtitles: const [],
        queried: false,
        error: '${Uri.tryParse(addonUrl)?.host ?? 'Add-on'}: $error',
      );
    }
  }

  static Future<_AddonStreamResult> _getAddonStreams(
    String addonUrl,
    String type,
    String videoId,
  ) async {
    try {
      final manifest = await loadManifest(addonUrl);
      if (!manifest.supportsStreams(type, videoId)) {
        return const _AddonStreamResult(offers: [], queried: false);
      }
      final response = await _httpClient
          .get(
            _streamUri(manifest.manifestUrl, type, videoId),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 15));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return _AddonStreamResult(
          offers: const [],
          queried: true,
          error: '${manifest.name}: HTTP ${response.statusCode}',
        );
      }
      final decoded = json.decode(response.body);
      if (decoded is! Map || decoded['streams'] is! List) {
        return _AddonStreamResult(
          offers: const [],
          queried: true,
          error: '${manifest.name}: invalid streams response',
        );
      }
      final offers = (decoded['streams'] as List)
          .whereType<Map>()
          .map(
            (stream) => StremioStreamOffer.fromJson(
              Map<String, dynamic>.from(stream),
              addonName: manifest.name,
            ),
          )
          .where(
            (offer) =>
                offer.isTorrent ||
                (offer.url != null &&
                    const {
                      'http',
                      'https',
                    }.contains(Uri.tryParse(offer.url!)?.scheme.toLowerCase())),
          )
          .toList();
      return _AddonStreamResult(offers: offers, queried: true);
    } catch (error) {
      return _AddonStreamResult(
        offers: const [],
        queried: false,
        error: '${Uri.tryParse(addonUrl)?.host ?? 'Add-on'}: $error',
      );
    }
  }
}
