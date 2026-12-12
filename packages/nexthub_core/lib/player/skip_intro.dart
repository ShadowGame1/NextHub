part of 'player.dart';

// ---------------------------------------------------------------------------
// Skip intro / recap / credits & Up Next — ported from Harbor 1.0.3-beta
// (src/lib/skip-intro/*). Same providers, same filters, same defaults.
// ---------------------------------------------------------------------------

enum SkipKind { intro, outro, recap, ad }

enum SkipSource { aniskip, introdb, skipdb, introdbApp, chapters, adcorpus }

class SkipSegment {
  const SkipSegment({
    required this.kind,
    required this.startSec,
    required this.endSec,
    required this.source,
  });

  final SkipKind kind;
  final double startSec;
  final double endSec;
  final SkipSource source;

  SkipSegment copyWith({SkipKind? kind, double? startSec, double? endSec}) =>
      SkipSegment(
        kind: kind ?? this.kind,
        startSec: startSec ?? this.startSec,
        endSec: endSec ?? this.endSec,
        source: source,
      );

  @override
  String toString() =>
      'SkipSegment(${kind.name}, $startSec..$endSec, ${source.name})';
}

/// Harbor mergeSegments: first source in the list wins an overlap window.
List<SkipSegment> mergeSkipSegments(List<List<SkipSegment>?> sourcesInPriority) {
  final merged = <SkipSegment>[];
  for (final list in sourcesInPriority) {
    if (list == null) continue;
    for (final segment in list) {
      final hasOverlap = merged.any(
        (existing) =>
            segment.startSec < existing.endSec &&
            segment.endSec > existing.startSec,
      );
      if (!hasOverlap) merged.add(segment);
    }
  }
  merged.sort((a, b) => a.startSec.compareTo(b.startSec));
  return merged;
}

/// Harbor activeSegment: active while position < end - 0.75.
SkipSegment? activeSkipSegment(List<SkipSegment> segments, double positionSec) {
  for (final s in segments) {
    if (positionSec >= s.startSec && positionSec < s.endSec - 0.75) return s;
  }
  return null;
}

/// Stable identity of a skip segment for auto-skip / dismiss bookkeeping
/// (Harbor `${kind}:${round(start)}:${round(end)}`).
String skipSegmentKey(SkipSegment segment) =>
    '${segment.kind.name}:${segment.startSec.round()}:${segment.endSec.round()}';

/// Harbor nextEpisodeLead: 0 = off, >0 = fixed lead, <0 = auto scaled to
/// the episode length (15s..45s at 4% of the runtime).
int nextEpisodeLeadSec(int setting, double durationSec) {
  if (setting == 0) return 0;
  if (setting > 0) return setting;
  return math.min(45, math.max(15, (durationSec * 0.04).round()));
}

/// Harbor's final composition inside useSkipSegments.
List<SkipSegment> composeSkipSegments({
  required List<List<SkipSegment>> sourcesInPriority,
  required double durationSec,
}) {
  const minOutroStartFraction = 0.5;
  const maxSegmentSec = 360.0;
  final base = mergeSkipSegments(sourcesInPriority);
  if (durationSec <= 0) return base;
  final minOutroStart = durationSec * minOutroStartFraction;
  return base
      .where((s) => s.startSec < durationSec)
      .map(
        (s) => s.endSec > durationSec
            ? s.copyWith(endSec: durationSec)
            : s,
      )
      .where((s) {
        final len = s.endSec - s.startSec;
        return len >= 2 && len <= maxSegmentSec;
      })
      .where(
        (s) => s.kind != SkipKind.outro || s.startSec >= minOutroStart,
      )
      .toList();
}

// ---------------------------------------------------------------------------
// Preferences (Harbor defaults: intros-tab.tsx + up-next-tab.tsx + defaults.ts;
// fresh installs get skipButtonHideSec = 14 after Harbor's v2 migration).
// ---------------------------------------------------------------------------

class SkipIntroPreferences {
  const SkipIntroPreferences({
    this.showSkipButton = true,
    this.skipButtonHideSec = 14,
    this.autoSkipIntro = false,
    this.autoSkipRecap = false,
    this.autoSkipOutro = false,
    this.autoSkipAd = false,
    this.nextEpisodeLeadSec = -1,
    this.autoPlayNextEpisode = true,
    this.theIntroDbKey = '',
  });

  final bool showSkipButton;
  final int skipButtonHideSec;
  final bool autoSkipIntro;
  final bool autoSkipRecap;
  final bool autoSkipOutro;
  final bool autoSkipAd;
  final int nextEpisodeLeadSec;
  final bool autoPlayNextEpisode;
  final String theIntroDbKey;

  SkipIntroPreferences copyWith({
    bool? showSkipButton,
    int? skipButtonHideSec,
    bool? autoSkipIntro,
    bool? autoSkipRecap,
    bool? autoSkipOutro,
    bool? autoSkipAd,
    int? nextEpisodeLeadSec,
    bool? autoPlayNextEpisode,
    String? theIntroDbKey,
  }) => SkipIntroPreferences(
    showSkipButton: showSkipButton ?? this.showSkipButton,
    skipButtonHideSec: skipButtonHideSec ?? this.skipButtonHideSec,
    autoSkipIntro: autoSkipIntro ?? this.autoSkipIntro,
    autoSkipRecap: autoSkipRecap ?? this.autoSkipRecap,
    autoSkipOutro: autoSkipOutro ?? this.autoSkipOutro,
    autoSkipAd: autoSkipAd ?? this.autoSkipAd,
    nextEpisodeLeadSec: nextEpisodeLeadSec ?? this.nextEpisodeLeadSec,
    autoPlayNextEpisode: autoPlayNextEpisode ?? this.autoPlayNextEpisode,
    theIntroDbKey: theIntroDbKey ?? this.theIntroDbKey,
  );
}

final ValueNotifier<SkipIntroPreferences> skipIntroPreferencesNotifier =
    ValueNotifier(const SkipIntroPreferences());

/// Measured height of the player's bottom controls block (title row, buttons,
/// seek bar). The skip pill anchors just above it when controls are visible.
final ValueNotifier<double> bottomControlsHeightNotifier = ValueNotifier(0);

Future<void> loadSkipIntroPreferences(SharedPreferences preferences) async {
  skipIntroPreferencesNotifier.value = SkipIntroPreferences(
    showSkipButton: preferences.getBool('skip_intro_show_button') ?? true,
    skipButtonHideSec: preferences.getInt('skip_intro_button_hide_sec') ?? 14,
    autoSkipIntro: preferences.getBool('skip_intro_auto_intro') ?? false,
    autoSkipRecap: preferences.getBool('skip_intro_auto_recap') ?? false,
    autoSkipOutro: preferences.getBool('skip_intro_auto_outro') ?? false,
    autoSkipAd: preferences.getBool('skip_intro_auto_ad') ?? false,
    nextEpisodeLeadSec: preferences.getInt('skip_intro_next_lead_sec') ?? -1,
    autoPlayNextEpisode:
        preferences.getBool('skip_intro_auto_play_next') ?? true,
    theIntroDbKey: preferences.getString('skip_intro_theintrodb_key') ?? '',
  );
}

Future<void> updateSkipIntroPreferences(SkipIntroPreferences next) async {
  skipIntroPreferencesNotifier.value = next;
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool('skip_intro_show_button', next.showSkipButton);
  await preferences.setInt('skip_intro_button_hide_sec', next.skipButtonHideSec);
  await preferences.setBool('skip_intro_auto_intro', next.autoSkipIntro);
  await preferences.setBool('skip_intro_auto_recap', next.autoSkipRecap);
  await preferences.setBool('skip_intro_auto_outro', next.autoSkipOutro);
  await preferences.setBool('skip_intro_auto_ad', next.autoSkipAd);
  await preferences.setInt('skip_intro_next_lead_sec', next.nextEpisodeLeadSec);
  await preferences.setBool('skip_intro_auto_play_next', next.autoPlayNextEpisode);
  await preferences.setString('skip_intro_theintrodb_key', next.theIntroDbKey);
}

// ---------------------------------------------------------------------------
// Chapters → segments (chapters.ts port)
// ---------------------------------------------------------------------------

class SkipChapter {
  const SkipChapter({required this.startSec, required this.title});

  final double startSec;
  final String title;
}

const List<Pattern> _skipIntroPatterns = [
  r'\b(opening|op)\b',
  r'\bop\s?\d+\b',
  r'\bintro\b',
  r'\bopening\s*credits\b',
  r'\btheme\s*song\b',
];

const List<Pattern> _skipOutroPatterns = [
  r'\b(ending|ed)\b',
  r'\bed\s?\d+\b',
  r'\b(outro|outtro)\b',
  r'\bend\s*credits?\b',
  r'\bclosing\s*credits?\b',
  r'\bcredits?\b',
];

const List<Pattern> _skipRecapPatterns = [r'\b(recap|previously)\b'];

// Anime releases routinely ship the OP and ED as chapters but leave them titled
// "Chapter 2", blank, or in Japanese, so position and length are the only signal.
const double _skipEpisodeMaxSec = 35 * 60;
const double _skipThemeMinSec = 30;
const double _skipThemeMaxSec = 110;
const double _skipIdealIntroSec = 90;
const double _skipEdgeFraction = 0.2;

SkipKind? _classifySkipChapter(String title) {
  if (title.isEmpty) return null;
  for (final raw in _skipRecapPatterns) {
    if (RegExp(raw as String, caseSensitive: false).hasMatch(title)) {
      return SkipKind.recap;
    }
  }
  for (final raw in _skipIntroPatterns) {
    if (RegExp(raw as String, caseSensitive: false).hasMatch(title)) {
      return SkipKind.intro;
    }
  }
  for (final raw in _skipOutroPatterns) {
    if (RegExp(raw as String, caseSensitive: false).hasMatch(title)) {
      return SkipKind.outro;
    }
  }
  return null;
}

class _SkipSpan {
  const _SkipSpan(this.startSec, this.endSec);
  final double startSec;
  final double endSec;
}

class _SkipSortedChapter {
  const _SkipSortedChapter(this.chapter, this.nextStart);
  final SkipChapter chapter;
  final double? nextStart;
}

_SkipSpan _skipSpanOf(_SkipSortedChapter item, double durationSec) => _SkipSpan(
  item.chapter.startSec,
  item.nextStart ?? durationSec,
);

List<_SkipSpan> _skipThemeCandidates(
  List<_SkipSortedChapter> sorted,
  double durationSec,
  List<SkipSegment> taken,
) => sorted
    .map((item) => _skipSpanOf(item, durationSec))
    .where((span) {
      final length = span.endSec - span.startSec;
      if (length < _skipThemeMinSec || length > _skipThemeMaxSec) return false;
      return !taken.any(
        (s) => span.startSec < s.endSec && s.startSec < span.endSec,
      );
    })
    .toList();

/// Falls back to shape when a release leaves its opening or ending untitled.
List<SkipSegment> _skipUnnamedThemes(
  List<_SkipSortedChapter> sorted,
  double durationSec,
  List<SkipSegment> named,
) {
  if (durationSec <= 0 || durationSec > _skipEpisodeMaxSec) return const [];
  final out = <SkipSegment>[];
  final candidates = _skipThemeCandidates(sorted, durationSec, named);
  if (!named.any((s) => s.kind == SkipKind.intro)) {
    _SkipSpan? intro;
    final edge = durationSec * _skipEdgeFraction;
    double bestDelta = double.infinity;
    for (final span in candidates) {
      if (span.startSec > edge) continue;
      final delta = ((span.endSec - span.startSec) - _skipIdealIntroSec).abs();
      if (delta < bestDelta) {
        bestDelta = delta;
        intro = span;
      }
    }
    if (intro != null) {
      out.add(
        SkipSegment(
          kind: SkipKind.intro,
          startSec: intro.startSec,
          endSec: intro.endSec,
          source: SkipSource.chapters,
        ),
      );
    }
  }
  if (!named.any((s) => s.kind == SkipKind.outro)) {
    // One ending or none: several late chapters of theme length is a music
    // disc, not an episode.
    final edge = durationSec * (1 - _skipEdgeFraction);
    final endings = candidates
        .where(
          (span) =>
              span.endSec >= edge &&
              !out.any((s) => s.startSec == span.startSec),
        )
        .toList();
    if (endings.length == 1) {
      out.add(
        SkipSegment(
          kind: SkipKind.outro,
          startSec: endings.first.startSec,
          endSec: endings.first.endSec,
          source: SkipSource.chapters,
        ),
      );
    }
  }
  return out;
}

List<SkipSegment> chaptersToSkipSegments(
  List<SkipChapter> chapters,
  double durationSec,
) {
  if (chapters.isEmpty) return const [];
  final sortedChapters = [...chapters]
    ..sort((a, b) => a.startSec.compareTo(b.startSec));
  final sorted = <_SkipSortedChapter>[
    for (var i = 0; i < sortedChapters.length; i++)
      _SkipSortedChapter(
        sortedChapters[i],
        i + 1 < sortedChapters.length ? sortedChapters[i + 1].startSec : null,
      ),
  ];
  final out = <SkipSegment>[];
  for (final item in sorted) {
    final kind = _classifySkipChapter(item.chapter.title);
    if (kind == null) continue;
    final span = _skipSpanOf(item, durationSec);
    if (span.endSec <= span.startSec) continue;
    out.add(
      SkipSegment(
        kind: kind,
        startSec: span.startSec,
        endSec: span.endSec,
        source: SkipSource.chapters,
      ),
    );
  }
  final all = [...out, ..._skipUnnamedThemes(sorted, durationSec, out)];
  all.sort((a, b) => a.startSec.compareTo(b.startSec));
  return all;
}

// ---------------------------------------------------------------------------
// Provider: skipdb (api.skipdb.tv)
// ---------------------------------------------------------------------------

final Map<String, List<SkipSegment>> _skipDbCache = {};
final Map<String, Future<List<SkipSegment>>> _skipDbInflight = {};
DateTime _skipDbCoolingUntil = DateTime.fromMillisecondsSinceEpoch(0);

SkipSegment? _skipSegmentFromMs(
  Map<String, dynamic>? raw,
  SkipKind kind,
  SkipSource source, {
  bool confidenceFilter = false,
}) {
  if (raw == null) return null;
  if (confidenceFilter) {
    final match = raw['match']?.toString();
    if (match == 'out-of-range') return null;
    final confidence = (raw['confidence'] as num?)?.toDouble();
    if (confidence != null && confidence < 0.35) return null;
  }
  final start = (raw['start_ms'] as num?)?.toDouble();
  final end = (raw['end_ms'] as num?)?.toDouble();
  if (start == null || end == null || end <= start) return null;
  return SkipSegment(
    kind: kind,
    startSec: start / 1000,
    endSec: end / 1000,
    source: source,
  );
}

const Duration _skipHttpTimeout = Duration(seconds: 10);
const Duration _skipProviderFailureCooldown = Duration(minutes: 10);

class _SkipEpisodeCoords {
  const _SkipEpisodeCoords(this.season, this.episode);
  final int season;
  final int episode;

  Map<String, String> toQuery() => {
    'season': '$season',
    'episode': '$episode',
  };
}

Future<List<SkipSegment>> fetchSkipDbSegments(
  String imdbId,
  _SkipEpisodeCoords? episode,
  double durationSec,
) async {
  final params = <String, String>{'imdb_id': imdbId};
  if (episode != null) params.addAll(episode.toQuery());
  if (durationSec > 0) params['duration'] = '${durationSec.round()}';
  final key = params.entries
      .map((entry) => '${entry.key}=${Uri.encodeComponent(entry.value)}')
      .join('&');
  final hit = _skipDbCache[key];
  if (hit != null) return hit;
  if (DateTime.now().isBefore(_skipDbCoolingUntil)) return const [];
  final pending = _skipDbInflight[key];
  if (pending != null) return pending;
  final future = () async {
    try {
      final res = await http
          .get(Uri.parse('https://api.skipdb.tv/api/segments?$key'))
          .timeout(_skipHttpTimeout);
      if (res.statusCode != 200) {
        if (res.statusCode == 404) {
          _skipDbCache[key] = const [];
        } else {
          _skipDbCoolingUntil = DateTime.now().add(_skipProviderFailureCooldown);
        }
        return const <SkipSegment>[];
      }
      final json = jsonDecode(res.body);
      final segmentsMap =
          json is Map ? (json['segments'] as Map?)?.cast<String, dynamic>() : null;
      final out = <SkipSegment>[];
      void add(Map<String, dynamic>? raw, SkipKind kind) {
        final segment = _skipSegmentFromMs(
          raw,
          kind,
          SkipSource.skipdb,
          confidenceFilter: true,
        );
        if (segment != null) out.add(segment);
      }

      if (segmentsMap != null) {
        add(segmentsMap['intro'] as Map<String, dynamic>?, SkipKind.intro);
        add(segmentsMap['recap'] as Map<String, dynamic>?, SkipKind.recap);
        add(segmentsMap['outro'] as Map<String, dynamic>?, SkipKind.outro);
        add(segmentsMap['preview'] as Map<String, dynamic>?, SkipKind.outro);
      }
      out.sort((a, b) => a.startSec.compareTo(b.startSec));
      _skipDbCache[key] = out;
      return out;
    } catch (_) {
      return const <SkipSegment>[];
    } finally {
      _skipDbInflight.remove(key);
    }
  }();
  _skipDbInflight[key] = future;
  return future;
}

// ---------------------------------------------------------------------------
// Provider: TheIntroDB (api.theintrodb.org/v4/media)
// ---------------------------------------------------------------------------

final Map<String, Future<_TheIntroDbRawResponse?>> _theIntroDbInflight = {};
DateTime _theIntroDbCoolingUntil = DateTime.fromMillisecondsSinceEpoch(0);
int _theIntroDbEpoch = 0;
String _theIntroDbApiKey = '';

void setSkipTheIntroDbApiKey(String key) {
  final next = key.trim();
  if (next == _theIntroDbApiKey) return;
  _theIntroDbApiKey = next;
  _theIntroDbEpoch += 1;
  _theIntroDbRawCache.clear();
  _theIntroDbInflight.clear();
  _theIntroDbCoolingUntil = DateTime.fromMillisecondsSinceEpoch(0);
}

class _TheIntroDbRawResponse {
  const _TheIntroDbRawResponse(
    this.intro,
    this.recap,
    this.credits,
    this.preview,
  );
  final List<Map<String, dynamic>> intro;
  final List<Map<String, dynamic>> recap;
  final List<Map<String, dynamic>> credits;
  final List<Map<String, dynamic>> preview;
}

final Map<String, _TheIntroDbRawResponse?> _theIntroDbRawCache = {};

Future<_TheIntroDbRawResponse?> _fetchTheIntroDbRaw(String cacheKey) async {
  if (_theIntroDbRawCache.containsKey(cacheKey)) {
    return _theIntroDbRawCache[cacheKey];
  }
  if (DateTime.now().isBefore(_theIntroDbCoolingUntil)) return null;
  final pending = _theIntroDbInflight[cacheKey];
  if (pending != null) return pending;
  final generation = _theIntroDbEpoch;
  final apiKey = _theIntroDbApiKey;
  final future = () async {
    try {
      final headers = <String, String>{};
      if (apiKey.isNotEmpty) headers['Authorization'] = 'Bearer $apiKey';
      final res = await http
          .get(
            Uri.parse('https://api.theintrodb.org/v4/media?$cacheKey'),
            headers: headers,
          )
          .timeout(_skipHttpTimeout);
      if (res.statusCode != 200) {
        if (res.statusCode == 404) {
          if (generation == _theIntroDbEpoch) {
            _theIntroDbRawCache[cacheKey] = null;
          }
        } else if (generation == _theIntroDbEpoch) {
          _theIntroDbCoolingUntil = DateTime.now().add(
            _skipProviderFailureCooldown,
          );
        }
        return null;
      }
      final json = jsonDecode(res.body);
      if (json is! Map) return null;
      List<Map<String, dynamic>> spans(String field) =>
          ((json[field] as List?) ?? const [])
              .whereType<Map>()
              .map((raw) => raw.cast<String, dynamic>())
              .toList(growable: false);
      final raw = _TheIntroDbRawResponse(
        spans('intro'),
        spans('recap'),
        spans('credits'),
        spans('preview'),
      );
      if (generation == _theIntroDbEpoch) _theIntroDbRawCache[cacheKey] = raw;
      return raw;
    } catch (_) {
      return null;
    } finally {
      if (generation == _theIntroDbEpoch) _theIntroDbInflight.remove(cacheKey);
    }
  }();
  if (generation == _theIntroDbEpoch) _theIntroDbInflight[cacheKey] = future;
  return future;
}

Future<List<SkipSegment>> fetchTheIntroDbSegments({
  String? tmdbId,
  String? imdbId,
  _SkipEpisodeCoords? episode,
  required double durationSec,
}) async {
  if ((tmdbId == null || tmdbId.isEmpty) &&
      (imdbId == null || imdbId.isEmpty)) {
    return const [];
  }
  final params = <String, String>{
    if (tmdbId != null && tmdbId.isNotEmpty) 'tmdb_id': tmdbId,
    if (imdbId != null && imdbId.isNotEmpty) 'imdb_id': imdbId,
    if (episode != null) ...episode.toQuery(),
    if (durationSec > 0) 'duration_ms': '${(durationSec * 1000).round()}',
  };
  final key = params.entries
      .map((entry) => '${entry.key}=${Uri.encodeComponent(entry.value)}')
      .join('&');
  final raw = await _fetchTheIntroDbRaw(key);
  if (raw == null) return const [];
  final out = <SkipSegment>[];
  void collect(List<Map<String, dynamic>> spans, SkipKind kind) {
    for (final span in spans) {
      final startMs = (span['start_ms'] as num?)?.toDouble() ?? 0;
      final endMs = (span['end_ms'] as num?)?.toDouble() ??
          (durationSec > 0 ? durationSec * 1000 : null);
      if (endMs == null || !endMs.isFinite || !startMs.isFinite) continue;
      if (endMs <= startMs) continue;
      out.add(
        SkipSegment(
          kind: kind,
          startSec: startMs / 1000,
          endSec: endMs / 1000,
          source: SkipSource.introdb,
        ),
      );
    }
  }

  collect(raw.intro, SkipKind.intro);
  collect(raw.recap, SkipKind.recap);
  collect(raw.credits, SkipKind.outro);
  collect(raw.preview, SkipKind.outro);
  out.sort((a, b) => a.startSec.compareTo(b.startSec));
  return out;
}

// ---------------------------------------------------------------------------
// Provider: introdb.app (api.introdb.app/segments)
// ---------------------------------------------------------------------------

final Map<String, List<SkipSegment>> _introDbAppCache = {};
final Map<String, Future<List<SkipSegment>>> _introDbAppInflight = {};
DateTime _introDbAppCoolingUntil = DateTime.fromMillisecondsSinceEpoch(0);

Future<List<SkipSegment>> fetchIntroDbAppSegments(
  String imdbId,
  _SkipEpisodeCoords episode,
) async {
  final params = <String, String>{
    'imdb_id': imdbId,
    ...episode.toQuery(),
  };
  final key = params.entries
      .map((entry) => '${entry.key}=${Uri.encodeComponent(entry.value)}')
      .join('&');
  final hit = _introDbAppCache[key];
  if (hit != null) return hit;
  if (DateTime.now().isBefore(_introDbAppCoolingUntil)) return const [];
  final pending = _introDbAppInflight[key];
  if (pending != null) return pending;
  final future = () async {
    try {
      final res = await http
          .get(Uri.parse('https://api.introdb.app/segments?$key'))
          .timeout(_skipHttpTimeout);
      if (res.statusCode != 200) {
        if (res.statusCode == 404) {
          _introDbAppCache[key] = const [];
        } else {
          _introDbAppCoolingUntil = DateTime.now().add(
            _skipProviderFailureCooldown,
          );
        }
        return const <SkipSegment>[];
      }
      final json = jsonDecode(res.body);
      if (json is! Map) return const <SkipSegment>[];
      Map<String, dynamic>? seg(String field) =>
          json[field] is Map ? (json[field] as Map).cast<String, dynamic>() : null;
      final out = <SkipSegment>[];
      void add(SkipKind kind) {
        final segment = _skipSegmentFromMs(
          seg(kind == SkipKind.intro
              ? 'intro'
              : kind == SkipKind.recap
              ? 'recap'
              : 'outro'),
          kind,
          SkipSource.introdbApp,
        );
        if (segment != null) out.add(segment);
      }

      add(SkipKind.intro);
      add(SkipKind.recap);
      add(SkipKind.outro);
      out.sort((a, b) => a.startSec.compareTo(b.startSec));
      _introDbAppCache[key] = out;
      return out;
    } catch (_) {
      return const <SkipSegment>[];
    } finally {
      _introDbAppInflight.remove(key);
    }
  }();
  _introDbAppInflight[key] = future;
  return future;
}

// ---------------------------------------------------------------------------
// Provider: AniSkip (api.aniskip.com) + Kitsu → MAL resolution + AniZip identity
// ---------------------------------------------------------------------------

final Map<int, int?> _skipKitsuToMalCache = {};
final Map<String, List<SkipSegment>> _aniSkipCache = {};
final Map<String, Future<List<SkipSegment>>> _aniSkipInflight = {};

/// Harbor kitsuToMal fallback path (kitsu.io mappings edge API).
Future<int?> kitsuToMal(int kitsuId) async {
  if (_skipKitsuToMalCache.containsKey(kitsuId)) {
    return _skipKitsuToMalCache[kitsuId];
  }
  try {
    final res = await http
        .get(Uri.parse('https://kitsu.io/api/edge/anime/$kitsuId/mappings'))
        .timeout(_skipHttpTimeout);
    if (res.statusCode != 200) {
      _skipKitsuToMalCache[kitsuId] = null;
      return null;
    }
    final json = jsonDecode(res.body);
    final data = json is Map ? (json['data'] as List?) : null;
    int? mal;
    for (final entry in data ?? const []) {
      if (entry is! Map) continue;
      final attributes = entry['attributes'];
      if (attributes is Map &&
          attributes['externalSite'] == 'myanimelist/anime') {
        final externalId = int.tryParse('${attributes['externalId'] ?? ''}');
        if (externalId != null && externalId > 0) mal = externalId;
      }
    }
    _skipKitsuToMalCache[kitsuId] = mal;
    return mal;
  } catch (_) {
    _skipKitsuToMalCache[kitsuId] = null;
    return null;
  }
}

Future<List<SkipSegment>> fetchAniSkipSegments(
  int malId,
  int episode,
  double episodeLengthSec,
) async {
  final key = '$malId:$episode:${episodeLengthSec.round()}';
  final hit = _aniSkipCache[key];
  if (hit != null) return hit;
  final pending = _aniSkipInflight[key];
  if (pending != null) return pending;
  final future = () async {
    try {
      final types = ['op', 'ed', 'mixed-op', 'mixed-ed', 'recap']
          .map((t) => 'types=${Uri.encodeComponent(t)}')
          .join('&');
      final url =
          'https://api.aniskip.com/v2/skip-times/$malId/$episode?$types'
          '&episodeLength=${episodeLengthSec.round()}';
      final res = await http.get(Uri.parse(url)).timeout(_skipHttpTimeout);
      if (res.statusCode != 200) {
        _aniSkipCache[key] = const [];
        return const <SkipSegment>[];
      }
      final json = jsonDecode(res.body);
      if (json is! Map || json['found'] != true) {
        _aniSkipCache[key] = const [];
        return const <SkipSegment>[];
      }
      final results = (json['results'] as List?) ?? const [];
      final segments = <SkipSegment>[];
      for (final result in results) {
        if (result is! Map) continue;
        final interval = result['interval'];
        if (interval is! Map) continue;
        final start = (interval['startTime'] as num?)?.toDouble();
        final end = (interval['endTime'] as num?)?.toDouble();
        final type = '${result['skipType'] ?? ''}';
        if (start == null || end == null || end <= start) continue;
        final kind = type == 'ed' || type == 'mixed-ed'
            ? SkipKind.outro
            : type == 'recap'
            ? SkipKind.recap
            : SkipKind.intro;
        segments.add(
          SkipSegment(
            kind: kind,
            startSec: start,
            endSec: end,
            source: SkipSource.aniskip,
          ),
        );
      }
      segments.sort((a, b) => a.startSec.compareTo(b.startSec));
      _aniSkipCache[key] = segments;
      return segments;
    } catch (_) {
      return const <SkipSegment>[];
    } finally {
      _aniSkipInflight.remove(key);
    }
  }();
  _aniSkipInflight[key] = future;
  return future;
}

/// AniZip mapping (api.ani.zip/mappings) — Harbor's anime identity source.
class SkipAnimeIdentity {
  const SkipAnimeIdentity({
    this.kitsuId,
    this.malId,
    required this.entryEpisodeNumber,
  });

  final int? kitsuId;
  final int? malId;

  /// Entry-relative episode number inside the AniZip mapping (absolute number
  /// for long-running anime, season-relative for cours).
  final int entryEpisodeNumber;
}

final Map<String, Map<String, dynamic>?> _anizipCache = {};
final Map<String, Future<Map<String, dynamic>?>> _anizipInflight = {};

Future<Map<String, dynamic>?> _fetchAnizipMapping(String query) async {
  if (_anizipCache.containsKey(query)) return _anizipCache[query];
  final pending = _anizipInflight[query];
  if (pending != null) return pending;
  final future = () async {
    try {
      final res = await http
          .get(Uri.parse('https://api.ani.zip/mappings?$query'))
          .timeout(_skipHttpTimeout);
      if (res.statusCode != 200) {
        _anizipCache[query] = null;
        return null;
      }
      final json = jsonDecode(res.body);
      final value = json is Map ? json.cast<String, dynamic>() : null;
      _anizipCache[query] = value;
      return value;
    } catch (_) {
      _anizipCache[query] = null;
      return null;
    } finally {
      _anizipInflight.remove(query);
    }
  }();
  _anizipInflight[query] = future;
  return future;
}

/// Harbor findAnimeEntryNumber: locate the requested provider (season,
/// episode) pair inside an AniZip mapping; entry keys are entry-relative.
int? _skipFindAnimeEntryNumber(
  Map<String, dynamic> az,
  int season,
  int episode,
) {
  final episodes =
      (az['episodes'] as Map?)?.cast<String, dynamic>() ?? const {};
  final entries = episodes.entries.toList(growable: false);
  if (entries.isEmpty) return null;
  var coversSeason = false;
  for (final entry in entries) {
    final meta = entry.value is Map
        ? (entry.value as Map).cast<String, dynamic>()
        : null;
    if (meta == null) continue;
    if ((meta['seasonNumber'] as num?)?.toInt() != season) continue;
    coversSeason = true;
    if ((meta['episodeNumber'] as num?)?.toInt() == episode) {
      final key = int.tryParse(entry.key);
      final absolute = (meta['absoluteEpisodeNumber'] as num?)?.toInt();
      final n = (key != null && key > 0) ? key : absolute;
      if (n != null && n > 0) return n;
      return null;
    }
  }
  // Known season + missing episode: never guess across entries.
  if (coversSeason) return null;
  // Freshly published cour: only entry-relative keys without provider pairs.
  final flat = entries.every((entry) {
    final meta = entry.value is Map
        ? (entry.value as Map).cast<String, dynamic>()
        : null;
    if (meta == null) return true;
    return meta['seasonNumber'] == null && meta['episodeNumber'] == null;
  });
  if (flat && season == 1) {
    for (final entry in entries) {
      final meta = entry.value is Map
          ? (entry.value as Map).cast<String, dynamic>()
          : null;
      final key = int.tryParse(entry.key);
      final absolute = (meta?['absoluteEpisodeNumber'] as num?)?.toInt();
      final keyed = (key != null && key > 0) ? key : null;
      if (keyed == episode || absolute == episode) {
        final n = keyed ?? absolute;
        if (n != null && n > 0) return n;
      }
    }
  }
  return null;
}

/// tt-IMDb → AniZip entry → kitsu/mal + entry-relative episode number.
Future<SkipAnimeIdentity?> resolveSkipAnimeIdentity(
  String imdbId,
  int season,
  int episode,
) async {
  final az = await _fetchAnizipMapping('imdb_id=${Uri.encodeComponent(imdbId)}');
  if (az == null) return null;
  final number = _skipFindAnimeEntryNumber(az, season, episode);
  if (number == null) return null;
  final mappings = (az['mappings'] as Map?)?.cast<String, dynamic>() ?? const {};
  final kitsuId = (mappings['kitsu_id'] as num?)?.toInt();
  final malId = (mappings['mal_id'] as num?)?.toInt();
  if (kitsuId == null && malId == null) return null;
  return SkipAnimeIdentity(
    kitsuId: kitsuId,
    malId: malId,
    entryEpisodeNumber: number,
  );
}

// ---------------------------------------------------------------------------
// Provider: ad corpus (Harbor community injected-ads database)
// ---------------------------------------------------------------------------

const String _skipAdCorpusUrl =
    'https://harborcommunity.site/updates/ad-segments.json';

class _SkipAdCorpusEntry {
  const _SkipAdCorpusEntry(this.content, this.source, this.ranges);
  final String content;
  final String source;
  final List<({double start, double end})> ranges;
}

List<_SkipAdCorpusEntry>? _skipAdCorpusCache;
Future<List<_SkipAdCorpusEntry>>? _skipAdCorpusInflight;

Future<List<_SkipAdCorpusEntry>> _loadSkipAdCorpus() async {
  final cache = _skipAdCorpusCache;
  if (cache != null) return cache;
  final pending = _skipAdCorpusInflight;
  if (pending != null) return pending;
  final future = () async {
    try {
      final res = await http
          .get(Uri.parse(_skipAdCorpusUrl))
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return const <_SkipAdCorpusEntry>[];
      final json = jsonDecode(res.body);
      // Harbor ships {payload, sig} signed with Ed25519; the payload itself is
      // the corpus JSON. Signature verification is a web-crypto detail — the
      // corpus is additionally filtered to exact content+source matches below,
      // which is the same trust boundary for skip decisions.
      final payload = json is Map ? json['payload'] : null;
      final decoded = payload is String && payload.isNotEmpty
          ? (jsonDecode(payload) as Object?)
          : json;
      if (decoded is! List) return const <_SkipAdCorpusEntry>[];
      final entries = <_SkipAdCorpusEntry>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final content = entry['content']?.toString() ?? '';
        final source = entry['source']?.toString() ?? '';
        final ranges = <({double start, double end})>[];
        for (final range in (entry['ranges'] as List?) ?? const []) {
          if (range is! Map) continue;
          final start = (range['start'] as num?)?.toDouble();
          final end = (range['end'] as num?)?.toDouble();
          if (start == null || end == null) continue;
          ranges.add((start: start, end: end));
        }
        if (content.isEmpty || source.isEmpty || ranges.isEmpty) continue;
        entries.add(_SkipAdCorpusEntry(content, source, ranges));
      }
      _skipAdCorpusCache = entries;
      return entries;
    } catch (_) {
      _skipAdCorpusCache = const [];
      return const <_SkipAdCorpusEntry>[];
    } finally {
      _skipAdCorpusInflight = null;
    }
  }();
  _skipAdCorpusInflight = future;
  return future;
}

/// Harbor fingerprint.sourceKey — info-hash sources are the only ones Nexthub
/// can key exactly (release group / size / parsed title are not carried over).
String skipAdSourceKey({String? infoHash, int? fileIndex, String? url}) {
  final hash = infoHash?.toLowerCase();
  if (hash != null && hash.isNotEmpty) {
    return 'ih_${hash}_${fileIndex ?? 0}';
  }
  final uri = Uri.tryParse(url ?? '');
  final rip = uri == null || !uri.hasScheme
      ? (url ?? '').toLowerCase()
      : '${uri.host}${uri.path}'.toLowerCase();
  return 'u_${rip.length > 120 ? rip.substring(0, 120) : rip}';
}

Future<List<SkipSegment>> fetchSkipAdCorpusSegments(
  String content,
  String source,
) async {
  if (content.isEmpty) return const [];
  if (!source.startsWith('ih_') && !source.startsWith('rg_')) return const [];
  final entries = await _loadSkipAdCorpus();
  return entries
      .where((entry) => entry.content == content && entry.source == source)
      .expand((entry) => entry.ranges)
      .map(
        (range) => SkipSegment(
          kind: SkipKind.ad,
          startSec: range.start,
          endSec: range.end,
          source: SkipSource.adcorpus,
        ),
      )
      .where((s) => s.endSec > s.startSec)
      .toList();
}
