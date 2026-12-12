/// 1:1 Dart port of Harbor's stream trust pipeline:
///  - `src/lib/streams/trust.ts` (the filter, title matching, cinema windows)
///  - `src/lib/streams/parser/parser-stream.ts` + `parser-metadata.ts` +
///    `parser-source.ts` + `parser-resolution.ts` + `parser-filename.ts`
///    (the release-name parse the filter reads)
///  - `src/lib/episode-span.ts` (same-season episode notation)
///  - `src/lib/streams/pipeline.ts` `rescueCorroboratedLeaks` +
///    `finalizeWithRescue` (the early-leak rescue pass)
///  - `src/lib/streams/identity.ts` `streamKey` (per-addon dedupe key)
///
/// Every regex, size floor, threshold, check order, and rejection reason
/// string matches Harbor exactly. `parseStreamFacts` receives the same raw
/// fields Harbor's `parseStream` reads off a Stremio Stream; `_checkOne`
/// consumes them in Harbor's order.
library;

import 'dart:math' as math;

import '../models/torrent_title_parser.dart';

// ---------------------------------------------------------------------------
// Types (Harbor src/lib/streams/types.ts, the fields trust reads)
// ---------------------------------------------------------------------------

const String res4k = '4K';
const String res1080p = '1080p';
const String res720p = '720p';
const String res480p = '480p';
const String resSD = 'SD';

class TrustOptions {
  const TrustOptions({
    this.kind,
    this.expectedTitle,
    this.expectedYear,
    this.expectedSeason,
    this.expectedEpisode,
    this.releaseDate,
    this.allowSeasonPacks = false,
    this.allowCam = false,
    this.allowSizeOutliers = false,
    this.strict = true,
    this.disabled = false,
    this.preferredLanguages,
    this.preferredAudioLangs,
    this.requirePreferredLanguage = false,
    this.isAnime = false,
    this.expectedTitles,
  });

  final String? kind; // "movie" | "series"
  final String? expectedTitle;
  final int? expectedYear;
  final int? expectedSeason;
  final int? expectedEpisode;
  final String? releaseDate;
  final bool allowSeasonPacks;
  final bool allowCam;
  final bool allowSizeOutliers;
  final bool strict;
  final bool disabled;
  final List<String>? preferredLanguages;
  final List<String>? preferredAudioLangs;
  final bool requirePreferredLanguage;
  final bool isAnime;
  final List<String>? expectedTitles;
}

// ---------------------------------------------------------------------------
// Episode span (episode-span.ts)
// ---------------------------------------------------------------------------

class EpisodeSpan {
  const EpisodeSpan({required this.season, required this.episode, required this.episodeEnd});

  final int season;
  final int episode;
  final int episodeEnd;
}

// Deliberately accepts only explicit, same-season TV notation. Bare numbers and
// cross-season ranges are not reliable enough to use for source selection.
final RegExp _spanSxxExxExx = RegExp(
    r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})[ ._-]*e(\d{1,4})(?!\d)',
    caseSensitive: false);
final RegExp _spanSxxExxEx = RegExp(
    r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})\s*-\s*e(\d{1,4})(?!\d)',
    caseSensitive: false);
final RegExp _spanSxxExxN = RegExp(
    r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})\s*-\s*(\d{1,4})(?!\d)',
    caseSensitive: false);
final RegExp _spanNxEx = RegExp(
    r'(?:^|[^a-z0-9])(\d{1,3})x(\d{1,4})\s*-\s*(\d{1,4})(?!\d)',
    caseSensitive: false);

final RegExp _singleSxxEyy = RegExp(r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})(?!\d)',
    caseSensitive: false);
final RegExp _singleNx = RegExp(r'(?:^|[^a-z0-9])(\d{1,3})x(\d{1,4})(?!\d)', caseSensitive: false);
final RegExp _singleSeasonEp = RegExp(
    r'(?:^|[^a-z0-9])season[ ._-]*(\d{1,3})[ ._-]*(?:episode|ep)[ ._-]*(\d{1,4})(?!\d)',
    caseSensitive: false);
final RegExp _crossSeasonRange = RegExp(
    r'(?:^|[^a-z0-9])s\d{1,3}[ ._-]*e\d{1,4}\s*-\s*s\d{1,3}[ ._-]*e\d{1,4}(?!\d)',
    caseSensitive: false);

EpisodeSpan? parseEpisodeSpan(String text) {
  if (_crossSeasonRange.hasMatch(text)) return null;
  for (final pattern in [_spanSxxExxExx, _spanSxxExxEx, _spanSxxExxN, _spanNxEx]) {
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final season = int.parse(match.group(1)!);
    final episode = int.parse(match.group(2)!);
    final episodeEnd = int.parse(match.group(3)!);
    if (season > 0 && episode > 0 && episodeEnd == episode + 1) {
      return EpisodeSpan(season: season, episode: episode, episodeEnd: episodeEnd);
    }
    return null;
  }
  for (final pattern in [_singleSxxEyy, _singleNx, _singleSeasonEp]) {
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final season = int.parse(match.group(1)!);
    final episode = int.parse(match.group(2)!);
    if (season > 0 && episode > 0) {
      return EpisodeSpan(season: season, episode: episode, episodeEnd: episode);
    }
  }
  return null;
}

bool episodeSpanContains(
  EpisodeSpan? span,
  int season,
  int episode,
) {
  return span != null &&
      span.season == season &&
      episode >= span.episode &&
      episode <= span.episodeEnd;
}

// ---------------------------------------------------------------------------
// Filename line extraction (parser-filename.ts)
// ---------------------------------------------------------------------------

final RegExp _torrentioNoiseRx = RegExp(
  r'^[\s👤👥💾📦⚡🌐📺🎬🔊📅⚙️🔗📂🧑‍💻🇬🇧🇺🇸🌍🕵️‍♂️🔑]+|[\s👤👥💾📦⚡🌐📺🎬🔊📅⚙️🔗📂🧑‍💻🇬🇧🇺🇸🌍🕵️‍♂️🔑]+$',
  unicode: true,
);

int _filenameScore(String line) {
  if (line.length < 8) return -100;
  if (RegExp(r'^(?:torrentio|comet|mediafusion|aiostreams|knightcrawler|jackettio|torbox)\b',
          caseSensitive: false)
      .hasMatch(line)) {
    return -100;
  }
  if (RegExp(r'^(?:4k|1080p|720p|480p|sd|hd|hdr|dv|uhd)$', caseSensitive: false)
      .hasMatch(line)) {
    return -100;
  }
  if (RegExp(r'^[👤👥💾📦⚡🌐📺🎬🔊📅⚙️🔗📂🧑‍💻🇬🇧🇺🇸🌍🕵️‍♂️🔑]', unicode: true).hasMatch(line)) {
    return -100;
  }
  if (RegExp(r'^(?:size|seeders?|peers?|languages?)\s*[:=]', caseSensitive: false)
      .hasMatch(line)) {
    return -50;
  }
  if (RegExp(r'^\[(?:RD|TB|AD|PM|DL)\+\]\s+\S+\s+library', caseSensitive: false)
      .hasMatch(line)) {
    return -50;
  }

  final hasYear = RegExp(r'\b(?:19|20)\d{2}\b').hasMatch(line);
  final hasResolution = RegExp(r'\b\d{3,4}p\b', caseSensitive: false).hasMatch(line) ||
      RegExp(r'\b(?:4k|uhd|2160p)\b', caseSensitive: false).hasMatch(line);
  final hasEpisode = RegExp(r'\bS\d{1,2}E\d{1,3}\b', caseSensitive: false).hasMatch(line);
  final hasSource = RegExp(
          r'\b(?:Blu[\.\-]?Ray|WEB[\.\-]?DL|WEBRip|HDRip|BDRip|HDTV|REMUX|Remux|HDCAM|TELESYNC|TELECINE|CAM|HDTS|DVDRip)\b',
          caseSensitive: false)
      .hasMatch(line);
  final hasCodec = RegExp(r'\b(?:x264|x265|HEVC|AVC|h264|h265|AV1|MPEG2|MPEG-2)\b',
          caseSensitive: false)
      .hasMatch(line);
  final hasContainer = RegExp(r'\.(?:mkv|mp4|m4v|avi|ts)\b', caseSensitive: false).hasMatch(line);
  final hasDots = '.'.allMatches(line).length >= 3;
  final technicalMarkers = [
    hasYear,
    hasResolution,
    hasEpisode,
    hasSource,
    hasCodec,
    hasContainer,
    hasDots,
  ].where((v) => v).length;

  if (technicalMarkers == 0) return -20;

  var s = 0;
  if (line.length >= 20) s += 2;
  if (hasDots) s += 3;
  if (hasYear) s += 2;
  if (hasResolution) s += 2;
  if (hasEpisode) s += 3;
  if (hasSource) s += 3;
  if (hasCodec) s += 1;
  if (hasContainer) s += 2;
  return s;
}

String extractFilenameLine({
  String? title,
  String? filename,
  String? fileName,
  String? description,
  String? name,
}) {
  final lines = <String>[];
  for (final raw in [title, filename ?? fileName, description, name]) {
    if (raw == null || raw.isEmpty) continue;
    for (final line in raw.split(RegExp(r'\r?\n'))) {
      final trimmed = line.replaceAll(_torrentioNoiseRx, '').trim();
      if (trimmed.isNotEmpty) lines.add(trimmed);
    }
  }
  var best = '';
  var bestScore = -1 << 63;
  for (final line in lines) {
    final s = _filenameScore(line);
    if (s > bestScore) {
      bestScore = s;
      best = line;
    }
  }
  return best;
}

// ---------------------------------------------------------------------------
// Source detection (parser-source.ts)
// ---------------------------------------------------------------------------

final List<(RegExp, String)> _sourceRx = [
  (RegExp(r'\bHC[\s._\-]?(?:HDRip|HD[\s._\-]?Rip|CAM(?:Rip)?)\b', caseSensitive: false), 'CAM'),
  (
    RegExp(r'\b(?:HD|Clean|New|HQ|TS)[\s._\-]?CAM(?:Rip)?\b|\bCAM(?:Rip)?\b', caseSensitive: false),
    'CAM'
  ),
  (RegExp(r'\bHD[\s._\-]?TS\b|\bHDTS\b', caseSensitive: false), 'HDTS'),
  (
    RegExp(
      r'\bTELESYNC\b|\bTS[\s._\-]?Rip\b|\bPDVDRip\b|\bTS\b(?=[\s._\-]\d{3,4}[pi]\b)|(?<=\b(?:19|20)\d{2}[\s._\-])TS\b',
      caseSensitive: false,
    ),
    'TS'
  ),
  (
    RegExp(
      r'\bTELECINE\b|\bHD[\s._\-]?TC\b|\bTC\b(?=[\s._\-]\d{3,4}[pi]\b)|(?<=\b(?:19|20)\d{2}[\s._\-])TC\b',
      caseSensitive: false,
    ),
    'TC'
  ),
  (
    RegExp(
      r'\bSCREENER\b|\bDVDSCR\b|\bDVDScreener\b|\bBDSCR\b|\bWEB[\s._\-]?SCR\b|\bSCR\b',
      caseSensitive: false,
    ),
    'SCR'
  ),
  (RegExp(r'\bRemux\b', caseSensitive: false), 'REMUX'),
  (RegExp(r'\bBluRay\b|\bBDRip\b|\bBRRip\b', caseSensitive: false), 'BluRay'),
  (RegExp(r'\bWEB[\.\-]?DL\b', caseSensitive: false), 'WEB-DL'),
  (RegExp(r'\bWEBRip\b|\bWEB-Rip\b', caseSensitive: false), 'WEBRip'),
  (RegExp(r'\bHDRip\b', caseSensitive: false), 'HDRip'),
  (RegExp(r'\bDVDRip\b', caseSensitive: false), 'DVDRip'),
  (RegExp(r'\bHDTV\b', caseSensitive: false), 'HDTV'),
  (RegExp(r'\bWEB\b', caseSensitive: false), 'WEB-DL'),
];

String detectSource(String text) {
  for (final (rx, label) in _sourceRx) {
    if (rx.hasMatch(text)) return label;
  }
  return 'Other';
}

// ---------------------------------------------------------------------------
// Resolution mapping (parser-resolution.ts)
// ---------------------------------------------------------------------------

String mapResolution(String? r) {
  if (r == null || r.isEmpty) return resSD;
  final lower = r.toLowerCase();
  if (lower.contains('2160') || lower == '4k' || lower == 'uhd') return res4k;
  if (lower.contains('1080')) return res1080p;
  if (lower.contains('720')) return res720p;
  if (lower.contains('480')) return res480p;
  return resSD;
}

// ---------------------------------------------------------------------------
// Metadata parsing (parser-metadata.ts)
// ---------------------------------------------------------------------------

final RegExp _sizeRx = RegExp(r'(\d+(?:\.\d+)?)\s*(GB|MB|TB|GiB|MiB|TiB)\b', caseSensitive: false);
final RegExp _seedersRx = RegExp(r'(?:👥|👤|S:|seeds?:?|\bS\s*=\s*)\s*(\d+)', caseSensitive: false);
final RegExp _batchRx = RegExp(r'\b(?:batch|season[\s\._]?pack)\b', caseSensitive: false);
final RegExp _episodeRangeRx = RegExp(r'\b(\d{1,4})\s*[-~]\s*(\d{1,4})\b');

int? parseSize(String text, int? hint) {
  if (hint != null && hint > 0) return hint;
  final match = _sizeRx.firstMatch(text);
  if (match == null) return null;
  final n = double.parse(match.group(1)!);
  final unit = match.group(2)!.toLowerCase();
  if (unit.startsWith('t')) return (n * 1024 * 1024 * 1024 * 1024).round();
  if (unit.startsWith('g')) return (n * 1024 * 1024 * 1024).round();
  if (unit.startsWith('m')) return (n * 1024 * 1024).round();
  return null;
}

int? parseSeeders(String text) {
  final match = _seedersRx.firstMatch(text);
  return match == null ? null : int.tryParse(match.group(1)!);
}

bool _hasBatchMarker(String text) {
  if (_batchRx.hasMatch(text)) return true;
  final match = _episodeRangeRx.firstMatch(text);
  if (match == null) return false;
  final lo = int.tryParse(match.group(1)!);
  final hi = int.tryParse(match.group(2)!);
  return lo != null && hi != null && hi - lo >= 2 && hi <= 999;
}

bool parseSeasonPack(String text, TorrentTitle ptt, String releaseName) {
  if (ptt.episode != null) return false;
  if (ptt.season != null) {
    return RegExp(r'\b(complete|season[\s\.]?pack|s\d{1,2}\b(?!e))\b', caseSensitive: false)
        .hasMatch(text);
  }
  return _hasBatchMarker(releaseName.isNotEmpty ? releaseName : text);
}

/// Harbor parser-metadata.ts `computeScamScore`.
int computeScamScore(String source, String resolution, int? size) {
  var s = 0;
  const mib = 1024 * 1024;
  const gib = 1024 * 1024 * 1024;
  if (resolution == res4k && size != null && size < 5 * gib) s += 3;
  if (resolution == res1080p && size != null && size < 700 * mib) s += 3;
  if (resolution == res720p && size != null && size < 250 * mib) s += 3;
  if (resolution == resSD && size != null && size < 250 * mib) s += 3;
  if (resolution == resSD && source == 'Other') s += 2;
  return s;
}

// ---------------------------------------------------------------------------
// Parsed stream (parser-stream.ts, the fields trust reads)
// ---------------------------------------------------------------------------

final RegExp _remuxRx = RegExp(r'\bRemux\b', caseSensitive: false);
final RegExp _hardcodedRx = RegExp(r'\b(HC|HARDCODED|HARDSUB)\b', caseSensitive: false);
final RegExp _arabicScriptRx = RegExp(
    r"[\p{Script=Arabic}][\p{Script=Arabic}\p{M}\s\u200c\u200d'\-]*",
    unicode: true);
final RegExp _directFileUrlRx = RegExp(r'\.(mkv|mp4|m4v|avi|webm|mov|ts)(?:\?|$)', caseSensitive: false);

class ParsedStream {
  ParsedStream({
    required this.ref,
    required this.hasPlayableUrl,
    required this.isTorrent,
    required this.urlIsDirectFile,
    required this.hasVideoSize,
    required this.hasFilenameHint,
    required this.filenameRaw,
    required this.title,
    required this.name,
    required this.description,
    required this.parsedTitle,
    required this.resolution,
    required this.source,
    required this.size,
    required this.seeders,
    required this.releaseGroup,
    required this.releaseGroupNormalized,
    required this.remux,
    required this.year,
    required this.season,
    required this.episode,
    required this.episodeEnd,
    required this.seasonPack,
    required this.hardcoded,
    required this.scamScore,
    required this.fileIdx,
  });

  /// Back-reference to the caller's stream object (offer row, etc).
  final Object ref;
  // Raw Stream fields Harbor's checkOne consults directly.
  final bool hasPlayableUrl; // url || infoHash || ytId || externalUrl || nzbUrl
  final bool isTorrent; // infoHash present
  final bool urlIsDirectFile; // url matches .mkv|.mp4|...(?:\?|$)
  final bool hasVideoSize; // behaviorHints.videoSize present
  final bool hasFilenameHint; // behaviorHints.filename/fileName present
  final String filenameRaw; // behaviorHints.filename ?? fileName ?? ''
  final String title;
  final String name;
  final String description;
  // Parsed facts.
  final String parsedTitle;
  final String resolution;
  final String source;
  final int? size;
  final int? seeders;
  final String? releaseGroup;
  final String? releaseGroupNormalized;
  final bool remux;
  final int? year;
  final int? season;
  final int? episode;
  final int? episodeEnd;
  final bool seasonPack;
  final bool hardcoded;
  final int scamScore;
  final int? fileIdx;

  String get titleNameDesc => '$title $name $description';

  String get filenameLower => filenameRaw.toLowerCase();

  /// `${filename} ${title} ${name}` lowercased — trust.ts's main haystack.
  String get haystack => '$filenameRaw $title $name'.toLowerCase();

  /// `${filename} ${title}` lowercased — the sequel-token haystack.
  String get filenameTitleLower => '$filenameRaw $title'.toLowerCase();

  /// `${filename} ${title} ${name}` — the short-format haystack.
  String get shortFormatHaystack => '$filenameRaw $title $name';
}

/// Harbor parser-stream.ts `parseStream`, carrying the raw fields checkOne
/// consults alongside the parsed facts. `title`/`description`/`name`/
/// `filename` mirror the Stremio Stream shape; `videoSize` is
/// behaviorHints.videoSize; `hasPlayableUrl` mirrors Harbor's
/// `!!s.url || !!s.infoHash || !!s.ytId || !!s.externalUrl || !!s.nzbUrl`.
ParsedStream parseStreamFacts({
  required Object ref,
  required bool hasPlayableUrl,
  String? title,
  String? filename,
  String? fileName,
  String? description,
  String? name,
  int? videoSize,
  String? url,
  bool isTorrent = false,
  int? fileIdx,
}) {
  final filenameRaw = (filename ?? fileName) ?? '';
  final filenameLine = extractFilenameLine(
    title: title,
    filename: filename,
    fileName: fileName,
    description: description,
    name: name,
  );
  final text = [filenameLine, title, description, name].whereType<String>().join(' ');
  final ptt = parseTorrentTitle(filenameLine.isNotEmpty ? filenameLine : text);
  // Torrent-title parsers can return "[" for bracket-prefixed Arabic releases,
  // preventing the trust filter from ever comparing the actual show title.
  final nativeScriptTitle = _arabicScriptRx.firstMatch(filenameLine)?.group(0)?.trim();

  final resolution = mapResolution(ptt.resolution);
  final source = detectSource(text);
  final size = parseSize(text, videoSize);
  final seeders = parseSeeders(text);
  final releaseGroup = ptt.group;
  final releaseGroupNormalized = (releaseGroup != null && releaseGroup.isNotEmpty)
      ? releaseGroup.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')
      : null;
  final remux = _remuxRx.hasMatch(text);
  final year = ptt.year;
  final span = parseEpisodeSpan(filenameLine.isNotEmpty ? filenameLine : text);
  final season = span?.season ?? ptt.season;
  final episode = span?.episode ?? ptt.episode;
  final episodeEnd = span?.episodeEnd ?? episode;
  final seasonPack = parseSeasonPack(text, ptt, filenameLine);
  final hardcoded = _hardcodedRx.hasMatch(text) || ptt.hardcoded();
  final scamScore = computeScamScore(source, resolution, size);

  final parsedTitle = nativeScriptTitle != null &&
          (ptt.title.isEmpty || ptt.title.trim().length < 3)
      ? nativeScriptTitle
      : (ptt.title.isNotEmpty
          ? ptt.title
          : filenameLine.substring(0, math.min(100, filenameLine.length)));

  return ParsedStream(
    ref: ref,
    hasPlayableUrl: hasPlayableUrl,
    isTorrent: isTorrent,
    urlIsDirectFile: url != null && _directFileUrlRx.hasMatch(url),
    hasVideoSize: videoSize != null,
    hasFilenameHint: filenameRaw.isNotEmpty,
    filenameRaw: filenameRaw,
    title: title ?? '',
    name: name ?? '',
    description: description ?? '',
    parsedTitle: parsedTitle,
    resolution: resolution,
    source: source,
    size: size,
    seeders: seeders,
    releaseGroup: releaseGroup,
    releaseGroupNormalized: releaseGroupNormalized,
    remux: remux,
    year: year,
    season: season,
    episode: episode,
    episodeEnd: episodeEnd,
    seasonPack: seasonPack,
    hardcoded: hardcoded,
    scamScore: scamScore,
    fileIdx: fileIdx != null && fileIdx >= 0 ? fileIdx : null,
  );
}

// ---------------------------------------------------------------------------
// Trust filter (trust.ts)
// ---------------------------------------------------------------------------

const List<String> _filenameBlacklist = [
  '.exe',
  '.zip',
  '.rar',
  '.lnk',
  '.scr',
  '.bat',
  '.iso',
  '.img',
];

final RegExp _trailerRx = RegExp(
  r'(?<![A-Za-z0-9])(?:trailer|teaser|tlr|trl|tra(?:iler)?|sneak[\s.\-_]?peek|preview|behind[\s.\-_]?the[\s.\-_]?scenes|featurette|making[\s.\-_]?of|deleted[\s.\-_]?scene|bloopers?|gag[\s.\-_]?reel|extras?|promo)(?![A-Za-z0-9])',
  caseSensitive: false,
);

final RegExp _placeholderBannerRx = RegExp(
  r'(?:🚫|⚠️?|❗|ℹ️?)\s*(?:no\s+streams?\s+(?:found|available)|streams?\s+filtered|streams?\s+blocked|filtered)',
  caseSensitive: false,
  unicode: true,
);

final RegExp _statusLineRx = RegExp(
  r'\b(?:expires?\s+in|days?\s+left|premium\s+(?:active|expir(?:ed|ing))|api\s+limit|quota\s+used)\b',
  caseSensitive: false,
);

const int _tinyStubFloor = 5 * 1024 * 1024;

// Notorious fake/scam release groups. These uploaders only ever post fakes
// (malware stubs, mislabeled ad-trailer reuploads), so they are rejected
// regardless of the cinema window. Scene-style tags are matched against the
// PARSED release group only (never free title text) so a legit title that
// merely contains a common word like "rude" is never nuked. The multi-word
// ad-studio brands are matched as word-boundary phrases in the haystack because
// they are rarely parsed as a clean release-group token.
const Set<String> _fakeGroupTokens = {
  'LAMA', 'DJT', 'TELLY', 'RUDE', 'TELESYNC', 'TELESYNCH', 'DRAGONMONEY',
};

final RegExp _fakeStudioRx = RegExp(
    r'(?:^|[^a-z0-9])(?:dragon[\s._-]?money|telesynch)(?:$|[^a-z0-9])',
    caseSensitive: false);

const int _mib = 1024 * 1024;
const int _gib = 1024 * 1024 * 1024;

// [in-cinema window, normal, older catalog]
final Map<String, List<int>> _movieMinSize = {
  res4k: [(2.5 * _gib).round(), (1.5 * _gib).round(), 600 * _mib],
  res1080p: [(1.2 * _gib).round(), 700 * _mib, 250 * _mib],
  res720p: [600 * _mib, 400 * _mib, 120 * _mib],
  res480p: [250 * _mib, 150 * _mib, 50 * _mib],
  resSD: [200 * _mib, 100 * _mib, 25 * _mib],
};

final Map<String, List<int>> _episodeMinSize = {
  res4k: [_gib, 600 * _mib, 200 * _mib],
  res1080p: [400 * _mib, 250 * _mib, 100 * _mib],
  res720p: [200 * _mib, 120 * _mib, 40 * _mib],
  res480p: [80 * _mib, 50 * _mib, 12 * _mib],
  resSD: [50 * _mib, 30 * _mib, 8 * _mib],
};

final Map<String, List<int>> _animeEpisodeMinSize = {
  res4k: [600 * _mib, 400 * _mib, 150 * _mib],
  res1080p: [220 * _mib, 150 * _mib, 50 * _mib],
  res720p: [100 * _mib, 60 * _mib, 20 * _mib],
  res480p: [40 * _mib, 28 * _mib, 8 * _mib],
  resSD: [25 * _mib, 18 * _mib, 5 * _mib],
};

final RegExp _shortFormatRx = RegExp(
  r'\b(short|shorts|mini|mini[\s.\-_]?episode|ova|special|specials|skit|sketch|chibi|micro|webisode|vignette|interlude)\b',
  caseSensitive: false,
);

bool _isShortFormat(ParsedStream s) => _shortFormatRx.hasMatch(s.shortFormatHaystack);

int _pickFloor(
  Map<String, List<int>> table,
  String resolution,
  bool inCinemaWindow,
  bool olderCatalog,
) {
  final floors = table[resolution] ?? table[resSD]!;
  if (olderCatalog) return floors[2];
  if (inCinemaWindow) return floors[0];
  return floors[1];
}

class StreamRejection {
  const StreamRejection({required this.stream, required this.reason});

  final ParsedStream stream;
  final String reason;
}

class StreamTrustOutcome {
  const StreamTrustOutcome({required this.keep, required this.rejected});

  final List<ParsedStream> keep;
  final List<StreamRejection> rejected;
}


/// Release names are latin-script; an expected title in another script
/// (Arabic, Hebrew, CJK…) can never token-match one. Harbor never hits this
/// (Cinemeta meta.name is always the original title), so when NO candidate
/// title carries ASCII letters the title check is skipped instead of
/// rejecting every stream.
bool _hasMatchableScript(List<String> titles) => titles.any(
  (title) => RegExp(r'[A-Za-z]').hasMatch(title),
);

StreamTrustOutcome applyTrust(List<ParsedStream> streams, TrustOptions opts) {
  if (opts.disabled) {
    return StreamTrustOutcome(keep: List.of(streams), rejected: const []);
  }
  final keep = <ParsedStream>[];
  final rejected = <StreamRejection>[];
  final inCinemaWindow = isInCinemaWindow(opts.releaseDate);
  final olderCatalog = isOlderCatalog(opts.releaseDate, opts.expectedYear);
  final strict = opts.strict;
  for (final s in streams) {
    final reason = _checkOne(s, opts, strict, inCinemaWindow, olderCatalog);
    if (reason != null) {
      rejected.add(StreamRejection(stream: s, reason: reason));
    } else {
      keep.add(s);
    }
  }
  return StreamTrustOutcome(keep: keep, rejected: rejected);
}

String? _checkOne(
  ParsedStream s,
  TrustOptions opts,
  bool strict,
  bool inCinemaWindow,
  bool olderCatalog,
) {
  final titleNameDesc = s.titleNameDesc;
  if (!s.hasPlayableUrl) {
    return 'no-playable-source';
  }
  if (_placeholderBannerRx.hasMatch(titleNameDesc)) {
    return 'addon-placeholder-banner';
  }
  if (!s.isTorrent && !s.urlIsDirectFile) {
    if (_statusLineRx.hasMatch(titleNameDesc) && !s.hasVideoSize && !s.hasFilenameHint) {
      return 'addon-status-card';
    }
  }

  final filename = s.filenameLower;
  final haystack = s.haystack;
  for (final ext in _filenameBlacklist) {
    if (filename.endsWith(ext)) return 'suspicious-extension:$ext';
  }

  if (_trailerRx.hasMatch(haystack)) {
    return 'trailer-or-extra';
  }

  if ((s.releaseGroupNormalized != null && _fakeGroupTokens.contains(s.releaseGroupNormalized)) ||
      _fakeStudioRx.hasMatch(haystack)) {
    return 'known-fake-group';
  }

  if (s.size != null && s.size! < _tinyStubFloor) {
    return 'size-stub';
  }

  if (opts.kind == 'movie' && s.size != null) {
    final floor = _pickFloor(_movieMinSize, s.resolution, inCinemaWindow, olderCatalog);
    if (s.size! < floor) return 'movie-stub-too-small-for-${s.resolution}';
  }

  if (opts.kind == 'movie' &&
      s.size != null &&
      inCinemaWindow &&
      s.source != 'CAM' &&
      s.source != 'TS' &&
      s.source != 'HDTS' &&
      s.source != 'TC') {
    final sizeMB = s.size! / _mib;
    if (sizeMB < 250) return 'new-release-virus-${sizeMB.round()}mb';
    if (sizeMB < 500 && !_isShortFormat(s)) {
      return 'new-release-stub-${sizeMB.round()}mb';
    }
  }

  if (opts.kind == 'movie' && !opts.isAnime) {
    if (s.seasonPack || s.season != null || s.episode != null) {
      return 'series-result-for-movie';
    }
  }

  if (strict &&
      opts.kind == 'movie' &&
      !opts.isAnime &&
      inCinemaWindow &&
      opts.expectedYear != null &&
      s.year == null &&
      s.source == 'Other' &&
      s.resolution == resSD) {
    return 'cinema-bare-untagged';
  }

  if (strict &&
      opts.kind == 'movie' &&
      opts.expectedTitle != null &&
      s.parsedTitle.isNotEmpty &&
      _hasMatchableScript([
        opts.expectedTitle!,
        ...?opts.expectedTitles,
      ])) {
    final titles = [opts.expectedTitle!, ...?opts.expectedTitles];
    if (!titles.any((title) => titleMatches(title, s.parsedTitle, s.year, opts.expectedYear))) {
      return 'title-mismatch';
    }
  }

  if (strict &&
      opts.kind == 'movie' &&
      inCinemaWindow &&
      opts.expectedYear != null &&
      s.year != null &&
      s.year != opts.expectedYear) {
    return 'cinema-year-mismatch:${s.year}-vs-${opts.expectedYear}';
  }

  if (strict && opts.kind == 'movie' && opts.expectedTitle != null) {
    final expectedSeq = sequelMarker(opts.expectedTitle!);
    if (expectedSeq != null && expectedSeq >= 2) {
      if (!_haystackHasSequelToken(s.filenameTitleLower, expectedSeq)) {
        return 'filename-missing-sequel';
      }
    }
  }

  if (strict && opts.kind == 'movie' && inCinemaWindow) {
    if (s.source == 'BluRay' || s.remux) {
      return 'fresh-cinema-fake-bluray';
    }
    if (s.resolution == res4k &&
        (s.source == 'WEB-DL' ||
            s.source == 'WEBRip' ||
            s.source == 'BDRip' ||
            s.source == 'HDRip')) {
      return 'fresh-cinema-fake-4k-web';
    }
    if ((s.resolution == res1080p || s.resolution == res720p) &&
        (s.source == 'WEB-DL' ||
            s.source == 'WEBRip' ||
            s.source == 'BDRip' ||
            s.source == 'HDRip')) {
      return 'fresh-cinema-fake-web';
    }
    if (s.source == 'HDTV' && (s.resolution == res4k || s.resolution == res1080p)) {
      return 'fresh-cinema-fake-hdtv';
    }
  }

  if (opts.kind == 'series' && s.size != null && !_isShortFormat(s)) {
    final table = opts.isAnime ? _animeEpisodeMinSize : _episodeMinSize;
    final floor = _pickFloor(table, s.resolution, inCinemaWindow, olderCatalog);
    if (s.size! < floor) return 'episode-stub-too-small-for-${s.resolution}';
  }

  if (strict &&
      opts.kind == 'series' &&
      !opts.isAnime &&
      opts.expectedTitle != null &&
      s.parsedTitle.isNotEmpty &&
      _hasMatchableScript([
        opts.expectedTitle!,
        ...?opts.expectedTitles,
      ])) {
    final titles = [opts.expectedTitle!, ...?opts.expectedTitles];
    if (!titles.any((title) => titleMatches(title, s.parsedTitle, s.year, opts.expectedYear))) {
      return 'title-mismatch';
    }
  }

  if (strict &&
      opts.kind == 'series' &&
      opts.isAnime &&
      opts.expectedTitles != null &&
      opts.expectedTitles!.isNotEmpty &&
      s.parsedTitle.isNotEmpty) {
    final ok = opts.expectedTitles!.any((t) => titleTokensPresent(t, s.parsedTitle));
    if (!ok) return 'anime-title-mismatch';
  }

  final hasFileIdx = s.fileIdx != null;
  if (strict &&
      opts.kind == 'series' &&
      !opts.isAnime &&
      opts.expectedEpisode != null &&
      s.seasonPack &&
      !opts.allowSeasonPacks &&
      !hasFileIdx) {
    return 'season-pack-not-episode';
  }

  if (strict &&
      !opts.isAnime &&
      !hasFileIdx &&
      opts.expectedSeason != null &&
      s.season != null &&
      s.season != opts.expectedSeason &&
      !s.seasonPack) {
    return 'season-mismatch:${s.season}-vs-${opts.expectedSeason}';
  }

  if (strict &&
      !opts.isAnime &&
      !hasFileIdx &&
      !s.seasonPack &&
      opts.expectedEpisode != null &&
      s.episode != null &&
      !episodeSpanContains(
        EpisodeSpan(
          season: s.season ?? 0,
          episode: s.episode!,
          episodeEnd: s.episodeEnd ?? s.episode!,
        ),
        opts.expectedSeason ?? s.season ?? 0,
        opts.expectedEpisode!,
      )) {
    return 'episode-mismatch:${s.episode}-vs-${opts.expectedEpisode}';
  }

  if (s.scamScore >= 5 && !opts.allowCam && !olderCatalog) {
    return 'scam-score-${s.scamScore}';
  }

  return null;
}

// ---------------------------------------------------------------------------
// Title matching (trust.ts)
// ---------------------------------------------------------------------------

const Map<String, int> _romanToNum = {
  'ii': 2,
  'iii': 3,
  'iv': 4,
  'v': 5,
  'vi': 6,
  'vii': 7,
  'viii': 8,
  'ix': 9,
  'x': 10,
};

const Set<String> _titleStopwords = {
  'the',
  'a',
  'an',
  'of',
  'and',
  'in',
  'to',
  'for',
  'on',
  'at',
  'by',
  'is',
  'or',
  'as',
  'from',
  'with',
  'into',
  'movie',
  'film',
};

const Map<int, String> _numToRoman = {
  2: 'ii',
  3: 'iii',
  4: 'iv',
  5: 'v',
  6: 'vi',
  7: 'vii',
  8: 'viii',
  9: 'ix',
  10: 'x',
};

const Map<int, String> _numToWord = {
  2: 'two',
  3: 'three',
  4: 'four',
  5: 'five',
  6: 'six',
  7: 'seven',
  8: 'eight',
  9: 'nine',
  10: 'ten',
};

bool _haystackHasSequelToken(String haystack, int expectedSeq) {
  final tokens = RegExp(r'[a-z0-9]+', caseSensitive: false).allMatches(haystack);
  final digit = expectedSeq.toString();
  final roman = _numToRoman[expectedSeq];
  final word = _numToWord[expectedSeq];
  for (final match in tokens) {
    final tok = match.group(0)!.toLowerCase();
    if (tok == digit) return true;
    if (roman != null && tok == roman) return true;
    if (word != null && tok == word) return true;
  }
  return false;
}

final RegExp _numberNameTailRx =
    RegExp(r'(?:\bno\.?|\bnr\.?|\bnumber|#|n°|№)\s*(?:\d{1,2}|[ivx]+)\s*$', caseSensitive: false);

int? sequelMarker(String title) {
  final cleaned = title
      .replaceAll(RegExp(r'\(\d{4}\)'), '')
      .replaceAll(RegExp(r'\b(part|chapter|vol|volume)\b', caseSensitive: false), '');
  final trimmed = cleaned.trim();
  if (_numberNameTailRx.hasMatch(trimmed)) return null;
  final match =
      RegExp(r'(?:\s|^)(\d{1,2}|[ivx]+)\s*$', caseSensitive: false).firstMatch(trimmed);
  if (match == null) return null;
  final tok = match.group(1)!.toLowerCase();
  if (RegExp(r'^\d+$').hasMatch(tok)) {
    final n = int.parse(tok);
    if (n >= 2 && n <= 20) return n;
    return null;
  }
  return _romanToNum[tok];
}

// NFKD-equivalent accent folding for the Latin ranges release names use, so
// `tokenize` sees plain letters the way the original's normalize('NFKD') +
// combining-mark strip produces them.
const Map<String, String> _accentFoldMap = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', 'ā': 'a', 'ă': 'a',
  'ç': 'c', 'ć': 'c', 'č': 'c',
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', 'ē': 'e', 'ĕ': 'e', 'ė': 'e', 'ě': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ī': 'i', 'ĭ': 'i',
  'ñ': 'n', 'ń': 'n', 'ň': 'n',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', 'ō': 'o', 'ŏ': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', 'ŭ': 'u',
  'ý': 'y', 'ÿ': 'y',
  'š': 's', 'ś': 's', 'ş': 's',
  'ž': 'z', 'ź': 'z', 'ż': 'z',
  'ř': 'r', 'ŕ': 'r',
  'ł': 'l', 'ĺ': 'l',
  'ť': 't',
  'ğ': 'g', 'ģ': 'g',
  'đ': 'd', 'ď': 'd',
};

List<String> tokenize(String text) {
  var lower = text.toLowerCase();
  // NFKD strips diacritics into combining marks; fold the Latin-1 range and
  // drop any combining marks so matching behaves like the original.
  final folded = StringBuffer();
  for (final char in lower.runes) {
    final ch = String.fromCharCode(char);
    folded.write(_accentFoldMap[ch] ?? ch);
  }
  lower = folded.toString().replaceAll(RegExp('[\u0300-\u0327]'), '');
  final words = RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(lower);
  final out = <String>[];
  for (final match in words) {
    final word = match.group(0)!;
    if (word.length < 3) continue;
    if (_titleStopwords.contains(word)) continue;
    out.add(word);
  }
  return out;
}

int _countOverlap(List<String> words, Set<String> lookup) {
  var hits = 0;
  for (final w in words) {
    if (lookup.contains(w)) {
      hits++;
      continue;
    }
    for (final l in lookup) {
      if (w.length >= 4 && l.length >= 4 && (w.startsWith(l) || l.startsWith(w))) {
        hits++;
        break;
      }
    }
  }
  return hits;
}

bool titleMatches(String expected, String parsed, int? parsedYear, int? expectedYear) {
  final expectedSeq = sequelMarker(expected);
  final parsedSeq = sequelMarker(parsed);
  final yearTolerance = _yearToleranceFor(expectedYear);
  if (expectedSeq != null && parsedSeq != null && parsedSeq != expectedSeq) return false;
  if (expectedSeq != null && parsedSeq == null) {
    if (parsedYear == null || expectedYear == null) return false;
    if ((parsedYear - expectedYear).abs() > yearTolerance) return false;
  }
  if (expectedSeq == null && parsedSeq != null && parsedSeq >= 2) {
    if (parsedYear == null || expectedYear == null) return false;
    if ((parsedYear - expectedYear).abs() > yearTolerance) return false;
  }
  final expectedTokens = tokenize(expected);
  final parsedTokens = tokenize(parsed);
  if (expectedTokens.isEmpty || parsedTokens.isEmpty) return true;
  final expectedSet = expectedTokens.toSet();
  final parsedSet = parsedTokens.toSet();
  final overlap = _countOverlap(expectedTokens, parsedSet);
  final reverseOverlap = _countOverlap(parsedTokens, expectedSet);
  final expectedRatio = overlap / expectedTokens.length;
  final parsedRatio = reverseOverlap / parsedTokens.length;
  // Short-title guard: when the expected title is 1-2 tokens (e.g. "Obsession"),
  // a parsed file like "DBM OBSESSION - Viva Las Vegas" technically overlaps on
  // "obsession" but has 4+ extra tokens that don't belong. Reject those before
  // they leak in as movie matches.
  if (expectedTokens.length <= 2 && parsedTokens.length - overlap > 2) {
    return false;
  }
  return expectedRatio >= 0.5 || parsedRatio >= 0.5 || overlap >= 2;
}

bool titleTokensPresent(String expected, String parsed) {
  final expectedTokens = tokenize(expected);
  final parsedTokens = tokenize(parsed);
  if (expectedTokens.isEmpty || parsedTokens.isEmpty) return true;
  final expectedSet = expectedTokens.toSet();
  final parsedSet = parsedTokens.toSet();
  final overlap = _countOverlap(expectedTokens, parsedSet);
  final reverseOverlap = _countOverlap(parsedTokens, expectedSet);
  final expectedRatio = overlap / expectedTokens.length;
  final parsedRatio = reverseOverlap / parsedTokens.length;
  return expectedRatio >= 0.5 || parsedRatio >= 0.5 || overlap >= 2;
}

int _yearToleranceFor(int? expectedYear) {
  if (expectedYear == null) return 1;
  final age = DateTime.now().year - expectedYear;
  if (age >= 30) return 4;
  if (age >= 15) return 3;
  if (age >= 5) return 2;
  return 1;
}

bool isInCinemaWindow(String? releaseDate) {
  if (releaseDate == null || releaseDate.isEmpty) return false;
  final d = _parseUtcDate(releaseDate);
  if (d == null) return false;
  final days = DateTime.now().toUtc().difference(d).inMinutes / (60 * 24);
  return days > -90 && days < 60;
}

bool isOlderCatalog(String? releaseDate, int? expectedYear) {
  if (releaseDate != null && releaseDate.isNotEmpty) {
    final d = _parseUtcDate(releaseDate);
    if (d != null) {
      final days = DateTime.now().toUtc().difference(d).inMinutes / (60 * 24);
      return days > 365 * 2;
    }
  }
  if (expectedYear != null) {
    return DateTime.now().year - expectedYear > 2;
  }
  return false;
}

/// JS `new Date('YYYY-MM-DD')` is UTC midnight; mirror that.
DateTime? _parseUtcDate(String text) {
  final d = DateTime.tryParse(text.length == 10 ? '${text}T00:00:00Z' : text);
  return d?.toUtc();
}

// ---------------------------------------------------------------------------
// Early-leak rescue (pipeline.ts rescueCorroboratedLeaks)
// ---------------------------------------------------------------------------

final RegExp _rescuableReasonRx = RegExp(r'^(fresh-cinema-fake|new-release-stub)');

/// Streams the trust filter rejected in the fresh-cinema window that are
/// corroborated by peers: same resolution and near-same size, listed three
/// times or under two different groups. They re-enter the ranked list.
Set<ParsedStream> rescueCorroboratedLeaks(List<StreamRejection> rejected, TrustOptions trust) {
  final rd = trust.releaseDate == null ? null : _parseUtcDate(trust.releaseDate!);
  if (rd == null) return {};
  final days = DateTime.now().toUtc().difference(rd).inMinutes / 86400000;
  if (!(days > -90 && days < 60)) return {};
  int minSize(String res) => res == res4k ? (2.5 * _gib).round() : _gib;
  final candidates = rejected
      .where(
        (r) =>
            _rescuableReasonRx.hasMatch(r.reason) &&
            (r.stream.resolution == res1080p || r.stream.resolution == res4k) &&
            r.stream.size != null &&
            r.stream.size! >= minSize(r.stream.resolution),
      )
      .toList();
  final clusters = <String, List<ParsedStream>>{};
  for (final r in candidates) {
    final bucket = (r.stream.size! / _gib * 4).round() / 4;
    final key = '${r.stream.resolution}|$bucket';
    clusters.putIfAbsent(key, () => []).add(r.stream);
  }
  final rescued = <ParsedStream>{};
  for (final streams in clusters.values) {
    final groups = streams.map((s) => s.releaseGroupNormalized).whereType<String>().toSet();
    if (streams.length >= 3 || groups.length >= 2) {
      rescued.addAll(streams);
    }
  }
  return rescued;
}

// ---------------------------------------------------------------------------
// Per-addon dedupe key (identity.ts streamKey)
// ---------------------------------------------------------------------------

/// Harbor's streamKey: a hash identifies a torrent, not a provider's playback
/// endpoint; season-pack URLs can select different episodes without fileIdx.
/// Mirrored as a plain string the caller can scope per addon.
String streamKey({
  String? url,
  Map<String, String>? requestHeaders,
  String? infoHash,
  int? fileIdx,
  List<String>? fileMustInclude,
}) {
  if (url != null && url.isNotEmpty) {
    final headerPart = requestHeaders == null
        ? 'null'
        : requestHeaders.entries.map((e) => '${e.key}:${e.value}').join('|');
    return '["url","$url","$headerPart"]';
  }
  if (infoHash != null && infoHash.isNotEmpty) {
    final includePart = (fileMustInclude ?? const <String>[]).join('|');
    return '["hash","${infoHash.toLowerCase()}",$fileIdx,"$includePart"]';
  }
  return 'unknown';
}
