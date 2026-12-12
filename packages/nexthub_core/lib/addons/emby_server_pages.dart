part of 'addons.dart';

class EmbyClient {
  EmbyClient(this.server);

  final EmbyServerConfig server;
  String get progressServerKey =>
      server.serverId.isEmpty ? server.url : server.serverId;

  Map<String, String> get headers => {
    'Accept': 'application/json',
    'X-Emby-Token': server.accessToken,
    'X-Emby-Authorization':
        'MediaBrowser Client="Nexthub", Device="Android", '
        'DeviceId="nexthub-android", Version="1.2"',
  };

  Uri uriFor(String path, [Map<String, String>? query]) {
    final base = Uri.parse(server.url);
    final currentPath = base.path.replaceAll(RegExp(r'/+$'), '');
    final apiPath = currentPath.endsWith('/emby')
        ? currentPath
        : '$currentPath/emby';
    return base.replace(
      path: '$apiPath/${path.replaceAll(RegExp(r'^/+'), '')}',
      queryParameters: query,
    );
  }

  Future<Map<String, dynamic>> getJson(
    String path, [
    Map<String, String>? query,
  ]) async {
    final response = await http
        .get(uriFor(path, query), headers: headers)
        .timeout(const Duration(seconds: 25));
    return _decodeResponse(response);
  }

  Future<Map<String, dynamic>> postJson(
    String path, {
    Map<String, String>? query,
    Map<String, dynamic> body = const {},
  }) async {
    final response = await http
        .post(
          uriFor(path, query),
          headers: {...headers, 'Content-Type': 'application/json'},
          body: json.encode(body),
        )
        .timeout(const Duration(seconds: 35));
    return _decodeResponse(response);
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401) {
        throw const EmbyRequestException(
          'Emby rejected the sign-in. Check the username and password.',
        );
      }
      if (response.statusCode == 404) {
        throw const EmbyRequestException(
          'Emby endpoint was not found. Check the server address.',
        );
      }
      throw EmbyRequestException('Server returned ${response.statusCode}.');
    }
    if (response.bodyBytes.isEmpty) return <String, dynamic>{};
    final decoded = json.decode(utf8.decode(response.bodyBytes));
    if (decoded is Map<String, dynamic>) return decoded;
    throw const EmbyRequestException('Emby returned an unexpected response.');
  }

  static Future<EmbyServerConfig> authenticate({
    required String url,
    required String username,
    required String password,
    required String name,
  }) async {
    final base = Uri.parse(url);
    final currentPath = base.path.replaceAll(RegExp(r'/+$'), '');
    final apiPath = currentPath.endsWith('/emby')
        ? currentPath
        : '$currentPath/emby';
    final authUri = base.replace(path: '$apiPath/Users/AuthenticateByName');
    final authHeader =
        'MediaBrowser Client="Nexthub", Device="Android", '
        'DeviceId="nexthub-android", Version="1.2"';
    final response = await http
        .post(
          authUri,
          headers: {
            'Accept': 'application/json',
            'Content-Type': 'application/json',
            'X-Emby-Authorization': authHeader,
            'Authorization': authHeader,
          },
          body: json.encode({'Username': username, 'Pw': password}),
        )
        .timeout(const Duration(seconds: 25));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      if (response.statusCode == 401 || response.statusCode == 400) {
        throw const EmbyRequestException(
          'Sign-in failed. Check the username and password.',
        );
      }
      throw EmbyRequestException(
        'Could not reach Emby (HTTP ${response.statusCode}).',
      );
    }
    final auth = json.decode(utf8.decode(response.bodyBytes));
    if (auth is! Map<String, dynamic>) {
      throw const EmbyRequestException(
        'Emby returned an invalid sign-in response.',
      );
    }
    final token = auth['AccessToken'] as String? ?? '';
    final user = auth['User'];
    final userId = user is Map<String, dynamic>
        ? user['Id']?.toString() ?? ''
        : '';
    if (token.isEmpty || userId.isEmpty) {
      throw const EmbyRequestException('Emby did not return a session token.');
    }
    var serverId = '';
    final connected = EmbyServerConfig(
      name: name,
      url: url,
      username: username,
      userId: userId,
      accessToken: token,
    );
    try {
      final info = await EmbyClient(connected).getJson('System/Info/Public');
      serverId = info['Id']?.toString() ?? '';
    } catch (_) {
      // Some reverse proxies restrict the public system-info route; the signed
      // in library can still be used without that optional server identifier.
    }
    return EmbyServerConfig(
      name: name,
      url: url,
      username: username,
      userId: userId,
      serverId: serverId,
      accessToken: token,
    );
  }

  Future<List<EmbyLibraryItem>> getItems({
    String? includeItemTypes,
    String? parentId,
    String? searchTerm,
    int startIndex = 0,
    int limit = 60,
  }) async {
    final query = <String, String>{
      'UserId': server.userId,
      'Recursive': 'true',
      'Fields':
          'Overview,Genres,People,ProviderIds,MediaSources,MediaStreams,'
          'RunTimeTicks,ProductionYear,CommunityRating,ImageTags,'
          'BackdropImageTags,OfficialRating,IndexNumber,ParentIndexNumber,'
          'UserData',
      'SortBy': 'SortName',
      'SortOrder': 'Ascending',
      'StartIndex': '$startIndex',
      'Limit': '$limit',
    };
    if (includeItemTypes != null) query['IncludeItemTypes'] = includeItemTypes;
    if (parentId != null) query['ParentId'] = parentId;
    if (searchTerm != null && searchTerm.trim().isNotEmpty) {
      query['SearchTerm'] = searchTerm.trim();
    }
    final payload = await getJson('Users/${server.userId}/Items', query);
    final items = payload['Items'];
    if (items is! List) return const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(EmbyLibraryItem.fromJson)
        .toList(growable: false);
  }

  Future<List<EmbyLibraryView>> getViews() async {
    final payload = await getJson('Users/${server.userId}/Views', {
      'UserId': server.userId,
    });
    final items = payload['Items'];
    if (items is! List) return const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map((item) {
          return EmbyLibraryView(
            id: item['Id']?.toString() ?? '',
            name: item['Name']?.toString() ?? 'Library',
          );
        })
        .where((view) => view.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<List<EmbyLibraryItem>> getSeasons(String seriesId) async {
    final payload = await getJson('Shows/$seriesId/Seasons', {
      'UserId': server.userId,
      'Fields': 'Overview,ImageTags,ProductionYear,IndexNumber,UserData',
      'SortBy': 'IndexNumber',
      'SortOrder': 'Ascending',
    });
    return _itemsFromPayload(payload);
  }

  Future<List<EmbyLibraryItem>> findSeasons(String seriesName) async {
    final matches = await getItems(
      includeItemTypes: 'Series',
      searchTerm: seriesName,
      limit: 30,
    );
    final normalized = _normalizedMediaTitle(seriesName);
    final series = matches
        .where((item) => _normalizedMediaTitle(item.name) == normalized)
        .firstOrNull;
    if (series == null) return const [];
    return getSeasons(series.id);
  }

  Future<List<EmbyLibraryItem>?> findEpisodesByName({
    required String seriesName,
    required int seasonNumber,
  }) async {
    final seasons = await findSeasons(seriesName);
    final season = seasons
        .where((item) => item.indexNumber == seasonNumber)
        .firstOrNull;
    if (season == null) return null;
    final series =
        (await getItems(
              includeItemTypes: 'Series',
              searchTerm: seriesName,
              limit: 30,
            ))
            .where(
              (item) =>
                  _normalizedMediaTitle(item.name) ==
                  _normalizedMediaTitle(seriesName),
            )
            .firstOrNull;
    if (series == null) return null;
    return getEpisodes(series.id, season.id);
  }

  Future<EmbyLibraryItem?> getItem(String itemId) async {
    final payload = await getJson('Users/${server.userId}/Items/$itemId', {
      'UserId': server.userId,
      'Fields':
          'Overview,Genres,People,ProviderIds,MediaSources,MediaStreams,'
          'RunTimeTicks,ProductionYear,CommunityRating,ImageTags,'
          'BackdropImageTags,OfficialRating,IndexNumber,ParentIndexNumber,'
          'UserData',
    });
    return payload.isEmpty ? null : EmbyLibraryItem.fromJson(payload);
  }

  Future<List<EmbyLibraryItem>> getEpisodes(
    String seriesId,
    String seasonId,
  ) async {
    final payload = await getJson('Shows/$seriesId/Episodes', {
      'UserId': server.userId,
      'SeasonId': seasonId,
      'Fields':
          'Overview,ImageTags,MediaSources,MediaStreams,RunTimeTicks,'
          'ProductionYear,IndexNumber,ParentIndexNumber,UserData',
      'SortBy': 'ParentIndexNumber,IndexNumber',
      'SortOrder': 'Ascending',
    });
    return _itemsFromPayload(payload);
  }

  Future<EmbyLibraryItem?> findMovie({
    required String title,
    String? imdbId,
    String? year,
  }) async {
    final candidates = await getItems(
      includeItemTypes: 'Movie',
      searchTerm: title,
      limit: 30,
    );
    final normalizedImdb = _normalizedImdbId(imdbId);
    if (normalizedImdb != null) {
      final byProvider = candidates.where((candidate) {
        final ids = candidate.raw['ProviderIds'];
        return ids is Map &&
            ids['Imdb']?.toString().toLowerCase() == normalizedImdb;
      }).firstOrNull;
      if (byProvider != null) return byProvider;
    }
    final normalizedTitle = _normalizedMediaTitle(title);
    final exact = candidates
        .where(
          (candidate) =>
              _normalizedMediaTitle(candidate.name) == normalizedTitle,
        )
        .toList();
    if (year != null && year.isNotEmpty) {
      final sameYear = exact
          .where((candidate) => candidate.productionYear?.toString() == year)
          .firstOrNull;
      if (sameYear != null) return sameYear;
    }
    return exact.length == 1 ? exact.first : null;
  }

  Future<EmbyLibraryItem?> findEpisode({
    required String seriesTitle,
    required int seasonNumber,
    required int episodeNumber,
    String? seriesImdbId,
    String? episodeTitle,
  }) async {
    final candidates = await getItems(
      includeItemTypes: 'Series',
      searchTerm: seriesTitle,
      limit: 30,
    );
    EmbyLibraryItem? series;
    final normalizedImdb = _normalizedImdbId(seriesImdbId);
    if (normalizedImdb != null) {
      series = candidates.where((candidate) {
        final ids = candidate.raw['ProviderIds'];
        return ids is Map &&
            ids['Imdb']?.toString().toLowerCase() == normalizedImdb;
      }).firstOrNull;
    }
    series ??= candidates
        .where(
          (candidate) =>
              _normalizedMediaTitle(candidate.name) ==
              _normalizedMediaTitle(seriesTitle),
        )
        .firstOrNull;
    if (series == null) return null;
    final seasons = await getSeasons(series.id);
    final season = seasons
        .where((candidate) => candidate.indexNumber == seasonNumber)
        .firstOrNull;
    if (season == null) return null;
    final episodes = await getEpisodes(series.id, season.id);
    final byNumber = episodes
        .where((candidate) => candidate.indexNumber == episodeNumber)
        .firstOrNull;
    if (byNumber != null) return byNumber;
    if (episodeTitle != null && episodeTitle.trim().isNotEmpty) {
      return episodes
          .where(
            (candidate) =>
                _normalizedMediaTitle(candidate.name) ==
                _normalizedMediaTitle(episodeTitle),
          )
          .firstOrNull;
    }
    return null;
  }

  List<EmbyLibraryItem> _itemsFromPayload(Map<String, dynamic> payload) {
    final items = payload['Items'];
    if (items is! List) return const [];
    return items
        .whereType<Map<String, dynamic>>()
        .map(EmbyLibraryItem.fromJson)
        .toList(growable: false);
  }

  Uri imageUri(EmbyLibraryItem item, {bool backdrop = false}) {
    final imageType = backdrop ? 'Backdrop' : 'Primary';
    final tag = backdrop
        ? (item.backdropTags.isEmpty ? '' : item.backdropTags.first)
        : item.primaryImageTag;
    final query = <String, String>{
      'maxWidth': backdrop ? '1600' : '900',
      'api_key': server.accessToken,
    };
    if (tag.isNotEmpty) query['tag'] = tag;
    return uriFor('Items/${item.id}/Images/$imageType', query);
  }

  Future<EmbyPlaybackSession> beginPlayback(
    EmbyLibraryItem item, {
    Duration startPosition = Duration.zero,
    String quality = 'original',
  }) async {
    final startTicks = startPosition.inMicroseconds * 10;
    // Harbor jellyfin-emby playback(): a quality preset below the version's
    // height/bitrate makes the server transcode; "original" direct-plays.
    final preset = embyQualityPreset(quality);
    final maxStreamingBitrate = (preset.maxBitrateKbps ?? 100000) * 1000;
    final info = await postJson(
      'Items/${item.id}/PlaybackInfo',
      query: {'UserId': server.userId},
      body: {
        'UserId': server.userId,
        'StartTimeTicks': startTicks,
        'IsPlayback': true,
        'EnableDirectPlay': true,
        'EnableDirectStream': true,
        'EnableTranscoding': true,
        'MaxStreamingBitrate': maxStreamingBitrate,
      },
    );
    final sources = info['MediaSources'];
    if (sources is! List || sources.isEmpty || sources.first is! Map) {
      throw const EmbyRequestException('Emby found no playable media source.');
    }
    final source = Map<String, dynamic>.from(sources.first as Map);
    final mediaSourceId = source['Id']?.toString() ?? '';
    if (mediaSourceId.isEmpty) {
      throw const EmbyRequestException('Emby returned no media source ID.');
    }
    final playSessionId =
        info['PlaySessionId'] as String? ??
        source['PlaySessionId'] as String? ??
        DateTime.now().microsecondsSinceEpoch.toRadixString(16);

    // Harbor versionFitsQuality: the version only direct-plays when it fits
    // the preset (or the preset is "original").
    final fits = embyVersionFitsQuality(source, quality);
    final transcodeUrl = source['TranscodingUrl']?.toString() ?? '';
    if (!fits && transcodeUrl.isNotEmpty) {
      // Emby hands back a relative transcoding url honoring
      // MaxStreamingBitrate; play it exactly like Harbor does.
      final base = Uri.parse(
        server.url.endsWith('/') ? server.url : '${server.url}/',
      );
      final resolved = base.resolve(
        transcodeUrl.replaceFirst(RegExp(r'^/+'), ''),
      );
      return EmbyPlaybackSession(
        item: item,
        mediaSourceId: mediaSourceId,
        playSessionId: playSessionId,
        streamUri: resolved,
        startPosition: startPosition,
        transcoded: true,
      );
    }
    final container = (source['Container'] as String? ?? 'mkv')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toLowerCase();
    final streamUri = uriFor(
      'Videos/${item.id}/stream.${container.isEmpty ? 'mkv' : container}',
      {
        'Static': 'true',
        'MediaSourceId': mediaSourceId,
        'PlaySessionId': playSessionId,
      },
    );
    return EmbyPlaybackSession(
      item: item,
      mediaSourceId: mediaSourceId,
      playSessionId: playSessionId,
      streamUri: streamUri,
      startPosition: startPosition,
    );
  }

  Future<void> reportPlaybackStart(EmbyPlaybackSession playback) async {
    await postJson(
      'Sessions/Playing',
      body: _sessionBody(playback, playback.startPosition),
    );
  }

  Future<void> reportPlaybackProgress(
    EmbyPlaybackSession playback,
    Duration position, {
    required bool paused,
  }) async {
    await postJson(
      'Sessions/Playing/Progress',
      body: {
        ..._sessionBody(playback, position),
        'IsPaused': paused,
        'CanSeek': true,
        'VolumeLevel': 100,
        'IsMuted': false,
      },
    );
  }

  Future<void> reportPlaybackStopped(
    EmbyPlaybackSession playback,
    Duration position,
  ) async {
    await postJson(
      'Sessions/Playing/Stopped',
      body: _sessionBody(playback, position),
    );
  }

  Map<String, dynamic> _sessionBody(
    EmbyPlaybackSession playback,
    Duration position,
  ) => {
    'ItemId': playback.item.id,
    'MediaSourceId': playback.mediaSourceId,
    'PlaySessionId': playback.playSessionId,
    'PositionTicks': position.inMicroseconds * 10,
    'PlayMethod': 'DirectStream',
    'QueueableMediaTypes': 'Video',
    'CanSeek': true,
  };
}

String? _normalizedImdbId(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  final root = value.trim().split(':').first.toLowerCase();
  return root.startsWith('tt') ? root : null;
}

String _normalizedMediaTitle(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

class EmbyRequestException implements Exception {
  const EmbyRequestException(this.message);
  final String message;
  @override
  String toString() => message;
}

class EmbyPlaybackSession {
  const EmbyPlaybackSession({
    required this.item,
    required this.mediaSourceId,
    required this.playSessionId,
    required this.streamUri,
    required this.startPosition,
    this.transcoded = false,
  });
  final EmbyLibraryItem item;
  final String mediaSourceId;
  final String playSessionId;
  final Uri streamUri;
  final Duration startPosition;

  /// Harbor MediaServerPlayback.direct: false when Emby is transcoding.
  final bool transcoded;
}

// Harbor's discovery.ts: from a typed address, the candidate origins to try
// (scheme swaps + the provider's default port) before giving up.
List<String> embyCandidateOrigins(String value) {
  final trimmed = value.trim().replaceAll(RegExp(r'/+$'), '');
  if (trimmed.isEmpty) return const [];
  final explicitScheme = RegExp(r'^[a-z][a-z\d+.-]+:\/\/').hasMatch(trimmed);
  final seed = explicitScheme ? trimmed : 'http://$trimmed';
  final parsed = Uri.tryParse(seed);
  if (parsed == null || parsed.host.isEmpty) return const [];
  final hasPort = parsed.port != 0;
  const defaultPort = 8096;
  final schemes = explicitScheme
      ? [parsed.scheme, parsed.scheme == 'http' ? 'https' : 'http']
      : ['http', 'https'];
  final out = <String>[];
  for (final scheme in schemes) {
    var origin = parsed.replace(scheme: scheme);
    out.add(_normalizeEmbyOrigin(origin.toString()));
    if (!hasPort) {
      out.add(
        _normalizeEmbyOrigin(
          origin.replace(scheme: scheme, port: defaultPort).toString(),
        ),
      );
    }
  }
  return out.toSet().toList(growable: false);
}

String _normalizeEmbyOrigin(String raw) {
  var value = raw.trim().replaceAll(RegExp(r'/+$'), '');
  if (!value.endsWith('/emby')) return value;
  return value;
}

/// Harbor discoverAndAuthenticate: try every candidate origin, keep the
/// most informative failure, return the first server that answers.
Future<EmbyServerConfig> discoverAndAuthenticateEmby({
  required String address,
  required String username,
  required String password,
  required String name,
}) async {
  final failures = <String>[];
  for (final origin in embyCandidateOrigins(address)) {
    try {
      return await EmbyClient.authenticate(
        url: origin,
        username: username,
        password: password,
        name: name,
      );
    } catch (cause) {
      failures.add('$cause');
    }
  }
  throw EmbyRequestException(
    failures.lastWhere(
      (message) => RegExp(r'HTTP \d{3}').hasMatch(message),
      orElse: () => failures.isNotEmpty
          ? failures.last
          : 'Could not find a media server at that address',
    ),
  );
}

/// Harbor discoverExistingConnection: an existing server's credentials stay;
/// find where it now answers across the candidate origins of the typed
/// address. Used when re-saving a server so a moved server (new IP, scheme
/// or port) is re-found instead of failing.
Future<String> discoverExistingEmbyOrigin(
  EmbyServerConfig existing,
  String address,
) async {
  final failures = <String>[];
  for (final origin in embyCandidateOrigins(address)) {
    try {
      final probe = EmbyServerConfig(
        name: existing.name,
        url: origin,
        username: existing.username,
        userId: existing.userId,
        serverId: existing.serverId,
        accessToken: existing.accessToken,
      );
      await EmbyClient(probe)
          .getJson('Users/${probe.userId}/Views', {'UserId': probe.userId});
      return origin;
    } catch (cause) {
      failures.add('$cause');
    }
  }
  throw EmbyRequestException(
    failures.lastWhere(
      (message) => RegExp(r'HTTP \d{3}').hasMatch(message),
      orElse: () => failures.isNotEmpty
          ? failures.last
          : 'Could not find a media server at that address',
    ),
  );
}

class EmbyServerMatch {
  const EmbyServerMatch({required this.server, required this.item});
  final EmbyServerConfig server;
  final EmbyLibraryItem item;
}

class EmbyLibraryView {
  const EmbyLibraryView({required this.id, required this.name});
  final String id;
  final String name;
}

/// Hydrates English titles/art for Emby library rows in the background.
/// Rows read [englishVersion] so they rebuild when their data lands.
Future<void> hydrateEmbyEnglish(List<EmbyLibraryItem> items) async {
  for (final item in items) {
    var tmdb = item.tmdbId;
    if (tmdb == null && item.imdbId != null) {
      final resolution = await TmdbIdentity.forItem(
        item.toMediaItem(),
        imdbHint: item.imdbId,
      );
      tmdb = resolution?.tmdbId;
    }
    if (tmdb != null)
      await TmdbEnglishCache.instance.fetch(tmdb, isSeries: item.isSeries);
  }
}

class EmbyLibraryItem {
  const EmbyLibraryItem({
    required this.id,
    required this.name,
    required this.type,
    this.overview = '',
    this.productionYear,
    this.communityRating,
    this.officialRating = '',
    this.primaryImageTag = '',
    this.backdropTags = const [],
    this.indexNumber,
    this.parentIndexNumber,
    this.userData = const {},
    this.raw = const {},
  });

  final String id;
  final String name;
  final String type;
  final String overview;
  final int? productionYear;
  final double? communityRating;
  final String officialRating;
  final String primaryImageTag;
  final List<String> backdropTags;
  final int? indexNumber;
  final int? parentIndexNumber;
  final Map<String, dynamic> userData;
  final Map<String, dynamic> raw;

  bool get isSeries => type.toLowerCase() == 'series';
  bool get isEpisode => type.toLowerCase() == 'episode';
  bool get isCollection => type.toLowerCase() == 'boxset';
  int? get tmdbId {
    final ids = raw['ProviderIds'];
    if (ids is! Map) return null;
    return int.tryParse(
      (ids['Tmdb'] ?? ids['TMDB'] ?? ids['TmdbId'])?.toString() ?? '',
    );
  }

  String? get imdbId {
    final ids = raw['ProviderIds'];
    if (ids is! Map) return null;
    final value = ids['Imdb']?.toString() ?? '';
    return value.startsWith('tt') ? value : null;
  }

  /// English display data for this item (title/art), hydrated through
  /// [TmdbEnglishCache] — the app shows English no matter what the Emby
  /// server's metadata language is.
  TmdbEnglishMeta? get english => TmdbEnglishCache.instance.get(tmdbId ?? 0);

  List<String> get genres => (raw['Genres'] as List? ?? const [])
      .whereType<String>()
      .toList(growable: false);
  int get playbackPositionTicks =>
      (userData['PlaybackPositionTicks'] as num?)?.toInt() ?? 0;
  Duration get playbackPosition =>
      Duration(microseconds: playbackPositionTicks ~/ 10);

  LocalMediaInfo get mediaInfo {
    var rawStreams = raw['MediaStreams'];
    if (rawStreams is! List) {
      final mediaSources = raw['MediaSources'];
      if (mediaSources is List && mediaSources.isNotEmpty) {
        final firstSource = mediaSources.first;
        rawStreams = firstSource is Map ? firstSource['MediaStreams'] : null;
      }
    }
    final streams = rawStreams is List
        ? rawStreams.whereType<Map>().toList(growable: false)
        : const <Map>[];
    Map? video;
    final audioTracks = <AudioTrack>[];
    final subtitleTracks = <SubtitleTrack>[];
    for (var i = 0; i < streams.length; i++) {
      final stream = streams[i];
      final type = stream['Type']?.toString().toLowerCase();
      if (type == 'video' && video == null) {
        video = stream;
      } else if (type == 'audio') {
        final index = (stream['Index'] as num?)?.toInt() ?? i;
        audioTracks.add(
          AudioTrack(
            '${index + 1}',
            stream['DisplayTitle']?.toString() ?? stream['Title']?.toString(),
            stream['Language']?.toString(),
            codec: stream['Codec']?.toString(),
            channelscount: (stream['Channels'] as num?)?.toInt(),
            samplerate: (stream['SampleRate'] as num?)?.toInt(),
            isDefault: stream['IsDefault'] == true,
          ),
        );
      } else if (type == 'subtitle') {
        final index = (stream['Index'] as num?)?.toInt() ?? i;
        subtitleTracks.add(
          SubtitleTrack(
            '${index + 1}',
            stream['DisplayTitle']?.toString() ?? stream['Title']?.toString(),
            stream['Language']?.toString(),
            codec: stream['Codec']?.toString(),
            isDefault: stream['IsDefault'] == true,
          ),
        );
      }
    }
    final height = (video?['Height'] as num?)?.toInt() ?? 0;
    final quality = height >= 2100
        ? '4K'
        : height >= 1000
        ? '1080p'
        : height >= 700
        ? '720p'
        : height >= 450
        ? '480p'
        : height > 0
        ? '${height}p'
        : 'Quality unavailable';
    return LocalMediaInfo(
      location: 'emby:$id',
      quality: quality,
      audioTracks: audioTracks,
      subtitleTracks: subtitleTracks,
    );
  }

  factory EmbyLibraryItem.fromJson(Map<String, dynamic> json) {
    final imageTags = json['ImageTags'];
    final primary = imageTags is Map<String, dynamic>
        ? imageTags['Primary'] as String? ?? ''
        : '';
    final backdrops = json['BackdropImageTags'];
    final userData = json['UserData'];
    return EmbyLibraryItem(
      id: json['Id']?.toString() ?? '',
      name: json['Name']?.toString() ?? 'Untitled',
      type: json['Type']?.toString() ?? '',
      overview: json['Overview'] as String? ?? '',
      productionYear: int.tryParse(json['ProductionYear']?.toString() ?? ''),
      communityRating: double.tryParse(
        json['CommunityRating']?.toString() ?? '',
      ),
      officialRating: json['OfficialRating'] as String? ?? '',
      primaryImageTag: primary,
      backdropTags: backdrops is List
          ? backdrops.whereType<String>().toList(growable: false)
          : const [],
      indexNumber: (json['IndexNumber'] as num?)?.toInt(),
      parentIndexNumber: (json['ParentIndexNumber'] as num?)?.toInt(),
      userData: userData is Map<String, dynamic> ? userData : const {},
      raw: json,
    );
  }

  MediaItem toMediaItem({String poster = '', String backdrop = ''}) {
    final year = productionYear == null ? '' : ' • $productionYear';
    final seasonEpisode = isEpisode && indexNumber != null
        ? ' • ${raw['SeriesName'] ?? ''} S${(parentIndexNumber ?? 0).toString().padLeft(2, '0')}E${indexNumber!.toString().padLeft(2, '0')}'
        : '';
    final kind = isEpisode
        ? 'EPISODE$seasonEpisode'
        : isSeries
        ? 'SERIES'
        : 'MOVIE';
    return MediaItem(
      id: tmdbId ?? 0,
      title: name,
      meta: '$kind$year • EMBY',
      poster: poster,
      backdrop: backdrop,
      isSeries: isSeries || isEpisode,
      overview: overview,
      rating: communityRating?.toStringAsFixed(1) ?? 'N/A',
      releaseDate:
          raw['PremiereDate']?.toString() ?? productionYear?.toString() ?? '',
      voteAverage: communityRating ?? 0,
    );
  }
}

/// Harbor hydrateLibraryMeta: details pages fetch everything from TMDB by
/// id, so an item without a Tmdb ProviderId is resolved by title search
/// (type + year) before opening. Results are cached per server item.
final Map<String, int?> _embyHydratedTmdbIds = {};

Future<int?> _resolveEmbyTmdbId(EmbyLibraryItem item) async {
  final key =
      '${item.isSeries ? 'tv' : 'movie'}:${item.name}:${item.productionYear ?? ''}';
  if (_embyHydratedTmdbIds.containsKey(key)) return _embyHydratedTmdbIds[key];
  int? resolved;
  try {
    final response = await http
        .get(
          Uri.https(
            'api.themoviedb.org',
            '/3/search/${item.isSeries ? 'tv' : 'movie'}',
            {
              'api_key': tmdbApiKey,
              'query': item.name,
              if (item.productionYear != null) 'year': '${item.productionYear}',
            },
          ),
        )
        .timeout(const Duration(seconds: 12));
    if (response.statusCode == 200) {
      final data = json.decode(response.body) as Map<String, dynamic>;
      final results = data['results'] as List? ?? const [];
      for (final node in results.whereType<Map>()) {
        final name = (node['name'] ?? node['title'])?.toString() ?? '';
        if (name.toLowerCase() == item.name.toLowerCase()) {
          resolved = (node['id'] as num?)?.toInt();
          break;
        }
      }
      resolved ??= results.isNotEmpty
          ? ((results.first as Map)['id'] as num?)?.toInt()
          : null;
    }
  } catch (_) {}
  _embyHydratedTmdbIds[key] = resolved;
  return resolved;
}

Future<void> openEmbyDetails(
  BuildContext context,
  EmbyServerConfig server,
  EmbyLibraryItem item,
) async {
  if (item.isCollection) {
    await Navigator.of(
      context,
    ).push(createSmoothRoute(EmbyItemDetailsPage(server: server, item: item)));
    return;
  }
  final client = EmbyClient(server);
  final match = EmbyServerMatch(server: server, item: item);
  var mediaItem = item.toMediaItem(
    poster: item.primaryImageTag.isEmpty
        ? ''
        : client.imageUri(item).toString(),
    backdrop: item.backdropTags.isEmpty
        ? ''
        : client.imageUri(item, backdrop: true).toString(),
  );
  // English-only display: the TMDB English title and art replace whatever
  // language the server's metadata carries.
  final englishId = mediaItem.id > 0
      ? mediaItem.id
      : (await _resolveEmbyTmdbId(item)) ?? 0;
  final english = await TmdbEnglishCache.instance.fetch(
    englishId,
    isSeries: item.isSeries,
  );
  if (english != null) {
    mediaItem = MediaItem(
      id: englishId,
      title: english.title,
      meta: mediaItem.meta,
      poster: mediaItem.poster,
      backdrop: mediaItem.backdrop,
      isSeries: mediaItem.isSeries,
      overview: mediaItem.overview,
      rating: mediaItem.rating,
      releaseDate: mediaItem.releaseDate,
      voteAverage: mediaItem.voteAverage,
      originalTitle: english.title,
    );
  }
  // No Tmdb ProviderId on the server item: resolve the TMDB id by search so
  // the details page hydrates full info (overview, cast, ratings…).
  if (english == null && mediaItem.id <= 0) {
    final resolved = await _resolveEmbyTmdbId(item);
    if (resolved != null && resolved > 0) {
      mediaItem = MediaItem(
        id: resolved,
        title: mediaItem.title,
        meta: mediaItem.meta,
        poster: mediaItem.poster,
        backdrop: mediaItem.backdrop,
        isSeries: mediaItem.isSeries,
        overview: mediaItem.overview,
        rating: mediaItem.rating,
        releaseDate: mediaItem.releaseDate,
        voteAverage: mediaItem.voteAverage,
      );
    }
  }
  final page = item.isSeries
      ? SeriesDetailsPage(series: mediaItem, embyMatch: match)
      : MovieDetailsPage(movie: mediaItem, embyMatch: match);
  await Navigator.of(context).push(createSmoothRoute(page));
}

class EmbyLibraryPage extends StatefulWidget {
  const EmbyLibraryPage({super.key, this.server});
  final EmbyServerConfig? server;
  @override
  State<EmbyLibraryPage> createState() => EmbyLibraryPageState();
}

class EmbyLibraryPageState extends State<EmbyLibraryPage> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final Map<String, List<EmbyLibraryView>> _viewsByServer = {};
  final Map<String, Future<List<EmbyLibraryView>>> _viewRequests = {};
  final Map<String, int> _offsets = {};
  final Map<String, bool> _hasMoreByServer = {};
  final Map<String, String> _errorsByServer = {};
  final List<EmbyServerMatch> _items = [];
  late final List<EmbyServerConfig> _servers;
  Timer? _searchTimer;
  int _filter = 0;
  String _serverFilter = '__all_servers__';
  String _libraryFilter = '';
  String _genreFilter = '';
  String _yearFilter = '';
  String _sortFilter = 'Title';
  String _searchTerm = '';
  bool _loading = false;
  int _generation = 0;

  String? get _includeType => switch (_filter) {
    1 => 'Movie',
    2 => 'Series',
    3 => 'BoxSet',
    _ => 'Movie,Series,BoxSet',
  };

  List<EmbyServerConfig> get _targetServers =>
      _serverFilter == '__all_servers__'
      ? _servers
      : _servers.where((server) => server.url == _serverFilter).toList();

  bool get _hasMore =>
      _targetServers.any((server) => _hasMoreByServer[server.url] ?? true);

  List<String> get _availableGenres =>
      _items.expand((entry) => entry.item.genres).toSet().toList()..sort();

  List<String> get _availableYears =>
      _items
          .map((entry) => entry.item.productionYear?.toString() ?? '')
          .where((year) => year.isNotEmpty)
          .toSet()
          .toList()
        ..sort((a, b) => b.compareTo(a));

  List<String> get _availableLibraries =>
      _targetServers
          .expand(
            (server) => _viewsByServer[server.url] ?? const <EmbyLibraryView>[],
          )
          .map((view) => view.name)
          .toSet()
          .toList()
        ..sort();

  List<EmbyServerMatch> get _visibleItems {
    final visible = _items.where((entry) {
      if (_genreFilter.isNotEmpty &&
          !entry.item.genres.contains(_genreFilter)) {
        return false;
      }
      if (_yearFilter.isNotEmpty &&
          entry.item.productionYear?.toString() != _yearFilter) {
        return false;
      }
      return true;
    }).toList();
    visible.sort((a, b) {
      switch (_sortFilter) {
        case 'Year':
          return (b.item.productionYear ?? 0).compareTo(
            a.item.productionYear ?? 0,
          );
        case 'Rating':
          return (b.item.communityRating ?? 0).compareTo(
            a.item.communityRating ?? 0,
          );
        default:
          return a.item.name.toLowerCase().compareTo(b.item.name.toLowerCase());
      }
    });
    return visible;
  }

  @override
  void initState() {
    super.initState();
    _servers = MediaSourceSettings().servers
        .where((server) => server.isConnected)
        .toList(growable: false);
    if (widget.server != null) _serverFilter = widget.server!.url;
    for (final server in _servers) {
      _hasMoreByServer[server.url] = true;
    }
    _scrollController.addListener(_checkForMore);
    unawaited(_loadMore(reset: true));
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_checkForMore)
      ..dispose();
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _checkForMore() {
    if (_scrollController.hasClients &&
        _scrollController.position.extentAfter < 700) {
      unawaited(_loadMore());
    }
  }

  Future<void> _loadMore({bool reset = false}) async {
    if ((!reset && _loading) || (!reset && !_hasMore)) return;
    final generation = reset ? ++_generation : _generation;
    if (_targetServers.isEmpty) return;
    final targets = _targetServers
        .where((server) => reset || (_hasMoreByServer[server.url] ?? true))
        .toList(growable: false);
    setState(() {
      _loading = true;
      if (reset) {
        _items.clear();
        _errorsByServer.clear();
        for (final server in _targetServers) {
          _offsets[server.url] = 0;
          _hasMoreByServer[server.url] = true;
        }
      }
    });
    try {
      final batches = await Future.wait(
        targets.map((server) async {
          try {
            final client = EmbyClient(server);
            final views = await _viewsFor(server, client);
            final view = _libraryFilter.isEmpty
                ? null
                : views
                      .where((value) => value.name == _libraryFilter)
                      .firstOrNull;
            final items = _libraryFilter.isNotEmpty && view == null
                ? const <EmbyLibraryItem>[]
                : await client.getItems(
                    includeItemTypes: _includeType,
                    parentId: view?.id,
                    searchTerm: _searchTerm,
                    startIndex: _offsets[server.url] ?? 0,
                  );
            return (server: server, items: items, error: '');
          } catch (error) {
            return (
              server: server,
              items: const <EmbyLibraryItem>[],
              error: '$error',
            );
          }
        }),
      );
      if (!mounted) return;
      if (generation != _generation) return;
      setState(() {
        for (final batch in batches) {
          if (batch.error.isNotEmpty) {
            _errorsByServer[batch.server.url] = batch.error;
            _hasMoreByServer[batch.server.url] = false;
            continue;
          }
          _items.addAll(
            batch.items.map(
              (item) => EmbyServerMatch(server: batch.server, item: item),
            ),
          );
          unawaited(hydrateEmbyEnglish(batch.items));
          _offsets[batch.server.url] =
              (_offsets[batch.server.url] ?? 0) + batch.items.length;
          _hasMoreByServer[batch.server.url] = batch.items.length == 60;
        }
      });
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  Future<List<EmbyLibraryView>> _viewsFor(
    EmbyServerConfig server,
    EmbyClient client,
  ) async {
    final cached = _viewsByServer[server.url];
    if (cached != null) return cached;
    final request = _viewRequests.putIfAbsent(server.url, client.getViews);
    try {
      final views = await request;
      _viewsByServer[server.url] = views;
      return views;
    } finally {
      _viewRequests.remove(server.url);
    }
  }

  void _changeSearch(String value) {
    _searchTimer?.cancel();
    _searchTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _searchTerm = value.trim());
      unawaited(_loadMore(reset: true));
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: backgroundColor,
    appBar: AppBar(
      title: const Text('Emby library'),
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
      actions: [
        IconButton(
          tooltip: 'Manage Emby servers',
          onPressed: () =>
              Navigator.of(context)
                  .push(createSmoothRoute(const LocalServerPage())),
          icon: const HarborIcon(HarborIcons.dns_rounded),
        ),
        IconButton(
          tooltip: 'Refresh library',
          onPressed: () => _loadMore(reset: true),
          icon: const HarborIcon(HarborIcons.refresh_rounded),
        ),
      ],
    ),
    body: Column(
      children: [
        _categoryBar(),
        _searchAndFilters(),
        Expanded(child: _buildGrid()),
      ],
    ),
  );

  Widget _categoryBar() {
    final counts = <int, int>{
      0: _items.length,
      1: _items
          .where((entry) => !entry.item.isSeries && !entry.item.isCollection)
          .length,
      2: _items.where((entry) => entry.item.isSeries).length,
      3: _items.where((entry) => entry.item.isCollection).length,
    };
    return SizedBox(
      height: 54,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 8),
        children: [
          _filterButton('All', 0, counts[0]!),
          const SizedBox(width: 8),
          _filterButton('Movies', 1, counts[1]!),
          const SizedBox(width: 8),
          _filterButton('Shows', 2, counts[2]!),
          const SizedBox(width: 8),
          _filterButton('Collections', 3, counts[3]!),
        ],
      ),
    );
  }

  Widget _searchAndFilters() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
    child: Column(
      children: [
        BpTypedField(
          controller: _searchController,
          onChanged: _changeSearch,
          decoration: InputDecoration(
            hintText: 'Search titles…',
            prefixIcon: const HarborIcon(HarborIcons.search_rounded),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _searchController.clear();
                      _changeSearch('');
                    },
                    icon: const HarborIcon(HarborIcons.close_rounded),
                  ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: .045),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: .08),
              ),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(20),
              borderSide: BorderSide(
                color: Colors.white.withValues(alpha: .08),
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
          ),
        ),
        const SizedBox(height: 9),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _dropdownFilter(
                context,
                'Server',
                _serverFilter,
                [
                  const DropdownMenuItem(
                    value: '__all_servers__',
                    child: Text('All servers'),
                  ),
                  ..._servers.map(
                    (server) => DropdownMenuItem(
                      value: server.url,
                      child: Text(server.name),
                    ),
                  ),
                ],
                (value) {
                  if (value == null || value == _serverFilter) return;
                  setState(() => _serverFilter = value);
                  unawaited(_loadMore(reset: true));
                },
              ),
              const SizedBox(width: 8),
              _dropdownFilter(
                context,
                'Library',
                _libraryFilter,
                [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All libraries'),
                  ),
                  ..._availableLibraries.map(
                    (name) => DropdownMenuItem(value: name, child: Text(name)),
                  ),
                ],
                (value) {
                  setState(() => _libraryFilter = value ?? '');
                  unawaited(_loadMore(reset: true));
                },
              ),
              const SizedBox(width: 8),
              _dropdownFilter(context, 'Genre', _genreFilter, [
                const DropdownMenuItem(value: '', child: Text('Genre')),
                ..._availableGenres.map(
                  (genre) => DropdownMenuItem(value: genre, child: Text(genre)),
                ),
              ], (value) => setState(() => _genreFilter = value ?? '')),
              const SizedBox(width: 8),
              _dropdownFilter(context, 'Year', _yearFilter, [
                const DropdownMenuItem(value: '', child: Text('Year')),
                ..._availableYears.map(
                  (year) => DropdownMenuItem(value: year, child: Text(year)),
                ),
              ], (value) => setState(() => _yearFilter = value ?? '')),
              const SizedBox(width: 8),
              _dropdownFilter(context, 'Sort', _sortFilter, const [
                DropdownMenuItem(value: 'Title', child: Text('Title')),
                DropdownMenuItem(value: 'Year', child: Text('Year')),
                DropdownMenuItem(value: 'Rating', child: Text('Rating')),
              ], (value) => setState(() => _sortFilter = value ?? 'Title')),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _dropdownFilter(
    BuildContext context,
    String label,
    String value,
    List<DropdownMenuItem<String>> items,
    ValueChanged<String?> onChanged,
  ) {
    final labels = <String, String>{
      for (final item in items)
        if (item.value != null)
          item.value!: (item.child is Text
              ? (item.child as Text).data ?? item.value!
              : item.value!),
    };
    return Builder(
      builder: (pillContext) => BouncyButton(
        scaleFactor: .97,
        onTap: () {
          unawaited(
            showHeldContextMenu<String>(
              pillContext,
              belowAnchor: true,
              items: [
                for (final entry in labels.entries)
                  SpringMenuItem(
                    entry.key,
                    entry.value,
                    entry.key == value
                        ? HarborIcons.check_rounded
                        : HarborIcons.radio_button_unchecked_rounded,
                    accent: entry.key == value,
                  ),
              ],
            ).then((selected) {
              if (selected != null) onChanged(selected);
            }),
          );
        },
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .055),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: Colors.white.withValues(alpha: .09)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                labels[value] ?? value,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(width: 4),
              HarborIcon(
                HarborIcons.keyboard_arrow_down_rounded,
                size: 15,
                color: Colors.white.withValues(alpha: .5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterButton(String label, int value, int count) => ChoiceChip(
    label: Text('$label  $count'),
    selected: _filter == value,
    onSelected: (_) {
      if (_filter == value) return;
      setState(() => _filter = value);
      unawaited(_loadMore(reset: true));
    },
    selectedColor: violetColor.withValues(alpha: .45),
    backgroundColor: Colors.white.withValues(alpha: .05),
    side: BorderSide(color: Colors.white.withValues(alpha: .08)),
  );

  Widget _buildGrid() {
    if (_errorsByServer.isNotEmpty && _items.isEmpty && !_loading) {
      final error = _errorsByServer.entries
          .map(
            (entry) =>
                '${_servers.firstWhere((server) => server.url == entry.key).name}: ${entry.value}',
          )
          .join('\n');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              HarborIcon(
                HarborIcons.cloud_off_rounded,
                color: pinkColor,
                size: 42,
              ),
              const SizedBox(height: 12),
              Text(error, textAlign: TextAlign.center),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: () => _loadMore(reset: true),
                    icon: const HarborIcon(HarborIcons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.of(context)
                            .push(createSmoothRoute(const LocalServerPage())),
                    icon: const HarborIcon(HarborIcons.dns_rounded),
                    label: const Text('Manage servers'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    if (_loading && _items.isEmpty) {
      return Center(child: CircularProgressIndicator(color: cyanColor));
    }
    if (_items.isEmpty) {
      return Center(
        child: Text(
          _servers.isEmpty
              ? 'Add an Emby server to browse its library.'
              : 'No items match these filters.',
        ),
      );
    }
    final width = MediaQuery.sizeOf(context).width;
    final count = width >= 1100
        ? 7
        : width >= 800
        ? 5
        : width >= 600
        ? 4
        : 3;
    final visibleItems = _visibleItems;
    return GridView.builder(
      controller: _scrollController,
      padding: tabletTvContentPadding(
        context,
        EdgeInsets.fromLTRB(
          16,
          4,
          16,
          tabletTvLayoutIsActive(context) ? 200 : 128,
        ),
        wideBottom: 20,
      ),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: count,
        crossAxisSpacing: 11,
        mainAxisSpacing: 15,
        childAspectRatio: .57,
      ),
      itemCount: visibleItems.length + (_hasMore || _loading ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == visibleItems.length) {
          if (_loading) {
            return const Center(
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          if (_errorsByServer.isNotEmpty) {
            return Center(
              child: IconButton(
                onPressed: _loadMore,
                icon: const HarborIcon(HarborIcons.refresh_rounded),
              ),
            );
          }
          return const SizedBox.shrink();
        }
        final entry = visibleItems[index];
        final item = entry.item;
        final client = EmbyClient(entry.server);
        return ValueListenableBuilder<int>(
          valueListenable: TmdbEnglishCache.instance.version,
          builder: (context, _, __) =>
              _embyLibraryTile(context, entry, item, client),
        );
      },
    );
  }

  Widget _embyLibraryTile(
    BuildContext context,
    EmbyServerMatch entry,
    EmbyLibraryItem item,
    EmbyClient client,
  ) {
    return BouncyButton(
      onTap: () => openEmbyDetails(context, entry.server, item),
      onLongPress: item.isSeries
          ? () => unawaited(
              showSeriesAvailabilityDialog(
                context,
                title: item.name,
                loadEpisodes: () async {
                  final result = <SeriesAvailabilityEpisode>[];
                  final seasons = await client.getSeasons(item.id);
                  for (final season in seasons) {
                    final episodes = await client.getEpisodes(
                      item.id,
                      season.id,
                    );
                    for (final episode in episodes) {
                      final info = episode.mediaInfo;
                      result.add(
                        SeriesAvailabilityEpisode(
                          season: season.indexNumber ?? 1,
                          episode: episode.indexNumber ?? 0,
                          title: episode.name,
                          source: entry.server.name,
                          quality: info.quality,
                          played: episode.userData['Played'] == true,
                        ),
                      );
                    }
                  }
                  return result;
                },
              ),
            )
          : () => unawaited(
              showMediaContextMenu(
                context,
                item.toMediaItem(
                  poster: client.imageUri(item).toString(),
                  backdrop: client.imageUri(item, backdrop: true).toString(),
                ),
                onDetails: () => openEmbyDetails(context, entry.server, item),
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _embyImageEnglish(client, item),
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .72),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .12),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HarborIcon(
                            HarborIcons.dns_rounded,
                            size: 12,
                            color: cyanColor,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            entry.server.name,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            item.english?.title ?? item.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(
            '${item.isCollection
                ? 'COLLECTION'
                : item.isSeries
                ? 'SERIES'
                : 'MOVIE'}${item.productionYear == null ? '' : ' • ${item.productionYear}'}',
            maxLines: 1,
            style: const TextStyle(color: Colors.white54, fontSize: 9),
          ),
        ],
      ),
    );
  }
}

class EmbyItemDetailsPage extends StatefulWidget {
  const EmbyItemDetailsPage({
    super.key,
    required this.server,
    required this.item,
  });
  final EmbyServerConfig server;
  final EmbyLibraryItem item;
  @override
  State<EmbyItemDetailsPage> createState() => _EmbyItemDetailsPageState();
}

class _EmbyItemDetailsPageState extends State<EmbyItemDetailsPage> {
  late final EmbyClient _client = EmbyClient(widget.server);
  List<EmbyLibraryItem> _seasons = const [];
  List<EmbyLibraryItem> _collectionItems = const [];
  bool _loadingSeasons = false;
  bool _loadingCollection = false;
  bool _launching = false;

  @override
  void initState() {
    super.initState();
    if (widget.item.isSeries) unawaited(_loadSeasons());
    if (widget.item.isCollection) unawaited(_loadCollectionItems());
  }

  Future<void> _loadSeasons() async {
    setState(() => _loadingSeasons = true);
    try {
      final seasons = await _client.getSeasons(widget.item.id);
      if (mounted) setState(() => _seasons = seasons);
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not load seasons: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _loadingSeasons = false);
    }
  }

  Future<void> _loadCollectionItems() async {
    setState(() => _loadingCollection = true);
    try {
      final items = await _client.getItems(
        parentId: widget.item.id,
        includeItemTypes: 'Movie,Series',
        limit: 100,
      );
      if (mounted) setState(() => _collectionItems = items);
    } catch (error) {
      if (mounted) {
        showAppToast(
          context,
          'Could not load this collection: $error',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _loadingCollection = false);
    }
  }

  Future<void> _play(EmbyLibraryItem item) async {
    if (_launching) return;
    setState(() => _launching = true);
    try {
      final playback = await _client.beginPlayback(
        item,
        startPosition: item.playbackPosition,
        quality: embyConnectionQuality(_client.server),
      );
      try {
        await _client.reportPlaybackStart(playback);
      } catch (_) {}
      if (!mounted) return;
      DateTime lastProgress = DateTime.fromMillisecondsSinceEpoch(0);
      await Navigator.of(context, rootNavigator: true).push(
        createInstantPlayerRoute(
          PlayerPage(
            item: item.toMediaItem(
              poster: item.primaryImageTag.isEmpty
                  ? ''
                  : _client.imageUri(item).toString(),
              backdrop: item.backdropTags.isEmpty
                  ? ''
                  : _client.imageUri(item, backdrop: true).toString(),
            ),
            mediaUrl: playback.streamUri.toString(),
            sourceHeaders: _client.headers,
            watchKey: 'emby:${_client.progressServerKey}:${item.id}',
            watchSourceType: 'emby',
            watchVideoId: item.id,
            watchFileName: item.name,
            initialPosition: item.playbackPosition,
            onPlaybackProgress: (position, duration, paused) async {
              final now = DateTime.now();
              if (now.difference(lastProgress) < const Duration(seconds: 15)) {
                return;
              }
              lastProgress = now;
              await _client.reportPlaybackProgress(
                playback,
                position,
                paused: paused,
              );
            },
            onPlaybackStopped: (position, _) =>
                _client.reportPlaybackStopped(playback, position),
          ),
        ),
      );
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not start playback: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _launching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final width = MediaQuery.sizeOf(context).width;
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    return Scaffold(
      backgroundColor: backgroundColor,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            expandedHeight: landscape ? 300 : 360,
            backgroundColor: backgroundColor,
            surfaceTintColor: Colors.transparent,
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  _embyImage(_client, item, backdrop: true),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, backgroundColor],
                        stops: [.25, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: width >= 700 ? 36 : 18,
                vertical: 10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: landscape ? 180 : 126,
                    height: landscape ? 260 : 190,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: _embyImage(_client, item),
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: TextStyle(
                            fontSize: landscape ? 30 : 25,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          [
                            item.productionYear?.toString(),
                            item.officialRating.isEmpty
                                ? null
                                : item.officialRating,
                            item.communityRating == null
                                ? null
                                : '★ ${item.communityRating!.toStringAsFixed(1)}',
                          ].whereType<String>().join('  •  '),
                          style: const TextStyle(color: Colors.white60),
                        ),
                        if (item.overview.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            item.overview,
                            maxLines: landscape ? 5 : 6,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              height: 1.45,
                            ),
                          ),
                        ],
                        if (!item.isSeries && !item.isCollection) ...[
                          const SizedBox(height: 18),
                          FilledButton.icon(
                            onPressed: _launching ? null : () => _play(item),
                            icon: _launching
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const HarborIcon(HarborUiIcons.playFilled),
                            label: Text(_launching ? 'Preparing…' : 'Play'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (item.isSeries) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
                child: Text(
                  'Seasons',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (_loadingSeasons)
              SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: cyanColor),
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: _seasons.length,
                itemBuilder: (context, index) {
                  final season = _seasons[index];
                  return ListTile(
                    leading: SizedBox(
                      width: 48,
                      height: 66,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: _embyImage(_client, season),
                      ),
                    ),
                    title: Text(season.name),
                    trailing: const HarborIcon(
                      HarborIcons.chevron_right_rounded,
                    ),
                    onTap: () => Navigator.of(context).push(
                      createSmoothRoute(
                        EmbyEpisodesPage(
                          server: widget.server,
                          series: item,
                          season: season,
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
          if (item.isCollection) ...[
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
                child: Text(
                  'Titles in this collection',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            if (_loadingCollection)
              SliverToBoxAdapter(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: CircularProgressIndicator(color: cyanColor),
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: _collectionItems.length,
                itemBuilder: (context, index) {
                  final collectionItem = _collectionItems[index];
                  return ListTile(
                    leading: SizedBox(
                      width: 48,
                      height: 66,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: _embyImage(_client, collectionItem),
                      ),
                    ),
                    title: Text(collectionItem.name),
                    subtitle: Text(
                      '${collectionItem.isSeries ? 'SERIES' : 'MOVIE'}${collectionItem.productionYear == null ? '' : ' • ${collectionItem.productionYear}'}',
                    ),
                    trailing: const HarborIcon(
                      HarborIcons.chevron_right_rounded,
                    ),
                    onTap: () => openEmbyDetails(
                      context,
                      widget.server,
                      collectionItem,
                    ),
                  );
                },
              ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }
}

class EmbyEpisodesPage extends StatefulWidget {
  const EmbyEpisodesPage({
    super.key,
    required this.server,
    required this.series,
    required this.season,
  });
  final EmbyServerConfig server;
  final EmbyLibraryItem series;
  final EmbyLibraryItem season;
  @override
  State<EmbyEpisodesPage> createState() => _EmbyEpisodesPageState();
}

class _EmbyEpisodesPageState extends State<EmbyEpisodesPage> {
  late final EmbyClient _client = EmbyClient(widget.server);
  List<EmbyLibraryItem> _episodes = const [];
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final items = await _client.getEpisodes(
        widget.series.id,
        widget.season.id,
      );
      if (mounted) setState(() => _episodes = items);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: backgroundColor,
    appBar: AppBar(
      title: Text('${widget.series.name} • ${widget.season.name}'),
      backgroundColor: backgroundColor,
      surfaceTintColor: Colors.transparent,
    ),
    body: _error != null
        ? Center(child: Text(_error!, textAlign: TextAlign.center))
        : _loading
        ? Center(child: CircularProgressIndicator(color: cyanColor))
        : _episodes.isEmpty
        ? const Center(child: Text('No episodes in this season.'))
        : ListView.separated(
            padding: tabletTvContentPadding(
              context,
              EdgeInsets.fromLTRB(
                16,
                16,
                16,
                tabletTvLayoutIsActive(context) ? 200 : 16,
              ),
              wideBottom: 20,
            ),
            itemCount: _episodes.length,
            separatorBuilder: (_, __) => const SizedBox(height: 9),
            itemBuilder: (context, index) {
              final episode = _episodes[index];
              final episodeNumber = episode.indexNumber == null
                  ? ''
                  : 'E${episode.indexNumber}';
              return Container(
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .045),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .07),
                  ),
                ),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(10),
                  leading: SizedBox(
                    width: 96,
                    height: 62,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _embyImage(_client, episode),
                    ),
                  ),
                  title: Text(
                    '$episodeNumber ${episode.name}'.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: episode.overview.isEmpty
                      ? null
                      : Text(
                          episode.overview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                  trailing: HarborIcon(
                    HarborUiIcons.playFilled,
                    color: cyanColor,
                  ),
                  onTap: () =>
                      _playEmbyEpisode(context, widget.server, episode),
                ),
              );
            },
          ),
  );
}

Future<void> _playEmbyEpisode(
  BuildContext context,
  EmbyServerConfig server,
  EmbyLibraryItem item,
) async {
  final client = EmbyClient(server);
  try {
    String? catalogVideoId;
    final episodeProviderIds = item.raw['ProviderIds'];
    if (episodeProviderIds is Map) {
      catalogVideoId = episodeProviderIds['Imdb']?.toString();
    }
    if ((catalogVideoId == null || catalogVideoId.isEmpty) &&
        item.raw['SeriesId'] != null) {
      try {
        final series = await client.getItem(item.raw['SeriesId'].toString());
        final seriesProviderIds = series?.raw['ProviderIds'];
        if (seriesProviderIds is Map) {
          final imdb = seriesProviderIds['Imdb']?.toString();
          if (imdb != null &&
              imdb.isNotEmpty &&
              item.parentIndexNumber != null &&
              item.indexNumber != null) {
            catalogVideoId =
                '$imdb:${item.parentIndexNumber}:${item.indexNumber}';
          }
        }
      } catch (_) {}
    }
    final playback = await client.beginPlayback(
      item,
      startPosition: item.playbackPosition,
    );
    try {
      await client.reportPlaybackStart(playback);
    } catch (_) {}
    if (!context.mounted) return;
    DateTime lastProgress = DateTime.fromMillisecondsSinceEpoch(0);
    await Navigator.of(context, rootNavigator: true).push(
      createInstantPlayerRoute(
        PlayerPage(
          item: item.toMediaItem(
            poster: item.primaryImageTag.isEmpty
                ? ''
                : client.imageUri(item).toString(),
            backdrop: item.backdropTags.isEmpty
                ? ''
                : client.imageUri(item, backdrop: true).toString(),
          ),
          mediaUrl: playback.streamUri.toString(),
          sourceHeaders: client.headers,
          watchKey: 'emby:${client.progressServerKey}:${item.id}',
          watchSourceType: 'emby',
          watchVideoId: item.id,
          catalogVideoId: catalogVideoId,
          watchSeriesTitle: item.raw['SeriesName']?.toString(),
          watchSeasonNumber: item.parentIndexNumber,
          watchEpisodeNumber: item.indexNumber,
          watchFileName: item.name,
          subtitleType: 'series',
          initialPosition: item.playbackPosition,
          onPlaybackProgress: (position, duration, paused) async {
            final now = DateTime.now();
            if (now.difference(lastProgress) < const Duration(seconds: 15)) {
              return;
            }
            lastProgress = now;
            await client.reportPlaybackProgress(
              playback,
              position,
              paused: paused,
            );
          },
          onPlaybackStopped: (position, _) =>
              client.reportPlaybackStopped(playback, position),
        ),
      ),
    );
  } catch (error) {
    if (context.mounted) {
      showAppToast(context, 'Could not start playback: $error', error: true);
    }
  }
}

/// English-first image for Emby rows: the TMDB art (hydrated through
/// [TmdbEnglishCache]) replaces the server's localized art once it lands.
Widget _embyImageEnglish(EmbyClient client, EmbyLibraryItem item) {
  final english = item.english;
  final art = (english?.backdrop.isNotEmpty ?? false)
      ? english!.backdrop
      : (english?.poster.isNotEmpty ?? false)
      ? english!.poster
      : null;
  if (art != null) {
    return Image.network(
      frameBuilder: harborImageFade(),
      art,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => _embyImage(client, item),
    );
  }
  return _embyImage(client, item);
}

Widget _embyImage(
  EmbyClient client,
  EmbyLibraryItem item, {
  bool backdrop = false,
}) {
  if ((!backdrop && item.primaryImageTag.isEmpty) ||
      (backdrop && item.backdropTags.isEmpty)) {
    return ColoredBox(
      color: Colors.white.withValues(alpha: .055),
      child: const Center(
        child: HarborIcon(
          HarborIcons.movie_outlined,
          color: Colors.white30,
          size: 34,
        ),
      ),
    );
  }
  return Image.network(
    frameBuilder: harborImageFade(),

    client.imageUri(item, backdrop: backdrop).toString(),
    headers: client.headers,
    fit: BoxFit.cover,
    errorBuilder: (_, __, ___) => ColoredBox(
      color: Colors.white.withValues(alpha: .055),
      child: const Center(
        child: HarborIcon(
          HarborIcons.movie_outlined,
          color: Colors.white30,
          size: 34,
        ),
      ),
    ),
  );
}
