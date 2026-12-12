part of 'addons.dart';

/// Trakt integration (device-code auth, continue-watching playback sync and
/// scrobbling), modeled after Harbor's implementation:
/// - Login via `POST /oauth/device/code` + polling for the token. The token
///   exchange normally needs the app secret, so we use the user's own secret
///   when configured, and otherwise fall back to Harbor's public proxy.
/// - `GET /sync/playback?limit=40` feeds Continue Watching; each item is
///   converted into a [WatchProgressEntry] with a remote progress fraction and
///   imported into the local store with newer-wins semantics.
/// - `POST /scrobble/start|pause|stop` mirrors playback into the Trakt history.
class TraktSession {
  const TraktSession({
    required this.accessToken,
    required this.refreshToken,
    required this.createdAt,
    required this.expiresIn,
    this.username,
  });

  final String accessToken;
  final String refreshToken;
  final int createdAt; // seconds since epoch, from Trakt
  final int expiresIn; // seconds
  final String? username;

  bool get isExpired =>
      DateTime.now().millisecondsSinceEpoch / 1000 >= createdAt + expiresIn;

  Map<String, dynamic> toJson() => {
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'createdAt': createdAt,
    'expiresIn': expiresIn,
    if (username != null) 'username': username,
  };

  factory TraktSession.fromJson(Map<String, dynamic> json) => TraktSession(
    accessToken: json['accessToken']?.toString() ?? '',
    refreshToken: json['refreshToken']?.toString() ?? '',
    createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    expiresIn: (json['expiresIn'] as num?)?.toInt() ?? 0,
    username: json['username']?.toString(),
  );
}

enum TraktLinkState {
  idle,
  awaitingCode,
  polling,
  connecting,
  connected,
  failed,
}

class TraktDeviceCode {
  const TraktDeviceCode({
    required this.deviceCode,
    required this.userCode,
    required this.verificationUrl,
    required this.expiresIn,
    required this.pollInterval,
  });

  final String deviceCode;
  final String userCode;
  final String verificationUrl;
  final int expiresIn;
  final int pollInterval;
}

class TraktService {
  TraktService._();
  static final TraktService instance = TraktService._();

  static const _apiBase = 'https://api.trakt.tv';
  static const _defaultClientId = 'wL17DxIVWSRSKgCXLJGnRvwT2c8vUcqUtxSo5u4Mt7Q';
  static const _proxyBase = 'https://harborcommunity.site/api/trakt';

  static const _sessionKey = 'trakt_session_v2';
  static const _clientIdKey = 'trakt_client_id';
  static const _clientSecretKey = 'trakt_client_secret';
  static const _cwEnabledKey = 'trakt_cw_enabled';
  static const _scrobbleEnabledKey = 'trakt_scrobble_enabled';
  static const _idCacheKey = 'trakt_id_cache_v1';
  // Harbor's watched-keys store: the pulled /sync/history key set, with the
  // account it was pulled for and when, so a checkmark survives a reload.
  static const _watchedKeysKey = 'trakt_watched_keys_v1';
  static const _unwatchedAtKey = 'trakt_unwatched_at_v1';

  final ValueNotifier<TraktSession?> session = ValueNotifier(null);
  final ValueNotifier<TraktLinkState> linkState = ValueNotifier(
    TraktLinkState.idle,
  );
  final ValueNotifier<TraktDeviceCode?> deviceCode = ValueNotifier(null);
  final ValueNotifier<List<WatchProgressEntry>> playbackEntries = ValueNotifier(
    const [],
  );
  final ValueNotifier<bool> continueWatchingEnabled = ValueNotifier(true);
  final ValueNotifier<bool> scrobbleEnabled = ValueNotifier(true);

  // Harbor's external-watched feed: the /sync/history keys that say a title
  // was fully watched elsewhere, feeding checkmarks and CW suppression here.
  final ValueNotifier<Set<String>> watchedKeys = ValueNotifier(
    const <String>{},
  );
  // Harbor's manual-unwatched override: a local unmark must win over a
  // stale remote mark until the title moves forward again.
  final Map<String, int> unwatchedAt = {};
  DateTime? _watchedKeysAt;
  bool _watchedKeysPrewarming = false;

  bool _loaded = false;
  bool _refreshing = false;
  Timer? _pollTimer;
  Timer? _refreshTimer;
  String? _deviceCode;
  int _playbackFailures = 0;
  final Map<String, Map<String, dynamic>> _idCache = {};

  String get clientId =>
      _prefs?.getString(_clientIdKey)?.trim().isNotEmpty == true
      ? _prefs!.getString(_clientIdKey)!.trim()
      : _defaultClientId;
  String? get clientSecret {
    final value = _prefs?.getString(_clientSecretKey)?.trim();
    return value == null || value.isEmpty ? null : value;
  }

  bool get isAuthenticated => session.value != null;
  bool get continueWatchingActive =>
      isAuthenticated && continueWatchingEnabled.value;
  bool get scrobblingActive => isAuthenticated && scrobbleEnabled.value;

  SharedPreferences? _prefs;

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    _prefs = await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_sessionKey);
    if (raw != null) {
      try {
        session.value = TraktSession.fromJson(
          json.decode(raw) as Map<String, dynamic>,
        );
      } catch (_) {}
    }
    continueWatchingEnabled.value = _prefs!.getBool(_cwEnabledKey) ?? true;
    scrobbleEnabled.value = _prefs!.getBool(_scrobbleEnabledKey) ?? true;
    final cachedIds = _prefs!.getString(_idCacheKey);
    if (cachedIds != null) {
      try {
        final decoded = json.decode(cachedIds) as Map<String, dynamic>;
        decoded.forEach(
          (key, value) =>
              _idCache[key] = (value as Map).cast<String, dynamic>(),
        );
      } catch (_) {}
    }
    _restoreWatchedKeyStore();
    session.addListener(_onSessionChanged);
    _onSessionChanged();
  }

  /// Harbor peekTraktWatched: the synchronous starting point for the first
  /// paint. The async pull still runs and replaces this, so a stale copy can
  /// only delay a card, never leave it permanently wrong.
  void _restoreWatchedKeyStore() {
    try {
      final raw = _prefs?.getString(_watchedKeysKey);
      if (raw == null) return;
      final node = json.decode(raw) as Map<String, dynamic>;
      final account = node['account']?.toString();
      if (account == null ||
          account.isEmpty ||
          account != session.value?.username)
        return;
      final at = (node['at'] as num?)?.toInt() ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - at > 86400000) return;
      final keys = node['keys'];
      if (keys is! List) return;
      watchedKeys.value = keys.whereType<String>().toSet();
      _watchedKeysAt = DateTime.fromMillisecondsSinceEpoch(at);
      final unw = _prefs?.getString(_unwatchedAtKey);
      if (unw != null) {
        final decoded = json.decode(unw) as Map<String, dynamic>;
        decoded.forEach((key, value) {
          final ms = (value as num?)?.toInt();
          if (ms != null) unwatchedAt[key] = ms;
        });
      }
    } catch (_) {}
  }

  Future<void> setContinueWatchingEnabled(bool value) async {
    continueWatchingEnabled.value = value;
    await _prefs?.setBool(_cwEnabledKey, value);
    if (value) {
      unawaited(refreshPlayback());
    } else {
      playbackEntries.value = const [];
    }
  }

  Future<void> setScrobbleEnabled(bool value) async {
    scrobbleEnabled.value = value;
    await _prefs?.setBool(_scrobbleEnabledKey, value);
  }

  Future<void> saveCredentials({
    required String clientId,
    String? secret,
  }) async {
    await _prefs?.setString(_clientIdKey, clientId.trim());
    if (secret == null || secret.trim().isEmpty) {
      await _prefs?.remove(_clientSecretKey);
    } else {
      await _prefs?.setString(_clientSecretKey, secret.trim());
    }
  }

  void _onSessionChanged() {
    _pollTimer?.cancel();
    _refreshTimer?.cancel();
    _refreshTimer = null;
    if (session.value == null) {
      playbackEntries.value = const [];
      linkState.value = TraktLinkState.idle;
      return;
    }
    _scheduleRefresh();
    if (continueWatchingEnabled.value) unawaited(refreshPlayback());
    unawaited(prewarmWatchedKeys());
  }

  void _scheduleRefresh() {
    final current = session.value;
    if (current == null) return;
    final expiresAtMs = (current.createdAt + current.expiresIn) * 1000;
    // Refresh an hour before expiry, with a hard fallback check each hour.
    final delay = Duration(
      milliseconds: math.max(
        (expiresAtMs - DateTime.now().millisecondsSinceEpoch) - 3600000,
        60000,
      ),
    );
    _refreshTimer = Timer(delay, () => unawaited(_ensureFreshToken()));
  }

  Future<bool> _ensureFreshToken() async {
    final current = session.value;
    if (current == null || _refreshing) return current != null;
    final expiresAtMs = (current.createdAt + current.expiresIn) * 1000;
    if (expiresAtMs - DateTime.now().millisecondsSinceEpoch > 3600000) {
      _scheduleRefresh();
      return true;
    }
    _refreshing = true;
    try {
      final refreshed = await _exchangeRefreshToken(current.refreshToken);
      if (refreshed != null) {
        session.value = refreshed;
        await _saveSession();
        _scheduleRefresh();
        return true;
      }
      // A refused refresh ends the connection; a transport hiccup keeps it.
      await signOut();
      return false;
    } finally {
      _refreshing = false;
    }
  }

  Map<String, String> _apiHeaders({bool authed = true}) {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'trakt-api-version': '2',
      'trakt-api-key': clientId,
    };
    final token = session.value?.accessToken;
    if (authed && token != null) headers['Authorization'] = 'Bearer $token';
    return headers;
  }

  /// Returns the decoded JSON body (map or list), or null on failure.
  Future<dynamic> getJson(Uri uri, {bool authed = true}) async {
    try {
      final response = await http
          .get(uri, headers: _apiHeaders(authed: authed))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 401 && authed) {
        if (await _ensureFreshToken()) {
          final retry = await http
              .get(uri, headers: _apiHeaders(authed: authed))
              .timeout(const Duration(seconds: 15));
          if (retry.statusCode == 200) return json.decode(retry.body);
        }
        return null;
      }
      if (response.statusCode == 429) {
        final retryAfter =
            int.tryParse(response.headers['retry-after'] ?? '1') ?? 1;
        await Future<void>.delayed(Duration(seconds: retryAfter.clamp(1, 30)));
        final retry = await http
            .get(uri, headers: _apiHeaders(authed: authed))
            .timeout(const Duration(seconds: 15));
        if (retry.statusCode == 200) return json.decode(retry.body);
        return null;
      }
      if (response.statusCode == 200) {
        return json.decode(response.body);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri, {
    required Map<String, dynamic> body,
    Map<String, String>? headers,
  }) async {
    try {
      final response = await http
          .post(uri, headers: headers ?? _apiHeaders(), body: json.encode(body))
          .timeout(const Duration(seconds: 20));
      return {'status': response.statusCode, 'body': response.body};
    } catch (error) {
      return {'status': -1, 'body': '$error'};
    }
  }

  // ---------------------------------------------------------------------------
  // Device link
  // ---------------------------------------------------------------------------

  Future<bool> startDeviceLink() async {
    await load();
    if (session.value != null) return true;
    linkState.value = TraktLinkState.connecting;
    final exchange = await _postJson(
      Uri.parse('$_apiBase/oauth/device/code'),
      body: {'client_id': clientId},
      headers: const {'Content-Type': 'application/json'},
    );
    final status = exchange['status'] as int? ?? -1;
    if (status != 200) {
      linkState.value = TraktLinkState.failed;
      return false;
    }
    final data =
        json.decode(exchange['body'] as String) as Map<String, dynamic>;
    final device = TraktDeviceCode(
      deviceCode: data['device_code'].toString(),
      userCode: data['user_code'].toString(),
      verificationUrl: data['verification_url'].toString(),
      expiresIn: (data['expires_in'] as num?)?.toInt() ?? 600,
      pollInterval: (data['interval'] as num?)?.toInt() ?? 5,
    );
    _deviceCode = device.deviceCode;
    deviceCode.value = device;
    linkState.value = TraktLinkState.awaitingCode;
    _startPolling(device);
    return true;
  }

  void _startPolling(TraktDeviceCode device) {
    _pollTimer?.cancel();
    var interval = device.pollInterval;
    final deadline = DateTime.now().add(Duration(seconds: device.expiresIn));
    _pollTimer = Timer.periodic(Duration(seconds: interval), (timer) async {
      if (DateTime.now().isAfter(deadline)) {
        timer.cancel();
        linkState.value = TraktLinkState.failed;
        return;
      }
      final exchange = await _exchangeDeviceToken(device.deviceCode);
      final result = exchange['status'] as int? ?? -1;
      if (result == 200) {
        timer.cancel();
        final data =
            json.decode(exchange['body'] as String) as Map<String, dynamic>;
        final sessionValue = TraktSession(
          accessToken: data['access_token'].toString(),
          refreshToken: data['refresh_token'].toString(),
          createdAt:
              (data['created_at'] as num?)?.toInt() ??
              DateTime.now().millisecondsSinceEpoch ~/ 1000,
          expiresIn: (data['expires_in'] as num?)?.toInt() ?? 0,
        );
        linkState.value = TraktLinkState.polling;
        session.value = sessionValue;
        await _saveSession();
        final me = await getJson(Uri.parse('$_apiBase/users/me'));
        final username = me?['user']?['username']?.toString();
        if (username != null && username.isNotEmpty) {
          session.value = TraktSession(
            accessToken: sessionValue.accessToken,
            refreshToken: sessionValue.refreshToken,
            createdAt: sessionValue.createdAt,
            expiresIn: sessionValue.expiresIn,
            username: username,
          );
          await _saveSession();
        }
        linkState.value = TraktLinkState.connected;
        unawaited(refreshPlayback());
      } else if (result == 429) {
        timer.cancel();
        interval += 5;
        _pollTimer = Timer.periodic(Duration(seconds: interval), (_) {});
        // Re-arm with the slower interval by restarting the loop lazily.
        _pollTimer?.cancel();
        _pollTimer = Timer(
          Duration(seconds: interval),
          () => _startPolling(device),
        );
      } else if (result == 410 || result == 418) {
        timer.cancel();
        linkState.value = TraktLinkState.failed;
      }
      // 400 = still pending, keep polling.
    });
  }

  Future<Map<String, dynamic>> _exchangeDeviceToken(String code) async {
    final secret = clientSecret;
    if (secret != null) {
      return _postJson(
        Uri.parse('$_apiBase/oauth/device/token'),
        body: {'code': code, 'client_id': clientId, 'client_secret': secret},
      );
    }
    return _postJson(
      Uri.parse('$_proxyBase/device-token'),
      body: {'code': code},
      headers: const {'Content-Type': 'application/json'},
    );
  }

  Future<TraktSession?> _exchangeRefreshToken(String refreshToken) async {
    final secret = clientSecret;
    final Map<String, dynamic> exchange;
    if (secret != null) {
      exchange = await _postJson(
        Uri.parse('$_apiBase/oauth/token'),
        body: {
          'refresh_token': refreshToken,
          'client_id': clientId,
          'client_secret': secret,
          'grant_type': 'refresh_token',
        },
      );
    } else {
      exchange = await _postJson(
        Uri.parse('$_proxyBase/token'),
        body: {'refresh_token': refreshToken, 'grant_type': 'refresh_token'},
        headers: const {'Content-Type': 'application/json'},
      );
    }
    final status = exchange['status'] as int? ?? -1;
    if (status != 200) return null;
    try {
      final data =
          json.decode(exchange['body'] as String) as Map<String, dynamic>;
      return TraktSession(
        accessToken: data['access_token'].toString(),
        refreshToken: data['refresh_token'].toString(),
        createdAt:
            (data['created_at'] as num?)?.toInt() ??
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
        expiresIn: (data['expires_in'] as num?)?.toInt() ?? 0,
        username: session.value?.username,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> signOut() async {
    _pollTimer?.cancel();
    _refreshTimer?.cancel();
    _deviceCode = null;
    deviceCode.value = null;
    session.value = null;
    playbackEntries.value = const [];
    await _prefs?.remove(_sessionKey);
  }

  Future<void> _saveSession() async {
    final current = session.value;
    if (current == null) {
      await _prefs?.remove(_sessionKey);
    } else {
      await _prefs?.setString(_sessionKey, json.encode(current.toJson()));
    }
  }

  // ---------------------------------------------------------------------------
  // Continue watching
  // ---------------------------------------------------------------------------

  Future<void> refreshPlayback() async {
    if (!continueWatchingActive) return;
    final raw = await getJson(Uri.parse('$_apiBase/sync/playback?limit=40'));
    if (raw == null) {
      _playbackFailures += 1;
      // Keep the last successful snapshot on failures; clear only after 404.
      return;
    }
    _playbackFailures = 0;
    final list = raw is List
        ? raw
        : (raw is Map<String, dynamic>
              ? (raw['items'] as List? ?? const [])
              : const <dynamic>[]);
    final entries = <WatchProgressEntry>[];
    for (final node in list.whereType<Map<String, dynamic>>()) {
      final entry = await _playbackNodeToEntry(node);
      if (entry != null) entries.add(entry);
    }
    playbackEntries.value = entries;
    for (final entry in entries) {
      await WatchProgressManager().importRemoteEntry(entry);
    }
  }

  Future<WatchProgressEntry?> _playbackNodeToEntry(
    Map<String, dynamic> node,
  ) async {
    final progressPct = ((node['progress'] as num?)?.toDouble() ?? 0).clamp(
      0.0,
      100.0,
    );
    if (progressPct <= 1 || progressPct >= 90) return null;
    final pausedAt =
        DateTime.tryParse(node['paused_at']?.toString() ?? '')
            ?.millisecondsSinceEpoch ??
        0;
    final isEpisode = node['type'] == 'episode';
    final show = node['show'] as Map<String, dynamic>?;
    final episode = node['episode'] as Map<String, dynamic>?;
    final movie = node['movie'] as Map<String, dynamic>?;
    final showIds = show?['ids'] as Map<String, dynamic>?;
    final episodeIds = episode?['ids'] as Map<String, dynamic>?;
    final movieIds = movie?['ids'] as Map<String, dynamic>?;

    final season = (episode?['season'] as num?)?.toInt();
    final episodeNumber = (episode?['number'] as num?)?.toInt();

    final String contentTitle;
    final int? tmdbId;
    final String? imdbId;
    final int? lookupTmdbId;
    final String lookupType;
    final String? showTitle;
    if (isEpisode) {
      showTitle = show?['title']?.toString();
      contentTitle = showTitle ?? 'Untitled';
      tmdbId = (showIds?['tmdb'] as num?)?.toInt();
      imdbId = showIds?['imdb']?.toString();
      lookupTmdbId = tmdbId;
      lookupType = 'tv';
    } else {
      showTitle = null;
      contentTitle = movie?['title']?.toString() ?? 'Untitled';
      tmdbId = (movieIds?['tmdb'] as num?)?.toInt();
      imdbId = movieIds?['imdb']?.toString();
      lookupTmdbId = tmdbId;
      lookupType = 'movie';
    }

    // Resolve artwork and the canonical TMDB id through TMDB.
    int? resolvedTmdbId = lookupTmdbId;
    String poster = '';
    String backdrop = '';
    try {
      final Map<String, dynamic>? details;
      if (lookupTmdbId != null && lookupTmdbId > 0) {
        details = await getJson(
          Uri.https('api.themoviedb.org', '/3/$lookupType/$lookupTmdbId', {
            'api_key': tmdbApiKey,
          }),
          authed: false,
        );
      } else if (imdbId != null && imdbId.isNotEmpty) {
        details = await getJson(
          Uri.https('api.themoviedb.org', '/3/find/$imdbId', {
            'api_key': tmdbApiKey,
            'external_source': 'imdb_id',
          }),
          authed: false,
        );
        if (details != null) {
          final found =
              (details[lookupType == 'movie' ? 'movie_results' : 'tv_results']
                          as List? ??
                      const [])
                  .whereType<Map<String, dynamic>>()
                  .firstOrNull;
          resolvedTmdbId = (found?['id'] as num?)?.toInt();
        }
      } else {
        details = null;
      }
      if (details != null) {
        poster = details['poster_path'] == null
            ? ''
            : 'https://image.tmdb.org/t/p/w500${details['poster_path']}';
        backdrop = details['backdrop_path'] == null
            ? ''
            : 'https://image.tmdb.org/t/p/original${details['backdrop_path']}';
      }
    } catch (_) {}

    if (resolvedTmdbId == null || resolvedTmdbId <= 0) return null;
    final episodeItem = isEpisode && season != null && episodeNumber != null;
    final cardTitle = episodeItem && showTitle?.isNotEmpty == true
        ? showTitle!
        : contentTitle;
    final syntheticDurationMs = isEpisode ? 2640000 : 6300000;
    final offsetMs = (progressPct / 100 * syntheticDurationMs).round();
    final item = MediaItem(
      id: resolvedTmdbId,
      title: cardTitle,
      meta: episodeItem
          ? 'EPISODE • $cardTitle S${season.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}'
          : 'MOVIE',
      poster: poster,
      backdrop: backdrop,
      isSeries: episodeItem,
      overview: '',
      rating: '',
      releaseDate: '',
    );
    return WatchProgressEntry(
      key: 'trakt:${node['id'] ?? resolvedTmdbId}',
      item: item,
      sourceType: 'trakt',
      sourceUrl: '',
      positionSeconds: offsetMs ~/ 1000,
      durationSeconds: syntheticDurationMs ~/ 1000,
      updatedAt: pausedAt > 0
          ? pausedAt
          : DateTime.now().millisecondsSinceEpoch,
      remoteProgress: progressPct / 100,
      seriesTitle: showTitle,
      seasonNumber: episodeItem ? season : null,
      episodeNumber: episodeItem ? episodeNumber : null,
      videoId: imdbId != null && imdbId.isNotEmpty
          ? (episodeItem ? '$imdbId:$season:$episodeNumber' : imdbId)
          : null,
      catalogVideoId: imdbId != null && imdbId.isNotEmpty
          ? (episodeItem ? '$imdbId:$season:$episodeNumber' : imdbId)
          : null,
    );
  }

  // ---------------------------------------------------------------------------
  // Scrobbling
  // ---------------------------------------------------------------------------

  // ---------------------------------------------------------------------------
  // User lists — Harbor's My List submenu source.
  // ---------------------------------------------------------------------------

  /// The signed-in user's Trakt lists, for the add-to-list menu.
  Future<List<({int traktId, String name})>> fetchUserLists() async {
    if (!isAuthenticated) return const [];
    final raw = await getJson(Uri.https('api.trakt.tv', '/users/me/lists'));
    if (raw is! List) return const [];
    final lists = <({int traktId, String name})>[];
    for (final node in raw.whereType<Map<String, dynamic>>()) {
      final ids = node['ids'] as Map<String, dynamic>?;
      final traktId = (ids?['trakt'] as num?)?.toInt();
      final name = (node['name'] as String?)?.trim() ?? '';
      if (traktId != null && name.isNotEmpty) {
        lists.add((traktId: traktId, name: name));
      }
    }
    return lists;
  }

  /// The signed-in user's Trakt lists with item counts (My Lists tab).
  Future<List<({int traktId, String name, int itemCount})>>
  fetchUserListsWithCounts() async {
    if (!isAuthenticated) return const [];
    final raw = await getJson(Uri.https('api.trakt.tv', '/users/me/lists'));
    if (raw is! List) return const [];
    final lists = <({int traktId, String name, int itemCount})>[];
    for (final node in raw.whereType<Map<String, dynamic>>()) {
      final ids = node['ids'] as Map<String, dynamic>?;
      final traktId = (ids?['trakt'] as num?)?.toInt();
      final name = (node['name'] as String?)?.trim() ?? '';
      if (traktId != null && name.isNotEmpty) {
        lists.add((
          traktId: traktId,
          name: name,
          itemCount: (node['item_count'] as num?)?.toInt() ?? 0,
        ));
      }
    }
    return lists;
  }

  /// Every movie/show on one Trakt list, ready for TMDB hydration.
  Future<List<Map<String, dynamic>>> fetchListItems(int listTraktId) async {
    if (!isAuthenticated) return const [];
    final raw = await getJson(
      Uri.https('api.trakt.tv', '/users/me/lists/$listTraktId/items', {
        'extended': 'full',
      }),
    );
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  /// Adds a title to a list. Returns 'added', 'already', or 'error'.
  Future<String> addToList({
    required int listTraktId,
    required int tmdbId,
    required bool isSeries,
  }) async {
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return 'error';
    final response = await _postJson(
      Uri.https('api.trakt.tv', '/lists/$listTraktId/items/add'),
      body: {
        if (isSeries)
          'shows': [
            {'ids': ids},
          ]
        else
          'movies': [
            {'ids': ids},
          ],
      },
    );
    final status = response['status'];
    if (status != 201 && status != 200) return 'error';
    try {
      final counts =
          json.decode(response['body'] as String) as Map<String, dynamic>;
      int sum(Map<String, dynamic>? node) =>
          node?.values.fold<int>(
            0,
            (total, value) => total + ((value as num?)?.toInt() ?? 0),
          ) ??
          0;
      final addedCount = sum(counts['added'] as Map<String, dynamic>?);
      final existingCount = sum(counts['existing'] as Map<String, dynamic>?);
      if (addedCount == 0 && existingCount > 0) return 'already';
    } catch (_) {}
    return 'added';
  }

  /// Creates a private list and returns its Trakt id, like Harbor's
  /// CreateListModal.
  Future<int?> createList(String name) async {
    final response = await _postJson(
      Uri.https('api.trakt.tv', '/lists'),
      body: {'name': name, 'description': '', 'privacy': 'private'},
    );
    final status = response['status'];
    if (status != 201 && status != 200) return null;
    try {
      final node =
          json.decode(response['body'] as String) as Map<String, dynamic>;
      final ids = node['ids'] as Map<String, dynamic>?;
      return (ids?['trakt'] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _resolveTraktIds({
    required int tmdbId,
    required bool isSeries,
  }) async {
    final cacheKey = '${isSeries ? 'tv' : 'movie'}:$tmdbId';
    final cached = _idCache[cacheKey];
    if (cached != null) return cached;
    final result = await getJson(
      Uri.https('api.trakt.tv', '/search/tmdb/$tmdbId', {
        'type': isSeries ? 'show' : 'movie',
      }),
    );
    if (result is! List) return null;
    final first = result.isEmpty ? null : result.first as Map<String, dynamic>?;
    if (first == null) return null;
    final node = first[isSeries ? 'show' : 'movie'] as Map<String, dynamic>?;
    final ids = node?['ids'] as Map<String, dynamic>?;
    if (ids == null) return null;
    _idCache[cacheKey] = ids;
    unawaited(_persistIdCache());
    return ids;
  }

  Future<void> _persistIdCache() async {
    try {
      await _prefs?.setString(_idCacheKey, json.encode(_idCache));
    } catch (_) {}
  }

  /// Harbor lib/trakt/calendar.ts fetchUpcomingEpisodes: /calendars/my/shows
  /// for the next [days] days. Returns rows with first_aired + show/episode
  /// info, or an empty list when signed out / offline.
  Future<List<Map<String, dynamic>>> fetchCalendarShows({int days = 21}) async {
    if (!isAuthenticated) return const [];
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final result = await getJson(
      Uri.https('api.trakt.tv', '/calendars/my/shows/$today/$days'),
    );
    if (result is! List) return const [];
    return [
      for (final row in result)
        if (row is Map<String, dynamic>) row,
    ];
  }

  /// Harbor fetchUpcomingMovies: /calendars/my/movies for the next [days].
  Future<List<Map<String, dynamic>>> fetchCalendarMovies({
    int days = 45,
  }) async {
    if (!isAuthenticated) return const [];
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final result = await getJson(
      Uri.https('api.trakt.tv', '/calendars/my/movies/$today/$days'),
    );
    if (result is! List) return const [];
    return [
      for (final row in result)
        if (row is Map<String, dynamic>) row,
    ];
  }

  Future<bool> scrobble(
    String action, {
    required int tmdbId,
    required bool isSeries,
    int? season,
    int? episode,
    required double progressPct,
  }) async {
    if (!scrobblingActive || tmdbId <= 0) return false;
    if (await _ensureFreshToken() != true) {
      if (session.value == null) return false;
    }
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return false;
    final clamped = progressPct.clamp(0.0, 100.0);
    final body = <String, dynamic>{
      'progress': clamped,
      if (isSeries) 'show': {'ids': ids} else 'movie': {'ids': ids},
      if (isSeries && season != null && episode != null)
        'episode': {'season': season, 'number': episode},
    };
    final exchange = await _postJson(
      Uri.parse('$_apiBase/scrobble/$action'),
      body: body,
    );
    final status = exchange['status'] as int? ?? -1;
    // 409 = already recorded (fine for stop), 201/200 = recorded.
    return status == 200 ||
        status == 201 ||
        (action == 'stop' && status == 409);
  }

  // ---------------------------------------------------------------------------
  // Harbor's commit paths (resolve.ts + scrobble.ts + history.ts)
  // ---------------------------------------------------------------------------

  /// Harbor scrobble.ts send(): the outcome matters to the commit paths.
  /// "recorded" | "already-recorded" | "failed".
  Future<String> _scrobbleOutcome(
    String action, {
    required Map<String, dynamic> idsBody,
    required double progressPct,
  }) async {
    if (!scrobblingActive) return 'failed';
    if (await _ensureFreshToken() != true && session.value == null)
      return 'failed';
    final clamped = progressPct.clamp(0.0, 100.0);
    final body = <String, dynamic>{...idsBody, 'progress': clamped};
    for (var attempt = 0; attempt < 2; attempt++) {
      final exchange = await _postJson(
        Uri.parse('$_apiBase/scrobble/$action'),
        body: body,
      );
      final status = exchange['status'] as int? ?? -1;
      if (status == 200 || status == 201) return 'recorded';
      if (action == 'stop' && status == 409) return 'already-recorded';
      if (attempt == 0 && action == 'stop') {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        continue;
      }
      return 'failed';
    }
    return 'failed';
  }

  Map<String, dynamic> _scrobbleIdsBody({
    required Map<String, dynamic> ids,
    required bool isSeries,
    Map<String, dynamic>? showIds,
    Map<String, dynamic>? episodeIds,
    int? season,
    int? episode,
  }) {
    if (!isSeries)
      return {
        'movie': {'ids': ids},
      };
    if (episodeIds != null && episodeIds.isNotEmpty) {
      return showIds != null && showIds.isNotEmpty
          ? {
              'show': {'ids': showIds},
              'episode': {'ids': episodeIds},
            }
          : {
              'episode': {'ids': episodeIds},
            };
    }
    return {
      'show': {'ids': ids},
      if (season != null && episode != null)
        'episode': {'season': season, 'number': episode},
    };
  }

  /// Harbor commitPlaybackState: start/pause, with the episode-resolution
  /// fallback — when Trakt 404s the verbatim numbering, re-resolve against
  /// Trakt's catalog and resend with Trakt's own ids, or Trakt never shows
  /// "now playing" for a renumbered season.
  Future<void> commitPlaybackState(
    String action, {
    required int tmdbId,
    required bool isSeries,
    int? season,
    int? episode,
    required double progressPct,
  }) async {
    if (action == 'stop') {
      await commitWatchedEpisode(
        tmdbId: tmdbId,
        isSeries: isSeries,
        season: season,
        episode: episode,
        progressPct: progressPct,
      );
      return;
    }
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return;
    final outcome = await _scrobbleOutcome(
      action,
      idsBody: _scrobbleIdsBody(
        ids: ids,
        isSeries: isSeries,
        season: season,
        episode: episode,
      ),
      progressPct: progressPct,
    );
    if (!isSeries || outcome == 'recorded' || season == null || episode == null)
      return;
    final resolved = await resolveForMeta('tmdb:tv:$tmdbId', season, episode);
    if (!resolved.ok || resolved.episode == null) return;
    final resolvedShowIds = resolved.episode!.showIds.toJson();
    await _scrobbleOutcome(
      action,
      idsBody: _scrobbleIdsBody(
        ids: resolvedShowIds,
        isSeries: isSeries,
        season: resolved.episode!.season,
        episode: resolved.episode!.number,
      ),
      progressPct: progressPct,
    );
  }

  /// Harbor commitWatchedEpisode: the terminal write. scrobble stop first;
  /// when that fails, push the episode into history directly; when the
  /// verbatim numbering is one Trakt does not have (a merged season, or a
  /// split entry Trakt keeps under its parent show), resolve against the
  /// catalog and retry; season 0 specials resolve as movies.
  Future<bool> commitWatchedEpisode({
    required int tmdbId,
    required bool isSeries,
    int? season,
    int? episode,
    required double progressPct,
  }) async {
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return false;
    const watchedPct = 70.0;
    final direct = await _scrobbleOutcome(
      'stop',
      idsBody: _scrobbleIdsBody(
        ids: ids,
        isSeries: isSeries,
        season: season,
        episode: episode,
      ),
      progressPct: progressPct,
    );
    if (direct == 'recorded' || direct == 'already-recorded') return true;
    if (progressPct >= watchedPct &&
        await _pushWatched(
          ids: ids,
          isSeries: isSeries,
          season: season,
          episode: episode,
        )) {
      return true;
    }
    if (!isSeries || season == null || episode == null) return false;
    final resolved = await resolveForMeta('tmdb:tv:$tmdbId', season, episode);
    if (!resolved.ok || resolved.episode == null) {
      if (season == 0) {
        final movieIds = await resolveSpecialMovie(
          'tmdb:tv:$tmdbId',
          season,
          episode,
        );
        if (movieIds == null || movieIds.isEmpty) return false;
        final movieOutcome = await _scrobbleOutcome(
          'stop',
          idsBody: _scrobbleIdsBody(ids: movieIds.toJson(), isSeries: false),
          progressPct: progressPct,
        );
        if (movieOutcome == 'recorded' || movieOutcome == 'already-recorded')
          return true;
        return progressPct >= watchedPct &&
            await _pushWatched(ids: movieIds.toJson(), isSeries: false);
      }
      return false;
    }
    final resolvedShowIds = resolved.episode!.showIds.toJson();
    final retry = await _scrobbleOutcome(
      'stop',
      idsBody: _scrobbleIdsBody(
        ids: resolvedShowIds,
        isSeries: isSeries,
        season: resolved.episode!.season,
        episode: resolved.episode!.number,
      ),
      progressPct: progressPct,
    );
    if (retry == 'recorded' || retry == 'already-recorded') return true;
    return progressPct >= watchedPct &&
        await _pushWatched(
          ids: resolvedShowIds,
          isSeries: isSeries,
          season: resolved.episode!.season,
          episode: resolved.episode!.number,
        );
  }

  /// Harbor markEpisodeWatched / markTitleWatched: the "Mark watched" action
  /// writes history directly (no scrobble), with the same resolution
  /// fallback.
  Future<bool> markWatched({
    required int tmdbId,
    required bool isSeries,
    int? season,
    int? episode,
  }) async {
    if (!isAuthenticated) return false;
    if (await _ensureFreshToken() != true && session.value == null)
      return false;
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return false;
    if (await _pushWatched(
      ids: ids,
      isSeries: isSeries,
      season: season,
      episode: episode,
    )) {
      return true;
    }
    if (!isSeries || season == null || episode == null) return false;
    final resolved = await resolveForMeta('tmdb:tv:$tmdbId', season, episode);
    if (!resolved.ok || resolved.episode == null) {
      if (season == 0) {
        final movieIds = await resolveSpecialMovie(
          'tmdb:tv:$tmdbId',
          season,
          episode,
        );
        if (movieIds == null || movieIds.isEmpty) return false;
        return _pushWatched(ids: movieIds.toJson(), isSeries: false);
      }
      return false;
    }
    return _pushWatched(
      ids: resolved.episode!.showIds.toJson(),
      isSeries: isSeries,
      season: resolved.episode!.season,
      episode: resolved.episode!.number,
    );
  }

  /// Harbor history.ts pushWatched: /sync/history, the movie or
  /// shows+seasons shape.
  Future<bool> _pushWatched({
    required Map<String, dynamic> ids,
    required bool isSeries,
    int? season,
    int? episode,
  }) async {
    final body = isSeries
        ? {
            'shows': [
              {
                'ids': ids,
                if (season != null && episode != null)
                  'seasons': [
                    {
                      'number': season,
                      'episodes': [
                        {'number': episode},
                      ],
                    },
                  ],
              },
            ],
          }
        : {
            'movies': [
              {'ids': ids},
            ],
          };
    final exchange = await _postJson(
      Uri.parse('$_apiBase/sync/history'),
      body: body,
    );
    final status = exchange['status'] as int? ?? -1;
    return status == 200 || status == 201;
  }

  // ---------------------------------------------------------------------------
  // Harbor watched-keys + feed/external-watched: the /sync/history import
  // ---------------------------------------------------------------------------

  /// Harbor fetchWatchedKeySet: /sync/history?limit=1000 folded into the
  /// same key shape the watched marks read (`tmdb:<id>` for movies,
  /// `tmdb:<show>:<s>:<e>` for episodes, imdb twins for both).
  Future<Set<String>?> fetchWatchedKeySet() async {
    if (!isAuthenticated) return null;
    if (await _ensureFreshToken() != true && session.value == null) return null;
    final rows = await getJson(Uri.parse('$_apiBase/sync/history?limit=1000'));
    if (rows is! List) return null;
    final keys = <String>{};
    for (final row in rows) {
      if (row is! Map<String, dynamic>) continue;
      final type = row['type']?.toString();
      if (type == 'movie') {
        final movie = row['movie'] as Map<String, dynamic>?;
        final ids = movie?['ids'] as Map<String, dynamic>?;
        if (ids == null) continue;
        final imdb = ids['imdb']?.toString();
        final tmdb = (ids['tmdb'] as num?)?.toInt();
        if (imdb != null && imdb.startsWith('tt')) keys.add('imdb:$imdb');
        if (tmdb != null) keys.add('tmdb:$tmdb');
      } else if (type == 'episode') {
        final show = row['show'] as Map<String, dynamic>?;
        final ids = show?['ids'] as Map<String, dynamic>?;
        final episode = row['episode'] as Map<String, dynamic>?;
        final season = (episode?['season'] as num?)?.toInt();
        final number = (episode?['number'] as num?)?.toInt();
        if (ids == null || season == null || number == null) continue;
        final imdb = ids['imdb']?.toString();
        final tmdb = (ids['tmdb'] as num?)?.toInt();
        if (imdb != null && imdb.startsWith('tt'))
          keys.add('imdb:$imdb:$season:$number');
        if (tmdb != null) keys.add('tmdb:$tmdb:$season:$number');
      }
    }
    return keys;
  }

  Future<void> _persistWatchedKeyStore() async {
    try {
      final account = session.value?.username;
      if (account == null || account.isEmpty) return;
      await _prefs?.setString(
        _watchedKeysKey,
        json.encode({
          'account': account,
          'at': DateTime.now().millisecondsSinceEpoch,
          'keys': watchedKeys.value.toList(),
        }),
      );
      await _prefs?.setString(
        _unwatchedAtKey,
        json.encode({
          for (final entry in unwatchedAt.entries) entry.key: entry.value,
        }),
      );
    } catch (_) {}
  }

  /// Harbor prewarmExternalWatched: pull the history key set at startup (and
  /// after each connect), so checkmarks and CW reflect what was watched on
  /// Trakt elsewhere.
  Future<void> prewarmWatchedKeys() async {
    if (_watchedKeysPrewarming) return;
    if (!isAuthenticated) return;
    // Daily TTL, the same one peekTraktWatched enforces.
    if (_watchedKeysAt != null &&
        DateTime.now().difference(_watchedKeysAt!) < const Duration(days: 1)) {
      return;
    }
    _watchedKeysPrewarming = true;
    try {
      final keys = await fetchWatchedKeySet();
      if (keys == null) return;
      watchedKeys.value = keys;
      _watchedKeysAt = DateTime.now();
      await _persistWatchedKeyStore();
    } finally {
      _watchedKeysPrewarming = false;
    }
  }

  /// Is this title watched on Trakt elsewhere? The mark strings use the
  /// watched-mark identity key format so checkmarks read both stores.
  bool traktWatchedMark(String mark) {
    if (!isAuthenticated || watchedKeys.value.isEmpty) return false;
    final override = unwatchedAt[mark];
    if (override != null &&
        override >= (_watchedKeysAt?.millisecondsSinceEpoch ?? 0)) {
      return false;
    }
    return watchedKeys.value.contains(mark);
  }

  /// A local unmark wins over the pulled mark until the next history pull
  /// (Harbor's unwatchedAt override).
  Future<void> rememberLocalUnwatched(String mark) async {
    unwatchedAt[mark] = DateTime.now().millisecondsSinceEpoch;
    await _persistWatchedKeyStore();
  }

  // ---------------------------------------------------------------------------
  // Harbor watchlist-sync: My Box writes back to the Trakt watchlist
  // ---------------------------------------------------------------------------

  Future<String> _watchlistWrite(
    String action, {
    required int tmdbId,
    required bool isSeries,
  }) async {
    if (!isAuthenticated) return 'signed-out';
    if (await _ensureFreshToken() != true && session.value == null)
      return 'error';
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return 'error';
    final exchange = await _postJson(
      Uri.parse('$_apiBase/sync/watchlist'),
      body: {
        if (isSeries)
          'shows': [
            {'ids': ids},
          ]
        else
          'movies': [
            {'ids': ids},
          ],
      },
    );
    final status = exchange['status'] as int? ?? -1;
    return status == 200 || status == 201 ? 'synced' : 'error';
  }

  Future<bool> watchlistAdd({required int tmdbId, required bool isSeries}) =>
      _watchlistWrite(
        'add',
        tmdbId: tmdbId,
        isSeries: isSeries,
      ).then((r) => r == 'synced');

  Future<bool> watchlistRemove({
    required int tmdbId,
    required bool isSeries,
  }) async {
    if (!isAuthenticated) return false;
    if (await _ensureFreshToken() != true && session.value == null)
      return false;
    final ids = await _resolveTraktIds(tmdbId: tmdbId, isSeries: isSeries);
    if (ids == null) return false;
    final exchange = await _postJson(
      Uri.parse('$_apiBase/sync/watchlist/remove'),
      body: {
        if (isSeries)
          'shows': [
            {'ids': ids},
          ]
        else
          'movies': [
            {'ids': ids},
          ],
      },
    );
    final status = exchange['status'] as int? ?? -1;
    return status == 200 || status == 201;
  }
}
