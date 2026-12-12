part of 'library.dart';

String _localVideoStem(String fileName) => fileName.replaceFirst(
  RegExp(
    r'\.(mkv|mp4|m4v|mov|avi|webm|3gp|mpeg|mpg|ts|m2ts|wmv|flv|vob|iso)$',
    caseSensitive: false,
  ),
  '',
);

List<String> _localPathParts(String location) => location
    .replaceAll('\\', '/')
    .split('/')
    .where((part) => part.isNotEmpty)
    .toList();

int? _seasonFromFolder(String folder) {
  if (RegExp(
    r'^(?:specials|season[ ._-]*specials)$',
    caseSensitive: false,
  ).hasMatch(folder.trim())) {
    return 0;
  }
  final match = RegExp(
    r'^(?:season[ ._-]*|s)0*(\d{1,2})$',
    caseSensitive: false,
  ).firstMatch(folder.trim());
  return match == null ? null : int.tryParse(match.group(1)!);
}

bool _isNfoFilename(String name) => name.trim().toLowerCase().endsWith('.nfo');

int? seasonFromLocation(String location) {
  final parts = _localPathParts(location);
  if (parts.isNotEmpty) parts.removeLast();
  for (final part in parts.reversed) {
    final season = _seasonFromFolder(part);
    if (season != null) return season;
  }
  return null;
}

bool _isEpisodeFolder(String folder) => RegExp(
  r'^(?:s\d{1,2}[ ._-]*e\d{1,3}|\d{1,2}x\d{1,3})$',
  caseSensitive: false,
).hasMatch(folder.trim());

bool _isGenericMediaFolder(String folder) => const {
  '0',
  'android',
  'data',
  'dcim',
  'download',
  'downloads',
  'external',
  'film',
  'films',
  'media',
  'movie',
  'movies',
  'series',
  'shows',
  'storage',
  'tv',
  'video',
  'videos',
}.contains(folder.trim().toLowerCase());

String? seriesFolderName(String location) {
  final parts = _localPathParts(location);
  if (parts.isNotEmpty) parts.removeLast();
  var index = parts.length - 1;
  while (index >= 0 &&
      (_seasonFromFolder(parts[index]) != null ||
          _isEpisodeFolder(parts[index]))) {
    index--;
  }
  if (index < 0 || _isGenericMediaFolder(parts[index])) return null;
  return parts[index];
}

bool _isTvLibraryPath(String location) => _localPathParts(
  location,
).any((part) => const {'tv', 'series', 'shows'}.contains(part.toLowerCase()));

String? _movieFolderTitle(String location, String stem) {
  final parts = _localPathParts(location);
  if (parts.isNotEmpty) parts.removeLast();
  if (parts.isEmpty) return null;
  final folder = parts.last;
  if (_isGenericMediaFolder(folder) ||
      _seasonFromFolder(folder) != null ||
      _isEpisodeFolder(folder)) {
    return null;
  }
  final folderTitle = _stripTrailingYear(_cleanLocalTitle(folder));
  final normalizedFolder = normalizeMediaTitle(folderTitle);
  final normalizedFile = normalizeMediaTitle(_cleanLocalTitle(stem));
  // The folder year only counts when the file itself carries the same year
  // ("Inception 2010/Inception.2010.mkv"). A generic container folder like
  // "Best Movies 2021" must never become the title of the files inside it.
  final folderYear = RegExp(r'\b((?:19|20)\d{2})\b')
      .firstMatch(folder)
      ?.group(1);
  final fileYear = RegExp(r'\b((?:19|20)\d{2})\b').firstMatch(stem)?.group(1);
  final hasFolderYear = folderYear != null && folderYear == fileYear;
  final hasMetadataId = _metadataIdFromName(folder) != null;
  if (hasFolderYear ||
      hasMetadataId ||
      (normalizedFolder.length >= 3 &&
          normalizedFile.startsWith(normalizedFolder))) {
    return folderTitle;
  }
  return null;
}

/// Removes a trailing standalone year ("Inception 2010" -> "Inception") so a
/// folder or file name year never rides along into the TMDB search query.
String _stripTrailingYear(String value) {
  var out = value.trim();
  while (out.isNotEmpty) {
    final match = RegExp(r'[\s._-]*(?:19|20)\d{2}[\s._-]*$').firstMatch(out);
    if (match == null || match.start == 0) break;
    out = out.substring(0, match.start).trim();
  }
  return out.isEmpty ? value.trim() : out;
}

String? _episodeNamePrefix(String stem) {
  final match = RegExp(
    r'^(.*?)[ ._-]*(?:s\d{1,2}[ ._-]*e\d{1,3}|s\d{1,2}[ ._-]*x\d{1,3}|\d{1,2}x\d{1,3}|season[ ._-]*\d+[ ._-]*(?:episode|ep)[ ._-]*\d+)',
    caseSensitive: false,
  ).firstMatch(stem);
  return match?.group(1)?.trim();
}

RegExpMatch? _numericEpisodeMarker(String stem) {
  return RegExp(
    r'^(.*?)[ ._-]+(\d{1,2})(\d{2})(?:$|[ ._-])',
    caseSensitive: false,
  ).firstMatch(stem);
}

String _cleanLocalTitle(String value) {
  var out = value
      .replaceAll(
        RegExp(
          r'[\[{]\s*(?:tmdb|tvdb|imdb)(?:id)?\s*[-=]\s*[a-z0-9-]+\s*[\]}]',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'\[[^\]]*\]|\{[^}]*\}'), ' ')
      .replaceAll(RegExp(r'[\[(](19|20)\d{2}[^\])]*[\])]'), ' ')
      .replaceAll(
        RegExp(
          r'\b(2160p|1080p|720p|480p|4k|8k|uhd|hdr(10\+?)?|dolby[ ._-]*vision|dv|x264|h264|avc|x265|h265|hevc|av1|xvid|webrip|web[ ._-]*dl|bluray|blu[ ._-]*ray|brrip|bdrip|hdtv|pdtv|remux|proper|repack|limited|internal|aac|ac3|eac3|dd(?:p)?[ ._-]*\+?[257](?:[._]1)?|dts|truehd|atmos|10bit)\b',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'\b[257]\.1\b'), ' ')
      .replaceAll(RegExp(r'[._]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[\s-]+|[\s-]+$'), '')
      .trim();
  // Drop trailing release-group / site tags and download copy markers so the
  // TMDB query carries the title only ("... Atmos-Pahe.in (1)" -> title).
  while (out.isNotEmpty) {
    final stripped = out
        .replaceAll(
          RegExp(
            r'[\s._-]*(?:pahe[ ._-]*in|yts(?:[ ._-]*(?:mx|lt|am))?|rarbg|psa|evo|fgt|csp|[\[(]\d+[\)])$',
            caseSensitive: false,
          ),
          '',
        )
        .trim();
    if (stripped == out || stripped.isEmpty) break;
    out = stripped;
  }
  return out;
}

String? _localNfoText(String xml, String tag) {
  final escaped = RegExp.escape(tag);
  final match = RegExp(
    '<$escaped(?:\\s[^>]*)?>([\\s\\S]*?)</$escaped>',
    caseSensitive: false,
  ).firstMatch(xml);
  return match?.group(1)?.replaceAll(RegExp(r'<[^>]+>'), '').trim();
}

String? _localNfoId(String xml, String type) {
  final escaped = RegExp.escape(type);
  final match = RegExp(
    "<uniqueid[^>]*type=[\\\"']$escaped[\\\"'][^>]*>([\\s\\S]*?)</uniqueid>",
    caseSensitive: false,
  ).firstMatch(xml);
  final value = match?.group(1)?.trim();
  if (value?.isNotEmpty == true) return value;
  return _localNfoText(xml, type == 'tmdb' ? 'tmdbid' : 'imdbid');
}

String? _localNfoArt(String xml, String aspect) {
  if (aspect == 'backdrop') {
    final fanart = RegExp(
      r'<fanart[^>]*>[\s\S]*?<thumb[^>]*>([\s\S]*?)</thumb>',
      caseSensitive: false,
    ).firstMatch(xml)?.group(1)?.trim();
    if (fanart?.isNotEmpty == true) return fanart;
  }
  final escaped = RegExp.escape(aspect);
  final match = RegExp(
    "<thumb[^>]*aspect=[\\\"']$escaped[\\\"'][^>]*>([\\s\\S]*?)</thumb>",
    caseSensitive: false,
  ).firstMatch(xml);
  return match?.group(1)?.trim();
}

({String source, String id})? _metadataIdFromName(String value) {
  final match = RegExp(
    r'[\[{]\s*(tmdbid|tmdb|tvdbid|tvdb|imdbid|imdb)\s*[-=]\s*([a-z0-9-]+)\s*[\]}]',
    caseSensitive: false,
  ).firstMatch(value);
  if (match == null) return null;
  final rawSource = match.group(1)!.toLowerCase();
  final source = rawSource.startsWith('tmdb')
      ? 'tmdb'
      : rawSource.startsWith('tvdb')
      ? 'tvdb'
      : 'imdb';
  return (source: source, id: match.group(2)!);
}

bool _localLowConfidence(LocalVideoEntry entry, MediaItem candidate) {
  if (entry.metadataSource != null || entry.nfoTitle?.isNotEmpty == true) {
    return false;
  }
  final expectedYear = entry.nfoYear?.toString() ?? _localMediaYear(entry);
  final candidateYear = RegExp(r'\b((?:19|20)\d{2})\b')
      .firstMatch('${candidate.releaseDate} ${candidate.meta}')
      ?.group(1);
  if (expectedYear != null && candidateYear != null) {
    final difference =
        (int.tryParse(expectedYear) ?? 0) - (int.tryParse(candidateYear) ?? 0);
    if (difference.abs() > 1) return true;
  }
  final sourceWords = _cleanLocalTitle(entry.nfoTitle ?? entry.title)
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.length > 1)
      .toSet();
  final candidateWords = _cleanLocalTitle(candidate.title)
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.length > 1)
      .toSet();
  if (sourceWords.isNotEmpty && candidateWords.isNotEmpty) {
    final shared = sourceWords.intersection(candidateWords).length;
    if (shared == 0 ||
        shared / math.min(sourceWords.length, candidateWords.length) < .5) {
      return true;
    }
  }
  return false;
}

MediaItem? _bestLocalCatalogMatch(
  LocalVideoEntry entry,
  List<MediaItem> candidates,
) {
  if (candidates.isEmpty) return null;
  final source = _cleanLocalTitle(entry.nfoTitle ?? entry.title)
      .toLowerCase()
      .split(RegExp(r'[^a-z0-9]+'))
      .where((token) => token.length > 1)
      .toSet();
  if (source.isEmpty) return candidates.first;
  final expectedYear =
      entry.nfoYear ?? int.tryParse(_localMediaYear(entry) ?? '');
  final scored = candidates.map((candidate) {
    final tokens = _cleanLocalTitle(candidate.title)
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((token) => token.length > 1)
        .toSet();
    final union = source.union(tokens).length;
    final overlap = union == 0
        ? 0.0
        : source.intersection(tokens).length / union;
    final foundYear = int.tryParse(
      RegExp(r'\b(?:19|20)\d{2}\b')
              .firstMatch('${candidate.releaseDate} ${candidate.meta}')
              ?.group(0) ??
          '',
    );
    final yearPenalty = expectedYear == null || foundYear == null
        ? 0.0
        : math.min((expectedYear - foundYear).abs(), 20) * .025;
    return (
      candidate: candidate,
      score: overlap - yearPenalty,
      overlap: overlap,
    );
  }).toList()..sort((a, b) => b.score.compareTo(a.score));
  final best = scored.first;
  if (best.overlap < .12) return null;
  return best.candidate;
}

String? _localMediaYear(LocalVideoEntry entry) {
  final yearPattern = RegExp(r'\b((?:19|20)\d{2})\b');
  final parts = _localPathParts(entry.location);
  if (parts.isNotEmpty) parts.removeLast();
  for (final part in parts.reversed) {
    final year = yearPattern.firstMatch(part)?.group(1);
    if (year != null) return year;
  }
  return yearPattern.firstMatch(entry.fileName)?.group(1);
}

String? _mediaDateKey(String value) {
  final yearFirst = RegExp(r'\b((?:19|20)\d{2})[._-](\d{1,2})[._-](\d{1,2})\b')
      .firstMatch(value);
  if (yearFirst != null) {
    final year = yearFirst.group(1)!;
    final month = int.tryParse(yearFirst.group(2)!) ?? 0;
    final day = int.tryParse(yearFirst.group(3)!) ?? 0;
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    }
  }
  final dayFirst = RegExp(r'\b(\d{1,2})[._-](\d{1,2})[._-]((?:19|20)\d{2})\b')
      .firstMatch(value);
  if (dayFirst != null) {
    final day = int.tryParse(dayFirst.group(1)!) ?? 0;
    final month = int.tryParse(dayFirst.group(2)!) ?? 0;
    final year = dayFirst.group(3)!;
    if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
      return '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
    }
  }
  return null;
}

bool matchesEmbyEpisode(
  LocalVideoEntry entry,
  int seasonNumber,
  int episodeNumber, {
  String? airDate,
}) {
  if (airDate != null) {
    final expectedDate = _mediaDateKey(airDate);
    if (expectedDate != null &&
        _mediaDateKey('${entry.fileName} ${entry.location}') == expectedDate) {
      return true;
    }
  }

  if (entry.isManual &&
      entry.manualSeasonNumber == seasonNumber &&
      entry.manualEpisodeNumber == episodeNumber) {
    return true;
  }

  final stem = _localVideoStem(entry.fileName);
  final seasonEpisodePatterns = [
    RegExp(
      r'(?:^|[^a-z0-9])s0*(\d{1,2})[ ._-]*e0*(\d{1,3})',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:^|[^a-z0-9])s0*(\d{1,2})[ ._-]*x[ ._-]*e?0*(\d{1,3})',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:^|[^a-z0-9])(\d{1,2})[ ._-]*x[ ._-]*0*(\d{1,3})',
      caseSensitive: false,
    ),
  ];
  for (final pattern in seasonEpisodePatterns) {
    for (final match in pattern.allMatches(stem)) {
      if (int.tryParse(match.group(1)!) != seasonNumber) continue;
      final firstEpisode = int.tryParse(match.group(2)!);
      if (firstEpisode == null) continue;
      if (firstEpisode == episodeNumber) return true;

      var tail = stem.substring(match.end);
      while (tail.isNotEmpty) {
        final range = RegExp(
          r'^[\s._-]*-[\s._-]*[ex]?[\s._-]*0*(\d{1,3})',
          caseSensitive: false,
        ).firstMatch(tail);
        if (range != null) {
          final rangeEnd = int.tryParse(range.group(1)!);
          if (rangeEnd != null &&
              episodeNumber > firstEpisode &&
              episodeNumber <= rangeEnd) {
            return true;
          }
          tail = tail.substring(range.end);
          continue;
        }
        final nextEpisode = RegExp(
          r'^[\s._-]*(?:e|x)[\s._-]*0*(\d{1,3})',
          caseSensitive: false,
        ).firstMatch(tail);
        if (nextEpisode == null) break;
        if (int.tryParse(nextEpisode.group(1)!) == episodeNumber) return true;
        tail = tail.substring(nextEpisode.end);
      }
    }
  }

  final seasonInPath = seasonFromLocation(entry.location);
  if (seasonInPath == seasonNumber &&
      RegExp(r'^\s*0*' + episodeNumber.toString() + r'(?:$|[ ._-])')
          .hasMatch(stem)) {
    return true;
  }
  final shorthand = '$seasonNumber${episodeNumber.toString().padLeft(2, '0')}';
  if ((seasonInPath == seasonNumber ||
          (seasonInPath == null && _isTvLibraryPath(entry.location))) &&
      RegExp(r'(?:^|[ ._-])0*' + shorthand + r'(?:$|[ ._-])').hasMatch(stem)) {
    return true;
  }
  return false;
}

class LocalVideoEntry {
  const LocalVideoEntry({
    required this.location,
    required this.fileName,
    required this.title,
    required this.isSeries,
    this.durationMs = 0,
    this.sizeBytes = 0,
    this.width = 0,
    this.height = 0,
    this.metadataId,
    this.metadataSource,
    this.isManual = false,
    this.manualSeasonNumber,
    this.manualEpisodeNumber,
    this.needsReview = false,
    this.confidenceChecked = false,
    this.nfoYear,
    this.nfoTitle,
    this.nfoPlot,
    this.nfoPoster,
    this.nfoBackdrop,
  });

  final String location;
  final String fileName;
  final String title;
  final bool isSeries;
  final int durationMs;
  final int sizeBytes;

  /// MediaStore dimensions: the resolution fallback for picker badges
  /// (Harbor resolutionLabel prefers the filename, then the measured size).
  final int width;
  final int height;
  final String? metadataId;
  final String? metadataSource;
  final bool isManual;
  final int? manualSeasonNumber;
  final int? manualEpisodeNumber;
  final bool needsReview;
  final bool confidenceChecked;
  final int? nfoYear;
  final String? nfoTitle;
  final String? nfoPlot;
  final String? nfoPoster;
  final String? nfoBackdrop;

  Map<String, dynamic> toJson() => {
    'location': location,
    'fileName': fileName,
    'title': title,
    'isSeries': isSeries,
    'durationMs': durationMs,
    'sizeBytes': sizeBytes,
    'width': width,
    'height': height,
    'metadataId': metadataId,
    'metadataSource': metadataSource,
    'isManual': isManual,
    'manualSeasonNumber': manualSeasonNumber,
    'manualEpisodeNumber': manualEpisodeNumber,
    'needsReview': needsReview,
    'confidenceChecked': confidenceChecked,
    'nfoYear': nfoYear,
    'nfoTitle': nfoTitle,
    'nfoPlot': nfoPlot,
    'nfoPoster': nfoPoster,
    'nfoBackdrop': nfoBackdrop,
  };

  factory LocalVideoEntry.fromJson(Map<String, dynamic> json) {
    final location = json['location'] as String? ?? '';
    final fileName = json['fileName'] as String? ?? '';
    final isManual = json['isManual'] as bool? ?? false;
    final parsed = parseLocalVideoName(fileName, location: location);
    final metadata = _metadataIdFromName('$fileName $location');
    final nfo = json['nfo'] is Map
        ? Map<String, dynamic>.from(json['nfo'] as Map)
        : const <String, dynamic>{};
    final nfoId = nfo['tmdbId']?.toString().trim().isNotEmpty == true
        ? (source: 'tmdb', id: nfo['tmdbId'].toString())
        : nfo['imdbId']?.toString().trim().isNotEmpty == true
        ? (source: 'imdb', id: nfo['imdbId'].toString())
        : null;
    final nfoTitle = (nfo['showTitle'] ?? nfo['title'] ?? json['nfoTitle'])
        ?.toString()
        .trim();
    final nfoPoster =
        nfo['poster']?.toString() ?? json['nfoPoster']?.toString();
    final nfoBackdrop =
        nfo['backdrop']?.toString() ?? json['nfoBackdrop']?.toString();
    return LocalVideoEntry(
      location: location,
      fileName: fileName,
      title: isManual
          ? (json['title'] as String? ?? 'Unknown video')
          : (nfoTitle?.isNotEmpty == true
                ? nfoTitle!
                : parsed.$1.isEmpty
                ? (json['title'] as String? ?? 'Unknown video')
                : parsed.$1),
      isSeries: isManual ? (json['isSeries'] as bool? ?? false) : parsed.$2,
      durationMs: json['durationMs'] as int? ?? 0,
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      metadataId: nfoId?.id ?? metadata?.id ?? json['metadataId'] as String?,
      metadataSource:
          nfoId?.source ??
          metadata?.source ??
          json['metadataSource'] as String?,
      isManual: isManual,
      manualSeasonNumber: json['manualSeasonNumber'] as int?,
      manualEpisodeNumber: json['manualEpisodeNumber'] as int?,
      needsReview:
          json['needsReview'] as bool? ??
          (nfoId == null && metadata == null && !isManual),
      confidenceChecked: json['confidenceChecked'] as bool? ?? false,
      nfoYear:
          int.tryParse(nfo['year']?.toString() ?? '') ??
          int.tryParse(json['nfoYear']?.toString() ?? ''),
      nfoTitle: nfoTitle,
      nfoPlot: nfo['plot']?.toString() ?? json['nfoPlot']?.toString(),
      nfoPoster: nfoPoster,
      nfoBackdrop: nfoBackdrop,
    );
  }

  factory LocalVideoEntry.fromDeviceJson(Map<dynamic, dynamic> json) {
    final fileName = json['fileName'] as String? ?? 'Unknown video';
    final location = json['location'] as String? ?? '';
    final parsed = parseLocalVideoName(fileName, location: location);
    final metadata = _metadataIdFromName('$fileName $location');
    final nfo = json['nfo'] is Map
        ? Map<String, dynamic>.from(json['nfo'] as Map)
        : const <String, dynamic>{};
    final nfoId = nfo['tmdbId']?.toString().trim().isNotEmpty == true
        ? (source: 'tmdb', id: nfo['tmdbId'].toString())
        : nfo['imdbId']?.toString().trim().isNotEmpty == true
        ? (source: 'imdb', id: nfo['imdbId'].toString())
        : null;
    final nfoTitle = (nfo['showTitle'] ?? nfo['title'])?.toString().trim();
    final nfoPoster = nfo['poster']?.toString();
    final nfoBackdrop = nfo['backdrop']?.toString();
    return LocalVideoEntry(
      location: location,
      fileName: fileName,
      title: nfoTitle?.isNotEmpty == true ? nfoTitle! : parsed.$1,
      isSeries: parsed.$2,
      durationMs: json['durationMs'] as int? ?? 0,
      sizeBytes: json['sizeBytes'] as int? ?? 0,
      width: (json['width'] as num?)?.toInt() ?? 0,
      height: (json['height'] as num?)?.toInt() ?? 0,
      metadataId: nfoId?.id ?? metadata?.id,
      metadataSource: nfoId?.source ?? metadata?.source,
      needsReview: nfoId == null && metadata == null,
      confidenceChecked: false,
      nfoYear: int.tryParse(nfo['year']?.toString() ?? ''),
      nfoTitle: nfoTitle,
      nfoPlot: nfo['plot']?.toString(),
      nfoPoster: nfoPoster,
      nfoBackdrop: nfoBackdrop,
    );
  }
}

(String, bool) parseLocalVideoName(String fileName, {String location = ''}) {
  final stem = _localVideoStem(fileName);
  final seriesFolder = seriesFolderName(location);
  final seasonInPath = seasonFromLocation(location);
  final prefix = _episodeNamePrefix(stem);
  final dateEpisode = RegExp(
    r'^(.*?)[ ._-]+(?:(?:19|20)\d{2}[.-]\d{1,2}[.-]\d{1,2}|\d{1,2}[.-]\d{1,2}[.-](?:19|20)\d{2})(?:$|[ ._-])',
    caseSensitive: false,
  ).firstMatch(stem);
  final numericMarker = _numericEpisodeMarker(stem);
  final numericToken = numericMarker == null
      ? ''
      : '${numericMarker.group(2)}${numericMarker.group(3)}';
  final numericLooksLikeYear = RegExp(r'^(?:19|20)\d{2}$')
      .hasMatch(numericToken);
  final numericSeasonMatchesPath =
      numericMarker != null &&
      seasonInPath != null &&
      int.tryParse(numericMarker.group(2)!) == seasonInPath;
  final seasonEpisodeName =
      seasonInPath != null && RegExp(r'^\s*\d{1,3}(?:$|[ ._-])').hasMatch(stem);
  final datePrefix = dateEpisode?.group(1)?.trim() ?? '';
  final isSeries =
      prefix != null ||
      (dateEpisode != null &&
          (datePrefix.isNotEmpty ||
              seasonInPath != null ||
              _isTvLibraryPath(location))) ||
      (numericMarker != null &&
          !numericLooksLikeYear &&
          (numericSeasonMatchesPath || _isTvLibraryPath(location))) ||
      (seasonEpisodeName && seriesFolder != null);

  String rawTitle;
  if (isSeries) {
    // The file's own show name wins ("breaking.bad.s01e02" -> "Breaking Bad");
    // the show folder is only a fallback for files named like "E05.mkv".
    rawTitle =
        (prefix?.trim().isNotEmpty == true ? prefix!.trim() : null) ??
        seriesFolder ??
        (datePrefix.isNotEmpty ? datePrefix : null) ??
        (numericMarker?.group(1)?.trim().isNotEmpty == true
            ? numericMarker!.group(1)!.trim()
            : null) ??
        stem;
  } else {
    final parentTitle = _movieFolderTitle(location, stem);
    rawTitle = parentTitle ?? stem;
  }

  final title = _stripTrailingYear(_cleanLocalTitle(rawTitle));
  return (title.isEmpty ? stem : title, isSeries);
}

class LocalMediaInfo {
  const LocalMediaInfo({
    required this.location,
    required this.quality,
    required this.audioTracks,
    required this.subtitleTracks,
    this.videoCodec = '',
    this.hdr = '',
  });

  final String location;
  final String quality;
  final List<AudioTrack> audioTracks;
  final List<SubtitleTrack> subtitleTracks;

  /// mpv video codec (hevc / h264 / av1 …) for picker badges.
  final String videoCodec;

  /// 'HDR10' (pq) or 'HLG' measured from the stream, for picker badges.
  final String hdr;

  String get audioSummary => audioTracks.isEmpty
      ? 'Audio info unavailable'
      : audioTracks.map(_audioTrackLabel).join(' / ');
}

String _audioTrackLabel(AudioTrack track) {
  final details = <String>[];
  final language = track.language?.trim();
  final title = track.title?.trim();
  final usableTitle = title?.isNotEmpty == true && !title!.contains('://')
      ? title
      : null;
  final name = (usableTitle ?? language)?.trim();
  if (name != null && name.isNotEmpty) details.add(name);
  if (track.codec?.isNotEmpty == true) details.add(track.codec!.toUpperCase());
  final channels = track.channelscount ?? track.audiochannels;
  if (channels != null && channels > 0) {
    details.add(
      channels == 6
          ? '5.1'
          : channels == 8
          ? '7.1'
          : '${channels}ch',
    );
  }
  return details.isEmpty ? 'Audio track' : details.join(' ');
}

String _videoQuality(VideoTrack? track, {int? fallbackHeight}) {
  final height = track?.h ?? track?.w ?? fallbackHeight;
  if (height == null || height <= 0) return 'Quality unavailable';
  if (height >= 2100) return '4K';
  if (height >= 1000) return '1080p';
  if (height >= 700) return '720p';
  if (height >= 450) return '480p';
  return '${height}p';
}

Future<LocalMediaInfo?> _probeLocalMedia(String location) async {
  final probe = Player();
  bool hasMediaTracks(Tracks tracks) =>
      tracks.video.any((track) => track.id != 'auto' && track.id != 'no') ||
      tracks.audio.any((track) => track.id != 'auto' && track.id != 'no') ||
      tracks.subtitle.any((track) => track.id != 'auto' && track.id != 'no');
  Future<Tracks> waitForTracks() => probe.stream.tracks
      .firstWhere(hasMediaTracks)
      .timeout(const Duration(seconds: 4), onTimeout: () => probe.state.tracks);
  try {
    await probe.setVolume(0);
    final tracksReady = waitForTracks();
    await probe.open(Media(location), play: false);
    var tracks = await tracksReady;
    if (!hasMediaTracks(tracks)) {
      final playingTracks = waitForTracks();
      await probe.play();
      tracks = await playingTracks;
      await probe.pause();
    }
    final audio = tracks.audio
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();
    final subtitles = tracks.subtitle
        .where((track) => track.id != 'auto' && track.id != 'no')
        .toList();
    final video = tracks.video.where(
      (track) => track.id != 'auto' && track.id != 'no',
    );
    final videoTrack = video.isEmpty ? null : video.first;
    // Harbor badge inputs measured from the stream: video codec plus the
    // transfer gamma (pq/2084 = HDR10, hlg = HLG).
    final videoCodec = videoTrack?.codec ?? '';
    var gamma = (probe.state.videoParams.gamma ?? '').toLowerCase();
    if (gamma.isEmpty) {
      final deadline = DateTime.now().add(const Duration(milliseconds: 1500));
      while (gamma.isEmpty && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        gamma = (probe.state.videoParams.gamma ?? '').toLowerCase();
      }
    }
    final hdr = gamma.contains('pq') || gamma.contains('2084')
        ? 'HDR10'
        : gamma.contains('hlg')
        ? 'HLG'
        : '';
    return LocalMediaInfo(
      location: location,
      quality: _videoQuality(
        videoTrack,
        fallbackHeight: probe.state.videoParams.h,
      ),
      audioTracks: audio,
      subtitleTracks: subtitles,
      videoCodec: videoCodec,
      hdr: hdr,
    );
  } catch (_) {
    return null;
  } finally {
    await probe.dispose();
  }
}

class LocalMediaInfoBar extends StatefulWidget {
  const LocalMediaInfoBar({
    super.key,
    required this.item,
    this.localEntry,
    this.useProvidedEntry = false,
    this.providedInfo,
    this.onSubtitleSelected,
    this.onExternalSubtitleSelected,
    this.compact = false,
    this.iconOnly = false,
  });
  final MediaItem item;
  final LocalVideoEntry? localEntry;
  final bool useProvidedEntry;
  final LocalMediaInfo? providedInfo;
  final ValueChanged<String>? onSubtitleSelected;
  final ValueChanged<Map<String, dynamic>>? onExternalSubtitleSelected;

  /// Harbor source bar: the bare Subs control — no info chrome. The hero
  /// source bar supplies its own glass and reads availability icons itself.
  final bool compact;

  /// Icon-only subtitle control for action-circle rows: just the glyph,
  /// with a selection dot — opens the same track picker.
  final bool iconOnly;

  @override
  State<LocalMediaInfoBar> createState() => LocalMediaInfoBarState();
}

class LocalMediaInfoBarState extends State<LocalMediaInfoBar> {
  late Future<LocalMediaInfo?> _info;
  bool _hasLocalFile = false;
  bool _hasProvidedInfo = false;
  String? _selectedSubtitleId;
  String? _selectedSubtitleName;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LocalMediaInfoBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.id != widget.item.id ||
        oldWidget.item.isSeries != widget.item.isSeries ||
        oldWidget.localEntry?.location != widget.localEntry?.location ||
        oldWidget.useProvidedEntry != widget.useProvidedEntry ||
        oldWidget.providedInfo?.location != widget.providedInfo?.location)
      _load();
  }

  void _load() {
    final manager = LocalLibraryManager();
    final entry = widget.useProvidedEntry
        ? widget.localEntry
        : manager.findFor(widget.item);
    _hasLocalFile = entry != null;
    _hasProvidedInfo = widget.providedInfo != null;
    _info = Future.value(widget.providedInfo);
    if (_hasProvidedInfo) return;
    if (entry == null) return;
    final location = entry.location;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _info = manager.probeMediaInfo(location));
    });
  }

  Future<void> _showSubtitleTracks(LocalMediaInfo? info) async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) => subtitlePopupSurface(
        dialogContext,
        heightFactor: .62,
        maxHeight: 480,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  HarborIcon(
                    HarborIcons.closed_caption_rounded,
                    color: cyanColor,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Subtitles',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          'Choose a track for the next playback',
                          style: TextStyle(color: Colors.white60, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const HarborIcon(HarborIcons.close_rounded),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                children: [
                  ListTile(
                    leading: HarborIcon(
                      HarborIcons.auto_awesome_rounded,
                      color: cyanColor,
                    ),
                    title: const Text('Automatic'),
                    trailing:
                        _selectedSubtitleId == null &&
                            _selectedSubtitleName == null
                        ? HarborIcon(
                            HarborIcons.check_rounded,
                            color: cyanColor,
                          )
                        : null,
                    onTap: () {
                      setState(() {
                        _selectedSubtitleId = null;
                        _selectedSubtitleName = null;
                      });
                      widget.onSubtitleSelected?.call('auto');
                      Navigator.pop(dialogContext);
                    },
                  ),
                  if (!_hasLocalFile && !_hasProvidedInfo)
                    const ListTile(
                      title: Text(
                        'No matching local video was found.',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  else if (info == null)
                    const ListTile(
                      title: Text(
                        'Could not read tracks from this file.',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  else if (info.subtitleTracks.isEmpty)
                    const ListTile(
                      leading: HarborIcon(HarborIcons.subtitles_off_rounded),
                      title: Text('No embedded subtitles in this file.'),
                    )
                  else
                    ...info.subtitleTracks.map(
                      (track) => ListTile(
                        leading: HarborIcon(
                          HarborIcons.closed_caption_rounded,
                          color: cyanColor,
                        ),
                        title: Text(
                          track.title?.isNotEmpty == true
                              ? track.title!
                              : (track.language?.isNotEmpty == true
                                    ? track.language!
                                    : 'Subtitle'),
                        ),
                        subtitle: Text(
                          [
                            if (track.language?.isNotEmpty == true)
                              track.language!,
                            if (track.codec?.isNotEmpty == true)
                              track.codec!.toUpperCase(),
                          ].join(' • '),
                        ),
                        trailing: _selectedSubtitleId == track.id
                            ? HarborIcon(
                                HarborIcons.check_rounded,
                                color: cyanColor,
                              )
                            : null,
                        onTap: () {
                          setState(() {
                            _selectedSubtitleId = track.id;
                            _selectedSubtitleName = null;
                          });
                          widget.onSubtitleSelected?.call(track.id);
                          Navigator.pop(dialogContext);
                        },
                      ),
                    ),
                  ListTile(
                    leading: const HarborIcon(
                      HarborIcons.subtitles_off_rounded,
                    ),
                    title: const Text('Turn subtitles off'),
                    onTap: () {
                      setState(() {
                        _selectedSubtitleId = 'no';
                        _selectedSubtitleName = null;
                      });
                      widget.onSubtitleSelected?.call('no');
                      Navigator.pop(dialogContext);
                    },
                  ),
                  ListTile(
                    leading: HarborIcon(
                      HarborIcons.folder_open_rounded,
                      color: cyanColor,
                    ),
                    title: const Text('Choose a subtitle file'),
                    subtitle: _selectedSubtitleName == null
                        ? const Text(
                            'SRT, ASS, SSA, VTT and other supported formats',
                          )
                        : Text(_selectedSubtitleName!),
                    trailing: _selectedSubtitleName != null
                        ? HarborIcon(
                            HarborIcons.check_rounded,
                            color: cyanColor,
                          )
                        : null,
                    onTap: () async {
                      Navigator.pop(dialogContext);
                      try {
                        final file = await LocalLibraryManager().pickSubtitle();
                        if (!mounted || file == null) return;
                        setState(() {
                          _selectedSubtitleName = file['fileName'] as String?;
                          _selectedSubtitleId = null;
                        });
                        widget.onExternalSubtitleSelected?.call(file);
                      } catch (error) {
                        if (mounted) {
                          showAppToast(
                            context,
                            'Could not load subtitle: $error',
                            error: true,
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<LocalMediaInfo?>(
    future: _info,
    builder: (context, snapshot) {
      final info = snapshot.data;
      if (widget.iconOnly) {
        return Center(
          child: InkWell(
            onTap: () => _showSubtitleTracks(info),
            borderRadius: BorderRadius.circular(22),
            child: Stack(
              alignment: Alignment.topRight,
              children: [
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: HarborIcon(
                    HarborIcons.subtitles_rounded,
                    color: Colors.white70,
                    size: 19,
                  ),
                ),
                if (_selectedSubtitleName != null)
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: Colors.cyanAccent,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        );
      }
      if (widget.compact) {
        return InkWell(
          onTap: () => _showSubtitleTracks(info),
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                HarborIcon(
                  HarborIcons.subtitles_rounded,
                  color: cyanColor,
                  size: 14,
                ),
                const SizedBox(width: 3),
                Text(
                  _selectedSubtitleName == null ? 'Subs' : 'Selected',
                  style: TextStyle(
                    fontSize: 9,
                    color: cyanColor,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      final quality =
          info?.quality ??
          (_hasLocalFile || _hasProvidedInfo ? 'Reading…' : 'No local file');
      final audio = info?.audioSummary ?? '';
      return ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: AdaptiveBackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Colors.white.withValues(alpha: .18)),
            ),
            child: Row(
              children: [
                HarborIcon(
                  _hasLocalFile || _hasProvidedInfo
                      ? HarborIcons.high_quality_rounded
                      : HarborIcons.info_outline_rounded,
                  color: cyanColor,
                  size: 16,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '$quality${audio.isEmpty ? '' : ' • $audio'}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 8.5,
                      height: 1.1,
                      color: Colors.white70,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 5),
                InkWell(
                  onTap: () => _showSubtitleTracks(info),
                  borderRadius: BorderRadius.circular(18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HarborIcon(
                          HarborIcons.subtitles_rounded,
                          color: cyanColor,
                          size: 14,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          _selectedSubtitleName == null ? 'Subs' : 'Selected',
                          style: TextStyle(
                            fontSize: 9,
                            color: cyanColor,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_hasLocalFile) ...[
                  const SizedBox(width: 3),
                  const HarborIcon(
                    HarborIcons.download_done_rounded,
                    color: Colors.greenAccent,
                    size: 14,
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class LocalLibraryManager {
  static final LocalLibraryManager _instance = LocalLibraryManager._();
  factory LocalLibraryManager() => _instance;
  LocalLibraryManager._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'scanProgress') {
        final value = (call.arguments as num?)?.toDouble();
        scanProgress.value = value?.clamp(0.0, 1.0);
      }
    });
  }

  Future<Map<String, dynamic>?> _readNfoSidecar(String location) async {
    try {
      final pathParts = _localPathParts(location);
      if (pathParts.isEmpty || location.startsWith('content://')) return null;
      final fileName = pathParts.removeLast();
      final stem = _localVideoStem(fileName);
      final showFolder = seriesFolderName(location);
      final seasonNumber = seasonFromLocation(location);
      final seasonStem = seasonNumber == null
          ? null
          : 'season${seasonNumber.toString().padLeft(2, '0')}';
      final names = <String>{
        '$stem.nfo',
        if (seasonStem != null) '$seasonStem.nfo',
        if (showFolder?.isNotEmpty == true) '$showFolder.nfo',
        if (showFolder?.isNotEmpty == true) '${showFolder}_series.nfo',
        'tvshow.nfo',
        'movie.nfo',
      }.toList();
      final xml = await _channel.invokeMethod<String>('readLocalSidecar', {
        'path': location,
        'names': names,
      });
      if (xml == null || xml.trim().isEmpty) return null;
      final title =
          _localNfoText(xml, 'title') ?? _localNfoText(xml, 'originaltitle');
      final showTitle = _localNfoText(xml, 'showtitle');
      final yearText =
          _localNfoText(xml, 'year') ??
          _localNfoText(xml, 'premiered')?.substring(0, 4);
      final tmdbId = _localNfoId(xml, 'tmdb');
      final imdbId = _localNfoId(xml, 'imdb');
      final poster = _localNfoArt(xml, 'poster');
      final backdrop =
          _localNfoArt(xml, 'landscape') ?? _localNfoArt(xml, 'backdrop');
      final plot = _localNfoText(xml, 'plot') ?? _localNfoText(xml, 'outline');
      if ([
        title,
        showTitle,
        yearText,
        tmdbId,
        imdbId,
        poster,
        backdrop,
        plot,
      ].every((value) => value == null || value.isEmpty)) {
        return null;
      }
      return {
        if (title != null) 'title': title,
        if (showTitle != null) 'showTitle': showTitle,
        if (yearText != null) 'year': yearText,
        if (tmdbId != null) 'tmdbId': tmdbId,
        if (imdbId != null) 'imdbId': imdbId,
        if (poster != null) 'poster': poster,
        if (backdrop != null) 'backdrop': backdrop,
        if (plot != null) 'plot': plot,
      };
    } catch (_) {
      return null;
    }
  }

  Future<void> hydrateNfoSidecars() async {
    await load();
    var changed = false;
    for (var index = 0; index < entries.length; index++) {
      final entry = entries[index];
      if (_isNfoFilename(entry.fileName) ||
          entry.location.startsWith('content://') ||
          entry.nfoTitle?.isNotEmpty == true ||
          entry.nfoPoster?.isNotEmpty == true ||
          entry.nfoPlot?.isNotEmpty == true) {
        continue;
      }
      final nfo = await _readNfoSidecar(entry.location);
      if (nfo == null) continue;
      final tmdbId = nfo['tmdbId']?.toString();
      final imdbId = nfo['imdbId']?.toString();
      final metadataId = tmdbId?.isNotEmpty == true
          ? tmdbId
          : imdbId?.isNotEmpty == true
          ? imdbId
          : entry.metadataId;
      final metadataSource = tmdbId?.isNotEmpty == true
          ? 'tmdb'
          : imdbId?.isNotEmpty == true
          ? 'imdb'
          : entry.metadataSource;
      entries[index] = LocalVideoEntry(
        location: entry.location,
        fileName: entry.fileName,
        title: entry.title,
        isSeries: entry.isSeries,
        durationMs: entry.durationMs,
        sizeBytes: entry.sizeBytes,
        metadataId: metadataId,
        metadataSource: metadataSource,
        isManual: entry.isManual,
        manualSeasonNumber: entry.manualSeasonNumber,
        manualEpisodeNumber: entry.manualEpisodeNumber,
        needsReview: entry.needsReview,
        confidenceChecked: entry.confidenceChecked,
        nfoYear: int.tryParse(nfo['year']?.toString() ?? '') ?? entry.nfoYear,
        nfoTitle:
            nfo['showTitle']?.toString() ??
            nfo['title']?.toString() ??
            entry.nfoTitle,
        nfoPlot: nfo['plot']?.toString() ?? entry.nfoPlot,
        nfoPoster: nfo['poster']?.toString() ?? entry.nfoPoster,
        nfoBackdrop: nfo['backdrop']?.toString() ?? entry.nfoBackdrop,
      );
      changed = true;
    }
    if (changed) {
      _rebuildEntryIndex();
      await _save();
    }
  }

  Future<Map<String, dynamic>?> deviceIdentity() async {
    try {
      return await _channel.invokeMapMethod<String, dynamic>(
        'getDeviceIdentity',
      );
    } catch (_) {
      return null;
    }
  }

  static const _channel = MethodChannel('com.example.nexthub/local_media');
  final ValueNotifier<double?> scanProgress = ValueNotifier<double?>(null);
  final List<LocalVideoEntry> entries = [];
  final Map<String, List<LocalVideoEntry>> _entryIndex = {};
  final Map<String, MediaItem> _matchedItems = {};
  final Map<String, MediaItem?> _catalogQueryCache = {};
  final Set<String> _attemptedCatalogQueries = {};
  final Map<String, Future<LocalMediaInfo?>> _mediaInfoCache = {};
  bool _loaded = false;
  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    entries
      ..clear()
      ..addAll(
        (prefs.getStringList('local_video_entries') ?? [])
            .map((value) {
              return LocalVideoEntry.fromJson(
                json.decode(value) as Map<String, dynamic>,
              );
            })
            .where(_looksLikeFeature),
      );
    for (final raw in prefs.getStringList('local_video_catalog_cache') ?? []) {
      try {
        final map = json.decode(raw) as Map<String, dynamic>;
        final key = map['key'] as String;
        _attemptedCatalogQueries.add(key);
        final item = map['item'];
        _catalogQueryCache[key] = item is Map<String, dynamic>
            ? MediaItem.fromJson(item)
            : null;
      } catch (_) {}
    }
    for (final entry in entries) {
      final item = _catalogQueryCache[_catalogKey(entry)];
      if (item != null) _matchedItems[entry.location] = item;
    }
    _loaded = true;
    try {
      await TorrentDownloadManager().load();
    } catch (_) {}
    mergeCompletedDownloads();
    _rebuildEntryIndex();
  }

  String _entryIndexKey(bool isSeries, String title) =>
      '${isSeries ? 'tv' : 'movie'}:${normalizeMediaTitle(title)}';

  /// Completed torrent downloads join the library automatically: their file
  /// already lives on this device and their TMDB identity is known, so they
  /// appear with full artwork without any scan or TMDB lookup.
  void mergeCompletedDownloads() {
    final downloads = TorrentDownloadManager().entries.value
        .where(
          (download) =>
              download.status == 'complete' && download.path.isNotEmpty,
        )
        .toList(growable: false);
    var changed = false;
    final livePaths = <String>{};
    for (final download in downloads) {
      final file = File(download.path);
      if (!file.existsSync()) continue;
      livePaths.add(download.path);
      final index = entries.indexWhere(
        (entry) => entry.location == download.path,
      );
      if (index < 0) {
        entries.add(
          LocalVideoEntry(
            location: download.path,
            fileName: download.fileName,
            title: download.item.title,
            isSeries: download.item.isSeries,
            sizeBytes: download.fileSize,
            metadataId: download.item.id > 0
                ? download.item.id.toString()
                : null,
            metadataSource: download.item.id > 0 ? 'tmdb' : null,
          ),
        );
        changed = true;
      }
      _matchedItems[download.path] = download.item;
    }
    // Rows pointing at download files that no longer exist are stale.
    final stale = entries
        .where(
          (entry) =>
              entry.location
                  .replaceAll('\\', '/')
                  .contains('NextHub/Downloads') &&
              !livePaths.contains(entry.location) &&
              !File(entry.location).existsSync(),
        )
        .map((entry) => entry.location)
        .toList();
    for (final location in stale) {
      entries.removeWhere((entry) => entry.location == location);
      _matchedItems.remove(location);
      _mediaInfoCache.remove(location);
      changed = true;
    }
    if (changed) {
      _rebuildEntryIndex();
      unawaited(_save());
    }
    unawaited(
      writeScanDebug(
        'downloads merged=${downloads.length} live=${livePaths.length} changed=$changed',
      ),
    );
  }

  void _rebuildEntryIndex() {
    _entryIndex.clear();
    for (final entry in entries) {
      _entryIndex
          .putIfAbsent(
            _entryIndexKey(entry.isSeries, entry.title),
            () => <LocalVideoEntry>[],
          )
          .add(entry);
    }
  }

  // Harbor's bulk Remove: drops the picked local files from the library
  // (files on disk stay untouched).
  Future<void> removeEntries(Set<String> locations) async {
    var changed = false;
    for (final location in locations) {
      final index = entries.indexWhere((entry) => entry.location == location);
      if (index < 0) continue;
      final entry = entries.removeAt(index);
      _matchedItems.remove(entry.location);
      _mediaInfoCache.remove(entry.location);
      changed = true;
    }
    if (!changed) return;
    _rebuildEntryIndex();
    await _save();
  }

  /// Public save for external callers (the folders modal removes rows).
  Future<void> persist() => _save();

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'local_video_entries',
      entries.map((entry) => json.encode(entry.toJson())).toList(),
    );
  }

  Future<int> scanDevice() async {
    scanProgress.value = 0;
    mergeCompletedDownloads();
    final result = await _channel.invokeMethod<List<dynamic>>(
      'scanDeviceVideos',
    );
    entries.removeWhere((entry) => !_looksLikeFeature(entry));
    // Re-merge after the filter: download rows live in app storage and always
    // count as features even when the file name has no release evidence.
    mergeCompletedDownloads();
    var added = 0;
    final knownLocations = entries.map((entry) => entry.location).toSet();
    final byLocation = {for (final entry in entries) entry.location: entry};
    _matchedItems.removeWhere(
      (location, _) => !knownLocations.contains(location),
    );
    _mediaInfoCache.removeWhere(
      (location, _) => !knownLocations.contains(location),
    );
    for (final row in result ?? const []) {
      final entry = LocalVideoEntry.fromDeviceJson(
        row as Map<dynamic, dynamic>,
      );
      final existing = entry.location.isEmpty
          ? null
          : byLocation[entry.location];
      if (existing != null) {
        // Backfill the MediaStore dimensions so picker badges get the
        // resolution fallback on entries scanned by older builds.
        if ((existing.width <= 0 || existing.height <= 0) &&
            entry.width > 0 &&
            entry.height > 0) {
          final merged = LocalVideoEntry.fromJson({
            ...existing.toJson(),
            'width': entry.width,
            'height': entry.height,
          });
          entries[entries.indexOf(existing)] = merged;
          byLocation[merged.location] = merged;
        }
        continue;
      }
      if (!_looksLikeFeature(entry) || entry.location.isEmpty) continue;
      if (!knownLocations.add(entry.location)) {
        continue;
      }
      entries.add(entry);
      byLocation[entry.location] = entry;
      added++;
    }
    _rebuildEntryIndex();
    await _save();
    unawaited(
      writeScanDebug(
        'rows=${result?.length ?? 0} added=$added total=${entries.length}\n'
        'files=${entries.map((entry) => entry.fileName).join(' | ')}\n',
      ),
    );
    return added;
  }

  /// Scan diagnostics land in the app's own storage so on-device behavior can
  /// be inspected from adb without relying on logcat in release builds.
  Future<void> writeScanDebug(String message) async {
    try {
      final downloadsDir = await _channel.invokeMethod<String>(
        'getAppDownloadsDirectory',
      );
      if (downloadsDir == null || downloadsDir.isEmpty) return;
      final debugFile = File(
        '${File(downloadsDir).parent.path}/scan_debug.txt',
      );
      await debugFile.parent.create(recursive: true);
      await debugFile.writeAsString(
        '${DateTime.now().toIso8601String()}  $message\n',
        mode: FileMode.append,
      );
    } catch (_) {}
  }

  bool _looksLikeFeature(LocalVideoEntry entry) {
    if (entry.isManual) {
      return entry.location.isNotEmpty && entry.title.trim().length >= 2;
    }
    if (_isNfoFilename(entry.fileName)) return false;
    final fileName = entry.fileName.trim();
    final path = entry.location.toLowerCase().replaceAll('\\', '/');
    final stem = fileName.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final sizeBytes = entry.sizeBytes;
    final durationMs = entry.durationMs;

    final personalFolder = RegExp(
      r'(?:^|/)(?:dcim|camera|pictures?|screenshots?|screen[\s_-]*recordings?|recordings?|whatsapp|snapchat|tiktok|instagram|telegram|messenger|capcut|inshot)(?:/|$)',
    ).hasMatch(path);
    final personalRecordingName = RegExp(
      r'^(?:vid|img|pxl|svid|mvimg|screenshot|screen[\s_-]*(?:recording|record)|recording|whatsapp[\s_-]*video|snapchat|tiktok|telegram|capcut|inshot)[\s_.-]*\d',
      caseSensitive: false,
    ).hasMatch(stem);
    final compactStem = stem.replaceAll(RegExp(r'[\s_.-]'), '');
    final generatedName = RegExp(
      r'^(?:\d{8,}|[a-f0-9]{24,})$',
      caseSensitive: false,
    ).hasMatch(compactStem);
    final extraContentFolder = RegExp(
      r'(?:^|/)(?:extras?|shorts?|scenes?|featurettes?|behind[ ._-]*the[ ._-]*scenes|deleted[ ._-]*scenes|interviews?|trailers?)(?:/|$)',
      caseSensitive: false,
    ).hasMatch(path);
    final extraContentName = RegExp(
      r'[-._](?:behindthescenes|deleted|featurette|interview|other|scene|short|trailer)(?:$|[-._])',
      caseSensitive: false,
    ).hasMatch(stem);
    if (personalFolder ||
        personalRecordingName ||
        generatedName ||
        extraContentFolder ||
        extraContentName) {
      return false;
    }
    // Harbor only ever scans folders the user picked, so device-sweep junk
    // has no place in the library: reject hash-named segment/HLS files and
    // code-like stems (camera/TV-tuner labels) that carry no media signal.
    final mediaSignal =
        _localMediaYear(entry) != null ||
        _episodeNamePrefix(stem) != null ||
        entry.metadataId != null ||
        RegExp(
          r'\b(2160p?|1080p?|720p?|480p?|4k|uhd)\b',
          caseSensitive: false,
        ).hasMatch(stem);
    final hexRun = RegExp(
      r'[0-9a-f]{12,}',
      caseSensitive: false,
    ).hasMatch(compactStem);
    final codeLike =
        RegExp(r'^[A-Za-z0-9 ]+$').hasMatch(stem.trim()) &&
        RegExp(r'\d{4,}').hasMatch(stem) &&
        !RegExp(r'[a-z]{3,}').hasMatch(stem);
    if (hexRun || (codeLike && !mediaSignal)) {
      return false;
    }
    // App-generated names (sketch1763402641), purely non-latin personal
    // recordings, and TV-channel captures that start with a resolution in
    // parentheses are not feature films either.
    final appGenerated = RegExp(r'^[a-z]{2,}\d{6,}$').hasMatch(stem);
    final latinWord = RegExp(r'[A-Za-z]{3,}').hasMatch(stem);
    final startsParen = stem.trim().startsWith('(');
    if (appGenerated ||
        (!latinWord && !mediaSignal) ||
        (startsParen && !latinWord)) {
      return false;
    }
    if (entry.title.trim().length < 2) {
      return false;
    }

    // Downloaded lecture/tutorial files ("6- Wax Pattern...", "01 - Intro")
    // carry a leading index and none of the media signals a film would have:
    // no year, no episode code, short runtime, and no movie folder.
    final lectureIndex = RegExp(r'^\d{1,3}[ ._-]*[-\u2013]');
    if (lectureIndex.hasMatch(stem) &&
        !entry.isSeries &&
        _episodeNamePrefix(stem) == null &&
        _localMediaYear(entry) == null &&
        durationMs < const Duration(minutes: 40).inMilliseconds) {
      return false;
    }

    // Harbor-style gate: any non-junk video above a small size floor is a
    // library candidate. Recognition (NFO / name / TMDB) happens afterwards,
    // and files that stay unidentified surface in the needs-review flow.
    return sizeBytes >= 50 * 1024 * 1024 ||
        (sizeBytes >= 15 * 1024 * 1024 &&
            durationMs >= const Duration(minutes: 15).inMilliseconds);
  }

  List<MediaItem> get discoveredItems => _matchedItems.values.toList();
  MediaItem? itemFor(LocalVideoEntry entry) => _matchedItems[entry.location];
  Future<LocalMediaInfo?> probeMediaInfo(String location) =>
      _mediaInfoCache.putIfAbsent(location, () => _probeLocalMedia(location));
  bool get needsCatalogEnrichment => entries.any(
    (entry) =>
        !_isNfoFilename(entry.fileName) &&
        (_matchedItems[entry.location] == null ||
            (entry.needsReview && !entry.confidenceChecked)) &&
        !_attemptedCatalogQueries.contains(_catalogKey(entry)),
  );

  String _catalogKey(LocalVideoEntry entry) =>
      'v8:${entry.isSeries ? 'tv' : 'movie'}:${entry.metadataSource ?? ''}:${entry.metadataId ?? ''}:${normalizeMediaTitle(entry.nfoTitle ?? entry.title)}:${entry.nfoYear ?? _localMediaYear(entry) ?? ''}';

  void _replaceEntry(
    String location, {
    required bool needsReview,
    required bool confidenceChecked,
  }) {
    final index = entries.indexWhere((entry) => entry.location == location);
    if (index < 0) return;
    final entry = entries[index];
    entries[index] = LocalVideoEntry(
      location: entry.location,
      fileName: entry.fileName,
      title: entry.title,
      isSeries: entry.isSeries,
      durationMs: entry.durationMs,
      sizeBytes: entry.sizeBytes,
      metadataId: entry.metadataId,
      metadataSource: entry.metadataSource,
      isManual: entry.isManual,
      manualSeasonNumber: entry.manualSeasonNumber,
      manualEpisodeNumber: entry.manualEpisodeNumber,
      needsReview: needsReview,
      confidenceChecked: confidenceChecked,
      nfoYear: entry.nfoYear,
      nfoTitle: entry.nfoTitle,
      nfoPlot: entry.nfoPlot,
      nfoPoster: entry.nfoPoster,
      nfoBackdrop: entry.nfoBackdrop,
    );
  }

  Future<void> _saveCatalogCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'local_video_catalog_cache',
      _attemptedCatalogQueries
          .where((key) => _catalogQueryCache[key] != null)
          .map(
            (key) => json.encode({
              'key': key,
              'item': _catalogQueryCache[key]?.toJson(),
            }),
          )
          .toList(),
    );
  }

  Future<void> enrichWithCatalog() async {
    var confidenceChanged = false;
    for (final entry in entries.toList(growable: false)) {
      final cached = _matchedItems[entry.location];
      if (cached == null || entry.confidenceChecked) continue;
      _replaceEntry(
        entry.location,
        needsReview: _localLowConfidence(entry, cached),
        confidenceChecked: true,
      );
      confidenceChanged = true;
    }
    if (confidenceChanged) await _save();
    final pending = entries
        .where(
          (entry) => !_attemptedCatalogQueries.contains(_catalogKey(entry)),
        )
        .toList();
    for (final entry in pending) {
      final cacheKey = _catalogKey(entry);
      if (_attemptedCatalogQueries.contains(cacheKey)) continue;
      MediaItem? result;
      try {
        final year = _localMediaYear(entry);
        if (entry.metadataId != null && entry.metadataSource != null) {
          try {
            final kind = entry.isSeries ? 'tv' : 'movie';
            final response = entry.metadataSource == 'tmdb'
                ? await http.get(
                    Uri.https(
                      'api.themoviedb.org',
                      '/3/$kind/${entry.metadataId}',
                      {'api_key': tmdbApiKey},
                    ),
                  )
                : await http.get(
                    Uri.https(
                      'api.themoviedb.org',
                      '/3/find/${entry.metadataId}',
                      {
                        'api_key': tmdbApiKey,
                        'external_source': entry.metadataSource == 'imdb'
                            ? 'imdb_id'
                            : 'tvdb_id',
                      },
                    ),
                  );
            if (response.statusCode == 200) {
              final data = json.decode(response.body) as Map<String, dynamic>;
              if (entry.metadataSource == 'tmdb' && data['id'] != null) {
                result = MediaItem.fromTmdbJson(
                  data,
                  forceSeries: entry.isSeries,
                );
              } else {
                final results =
                    (data[entry.isSeries ? 'tv_results' : 'movie_results']
                        as List? ??
                    const []);
                if (results.isNotEmpty) {
                  result = MediaItem.fromTmdbJson(
                    results.first as Map<String, dynamic>,
                    forceSeries: entry.isSeries,
                  );
                }
              }
            }
          } catch (_) {}
        }
        final endpoint = '/3/search/${entry.isSeries ? 'tv' : 'movie'}';
        // Stored titles may predate the current cleaner — re-clean before the
        // query so quality tags never reach TMDB.
        final queryTitle = _stripTrailingYear(
          _cleanLocalTitle(
            entry.nfoTitle?.trim().isNotEmpty == true
                ? entry.nfoTitle!.trim()
                : entry.title,
          ),
        );
        final queryYear = entry.nfoYear?.toString() ?? year;
        final fallbackStem = _stripTrailingYear(
          _cleanLocalTitle(_localVideoStem(entry.fileName)),
        );
        final queries = <Map<String, String>>[
          {
            'api_key': tmdbApiKey,
            'query': queryTitle,
            if (queryYear != null)
              entry.isSeries ? 'first_air_date_year' : 'year': queryYear,
          },
          if (queryYear != null) {'api_key': tmdbApiKey, 'query': queryTitle},
          if (fallbackStem.length >= 3 && fallbackStem != queryTitle)
            {'api_key': tmdbApiKey, 'query': fallbackStem},
        ];
        for (final parameters
            in result == null ? queries : const <Map<String, String>>[]) {
          final response = await http.get(
            Uri.https('api.themoviedb.org', endpoint, parameters),
          );
          var candidateCount = 0;
          if (response.statusCode == 200) {
            final candidates =
                (json.decode(response.body)['results'] as List? ?? const [])
                    .whereType<Map<String, dynamic>>()
                    .map(
                      (candidate) => MediaItem.fromTmdbJson(
                        candidate,
                        forceSeries: entry.isSeries,
                      ),
                    )
                    .toList(growable: false);
            candidateCount = candidates.length;
            final match = _bestLocalCatalogMatch(entry, candidates);
            if (match != null) {
              result = match;
              unawaited(
                writeScanDebug(
                  'match ${entry.fileName} -> "${match.title}" via $endpoint',
                ),
              );
              break;
            }
            unawaited(
              writeScanDebug(
                'query ${entry.fileName} endpoint=$endpoint status=${response.statusCode} candidates=$candidateCount no-match q="${parameters['query']}" y=${parameters['year'] ?? parameters['first_air_date_year'] ?? '-'} title="${entry.title}" nfo="${entry.nfoTitle ?? '-'}"',
              ),
            );
          } else {
            unawaited(
              writeScanDebug(
                'query ${entry.fileName} endpoint=$endpoint status=${response.statusCode} candidates=0',
              ),
            );
          }
        }
      } catch (_) {
        continue;
      }
      _catalogQueryCache[cacheKey] = result;
      if (result != null) {
        _attemptedCatalogQueries.add(cacheKey);
      } else {
        // A failed search (network not ready, TMDB hiccup) must retry on the
        // next enrichment pass, not stay cached as a permanent miss.
        _attemptedCatalogQueries.remove(cacheKey);
      }
      if (result != null && _localLowConfidence(entry, result)) {
        _replaceEntry(
          entry.location,
          needsReview: true,
          confidenceChecked: false,
        );
      } else if (result != null) {
        _replaceEntry(
          entry.location,
          needsReview: false,
          confidenceChecked: true,
        );
      } else if (!entry.isManual) {
        // No TMDB match at all: queue it for the review flow (Harbor marks
        // unidentified files the same way) instead of leaving a bare card.
        _replaceEntry(
          entry.location,
          needsReview: true,
          confidenceChecked: false,
        );
      }
      if (result != null) {
        for (final sameTitle in entries.where(
          (e) => _catalogKey(e) == cacheKey,
        )) {
          _matchedItems[sameTitle.location] = result;
        }
      }
    }
    await _saveCatalogCache();
    unawaited(
      writeScanDebug(
        'enrich: entries=${entries.length} matched=${_matchedItems.length} '
        'unmatched=${entries.where((entry) => _matchedItems[entry.location] == null).map((entry) => entry.fileName).join(' | ')}',
      ),
    );
  }

  Future<Map<String, dynamic>?> pickSubtitle() =>
      _channel.invokeMapMethod<String, dynamic>('pickSubtitle');

  Future<Map<String, dynamic>?> pickVideoForLibrary() =>
      _channel.invokeMapMethod<String, dynamic>('pickVideoForLibrary');

  Future<Map<String, dynamic>?> pickSubtitleFont() =>
      _channel.invokeMapMethod<String, dynamic>('pickSubtitleFont');

  Future<void> addManualVideo(
    Map<String, dynamic> selection, {
    required String title,
    required bool isSeries,
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    final location = selection['location'] as String? ?? '';
    final fileName = selection['fileName'] as String? ?? 'Video';
    final cleanTitle = title.trim();
    if (location.isEmpty || cleanTitle.length < 2) {
      throw ArgumentError('A video file and title are required.');
    }
    final metadata = _metadataIdFromName('$fileName $location');
    final oldEntry = entries.where((entry) => entry.location == location);
    for (final entry in oldEntry) {
      final oldKey = _catalogKey(entry);
      _attemptedCatalogQueries.remove(oldKey);
      _catalogQueryCache.remove(oldKey);
    }
    entries.removeWhere((entry) => entry.location == location);
    _matchedItems.remove(location);
    _mediaInfoCache.remove(location);
    entries.insert(
      0,
      LocalVideoEntry(
        location: location,
        fileName: fileName,
        title: cleanTitle,
        isSeries: isSeries,
        durationMs: selection['durationMs'] as int? ?? 0,
        sizeBytes: selection['sizeBytes'] as int? ?? 0,
        metadataId: metadata?.id,
        metadataSource: metadata?.source,
        isManual: true,
        manualSeasonNumber: isSeries ? seasonNumber : null,
        manualEpisodeNumber: isSeries ? episodeNumber : null,
      ),
    );
    _rebuildEntryIndex();
    await _save();
  }

  Future<void> fixMatch(
    LocalVideoEntry entry,
    MediaItem item, {
    int? seasonNumber,
    int? episodeNumber,
    String? imdbId,
  }) async {
    final index = entries.indexWhere(
      (value) => value.location == entry.location,
    );
    if (index < 0) return;
    final updated = LocalVideoEntry(
      location: entry.location,
      fileName: entry.fileName,
      title: item.title,
      isSeries: item.isSeries,
      durationMs: entry.durationMs,
      sizeBytes: entry.sizeBytes,
      metadataId: imdbId ?? entry.metadataId,
      metadataSource: imdbId != null ? 'imdb' : entry.metadataSource,
      isManual: true,
      manualSeasonNumber: item.isSeries
          ? (seasonNumber ?? entry.manualSeasonNumber)
          : null,
      manualEpisodeNumber: item.isSeries
          ? (episodeNumber ?? entry.manualEpisodeNumber)
          : null,
    );
    final oldKey = _catalogKey(entry);
    final newKey = _catalogKey(updated);
    _attemptedCatalogQueries
      ..remove(oldKey)
      ..remove(newKey)
      ..add(newKey);
    _catalogQueryCache
      ..remove(oldKey)
      ..remove(newKey)
      ..[newKey] = item;
    entries[index] = updated;
    _matchedItems[entry.location] = item;
    _rebuildEntryIndex();
    await _save();
    await _saveCatalogCache();
  }

  /// Harbor parity: a show-level item only means "some file of this show is
  /// on disk"; an episode-shaped item (meta carries SxxEyy) must match the
  /// exact episode file — no fuzzy title guessing, so episodes that are not
  /// on the device are never reported as local.
  LocalVideoEntry? findFor(MediaItem item) {
    final target = normalizeMediaTitle(item.title);
    final exact = _entryIndex[_entryIndexKey(item.isSeries, item.title)];
    if (exact?.isNotEmpty == true) {
      final span = item.isSeries ? _episodeSpanFromMeta(item.meta) : null;
      if (span != null) {
        for (final entry in exact!) {
          if (matchesEmbyEpisode(entry, span.$1, span.$2)) return entry;
        }
        return null;
      }
      return exact!.first;
    }
    if (target.length < 5) return null;
    if (item.isSeries) return null;
    for (final group in _entryIndex.entries) {
      if (group.key.startsWith('movie:') &&
          group.key.substring(group.key.indexOf(':') + 1).startsWith(target) &&
          group.value.isNotEmpty) {
        return group.value.first;
      }
    }
    return null;
  }

  /// Parses SxxEyy out of an episode-shaped meta line.
  (int, int)? _episodeSpanFromMeta(String meta) {
    final match = RegExp(
      r'S(\d{1,2})[ ._-]*E(\d{1,3})',
      caseSensitive: false,
    ).firstMatch(meta);
    if (match == null) return null;
    final season = int.tryParse(match.group(1)!);
    final episode = int.tryParse(match.group(2)!);
    if (season == null || episode == null) return null;
    return (season, episode);
  }

  void rememberCatalogItem(MediaItem item) {
    final entry = findFor(item);
    if (entry == null || _matchedItems[entry.location]?.id == item.id) return;
    _matchedItems[entry.location] = item;
    final key = _catalogKey(entry);
    _catalogQueryCache[key] = item;
    _attemptedCatalogQueries.add(key);
    unawaited(_saveCatalogCache());
  }

  LocalVideoEntry? findEpisode(
    String seriesTitle,
    int seasonNumber,
    int episodeNumber, {
    String? airDate,
  }) {
    final target = normalizeMediaTitle(seriesTitle);
    for (final entry in entries) {
      if (!entry.isSeries || normalizeMediaTitle(entry.title) != target)
        continue;
      if (matchesEmbyEpisode(
        entry,
        seasonNumber,
        episodeNumber,
        airDate: airDate,
      )) {
        return entry;
      }
    }
    return null;
  }

  Future<void> remove(LocalVideoEntry entry) async {
    entries.removeWhere((value) => value.location == entry.location);
    _rebuildEntryIndex();
    await _save();
  }
}

String normalizeMediaTitle(String value) => value
    .toLowerCase()
    .replaceAll(RegExp(r'[\s._-]+'), '')
    .replaceAll(RegExp(r'[^\w\u0600-\u06FF]'), '');

class LocalMediaBadge extends StatelessWidget {
  const LocalMediaBadge({super.key, required this.item, this.entry});
  final MediaItem item;
  final LocalVideoEntry? entry;

  @override
  Widget build(BuildContext context) {
    final manager = LocalLibraryManager();
    manager.rememberCatalogItem(item);
    final available = entry != null || manager.findFor(item) != null;
    if (!available) return const SizedBox.shrink();
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        color: const Color(0xE6101018),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.greenAccent.withValues(alpha: .75)),
      ),
      child: const HarborIcon(
        HarborIcons.download_done_rounded,
        color: Colors.greenAccent,
        size: 12,
      ),
    );
  }
}

Future<void> openLocalPlayer(
  BuildContext context,
  MediaItem item, {
  String? subtitleTrackId,
  String? externalSubtitlePath,
  String? externalSubtitleName,
}) async {
  final local = LocalLibraryManager().findFor(item);
  if (local == null) {
    showAppToast(
      context,
      'ما لقيت ملف مطابق في المكتبة المحلية.',
      actionLabel: 'افتح المكتبة',
      onAction: () =>
          Navigator.of(context)
              .push(createSmoothRoute(const LocalLibraryPage())),
    );
    return;
  }
  await Navigator.of(context).push(
    createInstantPlayerRoute(
      PlayerPage(
        item: item,
        mediaUrl: local.location,
        subtitleType: item.isSeries ? 'series' : 'movie',
        subtitleVideoId: local.metadataSource == 'imdb'
            ? local.metadataId
            : null,
        subtitleFileName: local.fileName,
        subtitleFileSize: local.sizeBytes,
        watchKey: watchProgressKey(item),
        watchSourceType: 'local',
        watchFileName: local.fileName,
        initialSubtitleTrackId: subtitleTrackId,
        externalSubtitlePath: externalSubtitlePath,
        externalSubtitleName: externalSubtitleName,
      ),
    ),
  );
}

class GlowOrb extends StatelessWidget {
  final Color color;
  final double size;
  const GlowOrb({super.key, required this.color, required this.size});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withValues(alpha: .14), color.withValues(alpha: 0)],
          stops: const [0, 1],
        ),
      ),
    ),
  );
}

// === إدارة My Box ===
/// Harbor's favorites slot: a local favorites store like My Box.
class FavoritesManager {
  static final FavoritesManager _instance = FavoritesManager._internal();
  factory FavoritesManager() => _instance;
  FavoritesManager._internal();

  final List<MediaItem> savedItems = [];
  final ValueNotifier<int> revision = ValueNotifier(0);
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final preferences = await SharedPreferences.getInstance();
    final entries = preferences.getStringList('favorite_items') ?? [];
    savedItems
      ..clear()
      ..addAll(
        entries.map(
          (entry) =>
              MediaItem.fromJson(json.decode(entry) as Map<String, dynamic>),
        ),
      );
    _loaded = true;
    revision.value++;
  }

  Future<void> _persist() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      'favorite_items',
      savedItems.map((item) => json.encode(item.toJson())).toList(),
    );
  }

  bool isInFavorites(int id) {
    return savedItems.any((item) => item.id == id);
  }

  void toggleFavorites(MediaItem item) {
    if (isInFavorites(item.id)) {
      savedItems.removeWhere((e) => e.id == item.id);
    } else {
      savedItems.insert(0, item);
    }
    revision.value++;
    unawaited(_persist());
  }
}

class MyBoxManager {
  static final MyBoxManager _instance = MyBoxManager._internal();
  factory MyBoxManager() => _instance;
  MyBoxManager._internal();

  final List<MediaItem> savedItems = [];

  /// Harbor's local `addedAt`: when each item was saved, driving the
  /// library's date groups (Today / This week / This month / years).
  final Map<int, int> addedAt = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final preferences = await SharedPreferences.getInstance();
    final entries = preferences.getStringList('my_box_items') ?? [];
    savedItems
      ..clear()
      ..addAll(
        entries.map(
          (entry) =>
              MediaItem.fromJson(json.decode(entry) as Map<String, dynamic>),
        ),
      );
    final dates = preferences.getString('harbor.mybox.addedAt');
    if (dates != null) {
      addedAt
        ..clear()
        ..addAll(
          (json.decode(dates) as Map<String, dynamic>).map(
            (key, value) => MapEntry(int.parse(key), (value as num).toInt()),
          ),
        );
    }
    _loaded = true;
  }

  Future<void> _persist() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      'my_box_items',
      savedItems.map((item) => json.encode(item.toJson())).toList(),
    );
    await preferences.setString(
      'harbor.mybox.addedAt',
      json.encode(addedAt.map((key, value) => MapEntry('$key', value))),
    );
  }

  bool isInBox(int id) {
    return savedItems.any((item) => item.id == id);
  }

  void toggleBox(MediaItem item) {
    if (isInBox(item.id)) {
      savedItems.removeWhere((e) => e.id == item.id);
      addedAt.remove(item.id);
    } else {
      savedItems.insert(0, item);
      addedAt[item.id] = DateTime.now().millisecondsSinceEpoch;
    }
    unawaited(_persist());
    // Harbor watchlist-sync: My Box is the watchlist, so the write lands on
    // Trakt too — removal goes through watchlist/remove.
    if (item.id > 0) {
      final adding = isInBox(item.id);
      if (adding) {
        unawaited(
          TraktService.instance.watchlistAdd(
            tmdbId: item.id,
            isSeries: item.isSeries,
          ),
        );
      } else {
        unawaited(
          TraktService.instance.watchlistRemove(
            tmdbId: item.id,
            isSeries: item.isSeries,
          ),
        );
      }
      unawaited(StremioBridges.setBookmark(item, on: adding));
    }
  }
}

// === صفحة My Box ===
class MyBoxPage extends StatefulWidget {
  const MyBoxPage({super.key});

  @override
  State<MyBoxPage> createState() => _MyBoxPageState();
}

class _MyBoxPageState extends State<MyBoxPage> {
  @override
  Widget build(BuildContext context) {
    final items = MyBoxManager().savedItems;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'My Box',
          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
        ),
        backgroundColor: backgroundColor,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
      ),
      body: items.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      shape: BoxShape.circle,
                    ),
                    child: HarborIcon(
                      HarborIcons.bookmark_border_rounded,
                      size: 60,
                      color: violetColor,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Your Box is empty',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Movies and series you save will appear here.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            )
          : GridView.builder(
              padding: tabletTvOrOptimizedContentPadding(
                context,
                EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  isTvLayoutActive(context) ? 200 : 140,
                ),
                wideBottom: 16,
              ),
              itemCount: items.length,
              gridDelegate: responsivePosterGridDelegate(
                context,
                phoneCrossAxisCount: 4,
                crossAxisSpacing: 8,
                mainAxisSpacing: 14,
                childAspectRatio: 0.52,
              ),
              itemBuilder: (context, index) {
                final item = items[index];
                return _buildSavedItemCard(item);
              },
            ),
    );
  }

  Widget _buildSavedItemCard(MediaItem item) {
    final scale = tabletTvOrOptimizedMediaScale(context);
    return BouncyButton(
      onTap: () async {
        if (item.isSeries) {
          await Navigator.push(
            context,
            createSmoothRoute(SeriesDetailsPage(series: item)),
          );
        } else {
          await Navigator.push(
            context,
            createSmoothRoute(MovieDetailsPage(movie: item)),
          );
        }
        setState(() {});
      },
      onLongPress: () => unawaited(showMediaContextMenu(context, item)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: item.poster.isNotEmpty
                  ? CachedNetworkImage(
                      imageUrl: item.poster,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(color: raisedColor),
                      errorWidget: (_, __, ___) =>
                          Container(color: raisedColor),
                    )
                  : Container(color: raisedColor),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10 * scale, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(
            item.meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 7.5 * scale, color: Colors.white54),
          ),
        ],
      ),
    );
  }
}
