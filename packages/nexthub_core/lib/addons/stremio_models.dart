part of 'addons.dart';

// Stremio addon models and torrent file/catalog records.

class StremioAddonManifest {
  const StremioAddonManifest({
    required this.manifestUrl,
    required this.id,
    required this.name,
    required this.types,
    required this.resources,
  });

  final Uri manifestUrl;
  final String id;
  final String name;
  final List<String> types;
  final List<dynamic> resources;

  bool supportsStreams(String type, String videoId) {
    for (final resource in resources) {
      final resourceName = resource is String
          ? resource
          : resource is Map
          ? resource['name']?.toString()
          : null;
      if (resourceName != 'stream') continue;

      final scopedTypes = resource is Map && resource['types'] is List
          ? (resource['types'] as List)
                .map((value) => value.toString())
                .toList()
          : types;
      if (scopedTypes.isNotEmpty && !scopedTypes.contains(type)) continue;

      final prefixes = resource is Map && resource['idPrefixes'] is List
          ? (resource['idPrefixes'] as List)
                .map((value) => value.toString())
                .toList()
          : const <String>[];
      if (prefixes.isNotEmpty && !prefixes.any(videoId.startsWith)) continue;
      return true;
    }
    return false;
  }

  bool supportsSubtitles(String type, String videoId) {
    for (final resource in resources) {
      final resourceName = resource is String
          ? resource
          : resource is Map
          ? resource['name']?.toString()
          : null;
      if (resourceName != 'subtitles') continue;

      final scopedTypes = resource is Map && resource['types'] is List
          ? (resource['types'] as List)
                .map((value) => value.toString())
                .toList()
          : types;
      if (scopedTypes.isNotEmpty && !scopedTypes.contains(type)) continue;

      final prefixes = resource is Map && resource['idPrefixes'] is List
          ? (resource['idPrefixes'] as List)
                .map((value) => value.toString())
                .toList()
          : const <String>[];
      if (prefixes.isNotEmpty && !prefixes.any(videoId.startsWith)) continue;
      return true;
    }
    return false;
  }
}

class StremioStreamOffer {
  StremioStreamOffer({
    required this.addonName,
    required this.name,
    required this.description,
    this.url,
    this.infoHash,
    this.fileIdx,
    this.videoHash,
    this.videoSize,
    this.filename,
    this.headers = const {},
    this.sources = const [],
    this.fileMustInclude = const [],
  });

  final String addonName;
  final String name;
  final String description;
  final String? url;
  final String? infoHash;
  final int? fileIdx;
  final String? videoHash;
  final int? videoSize;
  final String? filename;
  final Map<String, String> headers;
  List<String> sources;
  final List<String> fileMustInclude;

  bool get isTorrent => infoHash?.isNotEmpty == true;
  String get displayTitle => description.isNotEmpty ? description : name;

  factory StremioStreamOffer.fromJson(
    Map<String, dynamic> json, {
    required String addonName,
  }) {
    final behavior = json['behaviorHints'] is Map
        ? Map<String, dynamic>.from(json['behaviorHints'] as Map)
        : const <String, dynamic>{};
    final proxyHeaders = behavior['proxyHeaders'] is Map
        ? Map<String, dynamic>.from(behavior['proxyHeaders'] as Map)
        : const <String, dynamic>{};
    final requestHeaders = proxyHeaders['request'] is Map
        ? Map<String, dynamic>.from(proxyHeaders['request'] as Map)
        : const <String, dynamic>{};
    final rawFileIdx = json['fileIdx'] ?? behavior['fileIdx'];
    final sources = json['sources'] is List
        ? (json['sources'] as List)
              .map((value) => value.toString())
              .where((value) => value.isNotEmpty)
              .toList()
        : const <String>[];
    final fileMustInclude = json['fileMustInclude'] is List
        ? (json['fileMustInclude'] as List)
              .map((value) => value.toString())
              .where((value) => value.isNotEmpty)
              .toList()
        : const <String>[];

    final fileIdx = rawFileIdx is num
        ? rawFileIdx.toInt()
        : int.tryParse('$rawFileIdx');

    return StremioStreamOffer(
      addonName: addonName,
      name: json['name']?.toString().trim() ?? '',
      description:
          (json['description'] ?? json['title'])?.toString().trim() ?? '',
      url: json['url']?.toString(),
      infoHash: json['infoHash']?.toString(),
      fileIdx: fileIdx != null && fileIdx >= -1 ? fileIdx : null,
      videoHash: (json['videoHash'] ?? behavior['videoHash'])?.toString(),
      videoSize: _readOptionalInt(json['videoSize'] ?? behavior['videoSize']),
      filename: (json['filename'] ?? behavior['filename'])?.toString(),
      headers: requestHeaders.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      ),
      sources: sources,
      fileMustInclude: fileMustInclude,
    );
  }

  static int? _readOptionalInt(dynamic value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
}

class StremioSubtitleOffer {
  const StremioSubtitleOffer({
    required this.id,
    required this.url,
    required this.language,
    required this.label,
    required this.addonName,
  });

  final String id;
  final String url;
  final String language;
  final String label;
  final String addonName;

  String get selectionId => '$addonName::$id::$url';
}

class StremioSubtitleLoadReport {
  const StremioSubtitleLoadReport({
    required this.subtitles,
    required this.addonsQueried,
    required this.errors,
  });

  final List<StremioSubtitleOffer> subtitles;
  final int addonsQueried;
  final List<String> errors;
}

class StremioAddonLoadReport {
  const StremioAddonLoadReport({
    required this.offers,
    required this.addonsQueried,
    required this.errors,
  });

  final List<StremioStreamOffer> offers;
  final int addonsQueried;
  final List<String> errors;
}

class _AddonStreamResult {
  const _AddonStreamResult({
    required this.offers,
    required this.queried,
    this.error,
  });

  final List<StremioStreamOffer> offers;
  final bool queried;
  final String? error;
}

class _AddonSubtitleResult {
  const _AddonSubtitleResult({
    required this.subtitles,
    required this.queried,
    this.error,
  });

  final List<StremioSubtitleOffer> subtitles;
  final bool queried;
  final String? error;
}

class StremioTorrentFile {
  const StremioTorrentFile({
    required this.index,
    required this.name,
    required this.length,
  });

  final int index;
  final String name;
  final int length;

  String get formattedSize {
    if (length < 1024 * 1024) return '${(length / 1024).round()} KB';
    if (length < 1024 * 1024 * 1024) {
      return '${(length / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(length / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }
}

class StremioTorrentFileCatalog {
  const StremioTorrentFileCatalog({
    required this.baseUrl,
    required this.files,
    required this.connectedPeers,
    required this.swarmSize,
  });

  final String baseUrl;
  final List<StremioTorrentFile> files;
  final int connectedPeers;
  final int swarmSize;

  String get availabilityText => connectedPeers > 0
      ? '$connectedPeers peers connected'
      : swarmSize > 0
      ? '$swarmSize peers found in swarm'
      : 'No peers connected yet';
}
