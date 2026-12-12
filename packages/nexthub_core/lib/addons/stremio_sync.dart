part of 'addons.dart';

/// Harbor's Stremio account sync wiring: the bridges between the account
/// module (core/stremio_account.dart) and the app's watch-state stores, plus
/// the settings card (Harbor's settings/account/stremio-card.tsx +
/// auth-modal, restyled into this app's materials).
class StremioBridges {
  StremioBridges._();

  static final _tmdbImdbCache = <int, String?>{};
  static const _prefsKey = 'stremio_tmdb_imdb_map_v1';
  static Map<String, dynamic>? _prefsMap;

  /// TMDB → imdb: the bridge every Stremio cloud write needs (Stremio's
  /// canonical ids are imdb), cached like Harbor's tmdb-imdb-resolve.
  static Future<String?> tmdbImdbId(MediaItem item) async {
    if (item.id <= 0) {
      // Stremio imports can arrive with no TMDB id — resolve the identity
      // once (title search is cached) so the cloud write still lands.
      final resolution = await TmdbIdentity.forItem(item);
      final imdb = resolution?.imdbId;
      if (imdb != null && imdb.isNotEmpty) return imdb;
      return null;
    }
    final cached = _tmdbImdbCache[item.id];
    if (cached != null) return cached.isEmpty ? null : cached;
    await _loadPrefsMap();
    final stored = _prefsMap?['${item.isSeries ? 'tv' : 'movie'}:${item.id}']
        ?.toString();
    if (stored != null && stored.isNotEmpty) {
      _tmdbImdbCache[item.id] = stored;
      return stored;
    }
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/${item.isSeries ? 'tv' : 'movie'}/${item.id}/external_ids',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final node = json.decode(response.body) as Map<String, dynamic>;
        final imdb = node['imdb_id']?.toString();
        if (imdb != null && imdb.startsWith('tt')) {
          _tmdbImdbCache[item.id] = imdb;
          _prefsMap ??= {};
          _prefsMap!['${item.isSeries ? 'tv' : 'movie'}:${item.id}'] = imdb;
          await _persistPrefsMap();
          return imdb;
        }
      }
    } catch (_) {}
    _tmdbImdbCache[item.id] = '';
    return null;
  }

  /// imdb → TMDB: the bridge the external watched marks need to match
  /// TMDB-sourced plays.
  static Future<int?> tmdbIdForImdb(String imdbId) async {
    final service = StremioAccountService.instance;
    final cached = service.imdbToTmdb[imdbId];
    if (cached != null) return cached;
    for (final type in const ['tv', 'movie']) {
      try {
        final response = await http
            .get(
              Uri.https('api.themoviedb.org', '/3/find/$imdbId', {
                'api_key': tmdbApiKey,
                'external_source': 'imdb_id',
              }),
            )
            .timeout(const Duration(seconds: 10));
        if (response.statusCode != 200) continue;
        final node = json.decode(response.body) as Map<String, dynamic>;
        final results = (node['${type}_results'] as List? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        if (results.isEmpty) continue;
        final tmdbId = (results.first['id'] as num?)?.toInt();
        if (tmdbId != null && tmdbId > 0) {
          service.imdbToTmdb[imdbId] = tmdbId;
          await _persistImdbMap();
          return tmdbId;
        }
      } catch (_) {}
    }
    return null;
  }

  static Future<void> _loadPrefsMap() async {
    if (_prefsMap != null) return;
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_prefsKey);
    if (raw != null) {
      try {
        _prefsMap = (json.decode(raw) as Map).cast<String, dynamic>();
      } catch (_) {
        _prefsMap = {};
      }
    } else {
      _prefsMap = {};
    }
  }

  static Future<void> _persistPrefsMap() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_prefsKey, json.encode(_prefsMap ?? {}));
  }

  static Future<void> _persistImdbMap() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      'stremio_imdb_map_v1',
      json.encode(StremioAccountService.instance.imdbToTmdb),
    );
  }

  /// Harbor's mark-watched fan-out, Stremio leg: movie → flaggedWatched,
  /// episode → the bitfield merge, with Cinemeta as the episode-list source
  /// (stremio-episode-watched.ts).
  static Future<void> setTitleWatched(
    MediaItem item, {
    int? season,
    int? episode,
    required bool on,
  }) async {
    final service = StremioAccountService.instance;
    if (!service.isSignedIn || item.id <= 0) return;
    try {
      final imdb = await tmdbImdbId(item);
      if (imdb == null) return;
      if (item.isSeries) {
        if (season == null || episode == null) return;
        final videos = await stremioCinemetaVideos(imdb);
        if (videos == null || videos.isEmpty) return;
        final localWatched = on ? {'$season:$episode'} : const <String>{};
        final localUnwatched = on ? const <String>{} : {'$season:$episode'};
        await service.setEpisodesWatched(
          imdb,
          videos: videos,
          localWatched: localWatched,
          localUnwatched: localUnwatched,
        );
      } else {
        await service.markMovieWatched(imdb, on);
      }
    } catch (_) {}
  }

  /// The local unmark override, so a stale cloud mark cannot resurrect.
  static Future<void> rememberUnwatched(
    MediaItem item, {
    int? season,
    int? episode,
  }) async {
    final service = StremioAccountService.instance;
    if (!service.isSignedIn) return;
    final imdb = await tmdbImdbId(item);
    if (imdb == null) return;
    if (item.isSeries && season != null && episode != null) {
      await service.rememberLocalUnwatched(
        'episode:series:imdb:$imdb:s$season:e$episode',
      );
      final tmdbId = await tmdbIdForImdb(imdb);
      if (tmdbId != null) {
        await service.rememberLocalUnwatched(
          'episode:series:tmdb:$tmdbId:s$season:e$episode',
        );
      }
    } else {
      await service.rememberLocalUnwatched('title:movie:imdb:$imdb');
      final tmdbId = await tmdbIdForImdb(imdb);
      if (tmdbId != null) {
        await service.rememberLocalUnwatched('title:movie:tmdb:$tmdbId');
      }
    }
  }

  /// Harbor watchlist-sync's Stremio leg: My Box add / remove lands on the
  /// Stremio library as a bookmark.
  static Future<void> setBookmark(MediaItem item, {required bool on}) async {
    final service = StremioAccountService.instance;
    if (!service.isSignedIn || item.id <= 0) return;
    try {
      final key = service.authKey!;
      final imdb = await tmdbImdbId(item);
      if (imdb == null) return;
      if (on) {
        await service.saveStremioBookmark(
          key,
          imdb,
          type: item.isSeries ? 'series' : 'movie',
          name: item.title,
          poster: item.poster.isNotEmpty ? item.poster : null,
        );
      } else {
        await service.removeStremioBookmark(key, imdb);
      }
    } catch (_) {}
  }

  /// Harbor use-stremio-sync writeLibraryItem: playback progress lands on
  /// the Stremio library item — timeOffset/duration/video_id, flagged at the
  /// credits ratio, bookmark membership preserved, the series watched field
  /// kept at the freshest of (prev, fresh layer, queued write, cloud).
  static const _stremioMinPositionSec = 6;
  static const _stremioCreditsRatio = 0.9;
  static const _stremioStubMaxSec = 150;

  static Future<void> syncPlaybackProgress(
    MediaItem item, {
    required Duration position,
    required Duration duration,
    required bool terminal,
    int? season,
    int? episode,
  }) async {
    final service = StremioAccountService.instance;
    final key = service.authKey;
    if (!service.isSignedIn || key == null || item.id <= 0) return;
    if (duration.inSeconds > 0 && duration.inSeconds < _stremioStubMaxSec)
      return;
    if (position.inSeconds < _stremioMinPositionSec) return;
    try {
      final imdb = await tmdbImdbId(item);
      if (imdb == null) return;
      final isSeries = item.isSeries && season != null && episode != null;
      final vid = isSeries ? '$imdb:$season:$episode' : imdb;
      final now = DateTime.now().toUtc().toIso8601String();
      final offsetMs = position.inMilliseconds;
      final durationMs = duration.inMilliseconds;
      final watchedRatio = durationMs > 0 ? offsetMs / durationMs : 0.0;
      final nowFlagged = durationMs > 0 && watchedRatio > _stremioCreditsRatio;
      StremioLibraryItem? base;
      try {
        base = await service.libraryGetOneStrict(key, imdb);
      } catch (_) {}
      final prevState = base;
      final prevTimeWatched = prevState?.timeWatched ?? 0;
      final prevOverall = prevState?.overallTimeWatched ?? 0;
      final prevFlagged = prevState?.flaggedWatched ?? 0;
      final prevTimes = prevState?.timesWatched ?? 0;
      final prevWatched = (prevState?.watched?.isEmpty ?? true)
          ? null
          : prevState!.watched;
      final videoChanged =
          prevState?.videoId != null && prevState!.videoId != vid;
      final meaningfulResume =
          durationMs > 0 &&
          offsetMs >= 45000 &&
          watchedRatio < _stremioCreditsRatio;
      final effPrevFlagged = videoChanged || meaningfulResume ? 0 : prevFlagged;
      // Progress saves must not undo a bookmark removal made during playback.
      var removed = base?.removed ?? true;
      var temp = base?.temp ?? true;
      if (temp && !nowFlagged && prevTimes == 0) removed = true;
      if (removed) temp = true;
      String? bestWatched;
      if (isSeries) {
        var bestMtime = base?.mtimeMs ?? 0;
        bestWatched = prevWatched;
        final queued = service.queuedWatched(imdb);
        if (queued != null &&
            queued.watched != null &&
            queued.mtime >= bestMtime) {
          bestWatched = queued.watched;
          bestMtime = queued.mtime;
        }
        final fresh = service.freshWatched[imdb];
        if (fresh != null && fresh.mtime >= bestMtime) {
          bestWatched = fresh.watched;
          bestMtime = fresh.mtime;
        }
      }
      final write = StremioLibraryItem(
        id: imdb,
        name: (base?.name.trim().isNotEmpty == true ? base!.name : item.title)
            .trim(),
        type: isSeries ? 'series' : 'movie',
        poster: item.poster.isNotEmpty ? item.poster : base?.poster,
        background: item.backdrop.isNotEmpty ? item.backdrop : base?.background,
        posterShape: base?.posterShape,
        removed: removed,
        temp: temp,
        ctime: base?.ctime ?? now,
        mtime: now,
        timeOffset: nowFlagged ? 0 : offsetMs,
        duration: durationMs,
        timeWatched: offsetMs,
        overallTimeWatched: prevOverall + (videoChanged ? prevTimeWatched : 0),
        timesWatched: nowFlagged && effPrevFlagged == 0
            ? prevTimes + 1
            : prevTimes,
        flaggedWatched: nowFlagged ? 1 : effPrevFlagged,
        videoId: vid,
        watched: bestWatched,
        lastWatched: base?.lastWatched,
        behaviorHints: base?.behaviorHints ?? const {},
      );
      await service.cloudLibraryPut(key, write);
      if (nowFlagged && !isSeries) {
        // Movies mark themselves watched at the credits ratio, the way the
        // local player's watched flow does.
        unawaited(
          TraktService.instance.commitWatchedEpisode(
            tmdbId: item.id,
            isSeries: false,
            progressPct: 100,
          ),
        );
      }
    } catch (_) {}
  }

  /// Harbor isCwMember: Stremio library items with playback progress become
  /// Continue Watching cards (movies marked watched or finished by ratio do
  /// not).
  static Future<void> importContinueWatching() async {
    final service = StremioAccountService.instance;
    if (!service.isSignedIn) return;
    try {
      final items = await service.libraryIfChanged();
      for (final i in items) {
        if (i.removed && !i.temp) continue;
        if (stremioAnimeCloudId.hasMatch(i.id)) continue;
        if (stremioIsSeriesType(i.type)
            ? (i.timeOffset > 0)
            : (i.timeOffset > 0)) {
          // An in-progress title, either type.
        } else {
          continue;
        }
        if (i.duration > 0 &&
            i.timeOffset / i.duration >= stremioCwFinishedRatio)
          continue;
        if (!stremioIsSeriesType(i.type) && stremioMovieWatched(i)) continue;
        final isSeries = stremioIsSeriesType(i.type);
        int? season;
        int? episodeNumber;
        if (isSeries && i.videoId != null) {
          final parts = i.videoId!.split(':');
          if (parts.length >= 3) {
            season = int.tryParse(parts[parts.length - 2]);
            episodeNumber = int.tryParse(parts[parts.length - 1]);
          }
        }
        final tmdbId = i.id.startsWith('tt') ? await tmdbIdForImdb(i.id) : null;
        final cardTitle = isSeries && i.name.isNotEmpty ? i.name : i.name;
        final syntheticDurationMs = isSeries ? 2640000 : 6300000;
        final item = MediaItem(
          id: tmdbId ?? 0,
          title: cardTitle,
          meta: isSeries ? 'SERIES' : 'MOVIE',
          poster: i.poster ?? '',
          backdrop: i.background ?? '',
          isSeries: isSeries,
          overview: '',
          rating: '',
          releaseDate: '',
        );
        if (i.duration <= 0) continue;
        await WatchProgressManager().importRemoteEntry(
          WatchProgressEntry(
            key:
                'stremio:${i.id}${isSeries && season != null ? ':$season:$episodeNumber' : ''}',
            item: item,
            sourceType: 'stremio',
            sourceUrl: '',
            positionSeconds: i.timeOffset ~/ 1000,
            durationSeconds: i.duration ~/ 1000 > 0
                ? i.duration ~/ 1000
                : syntheticDurationMs ~/ 1000,
            updatedAt: i.mtimeMs > 0
                ? i.mtimeMs
                : DateTime.now().millisecondsSinceEpoch,
            remoteProgress: i.duration > 0
                ? (i.timeOffset / i.duration).clamp(0.0, 1.0)
                : null,
            seriesTitle: isSeries ? i.name : null,
            seasonNumber: season,
            episodeNumber: episodeNumber,
            videoId: isSeries && season != null && episodeNumber != null
                ? '${i.id}:$season:$episodeNumber'
                : i.id,
            catalogVideoId: i.id,
          ),
        );
      }
    } catch (_) {}
  }
}

/// Harbor's Stremio account card + auth modal, restyled into this app's
/// settings materials.
class StremioAccountSection extends StatefulWidget {
  const StremioAccountSection();

  @override
  State<StremioAccountSection> createState() => _StremioAccountSectionState();
}

class _StremioAccountSectionState extends State<StremioAccountSection> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _reveal = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(StremioAccountService.instance.load());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signInEmail() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await StremioAccountService.instance.login(
        _email.text.trim(),
        _password.text,
      );
      _password.clear();
      if (mounted) showAppToast(context, 'Signed in to Stremio.');
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Sign-in failed. $error');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signInBrowser() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await StremioAccountService.instance.startBrowserAuth();
      if (mounted) showAppToast(context, 'Signed in to Stremio.');
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Sign-in failed. $error');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surfaceColor,
        title: const Text('Sign out of Stremio'),
        content: const Text(
          'Your Stremio library and watch state are kept on Stremio\'s '
          'servers; this device stops syncing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await StremioAccountService.instance.signOut();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<StremioUser?>(
      valueListenable: StremioAccountService.instance.session,
      builder: (context, user, _) {
        final signedIn = user != null;
        final maskedEmail = () {
          final email = user?.email ?? '';
          final at = email.indexOf('@');
          if (at <= 0) return email;
          final local = email.substring(0, at);
          final domain = email.substring(at);
          return '${local.substring(0, 1)}${'*' * (local.length - 1).clamp(1, 8)}$domain';
        }();
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    height: 44,
                    width: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.all(9),
                    child: HarborLogo(
                      HarborServiceLogos.stremio,
                      folder: 'brand',
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Stremio',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          signedIn
                              ? (mounted && _reveal ? user.email : maskedEmail)
                              : 'Sync your library, watch state and add-ons.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: signedIn
                                ? Colors.greenAccent
                                : Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (signedIn)
                    BouncyButton(
                      scaleFactor: .95,
                      onTap: () => setState(() => _reveal = !_reveal),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Text(
                          _reveal ? 'Hide' : 'Reveal',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  BouncyButton(
                    scaleFactor: .95,
                    onTap: signedIn ? _signOut : _signInBrowser,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: signedIn
                            ? Colors.white.withValues(alpha: .08)
                            : const Color(0xFF7B5CFF),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        signedIn ? 'Sign out' : 'Sign in',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (!signedIn) ...[
                const SizedBox(height: 14),
                Text(
                  'Sign in through your browser (works with email, Facebook and Apple accounts) or with your Stremio email.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white54,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                if (_busy)
                  const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Stremio email',
                            prefixIcon: const HarborIcon(
                              HarborIcons.people_alt_rounded,
                              size: 18,
                            ),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: .06),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _password,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          onSubmitted: (_) => unawaited(_signInEmail()),
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Password',
                            prefixIcon: const HarborIcon(
                              HarborIcons.lock_outline_rounded,
                              size: 18,
                            ),
                            filled: true,
                            fillColor: Colors.white.withValues(alpha: .06),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      BouncyButton(
                        scaleFactor: .95,
                        onTap:
                            _email.text.isNotEmpty && _password.text.isNotEmpty
                            ? () => unawaited(_signInEmail())
                            : _signInEmail,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF7B5CFF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'Sign in',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: Colors.redAccent,
                    fontSize: 11.5,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text(
                signedIn
                    ? 'Watch state syncs both ways — what you watch here lands in Stremio, and Stremio\'s marks and progress show up here.'
                    : 'Your Stremio library, add-on collection and watch history stay private to the signed-in account.',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
