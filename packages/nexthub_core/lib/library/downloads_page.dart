part of 'library.dart';

String watchProgressKey(MediaItem item, {String? videoId}) {
  final episodeKey = videoId?.trim();
  if (episodeKey != null && episodeKey.isNotEmpty) return episodeKey;
  return '${item.isSeries ? 'tv' : 'movie'}:${item.id}:${item.title.trim().toLowerCase()}';
}

String _normalizedWatchTitle(String title) => title
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\u0600-\u06ff]+'), ' ')
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ');

String? _watchProgressImdbId(String? raw) {
  final match = RegExp(r'\btt\d{5,}').firstMatch(raw ?? '');
  return match?.group(0);
}

bool _isEpisodePlayback(MediaItem item, int? season, int? episode) =>
    season != null ||
    episode != null ||
    item.meta.toUpperCase().contains('EPISODE');

String? _watchProgressShowTitle(MediaItem item) {
  if (!item.isSeries && !item.meta.toUpperCase().contains('EPISODE')) {
    return null;
  }
  final fromMeta = RegExp(
    r'EPISODE\s*[•:-]\s*(.*?)\s+S\d{1,2}E\d{1,3}',
    caseSensitive: false,
  ).firstMatch(item.meta)?.group(1)?.trim();
  final fromTitle = RegExp(
    r'\b(.+?)\s+S\d{1,2}E\d{1,3}\b',
    caseSensitive: false,
  ).firstMatch(item.title)?.group(1)?.trim();
  return [
    fromMeta,
    fromTitle,
  ].whereType<String>().where((title) => title.isNotEmpty).firstOrNull;
}

/// Stable content identity keys for continue-watching deduplication.
///
/// Series are identified per SHOW (one card per series, tracking its latest
/// watched episode), and every key set includes imdb / tmdb / title aliases so
/// switching playback source never creates duplicate cards.
List<String> _watchProgressIdentityKeys({
  required MediaItem item,
  String? videoId,
  String? catalogVideoId,
  String? seriesTitle,
  int? seasonNumber,
  int? episodeNumber,
}) {
  final combinedIds = '${videoId ?? ''} ${catalogVideoId ?? ''}';
  final imdb = _watchProgressImdbId(combinedIds);
  final isEpisodeLevel =
      seasonNumber != null ||
      episodeNumber != null ||
      item.meta.toUpperCase().contains('EPISODE') ||
      RegExp(r'\btt\d{5,}:\d+:\d+').hasMatch(combinedIds);
  final kind = item.isSeries || isEpisodeLevel ? 'series' : 'movie';
  String? inferredSeriesTitle = seriesTitle?.trim();
  if (inferredSeriesTitle == null || inferredSeriesTitle.isEmpty) {
    inferredSeriesTitle = RegExp(
      r'EPISODE\s*[•:-]\s*(.*?)\s+S\d{1,2}E\d{1,3}',
      caseSensitive: false,
    ).firstMatch(item.meta)?.group(1)?.trim();
  }
  if (inferredSeriesTitle == null || inferredSeriesTitle.isEmpty) {
    inferredSeriesTitle = RegExp(
      r'\b(.+?)\s+S\d{1,2}E\d{1,3}\b',
      caseSensitive: false,
    ).firstMatch(item.title)?.group(1)?.trim();
  }
  if ((inferredSeriesTitle == null || inferredSeriesTitle.isEmpty) &&
      kind == 'series' &&
      !isEpisodeLevel) {
    inferredSeriesTitle = item.title;
  }
  final normalizedTitle = _normalizedWatchTitle(
    kind == 'series' && inferredSeriesTitle?.isNotEmpty == true
        ? inferredSeriesTitle!
        : item.title,
  );
  final year =
      RegExp(r'\b(?:19|20)\d{2}\b')
          .firstMatch('${item.releaseDate} ${item.meta}')
          ?.group(0) ??
      '';
  final parentTmdb = RegExp(
    r'(?:tmdb:tv:|tmdb:)(\d+)(?::\d+:\d+)?',
    caseSensitive: false,
  ).firstMatch(combinedIds)?.group(1);
  final isUnknownSeriesEpisode =
      kind == 'series' && inferredSeriesTitle?.isNotEmpty != true;
  final isUnknownSeriesTitle =
      kind == 'series' && inferredSeriesTitle?.isNotEmpty != true;
  final keys = <String>[
    if (imdb != null) '$kind:imdb:$imdb',
    if (parentTmdb != null) '$kind:tmdb:$parentTmdb',
    if (item.id > 0 && (kind == 'movie' || (item.isSeries && !isEpisodeLevel)))
      '$kind:id:${item.id}',
    // Conservative fallback: an episode without any resolvable parent-show
    // identity shares one series slot rather than creating duplicate cards.
    if (isUnknownSeriesEpisode) 'series:unresolved',
    if (!isUnknownSeriesTitle)
      '$kind:title:$normalizedTitle:${kind == 'series' ? '' : year}',
  ];
  // The Trakt history import keys titles by their tracker ids; a catalog
  // item's id IS its TMDB id, so it joins the identity even when the source
  // ids carried no tmdb: prefix. Without it, remote episode keys never match
  // a TMDB-sourced play.
  if (item.id > 0 && !keys.any((key) => key.startsWith('$kind:tmdb:'))) {
    keys.insert(0, '$kind:tmdb:${item.id}');
  }
  return keys;
}

String _watchProgressIdentity(MediaItem item) =>
    _watchProgressIdentityKeys(item: item).first;

/// One dated section of Harbor's GroupedGrid.
class LibraryGroup<T> {
  const LibraryGroup(this.rank, this.label, this.items);
  final int rank;
  final String label;
  final List<T> items;
}

class WatchProgressEntry {
  const WatchProgressEntry({
    required this.key,
    required this.item,
    required this.sourceType,
    required this.sourceUrl,
    required this.positionSeconds,
    required this.durationSeconds,
    required this.updatedAt,
    this.remoteProgress,
    this.headers = const {},
    this.videoId,
    this.infoHash,
    this.fileIndex,
    this.trackers = const [],
    this.statsUrl,
    this.fileName,
    this.catalogVideoId,
    this.seriesTitle,
    this.seasonNumber,
    this.episodeNumber,
  });

  final String key;
  final MediaItem item;
  final String sourceType;
  final String sourceUrl;
  final Map<String, String> headers;
  final String? videoId;
  final String? infoHash;
  final int? fileIndex;
  final List<String> trackers;
  final String? statsUrl;
  final String? fileName;
  final String? catalogVideoId;
  final String? seriesTitle;
  final int? seasonNumber;
  final int? episodeNumber;
  final int positionSeconds;
  final int durationSeconds;
  final int updatedAt;

  /// Remote playback fraction (0..1) from Trakt, when this entry was imported
  /// from a tracker. The real duration is unknown until playback starts, so
  /// resume seeks to `remoteProgress * realDuration` instead of positionSeconds.
  final double? remoteProgress;

  double get progress => durationSeconds <= 0
      ? 0
      : (positionSeconds / durationSeconds).clamp(0.0, 1.0);

  Map<String, dynamic> toJson() => {
    'key': key,
    'item': item.toJson(),
    'sourceType': sourceType,
    'sourceUrl': sourceUrl,
    'headers': headers,
    'videoId': videoId,
    'infoHash': infoHash,
    'fileIndex': fileIndex,
    'trackers': trackers,
    'statsUrl': statsUrl,
    'fileName': fileName,
    'catalogVideoId': catalogVideoId,
    'seriesTitle': seriesTitle,
    'seasonNumber': seasonNumber,
    'episodeNumber': episodeNumber,
    'positionSeconds': positionSeconds,
    'durationSeconds': durationSeconds,
    'updatedAt': updatedAt,
    if (remoteProgress != null) 'remoteProgress': remoteProgress,
  };

  factory WatchProgressEntry.fromJson(Map<String, dynamic> json) {
    final rawItem = json['item'];
    return WatchProgressEntry(
      key: json['key']?.toString() ?? '',
      item: rawItem is Map<String, dynamic>
          ? MediaItem.fromJson(rawItem)
          : MediaItem(
              id: 0,
              title: 'Untitled',
              meta: '',
              poster: '',
              backdrop: '',
            ),
      sourceType: json['sourceType']?.toString() ?? 'direct',
      sourceUrl: json['sourceUrl']?.toString() ?? '',
      headers:
          (json['headers'] as Map?)?.map(
            (key, value) => MapEntry(key.toString(), value.toString()),
          ) ??
          const {},
      videoId: json['videoId']?.toString(),
      infoHash: json['infoHash']?.toString(),
      fileIndex: (json['fileIndex'] as num?)?.toInt(),
      trackers: (json['trackers'] as List? ?? []).map((e) => '$e').toList(),
      statsUrl: json['statsUrl']?.toString(),
      fileName: json['fileName']?.toString(),
      catalogVideoId: json['catalogVideoId']?.toString(),
      seriesTitle: json['seriesTitle']?.toString(),
      seasonNumber: (json['seasonNumber'] as num?)?.toInt(),
      episodeNumber: (json['episodeNumber'] as num?)?.toInt(),
      positionSeconds: (json['positionSeconds'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      remoteProgress: (json['remoteProgress'] as num?)?.toDouble(),
    );
  }
}

class WatchProgressManager {
  WatchProgressManager._();
  static final WatchProgressManager _instance = WatchProgressManager._();
  factory WatchProgressManager() => _instance;

  static const _preferenceKey = 'watch_progress_entries_v1';
  final ValueNotifier<List<WatchProgressEntry>> entries = ValueNotifier([]);
  bool _loaded = false;

  /// A title only becomes a continue-watching card after this much watch time
  /// (2.5 minutes), or half of a very short video.
  static const double _minimumWatchSeconds = 150;

  static int _minimumWatchSecondsFor(int durationSeconds) =>
      durationSeconds <= 240 ? (durationSeconds * .5).round() : 150;

  /// Public view of the entry's identity keys, for the Continue Watching
  /// dismissal store's checkpoints.
  static List<String> identityKeysFor(WatchProgressEntry entry) =>
      WatchProgressManager()._keysOf(entry);

  List<String> _keysOf(WatchProgressEntry entry, {bool primaryOnly = false}) {
    final keys = _watchProgressIdentityKeys(
      item: entry.item,
      videoId: entry.videoId,
      catalogVideoId: entry.catalogVideoId,
      seriesTitle: entry.seriesTitle,
      seasonNumber: entry.seasonNumber,
      episodeNumber: entry.episodeNumber,
    );
    return primaryOnly ? keys.take(1).toList(growable: false) : keys;
  }

  WatchProgressEntry? _findMatchingEntry(
    List<WatchProgressEntry> list,
    List<String> keys,
  ) {
    for (final entry in list) {
      final entryKeys = _keysOf(entry);
      for (final key in keys) {
        if (entryKeys.contains(key)) return entry;
      }
    }
    return null;
  }

  /// The entry's (normalized title, release year) pair from its title
  /// identity key, or null when the entry has none.
  (String, String)? _titleIdentityOf(WatchProgressEntry entry) {
    final key = _keysOf(
      entry,
    ).firstWhere((key) => key.contains(':title:'), orElse: () => '');
    if (key.isEmpty) return null;
    final rest = key.substring(key.indexOf(':title:') + 7);
    final split = rest.lastIndexOf(':');
    if (split < 0) return null;
    return (rest.substring(0, split), rest.substring(split + 1));
  }

  /// The final continue-watching sweep: merges entries whose identity-key
  /// sets missed each other but whose normalized title (and year, when both
  /// carry one) agree. Remote imports (Stremio/Trakt) can arrive with no
  /// ids and no release year, so their key set never intersects the catalog
  /// entry's — the same title must still be one card, and a backlog of
  /// already-saved duplicates collapses on the next load.
  List<WatchProgressEntry> _dedupeEntries(List<WatchProgressEntry> input) {
    final unique = <WatchProgressEntry>[];
    for (final entry in input) {
      final keys = _keysOf(entry);
      final titleId = _titleIdentityOf(entry);
      WatchProgressEntry? match;
      for (final candidate in unique) {
        if (_keysOf(candidate).any(keys.contains)) {
          match = candidate;
          break;
        }
        if (titleId == null) continue;
        final candidateTitle = _titleIdentityOf(candidate);
        if (candidateTitle != null &&
            titleId.$1 == candidateTitle.$1 &&
            (titleId.$2.isEmpty ||
                candidateTitle.$2.isEmpty ||
                titleId.$2 == candidateTitle.$2)) {
          match = candidate;
          break;
        }
      }
      if (match == null) {
        unique.add(entry);
      } else if (entry.updatedAt > match.updatedAt) {
        unique[unique.indexOf(match)] = entry;
      }
    }
    return unique;
  }

  WatchProgressEntry _normalizeSeriesEntry(WatchProgressEntry entry) {
    final isEpisode = _isEpisodePlayback(
      entry.item,
      entry.seasonNumber,
      entry.episodeNumber,
    );
    if (!isEpisode || entry.seriesTitle?.trim().isNotEmpty == true) {
      return entry;
    }
    final showTitle = _watchProgressShowTitle(entry.item) ?? entry.item.title;
    return WatchProgressEntry(
      key: entry.key,
      item: entry.item,
      sourceType: entry.sourceType,
      sourceUrl: entry.sourceUrl,
      headers: entry.headers,
      videoId: entry.videoId,
      infoHash: entry.infoHash,
      fileIndex: entry.fileIndex,
      trackers: entry.trackers,
      statsUrl: entry.statsUrl,
      fileName: entry.fileName,
      catalogVideoId: entry.catalogVideoId,
      seriesTitle: showTitle,
      seasonNumber: entry.seasonNumber,
      episodeNumber: entry.episodeNumber,
      positionSeconds: entry.positionSeconds,
      durationSeconds: entry.durationSeconds,
      updatedAt: entry.updatedAt,
      remoteProgress: entry.remoteProgress,
    );
  }

  Future<void> load() async {
    if (_loaded) return;
    await CwDismissStore().load();
    final preferences = await SharedPreferences.getInstance();
    final loaded = <WatchProgressEntry>[];
    for (final encoded in preferences.getStringList(_preferenceKey) ?? []) {
      try {
        final value = WatchProgressEntry.fromJson(
          json.decode(encoded) as Map<String, dynamic>,
        );
        if (value.key.isNotEmpty && value.durationSeconds > 0)
          loaded.add(value);
      } catch (_) {}
    }
    loaded.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    // Backfill missing parent-show names before deduplicating legacy entries;
    // episode titles alone are not unique across seasons or playback sources.
    final normalizedLoaded = loaded.map(_normalizeSeriesEntry).toList();
    final unique = _dedupeEntries(normalizedLoaded);
    entries.value = unique.toList(growable: false);
    if (unique.length != loaded.length ||
        normalizedLoaded.asMap().entries.any(
          (entry) => entry.value.seriesTitle != loaded[entry.key].seriesTitle,
        )) {
      await preferences.setStringList(
        _preferenceKey,
        entries.value.map((entry) => json.encode(entry.toJson())).toList(),
      );
    }
    watchedMarks
      ..clear()
      ..addAll(preferences.getStringList(_watchedMarksKey) ?? const []);
    _loaded = true;
  }

  // ---------------------------------------------------------------------------
  // Watched marks — Harbor's watched-state pair. A mark is per scope: the
  // whole title, or one episode of it ("Mark episode as watched").
  // ---------------------------------------------------------------------------

  static const _watchedMarksKey = 'watched_marks_v1';
  final Set<String> watchedMarks = {};

  Future<void> _saveWatchedMarks() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(_watchedMarksKey, watchedMarks.toList());
  }

  bool isWatched(MediaItem item, {int? seasonNumber, int? episodeNumber}) {
    final keys = _watchProgressIdentityKeys(item: item);
    bool check(String mark) =>
        watchedMarks.contains(mark) ||
        TraktService.instance.traktWatchedMark(mark) ||
        StremioAccountService.instance.stremioWatchedMark(mark);
    if (seasonNumber == null && episodeNumber == null) {
      return keys.any((key) => check('title:$key'));
    }
    return keys.any(
      (key) =>
          check('episode:$key:s${seasonNumber ?? 0}:e${episodeNumber ?? 0}'),
    );
  }

  /// Marks watched (or clears the mark). Watching also clears the matching
  /// continue-watching progress, the way finishing playback would.
  Future<void> setWatched(
    MediaItem item, {
    required bool on,
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    if (item.id <= 0 && item.title.trim().isNotEmpty) {
      // Marking an id-less entry (imported tracker card, add-on meta) still
      // fans out: resolve the identity once, then use it for the keys and
      // both cloud writes.
      final resolution = await TmdbIdentity.forItem(item);
      final tmdbId = resolution?.tmdbId ?? 0;
      if (tmdbId > 0) {
        item = MediaItem(
          id: tmdbId,
          title: item.title,
          meta: item.meta,
          poster: item.poster,
          backdrop: item.backdrop,
          isSeries: item.isSeries,
          overview: item.overview,
          rating: item.rating,
          releaseDate: item.releaseDate,
          voteAverage: item.voteAverage,
        );
      }
    }
    final keys = _watchProgressIdentityKeys(item: item);
    final episodeScope = seasonNumber != null || episodeNumber != null;
    for (final key in keys) {
      final mark = episodeScope
          ? 'episode:$key:s${seasonNumber ?? 0}:e${episodeNumber ?? 0}'
          : 'title:$key';
      if (on) {
        watchedMarks.add(mark);
      } else {
        watchedMarks.remove(mark);
      }
    }
    await _saveWatchedMarks();
    // Harbor's tracker commit: marking watched writes Trakt history, with
    // the same episode-resolution fallback the player's stop uses; unmarking
    // keeps the local unwatched override so a stale remote mark cannot
    // resurrect it. The Stremio leg fans the same write out to the cloud
    // library (stremio-watched-sync).
    if (item.id > 0) {
      if (on) {
        unawaited(
          TraktService.instance.markWatched(
            tmdbId: item.id,
            isSeries: item.isSeries,
            season: episodeScope ? seasonNumber : null,
            episode: episodeScope ? episodeNumber : null,
          ),
        );
        unawaited(
          StremioBridges.setTitleWatched(
            item,
            season: seasonNumber,
            episode: episodeNumber,
            on: true,
          ),
        );
      } else {
        final keys = _watchProgressIdentityKeys(item: item);
        for (final key in keys) {
          unawaited(
            TraktService.instance.rememberLocalUnwatched(
              episodeScope
                  ? 'episode:$key:s${seasonNumber ?? 0}:e${episodeNumber ?? 0}'
                  : 'title:$key',
            ),
          );
        }
        unawaited(
          StremioBridges.rememberUnwatched(
            item,
            season: seasonNumber,
            episode: episodeNumber,
          ),
        );
        unawaited(
          StremioBridges.setTitleWatched(
            item,
            season: seasonNumber,
            episode: episodeNumber,
            on: false,
          ),
        );
      }
    }
    if (on) {
      if (episodeScope) {
        final targets = entries.value
            .where(
              (entry) =>
                  entry.seasonNumber == seasonNumber &&
                  entry.episodeNumber == episodeNumber &&
                  _watchProgressIdentityKeys(
                    item: entry.item,
                    seriesTitle: entry.seriesTitle,
                  ).any(keys.contains),
            )
            .toList(growable: false);
        for (final target in targets) {
          await remove(target);
        }
      } else {
        await markWatched(item);
      }
    }
  }

  /// Harbor's Drop show: the show leaves Continue Watching and its watched
  /// marks are cleared. (There is no tracker behind the app to be told.)
  Future<void> dropShow(MediaItem item) async {
    final keys = _watchProgressIdentityKeys(item: item);
    entries.value = entries.value
        .where((entry) => !_keysOf(entry).any(keys.contains))
        .toList(growable: false);
    watchedMarks.removeWhere(
      (mark) => keys.any(
        (key) => mark == 'title:$key' || mark.startsWith('episode:$key:'),
      ),
    );
    await _save();
    await _saveWatchedMarks();
  }

  WatchProgressEntry? find(String key) =>
      entries.value.where((entry) => entry.key == key).firstOrNull;

  WatchProgressEntry? findForItem(MediaItem item) =>
      _findMatchingEntry(entries.value, _watchProgressIdentityKeys(item: item));

  Future<void> remove(WatchProgressEntry target) async {
    final keys = _keysOf(target);
    entries.value = entries.value
        .where((entry) => !_keysOf(entry).any(keys.contains))
        .toList(growable: false);
    await _save();
  }

  Future<void> markWatched(MediaItem item) async {
    final keys = _watchProgressIdentityKeys(item: item);
    entries.value = entries.value
        .where((entry) => !_keysOf(entry).any(keys.contains))
        .toList(growable: false);
    await _save();
  }

  Future<void> update({
    required String key,
    required MediaItem item,
    required String sourceType,
    required String sourceUrl,
    required Duration position,
    required Duration duration,
    Map<String, String> headers = const {},
    String? videoId,
    String? infoHash,
    int? fileIndex,
    List<String> trackers = const [],
    String? statsUrl,
    String? fileName,
    String? catalogVideoId,
    String? seriesTitle,
    int? seasonNumber,
    int? episodeNumber,
  }) async {
    if (key.isEmpty || duration.inSeconds <= 0) return;
    final keys = _watchProgressIdentityKeys(
      item: item,
      videoId: videoId,
      catalogVideoId: catalogVideoId,
      seriesTitle: seriesTitle,
      seasonNumber: seasonNumber,
      episodeNumber: episodeNumber,
    );
    final existing = _findMatchingEntry(entries.value, keys);
    // A title only earns a continue-watching card after the minimum watch time.
    // An existing card keeps its better position instead of regressing when a
    // fresh playback only runs for a few seconds.
    final minimum = _minimumWatchSecondsFor(duration.inSeconds);
    if (position.inSeconds < minimum) {
      if (existing == null) return;
      final incomingIsEpisode = _isEpisodePlayback(
        item,
        seasonNumber,
        episodeNumber,
      );
      final existingIsEpisode = _isEpisodePlayback(
        existing.item,
        existing.seasonNumber,
        existing.episodeNumber,
      );
      if (incomingIsEpisode || existingIsEpisode) {
        final sameEpisode =
            incomingIsEpisode &&
            existingIsEpisode &&
            seasonNumber == existing.seasonNumber &&
            episodeNumber == existing.episodeNumber;
        if (!sameEpisode) return;
      }
      if (position.inSeconds <= existing.positionSeconds) return;
    }
    final progress = position.inMilliseconds / duration.inMilliseconds;
    final resolvedSeriesTitle = seriesTitle?.trim().isNotEmpty == true
        ? seriesTitle!.trim()
        : existing?.seriesTitle ?? _watchProgressShowTitle(item);
    final savedItem =
        _isEpisodePlayback(item, seasonNumber, episodeNumber) &&
            resolvedSeriesTitle?.isNotEmpty == true
        ? MediaItem(
            id: item.id,
            title: resolvedSeriesTitle!,
            meta: item.meta,
            poster: item.poster,
            backdrop: item.backdrop,
            isSeries: true,
            overview: item.overview,
            rating: item.rating,
            releaseDate: item.releaseDate,
            voteAverage: item.voteAverage,
          )
        : item;
    final updated = entries.value
        .where((entry) => !_keysOf(entry).any(keys.contains))
        .toList();
    if (progress >= .85) {
      entries.value = updated;
    } else {
      updated.insert(
        0,
        WatchProgressEntry(
          key: key,
          item: savedItem,
          sourceType: sourceType,
          sourceUrl: sourceUrl,
          headers: headers,
          videoId: videoId,
          infoHash: infoHash,
          fileIndex: fileIndex,
          trackers: trackers,
          statsUrl: statsUrl,
          fileName: fileName,
          catalogVideoId: catalogVideoId,
          seriesTitle: _isEpisodePlayback(item, seasonNumber, episodeNumber)
              ? resolvedSeriesTitle
              : seriesTitle,
          seasonNumber: seasonNumber,
          episodeNumber: episodeNumber,
          positionSeconds: position.inSeconds,
          durationSeconds: duration.inSeconds,
          updatedAt: DateTime.now().millisecondsSinceEpoch,
        ),
      );
      entries.value = _dedupeEntries(updated).take(80).toList(growable: false);
    }
    await _save();
  }

  Future<void> _save() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _preferenceKey,
      entries.value.map((entry) => json.encode(entry.toJson())).toList(),
    );
  }

  /// Imports a remote (Trakt) playback entry. Remote entries always pass the
  /// watch-time rule (they were watched elsewhere) and only replace the local
  /// entry when the remote pause is newer.
  Future<void> importRemoteEntry(WatchProgressEntry remote) async {
    await load();
    final keys = _watchProgressIdentityKeys(
      item: remote.item,
      videoId: remote.videoId,
      catalogVideoId: remote.catalogVideoId,
      seriesTitle: remote.seriesTitle,
      seasonNumber: remote.seasonNumber,
      episodeNumber: remote.episodeNumber,
    );
    final existing = _findMatchingEntry(entries.value, keys);
    if (existing != null && existing.updatedAt >= remote.updatedAt) return;
    if (remote.durationSeconds > 0) {
      final remoteProgress = remote.positionSeconds / remote.durationSeconds;
      if (remoteProgress >= .85) return;
      if (remote.positionSeconds <
          _minimumWatchSecondsFor(remote.durationSeconds)) {
        return;
      }
    }
    final updated = entries.value
        .where((entry) => !_keysOf(entry).any(keys.contains))
        .toList();
    updated.insert(0, remote);
    entries.value = _dedupeEntries(updated).take(80).toList(growable: false);
    await _save();
  }

  /// Harbor hydrates imported watch entries with their meta identity. A play
  /// started from an id-less entry (imported Stremio/Trakt card, add-on
  /// meta) scrobbles nothing (Trakt) and writes no library item (Stremio),
  /// and its detail page stays empty. One startup pass resolves every
  /// id-less entry and persists the item rewrite.
  Future<void> repairMissingTmdbIds() async {
    await load();
    // Id-less entries need identity; entries that already carry a TMDB id
    // are still included when their landscape art is missing or their only
    // artwork is a portrait Stremio (metahub/addon) poster — the CW cards
    // are 16:9 and that poster renders center-cropped. One detail fetch
    // hydrates/overwrites the backdrop from TMDB for the whole row.
    // English-only display: any entry whose title is not latin-script is
    // always repaired (TMDB English title + art), alongside the id-less /
    // artless / portrait-only cases.
    final needs = entries.value
        .where(
          (entry) =>
              entry.item.title.trim().isNotEmpty &&
              (entry.item.id <= 0 ||
                  entry.item.backdrop.isEmpty ||
                  _ContinueWatchingArtworkState._looksPortrait(
                    entry.item.poster,
                  ) ||
                  !RegExp(r'[A-Za-z]').hasMatch(entry.item.title)),
        )
        .toList(growable: false);
    mdblog('CW repair needs=${needs.length}');
    if (needs.isEmpty) return;
    var changed = false;
    final repairedEntries = List<WatchProgressEntry>.from(entries.value);
    final detailCache = <int, Map<String, dynamic>>{};
    for (final entry in needs) {
      try {
        mdblog(
          'CW repair step "${entry.item.title}" id=${entry.item.id} '
          'imdbHint=${entry.catalogVideoId ?? '-'}',
        );
        int tmdbId;
        String? resolvedImdb;
        if (entry.item.id > 0) {
          tmdbId = entry.item.id;
        } else {
          final resolution = await TmdbIdentity.forItem(
            entry.item,
            imdbHint: entry.catalogVideoId,
          );
          tmdbId = resolution?.tmdbId ?? 0;
          resolvedImdb = resolution?.imdbId;
          mdblog(
            'CW repair id-less "${entry.item.title}" imdb=${entry.catalogVideoId} '
            '-> tmdb=$tmdbId imdb=${resolvedImdb ?? '-'}',
          );
          if (tmdbId <= 0) continue;
        }
        final old = entry.item;
        // Hydrate the artwork too: imported entries often carry no poster at
        // all, which is why their cards render blank.
        var poster = old.poster;
        var backdrop = old.backdrop;
        var overview = old.overview;
        Map<String, dynamic>? data = detailCache[tmdbId];
        if (data == null) {
          try {
            final detail = await http
                .get(
                  Uri.parse(
                    'https://api.themoviedb.org/3/${old.isSeries ? 'tv' : 'movie'}/$tmdbId?api_key=$tmdbApiKey',
                  ),
                )
                .timeout(const Duration(seconds: 7));
            if (detail.statusCode == 200) {
              final decoded = jsonDecode(detail.body);
              if (decoded is Map<String, dynamic>) {
                data = decoded;
                detailCache[tmdbId] = decoded;
              }
            }
          } catch (_) {}
        }
        String englishTitle = old.title;
        if (data != null) {
          // English-only display: the TMDB default-language title replaces
          // whatever the source (Emby/Trakt/Stremio) carried.
          final tmdbTitle = (data['title'] ?? data['name'])?.toString() ?? '';
          if (tmdbTitle.isNotEmpty) englishTitle = tmdbTitle;
          final posterPath = data['poster_path']?.toString();
          if (poster.isEmpty && posterPath != null) {
            poster = 'https://image.tmdb.org/t/p/w500$posterPath';
          }
          // Always refresh the landscape art: the 16:9 CW card (and the
          // detail hero) look wrong with a portrait Stremio poster, and the
          // TMDB backdrop is the canonical landscape image for the title.
          final backdropPath = data['backdrop_path']?.toString();
          if (backdropPath != null && backdropPath.isNotEmpty) {
            backdrop = 'https://image.tmdb.org/t/p/original$backdropPath';
          }
          final tmdbOverview = data['overview']?.toString() ?? '';
          if (overview.isEmpty) overview = tmdbOverview;
        }
        final repairedItem = MediaItem(
          id: tmdbId,
          title: englishTitle,
          meta: old.meta,
          poster: poster,
          backdrop: backdrop,
          isSeries: old.isSeries,
          overview: overview,
          rating: old.rating,
          releaseDate: old.releaseDate,
          voteAverage: old.voteAverage,
        );
        mdblog(
          'CW repair hydrated "${entry.item.title}" tmdb=$tmdbId '
          'backdrop=${backdrop.isEmpty ? '-' : 'set'} '
          'poster=${poster.isEmpty ? '-' : 'set'}',
        );
        final index = repairedEntries.indexOf(entry);
        if (index < 0) continue;
        repairedEntries[index] = WatchProgressEntry(
          key: entry.key,
          item: repairedItem,
          sourceType: entry.sourceType,
          sourceUrl: entry.sourceUrl,
          positionSeconds: entry.positionSeconds,
          durationSeconds: entry.durationSeconds,
          updatedAt: entry.updatedAt,
          remoteProgress: entry.remoteProgress,
          headers: entry.headers,
          videoId: entry.videoId,
          infoHash: entry.infoHash,
          fileIndex: entry.fileIndex,
          trackers: entry.trackers,
          statsUrl: entry.statsUrl,
          fileName: entry.fileName,
          catalogVideoId: entry.catalogVideoId ?? resolvedImdb,
          seriesTitle: old.isSeries && data != null
              ? ((data['name'] ?? data['title'])?.toString() ?? '')
                        .trim()
                        .isNotEmpty
                    ? (data['name'] ?? data['title']).toString()
                    : entry.seriesTitle
              : entry.seriesTitle,
          seasonNumber: entry.seasonNumber,
          episodeNumber: entry.episodeNumber,
        );
        changed = true;
      } catch (e) {
        mdblog('CW repair error "${entry.item.title}": $e');
      }
    }
    mdblog('CW repair loop finished changed=$changed');
    if (!changed) return;
    entries.value = repairedEntries;
    await _save();
  }
}

class TorrentDownloadEntry {
  const TorrentDownloadEntry({
    required this.id,
    required this.item,
    required this.watchKey,
    required this.videoId,
    required this.infoHash,
    required this.fileIndex,
    required this.trackers,
    required this.fileName,
    required this.fileSize,
    required this.path,
    required this.receivedBytes,
    required this.status,
    required this.updatedAt,
    this.error,
  });

  final String id;
  final MediaItem item;
  final String watchKey;
  final String? videoId;
  final String infoHash;
  final int fileIndex;
  final List<String> trackers;
  final String fileName;
  final int fileSize;
  final String path;
  final int receivedBytes;
  final String status;
  final int updatedAt;
  final String? error;

  double get progress =>
      fileSize <= 0 ? 0 : (receivedBytes / fileSize).clamp(0.0, 1.0);

  TorrentDownloadEntry copyWith({
    int? receivedBytes,
    String? status,
    String? error,
    bool clearError = false,
  }) => TorrentDownloadEntry(
    id: id,
    item: item,
    watchKey: watchKey,
    videoId: videoId,
    infoHash: infoHash,
    fileIndex: fileIndex,
    trackers: trackers,
    fileName: fileName,
    fileSize: fileSize,
    path: path,
    receivedBytes: receivedBytes ?? this.receivedBytes,
    status: status ?? this.status,
    updatedAt: DateTime.now().millisecondsSinceEpoch,
    error: clearError ? null : error ?? this.error,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'item': item.toJson(),
    'watchKey': watchKey,
    'videoId': videoId,
    'infoHash': infoHash,
    'fileIndex': fileIndex,
    'trackers': trackers,
    'fileName': fileName,
    'fileSize': fileSize,
    'path': path,
    'receivedBytes': receivedBytes,
    'status': status,
    'updatedAt': updatedAt,
    'error': error,
  };

  factory TorrentDownloadEntry.fromJson(Map<String, dynamic> json) {
    final rawItem = json['item'];
    return TorrentDownloadEntry(
      id: json['id']?.toString() ?? '',
      item: rawItem is Map<String, dynamic>
          ? MediaItem.fromJson(rawItem)
          : MediaItem(
              id: 0,
              title: 'Untitled',
              meta: '',
              poster: '',
              backdrop: '',
            ),
      watchKey: json['watchKey']?.toString() ?? '',
      videoId: json['videoId']?.toString(),
      infoHash: json['infoHash']?.toString() ?? '',
      fileIndex: (json['fileIndex'] as num?)?.toInt() ?? 0,
      trackers: (json['trackers'] as List? ?? []).map((e) => '$e').toList(),
      fileName: json['fileName']?.toString() ?? 'video.mkv',
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      path: json['path']?.toString() ?? '',
      receivedBytes: (json['receivedBytes'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'paused',
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      error: json['error']?.toString(),
    );
  }
}

class TorrentDownloadManager {
  TorrentDownloadManager._();
  static final TorrentDownloadManager _instance = TorrentDownloadManager._();
  factory TorrentDownloadManager() => _instance;

  static const _preferenceKey = 'torrent_download_entries_v1';
  static const _storageChannel = MethodChannel(
    'com.example.nexthub/local_media',
  );
  final ValueNotifier<List<TorrentDownloadEntry>> entries = ValueNotifier([]);
  final Map<String, HttpClient> _clients = {};
  final Set<String> _pauseRequested = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    final preferences = await SharedPreferences.getInstance();
    final loaded = <TorrentDownloadEntry>[];
    for (final encoded in preferences.getStringList(_preferenceKey) ?? []) {
      try {
        final entry = TorrentDownloadEntry.fromJson(
          json.decode(encoded) as Map<String, dynamic>,
        );
        if (entry.id.isNotEmpty) {
          loaded.add(
            entry.status == 'downloading'
                ? entry.copyWith(status: 'paused')
                : entry,
          );
        }
      } catch (_) {}
    }
    loaded.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    entries.value = loaded;
    _loaded = true;
    await _save();
  }

  bool hasMedia(int mediaId, {required bool isSeries}) => entries.value.any(
    (entry) =>
        entry.item.id == mediaId &&
        entry.item.isSeries == isSeries &&
        entry.status == 'complete',
  );

  bool hasWatchKey(String key) => entries.value.any(
    (entry) => entry.watchKey == key && entry.status == 'complete',
  );

  Future<void> add({
    required MediaItem item,
    required String? videoId,
    required StremioTorrentPlaybackSource source,
  }) async {
    await load();
    final hash = source.infoHash;
    final index = source.fileIndex;
    if (hash == null || index == null) {
      throw StateError('The selected torrent file is missing its identity.');
    }
    final id = '$hash:$index';
    final existing = entries.value.where((entry) => entry.id == id).firstOrNull;
    if (existing != null) {
      if (existing.status != 'complete') unawaited(resume(existing.id));
      return;
    }
    final directory = await _storageChannel.invokeMethod<String>(
      'getAppDownloadsDirectory',
    );
    if (directory == null || directory.isEmpty) {
      throw StateError('Could not access the app Downloads folder.');
    }
    final safeName = source.fileName
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .trim();
    final storedName =
        '${hash.substring(0, 8)}_${safeName.isEmpty ? 'video.mkv' : safeName}';
    final file = File('$directory${Platform.pathSeparator}$storedName');
    if (await file.exists()) await file.delete();
    final entry = TorrentDownloadEntry(
      id: id,
      item: item,
      watchKey: watchProgressKey(item, videoId: videoId),
      videoId: videoId,
      infoHash: hash,
      fileIndex: index,
      trackers: source.trackers,
      fileName: safeName.isEmpty ? 'video.mkv' : safeName,
      fileSize: source.fileSize,
      path: file.path,
      receivedBytes: 0,
      status: 'queued',
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    entries.value = [entry, ...entries.value];
    await _save();
    unawaited(_run(entry.id));
  }

  Future<void> resume(String id) async {
    await load();
    final entry = entries.value.where((value) => value.id == id).firstOrNull;
    if (entry == null ||
        entry.status == 'complete' ||
        _clients.containsKey(id)) {
      return;
    }
    _pauseRequested.remove(id);
    _replace(entry.copyWith(status: 'queued', clearError: true));
    unawaited(_run(id));
  }

  Future<void> pause(String id) async {
    _pauseRequested.add(id);
    _clients.remove(id)?.close(force: true);
    final entry = entries.value.where((value) => value.id == id).firstOrNull;
    if (entry != null) {
      _replace(entry.copyWith(status: 'paused'));
      await _save();
    }
  }

  Future<void> remove(String id) async {
    _pauseRequested.add(id);
    _clients.remove(id)?.close(force: true);
    final entry = entries.value.where((value) => value.id == id).firstOrNull;
    entries.value = entries.value.where((value) => value.id != id).toList();
    await _save();
    if (entry != null) {
      final file = File(entry.path);
      if (await file.exists()) await file.delete();
    }
  }

  Future<void> _run(String id) async {
    final initial = entries.value.where((value) => value.id == id).firstOrNull;
    if (initial == null) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    _clients[id] = client;
    _replace(initial.copyWith(status: 'downloading', clearError: true));
    await _save();
    RandomAccessFile? sink;
    var received = initial.receivedBytes;
    var lastSaved = DateTime.now();
    try {
      final restored = await StremioTorrentServer.restoreTorrentSource(
        infoHash: initial.infoHash,
        fileIndex: initial.fileIndex,
        trackers: initial.trackers,
      );
      final file = File(initial.path);
      await file.parent.create(recursive: true);
      if (await file.exists()) received = await file.length();
      final streamUri = Uri.parse(restored.url);
      final uri = streamUri.replace(
        queryParameters: {
          ...streamUri.queryParametersAll,
          'download': const ['1'],
        },
      );
      final request = await client.getUrl(uri);
      if (received > 0)
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=$received-');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok &&
          response.statusCode != HttpStatus.partialContent) {
        throw HttpException(
          'The torrent returned HTTP ${response.statusCode}.',
        );
      }
      if (received > 0 && response.statusCode == HttpStatus.ok) {
        received = 0;
      }
      sink = await file.open(
        mode: received > 0 ? FileMode.append : FileMode.write,
      );
      await for (final chunk in response) {
        if (_pauseRequested.contains(id)) break;
        await sink.writeFrom(chunk);
        received += chunk.length;
        if (DateTime.now().difference(lastSaved) >=
            const Duration(seconds: 1)) {
          final current = entries.value
              .where((value) => value.id == id)
              .firstOrNull;
          if (current != null)
            _replace(current.copyWith(receivedBytes: received));
          await _save();
          lastSaved = DateTime.now();
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;
      final current = entries.value
          .where((value) => value.id == id)
          .firstOrNull;
      if (current == null) return;
      if (_pauseRequested.contains(id)) {
        _replace(current.copyWith(receivedBytes: received, status: 'paused'));
      } else if (received >= current.fileSize && current.fileSize > 0) {
        _replace(current.copyWith(receivedBytes: received, status: 'complete'));
      } else {
        _replace(
          current.copyWith(
            receivedBytes: received,
            status: 'paused',
            error: 'Download stopped before the whole file arrived. Resume to continue.',
          ),
        );
      }
      await _save();
    } catch (error) {
      final current = entries.value
          .where((value) => value.id == id)
          .firstOrNull;
      if (current != null) {
        _replace(
          current.copyWith(
            receivedBytes: received,
            status: _pauseRequested.contains(id) ? 'paused' : 'failed',
            error: _pauseRequested.contains(id) ? null : error.toString(),
            clearError: _pauseRequested.contains(id),
          ),
        );
        await _save();
      }
    } finally {
      try {
        await sink?.close();
      } catch (_) {}
      client.close(force: true);
      if (identical(_clients[id], client)) _clients.remove(id);
      _pauseRequested.remove(id);
    }
  }

  void _replace(TorrentDownloadEntry replacement) {
    entries.value = [
      for (final entry in entries.value)
        if (entry.id == replacement.id) replacement else entry,
    ];
  }

  Future<void> _save() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(
      _preferenceKey,
      entries.value.map((entry) => json.encode(entry.toJson())).toList(),
    );
  }
}

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: backgroundColor,
    appBar: AppBar(
      title: const Text('Downloads'),
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
    ),
    body: ValueListenableBuilder<List<TorrentDownloadEntry>>(
      valueListenable: TorrentDownloadManager().entries,
      builder: (context, entries, _) => entries.isEmpty
          ? const Center(
              child: Text(
                'Your downloaded files will appear here.',
                style: TextStyle(color: Colors.white54),
              ),
            )
          : ListView.separated(
              padding: tabletTvContentPadding(
                context,
                EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  tabletTvLayoutIsActive(context) ? 200 : 16,
                ),
                wideBottom: 18,
              ),
              itemCount: entries.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) =>
                  _downloadCard(context, entries[index]),
            ),
    ),
  );

  Widget _downloadCard(BuildContext context, TorrentDownloadEntry entry) {
    final manager = TorrentDownloadManager();
    final complete = entry.status == 'complete';
    final running = entry.status == 'downloading' || entry.status == 'queued';
    return HeldPressRegion(
      onLongPress: () => unawaited(showMediaContextMenu(context, entry.item)),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .055),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: .10)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: entry.item.poster.isEmpty
                  ? Container(width: 54, height: 76, color: Colors.white10)
                  : CachedNetworkImage(
                      imageUrl: entry.item.poster,
                      width: 54,
                      height: 76,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(
                        width: 54,
                        height: 76,
                        color: Colors.white10,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    entry.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  if (harborTextBadges(entry.fileName).isNotEmpty) ...[
                    const SizedBox(height: 5),
                    HarborTextBadgeStrip(
                      text: entry.fileName,
                      size: 'xs',
                      take: 6,
                    ),
                  ],
                  const SizedBox(height: 7),
                  if (entry.status == 'complete')
                    const Text(
                      'Ready offline',
                      style: TextStyle(color: Colors.greenAccent, fontSize: 11),
                    )
                  else ...[
                    LinearProgressIndicator(
                      value: entry.progress,
                      minHeight: 4,
                      color: cyanColor,
                      backgroundColor: Colors.white12,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${(entry.progress * 100).toStringAsFixed(0)}% • ${_downloadSize(entry.receivedBytes)} / ${_downloadSize(entry.fileSize)}',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                      ),
                    ),
                  ],
                  if (entry.error != null)
                    Text(
                      entry.error!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.orangeAccent,
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
            if (complete)
              IconButton(
                tooltip: 'Play',
                onPressed: () =>
                    Navigator.of(context, rootNavigator: true).push(
                      createInstantPlayerRoute(
                        PlayerPage(
                          item: entry.item,
                          mediaUrl: entry.path,
                          watchKey: entry.watchKey,
                          watchVideoId: entry.videoId,
                          watchSourceType: 'download',
                          watchFileName: entry.fileName,
                          initialPosition:
                              WatchProgressManager().find(entry.watchKey) ==
                                  null
                              ? Duration.zero
                              : Duration(
                                  seconds: WatchProgressManager()
                                      .find(entry.watchKey)!
                                      .positionSeconds,
                                ),
                        ),
                      ),
                    ),
                icon: HarborIcon(HarborUiIcons.playFilled, color: cyanColor),
              )
            else if (running)
              IconButton(
                onPressed: () => manager.pause(entry.id),
                icon: const HarborIcon(
                  HarborIcons.pause_circle_outline_rounded,
                ),
              )
            else
              IconButton(
                onPressed: () => manager.resume(entry.id),
                icon: HarborIcon(
                  HarborIcons.download_rounded,
                  color: cyanColor,
                ),
              ),
            IconButton(
              onPressed: () => manager.remove(entry.id),
              icon: const HarborIcon(
                HarborIcons.delete_outline_rounded,
                color: Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _downloadSize(int bytes) {
    if (bytes >= 1024 * 1024 * 1024)
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
    if (bytes >= 1024 * 1024)
      return '${(bytes / (1024 * 1024)).toStringAsFixed(0)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
}

Future<void> resumeWatchProgress(
  BuildContext context,
  WatchProgressEntry progress,
) async {
  try {
    await LocalLibraryManager().load();
    final local =
        LocalLibraryManager().entries
            .where(
              (entry) =>
                  progress.fileName != null &&
                  entry.fileName.toLowerCase() ==
                      progress.fileName!.toLowerCase(),
            )
            .firstOrNull ??
        (progress.seasonNumber != null && progress.episodeNumber != null
            ? LocalLibraryManager().findEpisode(
                progress.seriesTitle ?? progress.item.title,
                progress.seasonNumber!,
                progress.episodeNumber!,
              )
            : LocalLibraryManager().findFor(progress.item));
    final connectedServers = MediaSourceSettings().servers
        .where((server) => server.isConnected)
        .toList(growable: false);
    final hasOtherSource =
        (local != null && progress.sourceType != 'local') ||
        connectedServers.length > (progress.sourceType == 'emby' ? 1 : 0) ||
        (MediaSourceSettings().stremioAddons.isNotEmpty &&
            progress.sourceType != 'torrent');
    if (hasOtherSource) {
      EmbyServerMatch? savedEmbyMatch;
      if (progress.sourceType == 'emby' && progress.videoId != null) {
        final token = progress.headers['X-Emby-Token'];
        final server = MediaSourceSettings().servers
            .where((candidate) => candidate.accessToken == token)
            .firstOrNull;
        if (server != null) {
          try {
            final item = await EmbyClient(server).getItem(progress.videoId!);
            if (item != null)
              savedEmbyMatch = EmbyServerMatch(server: server, item: item);
          } catch (_) {}
        }
      }
      final catalogId =
          progress.catalogVideoId ??
          (progress.sourceType == 'emby' ? null : progress.videoId);
      final isEpisode =
          progress.seasonNumber != null && progress.episodeNumber != null;
      if (!context.mounted) return;
      final playbackItem =
          progress.seriesTitle?.isNotEmpty == true && progress.item.isSeries
          ? MediaItem(
              id: progress.item.id,
              title: progress.seriesTitle!,
              meta: progress.item.meta,
              poster: progress.item.poster,
              backdrop: progress.item.backdrop,
              isSeries: true,
              overview: progress.item.overview,
              rating: progress.item.rating,
              releaseDate: progress.item.releaseDate,
            )
          : progress.item;
      await openStremioStreamPicker(
        context,
        playbackItem,
        videoType: isEpisode || playbackItem.isSeries ? 'series' : 'movie',
        videoId: catalogId,
        localEntry: local,
        initialPosition: progress.remoteProgress != null
            ? Duration.zero
            : Duration(seconds: progress.positionSeconds),
        resumeFraction: progress.remoteProgress,
        preferredEmbyMatch: savedEmbyMatch,
        resumeProgress: progress,
        autoResumeSingleSource: true,
        serverSearchTitle: progress.seriesTitle ?? progress.item.title,
        serverSeasonNumber: progress.seasonNumber,
        serverEpisodeNumber: progress.episodeNumber,
      );
      return;
    }
    var url = progress.sourceUrl;
    String? statsUrl = progress.statsUrl;
    var headers = progress.headers;
    Future<void> Function(Duration, Duration, bool)? onPlaybackProgress;
    Future<void> Function(Duration, Duration)? onPlaybackStopped;
    final initialPosition = Duration(seconds: progress.positionSeconds);
    if (progress.sourceType == 'torrent') {
      final hash = progress.infoHash;
      final index = progress.fileIndex;
      if (hash == null || index == null) {
        throw StateError('The saved torrent source is incomplete.');
      }
      final restored = await StremioTorrentServer.restoreTorrentSource(
        infoHash: hash,
        fileIndex: index,
        trackers: progress.trackers,
      );
      url = restored.url;
      statsUrl = restored.statsUrl;
    } else if (progress.sourceType == 'emby') {
      final token = progress.headers['X-Emby-Token'];
      final server = MediaSourceSettings().servers
          .where((candidate) => candidate.accessToken == token)
          .firstOrNull;
      if (server == null || progress.videoId == null) {
        throw StateError('Reconnect the Emby server to resume this item.');
      }
      final client = EmbyClient(server);
      final isEpisode = progress.item.meta.toUpperCase().contains('EPISODE');
      final embyItem = EmbyLibraryItem(
        id: progress.videoId!,
        name: progress.item.title,
        type: isEpisode
            ? 'Episode'
            : progress.item.isSeries
            ? 'Series'
            : 'Movie',
        overview: progress.item.overview,
      );
      final playback = await client.beginPlayback(
        embyItem,
        startPosition: initialPosition,
      );
      try {
        await client.reportPlaybackStart(playback);
      } catch (_) {}
      url = playback.streamUri.toString();
      headers = client.headers;
      DateTime lastProgress = DateTime.fromMillisecondsSinceEpoch(0);
      onPlaybackProgress = (position, duration, paused) async {
        final now = DateTime.now();
        if (now.difference(lastProgress) < const Duration(seconds: 15)) return;
        lastProgress = now;
        await client.reportPlaybackProgress(playback, position, paused: paused);
      };
      onPlaybackStopped = (position, _) =>
          client.reportPlaybackStopped(playback, position);
    }
    if (url.isEmpty) throw StateError('The saved video source is unavailable.');
    if (!context.mounted) return;
    await Navigator.of(context, rootNavigator: true).push(
      createInstantPlayerRoute(
        PlayerPage(
          item: progress.item,
          mediaUrl: url,
          sourceHeaders: headers,
          torrentStatsUrl: statsUrl,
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
          initialPosition: progress.remoteProgress == null
              ? initialPosition
              : Duration.zero,
          initialPositionFraction: progress.remoteProgress,
          onPlaybackProgress: onPlaybackProgress,
          onPlaybackStopped: onPlaybackStopped,
        ),
      ),
    );
  } catch (error) {
    if (!context.mounted) return;
    showAppToast(context, 'Could not resume this item: $error', error: true);
  }
}
