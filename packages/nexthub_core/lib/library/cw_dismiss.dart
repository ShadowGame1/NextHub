/// Harbor's Continue Watching dismissal store, ported from cw-dismiss.ts.
///
/// A dismissal hides a Continue Watching card while keeping Harbor's rule that
/// only moving forward can bring it back: newer activity on the title, a
/// further-watched position on the same episode, or an episode ahead of the
/// one that was dismissed all lift the dismissal; a stale copy reporting an
/// earlier episode stays hidden.
///
/// Persisted in Harbor's exact checkpoint schema: `key -> number` (legacy
/// shape) or `key -> { t, v?, s?, e?, p? }` where `t` is the dismissal
/// timestamp, `v` the video id, `s`/`e` the dismissed episode, and `p` the
/// watch progress ratio at dismissal time.
part of 'library.dart';

class CwDismissal {
  const CwDismissal({
    required this.t,
    this.videoId,
    this.season,
    this.episode,
    this.progress = 0,
  });

  factory CwDismissal.fromJson(String key, dynamic value) {
    // Legacy entries are plain timestamps (strings or numbers).
    if (value is num) return CwDismissal(t: value.toInt());
    if (value is String) {
      final parsed = int.tryParse(value) ?? 0;
      return CwDismissal(t: parsed);
    }
    if (value is Map) {
      final t = value['t'];
      final pos = value['p'];
      return CwDismissal(
        t: t is num ? t.toInt() : 0,
        videoId: value['v'] is String && (value['v'] as String).isNotEmpty
            ? value['v'] as String
            : null,
        season: value['s'] is num ? (value['s'] as num).toInt() : null,
        episode: value['e'] is num ? (value['e'] as num).toInt() : null,
        progress: pos is num ? pos.toDouble() : 0,
      );
    }
    return CwDismissal(t: 0);
  }

  final int t;
  final String? videoId;
  final int? season;
  final int? episode;
  final double progress;

  Map<String, dynamic> toJson() => {
    't': t,
    if (videoId != null) 'v': videoId,
    if (season != null) 's': season,
    if (episode != null) 'e': episode,
    'p': progress,
  };
}

class CwDismissStore {
  CwDismissStore._();
  static final CwDismissStore _instance = CwDismissStore._();
  factory CwDismissStore() => _instance;

  /// Harbor: harbor.cw.dismissed.v1
  static const _preferenceKey = 'cw_dismissed_v1';

  final ValueNotifier<int> version = ValueNotifier(0);

  final Map<String, CwDismissal> _dismissed = {};
  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_preferenceKey);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        // Legacy array shape: bare ids, stamped at load time.
        final now = DateTime.now().millisecondsSinceEpoch;
        for (final v in decoded) {
          if (v is String && v.isNotEmpty) _dismissed[v] = CwDismissal(t: now);
        }
      } else if (decoded is Map) {
        decoded.forEach((key, value) {
          if (key is String && key.isNotEmpty) {
            _dismissed[key] = CwDismissal.fromJson(key, value);
          }
        });
      }
    } catch (_) {
      // Keep the store empty rather than half-read; Harbor keeps the original
      // data intact when storage is malformed.
    }
  }

  /// Harbor's episodeFromVideoId for the common `tt…:S:E` shape.
  static ({int season, int episode})? _episodeFromVideoId(String videoId) {
    final match = RegExp(r'^(?:tt\d+|tmdb[^:]*|series:[^:]*):(\d+):(\d+)')
        .firstMatch(videoId);
    if (match == null) return null;
    final season = int.tryParse(match.group(1) ?? '');
    final episode = int.tryParse(match.group(2) ?? '');
    if (season == null || episode == null) return null;
    return (season: season, episode: episode);
  }

  /// Harbor's isEpisodeAhead: a dismissal is lifted only by moving forward.
  /// An entry reporting an earlier episode — a stale tracker copy, or a
  /// sibling entry sharing the same id — is not new progress, so it stays
  /// hidden. Null means "cannot tell" and counts as ahead ( Harbor lifts it).
  static bool? _episodeAhead(
    ({int season, int episode})? current,
    ({int season, int episode})? dismissed,
  ) {
    if (current == null || dismissed == null) return null;
    if (current.season != dismissed.season) {
      return current.season > dismissed.season;
    }
    return current.episode > dismissed.episode;
  }

  static double _progressRatioOf(WatchProgressEntry entry) {
    if (entry.durationSeconds <= 0) return 0;
    return (entry.positionSeconds / entry.durationSeconds).clamp(0.0, 1.0);
  }

  /// Harbor's isDismissedCheckpoint: does a dismissal still hold for `entry`?
  bool _checkpointHolds(CwDismissal d, WatchProgressEntry entry) {
    // Newer activity from any source un-dismisses even when the video id is
    // unchanged (Harbor joins _mtime, lastWatched and its own resume time).
    if (entry.updatedAt > d.t) return false;
    final curVid = entry.videoId ?? entry.catalogVideoId ?? '';
    final dismissedVid = d.videoId ?? '';
    // Further-ahead position on the same episode un-dismisses even when its
    // timestamp predates the dismissal (dismissed after watching elsewhere).
    if (d.progress > 0 &&
        d.season != null &&
        d.episode != null &&
        entry.seasonNumber == d.season &&
        entry.episodeNumber == d.episode &&
        _progressRatioOf(entry) > d.progress + 0.01) {
      return false;
    }
    if (dismissedVid.isNotEmpty && curVid.isNotEmpty) {
      if (dismissedVid != curVid) {
        final ahead = _episodeAhead(
          _episodeFromVideoId(curVid),
          _episodeFromVideoId(dismissedVid),
        );
        if (ahead == null || ahead) return false;
      }
    } else if (d.season != null && d.episode != null) {
      final ahead = _episodeAhead(
        entry.seasonNumber != null && entry.episodeNumber != null
            ? (season: entry.seasonNumber!, episode: entry.episodeNumber!)
            : null,
        (season: d.season!, episode: d.episode!),
      );
      if (ahead == null || ahead) return false;
    }
    return true;
  }

  /// Harbor's isCwDismissed, over the entry's identity keys plus the
  /// source-scoped variants. The strongest (latest) checkpoint wins, then the
  /// checkpoint rules decide whether it still holds.
  bool isDismissed(WatchProgressEntry entry) {
    if (!_loaded || _dismissed.isEmpty) return false;
    final keys = <String>[
      ...WatchProgressManager.identityKeysFor(entry),
      for (final key in WatchProgressManager.identityKeysFor(entry))
        '${entry.sourceType}|$key',
    ];
    CwDismissal? best;
    for (final key in keys) {
      final d = _dismissed[key];
      if (d == null) continue;
      if (best == null || d.t > best.t) best = d;
    }
    if (best == null) return false;
    return _checkpointHolds(best, entry);
  }

  /// Harbor's dismissCw for a single (non-grouped) card: record the
  /// checkpoint for every identity key plus its source variants, then clear
  /// the saved position — Harbor clears the resume entry and zeroes the cloud
  /// timeOffset, so the card leaves Continue Watching with its position gone.
  Future<void> dismiss(WatchProgressEntry entry) async {
    await load();
    final now = DateTime.now().millisecondsSinceEpoch;
    final checkpoint = CwDismissal(
      t: now,
      videoId: entry.videoId ?? entry.catalogVideoId,
      season: entry.seasonNumber,
      episode: entry.episodeNumber,
      progress: _progressRatioOf(entry),
    );
    final keys = <String>[
      ...WatchProgressManager.identityKeysFor(entry),
      for (final key in WatchProgressManager.identityKeysFor(entry))
        '${entry.sourceType}|$key',
    ];
    for (final key in keys) {
      final existing = _dismissed[key];
      if (existing == null || checkpoint.t > existing.t) {
        _dismissed[key] = checkpoint;
      }
    }
    await _save();
    version.value++;
    // Harbor clears the position as part of the dismissal.
    await WatchProgressManager().remove(entry);
  }

  /// Harbor's undismissCw: lift a dismissal by id, including the id variants
  /// the store may have written (`series:`, `movie:`, `tmdb:` prefixes) and
  /// the source-scoped keys.
  Future<void> undismiss(Iterable<String> ids) async {
    await load();
    var changed = false;
    for (final raw in ids) {
      final clean = raw.replaceFirst(RegExp(r'^(series|movie|tmdb):'), '').trim();
      final variants = <String>[raw, if (clean.isNotEmpty) clean];
      for (final variant in variants) {
        final matches = _dismissed.keys
            .where(
              (key) => key == variant ||
                  key.endsWith('|$variant') ||
                  key.contains('|$variant|'),
            )
            .toList(growable: false);
        for (final key in matches) {
          if (_dismissed.remove(key) != null) changed = true;
        }
      }
    }
    if (changed) {
      await _save();
      version.value++;
    }
  }

  Future<void> _save() async {
    final preferences = await SharedPreferences.getInstance();
    final out = <String, dynamic>{};
    _dismissed.forEach((key, value) => out[key] = value.toJson());
    await preferences.setString(_preferenceKey, jsonEncode(out));
  }
}
