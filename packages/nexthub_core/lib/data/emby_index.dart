part of 'data.dart';

// ---------------------------------------------------------------------------
// Harbor media-server index, ported from lib/media-server/*:
// - every connected Emby server is synced into a local index of movies,
//   series, seasons and episodes with their ProviderIds identity
//   (lib/media-server/jellyfin-emby.ts `normalized`)
// - the picker matches a title by tmdb/imdb identity, never by fuzzy title
//   (lib/media-server/selectors.ts `matchingServerItems` + `identityMatches`)
// - season packs and multi-episode files are resolved with the episode-span
//   parser (lib/episode-span.ts)
// ---------------------------------------------------------------------------

/// Harbor EpisodeSpan: only explicit, same-season TV notation is trusted.
class _EmbyEpisodeSpan {
  const _EmbyEpisodeSpan(this.season, this.episode, this.episodeEnd);
  final int season;
  final int episode;
  final int episodeEnd;
}

final _embySpanPatterns = <RegExp>[
  RegExp(r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})[ ._-]*e(\d{1,4})(?!\d)', caseSensitive: false),
  RegExp(r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})\s*-\s*e(\d{1,4})(?!\d)', caseSensitive: false),
  RegExp(r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})\s*-\s*(\d{1,4})(?!\d)', caseSensitive: false),
  RegExp(r'(?:^|[^a-z0-9])(\d{1,3})x(\d{1,4})\s*-\s*(\d{1,4})(?!\d)', caseSensitive: false),
];

final _embySinglePatterns = <RegExp>[
  RegExp(r'(?:^|[^a-z0-9])s(\d{1,3})[ ._-]*e(\d{1,4})(?!\d)', caseSensitive: false),
  RegExp(r'(?:^|[^a-z0-9])(\d{1,3})x(\d{1,4})(?!\d)', caseSensitive: false),
  RegExp(
    r'(?:^|[^a-z0-9])season[ ._-]*(\d{1,3})[ ._-]*(?:episode|ep)[ ._-]*(\d{1,4})(?!\d)',
    caseSensitive: false,
  ),
];

final _embyCrossSeasonSpanRe = RegExp(
  r'(?:^|[^a-z0-9])s\d{1,3}[ ._-]*e\d{1,4}\s*-\s*s\d{1,3}[ ._-]*e\d{1,4}(?!\d)',
  caseSensitive: false,
);

_EmbyEpisodeSpan? _parseEmbyEpisodeSpan(String text) {
  if (_embyCrossSeasonSpanRe.hasMatch(text)) return null;
  for (final pattern in _embySpanPatterns) {
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final season = int.tryParse(match.group(1) ?? '') ?? 0;
    final episode = int.tryParse(match.group(2) ?? '') ?? 0;
    final episodeEnd = int.tryParse(match.group(3) ?? '') ?? 0;
    if (season > 0 && episode > 0 && episodeEnd == episode + 1) {
      return _EmbyEpisodeSpan(season, episode, episodeEnd);
    }
    return null;
  }
  for (final pattern in _embySinglePatterns) {
    final match = pattern.firstMatch(text);
    if (match == null) continue;
    final season = int.tryParse(match.group(1) ?? '') ?? 0;
    final episode = int.tryParse(match.group(2) ?? '') ?? 0;
    if (season > 0 && episode > 0) {
      return _EmbyEpisodeSpan(season, episode, episode);
    }
  }
  return null;
}

/// Harbor episodeSpanContains.
bool _embySpanContains(
  Map<String, dynamic> span,
  int season,
  int episode,
) {
  final spanSeason = span['season'];
  final spanEpisode = span['episode'];
  if (spanSeason is! int || spanSeason != season) return false;
  if (spanEpisode is! int) return false;
  final episodeEnd = span['episodeEnd'];
  return episode >= spanEpisode && episode <= (episodeEnd is int ? episodeEnd : spanEpisode);
}

/// Harbor MediaIdentity: tmdb / imdb / tvdb ids plus season/episode.
class EmbyMediaIdentity {
  const EmbyMediaIdentity({
    this.tmdbId,
    this.imdbId,
    this.tvdbId,
    this.season,
    this.episode,
    this.episodeEnd,
  });

  final int? tmdbId;
  final String? imdbId;
  final int? tvdbId;
  final int? season;
  final int? episode;
  final int? episodeEnd;

  Map<String, dynamic> toJson() => {
    if (tmdbId != null) 'tmdbId': tmdbId,
    if (imdbId != null && imdbId!.isNotEmpty) 'imdbId': imdbId,
    if (tvdbId != null) 'tvdbId': tvdbId,
    if (season != null) 'season': season,
    if (episode != null) 'episode': episode,
    if (episodeEnd != null) 'episodeEnd': episodeEnd,
  };

  factory EmbyMediaIdentity.fromJson(Map<String, dynamic> json) => EmbyMediaIdentity(
    tmdbId: (json['tmdbId'] as num?)?.toInt(),
    imdbId: json['imdbId'] as String?,
    tvdbId: (json['tvdbId'] as num?)?.toInt(),
    season: (json['season'] as num?)?.toInt(),
    episode: (json['episode'] as num?)?.toInt(),
    episodeEnd: (json['episodeEnd'] as num?)?.toInt(),
  );
}

/// Harbor identityMatches: pure id equality (no fuzzy title matching).
bool _embyIdentityMatches(EmbyMediaIdentity a, EmbyMediaIdentity b) {
  final base =
      (a.tmdbId != null && a.tmdbId == b.tmdbId) ||
      (a.imdbId != null &&
          a.imdbId!.isNotEmpty &&
          a.imdbId!.toLowerCase() == b.imdbId?.toLowerCase()) ||
      (a.tvdbId != null && a.tvdbId == b.tvdbId);
  if (!base) return false;
  if (a.season != null ||
      b.season != null ||
      a.episode != null ||
      b.episode != null) {
    return a.season == b.season && a.episode == b.episode;
  }
  return true;
}

/// One playable version of an indexed item (Harbor MediaServerVersion).
class EmbyIndexVersion {
  const EmbyIndexVersion({
    required this.id,
    required this.rawSource,
    this.name,
    this.filename,
    this.season,
    this.episode,
    this.episodeEnd,
  });

  final String id;
  final String? name;
  final String? filename;
  final int? season;
  final int? episode;
  final int? episodeEnd;
  /// Trimmed Emby MediaSource payload (Id/Name/Path/Container/Size +
  /// video/audio MediaStreams) so the existing picker badge rows keep
  /// rendering exactly what they rendered with the live lookup.
  final Map<String, dynamic> rawSource;

  Map<String, dynamic> toJson() => {
    'id': id,
    if (name != null) 'name': name,
    if (filename != null) 'filename': filename,
    if (season != null) 'season': season,
    if (episode != null) 'episode': episode,
    if (episodeEnd != null) 'episodeEnd': episodeEnd,
    'rawSource': rawSource,
  };

  factory EmbyIndexVersion.fromJson(Map<String, dynamic> json) => EmbyIndexVersion(
    id: json['id']?.toString() ?? '',
    name: json['name'] as String?,
    filename: json['filename'] as String?,
    season: (json['season'] as num?)?.toInt(),
    episode: (json['episode'] as num?)?.toInt(),
    episodeEnd: (json['episodeEnd'] as num?)?.toInt(),
    rawSource: json['rawSource'] is Map<String, dynamic>
        ? Map<String, dynamic>.from(json['rawSource'] as Map)
        : const {},
  );
}

/// One indexed title on one server (Harbor MediaServerItem).
/// Requests the home Library tab to switch to a given tab key (Harbor's
/// post-connect destination: a freshly connected server lands in the
/// library's Media servers tab, not the old page).
final ValueNotifier<String?> libraryTabRequestNotifier = ValueNotifier(null);

class EmbyIndexItem {
  const EmbyIndexItem({
    required this.connectionId,
    required this.libraryId,
    required this.libraryName,
    required this.itemId,
    required this.kind,
    required this.title,
    required this.identity,
    this.parentId,
    this.year,
    this.posterTag,
    this.playbackPositionTicks = 0,
    this.versions = const [],
  });

  final String connectionId;
  final String libraryId;
  final String libraryName;
  final String itemId;
  /// 'movie' | 'series' | 'season' | 'episode'
  final String kind;
  final String title;
  final EmbyMediaIdentity identity;
  final String? parentId;
  final int? year;
  final String? posterTag;
  final int playbackPositionTicks;
  final List<EmbyIndexVersion> versions;

  Map<String, dynamic> toJson() => {
    'connectionId': connectionId,
    'libraryId': libraryId,
    'libraryName': libraryName,
    'itemId': itemId,
    'kind': kind,
    'title': title,
    'identity': identity.toJson(),
    if (parentId != null) 'parentId': parentId,
    if (year != null) 'year': year,
    if (posterTag != null) 'posterTag': posterTag,
    'playbackPositionTicks': playbackPositionTicks,
    'versions': [for (final v in versions) v.toJson()],
  };

  factory EmbyIndexItem.fromJson(Map<String, dynamic> json) => EmbyIndexItem(
    connectionId: json['connectionId']?.toString() ?? '',
    libraryId: json['libraryId']?.toString() ?? '',
    libraryName: json['libraryName']?.toString() ?? '',
    itemId: json['itemId']?.toString() ?? '',
    kind: json['kind']?.toString() ?? '',
    title: json['title']?.toString() ?? 'Untitled',
    identity: json['identity'] is Map<String, dynamic>
        ? EmbyMediaIdentity.fromJson(json['identity'] as Map<String, dynamic>)
        : const EmbyMediaIdentity(),
    parentId: json['parentId'] as String?,
    year: (json['year'] as num?)?.toInt(),
    posterTag: json['posterTag'] as String?,
    playbackPositionTicks: (json['playbackPositionTicks'] as num?)?.toInt() ?? 0,
    versions: json['versions'] is List
        ? (json['versions'] as List)
              .whereType<Map<String, dynamic>>()
              .map(EmbyIndexVersion.fromJson)
              .toList(growable: false)
        : const [],
  );
}

/// Harbor normalized(): raw Emby item -> indexed item.
EmbyIndexItem? _normalizedEmbyItem(
  String connectionId,
  String libraryId,
  String libraryName,
  Map<String, dynamic> raw,
) {
  const kinds = {
    'Movie': 'movie',
    'Series': 'series',
    'Season': 'season',
    'Episode': 'episode',
  };
  final kind = kinds[raw['Type']?.toString()];
  final id = raw['Id']?.toString() ?? '';
  if (kind == null || id.isEmpty) return null;
  final ids = raw['ProviderIds'];
  final providerIds = ids is Map<String, dynamic>
      ? ids
      : ids is Map
      ? Map<String, dynamic>.from(ids)
      : const <String, dynamic>{};
  final path = raw['Path']?.toString() ?? '';
  final filename = path.isEmpty ? null : path.split(RegExp(r'[\\/]')).last;
  final hint = kind == 'episode'
      ? _parseEmbyEpisodeSpan(filename ?? raw['Name']?.toString() ?? '')
      : null;
  final season = kind == 'episode'
      ? ((raw['ParentIndexNumber'] as num?)?.toInt() ?? hint?.season)
      : null;
  final episode = kind == 'episode'
      ? ((raw['IndexNumber'] as num?)?.toInt() ?? hint?.episode)
      : null;
  final imageTags = raw['ImageTags'];
  final posterTag = imageTags is Map && imageTags['Primary'] != null
      ? imageTags['Primary'].toString()
      : null;
  final userData = raw['UserData'];
  final versions = <EmbyIndexVersion>[];
  final sources = raw['MediaSources'];
  if (sources is List) {
    for (final entry in sources) {
      if (entry is! Map) continue;
      final source = Map<String, dynamic>.from(entry);
      final streams = source['MediaStreams'] is List
          ? List<dynamic>.from(source['MediaStreams'] as List)
          : const <dynamic>[];
      final versionPath = source['Path']?.toString() ?? path;
      final versionFilename = versionPath.isEmpty
          ? filename
          : versionPath.split(RegExp(r'[\\/]')).last;
      final span = _parseEmbyEpisodeSpan(versionFilename ?? '');
      // Trimmed media source: exactly what the picker badge rows read.
      final trimmedStreams = <Map<String, dynamic>>[];
      for (final stream in streams) {
        if (stream is! Map) continue;
        final type = stream['Type']?.toString().toLowerCase() ?? '';
        if (type != 'video' && type != 'audio') continue;
        trimmedStreams.add({
          'Type': stream['Type']?.toString() ?? type,
          'Codec': stream['Codec']?.toString() ?? '',
          'DisplayTitle': stream['DisplayTitle']?.toString() ?? '',
          // Harbor's version fields read these: HDR/DV from the video range,
          // profiles and dimensions as badge/fallback inputs.
          if (type == 'video') ...{
            'VideoRangeType': stream['VideoRangeType']?.toString() ?? '',
            'VideoRange': stream['VideoRange']?.toString() ?? '',
            'Profile': stream['Profile']?.toString() ?? '',
            'Width': stream['Width'] is num ? (stream['Width'] as num).toInt() : null,
            'Height': stream['Height'] is num ? (stream['Height'] as num).toInt() : null,
          } else ...{
            'Profile': stream['Profile']?.toString() ?? '',
            'Channels': stream['Channels'] is num ? (stream['Channels'] as num).toInt() : null,
          },
        });
      }
      final trimmedSource = <String, dynamic>{
        if (source['Id'] != null) 'Id': source['Id'].toString(),
        if (source['Name'] != null) 'Name': source['Name'].toString(),
        if (versionPath.isNotEmpty) 'Path': versionPath,
        if (source['Container'] != null) 'Container': source['Container'].toString(),
        'Size': source['Size'] is num
            ? (source['Size'] as num).toInt()
            : int.tryParse(source['Size']?.toString() ?? '') ?? 0,
        'MediaStreams': trimmedStreams,
        // Harbor MediaServerVersionBadges descriptor: filename + version
        // fields (resolution / codec / profiles / HDR / DV / Atmos /
        // container) joined, so the badge parser sees exactly what Harbor
        // feeds its FormatBadge stack.
        'HarborDescriptor': _embyVersionDescriptor(
          versionFilename: versionFilename,
          container: source['Container']?.toString(),
          streams: trimmedStreams,
        ),
      };
      versions.add(EmbyIndexVersion(
        id: source['Id']?.toString() ?? id,
        name: source['Name']?.toString(),
        filename: versionFilename,
        season: span?.season,
        episode: span?.episode,
        episodeEnd: span?.episodeEnd,
        rawSource: trimmedSource,
      ));
    }
  }
  return EmbyIndexItem(
    connectionId: connectionId,
    libraryId: libraryId,
    libraryName: libraryName,
    itemId: id,
    kind: kind,
    title: raw['Name']?.toString() ?? 'Untitled',
    parentId: kind == 'episode'
        ? ((raw['SeriesId'] ?? raw['ParentId'])?.toString())
        : raw['ParentId']?.toString(),
    year: (raw['ProductionYear'] as num?)?.toInt(),
    identity: EmbyMediaIdentity(
      tmdbId: int.tryParse(providerIds['Tmdb']?.toString() ?? ''),
      imdbId: providerIds['Imdb']?.toString(),
      tvdbId: int.tryParse(providerIds['Tvdb']?.toString() ?? ''),
      season: season,
      episode: episode,
      episodeEnd: hint?.episodeEnd,
    ),
    posterTag: posterTag,
    playbackPositionTicks: userData is Map
        ? ((userData['PlaybackPositionTicks'] as num?)?.toInt() ?? 0)
        : 0,
    versions: versions,
  );
}

/// Harbor MediaServerVersionBadges descriptor: filename + version fields
/// (resolution, video codec/profile, HDR, Dolby Vision, audio codec/profile,
/// Atmos, container) joined into the string the badge parser consumes.
String _embyVersionDescriptor({
  required String? versionFilename,
  required String? container,
  required List<Map<String, dynamic>> streams,
}) {
  Map<String, dynamic>? video;
  Map<String, dynamic>? audio;
  for (final stream in streams) {
    if (video == null && stream['Type'].toString().toLowerCase() == 'video') {
      video = stream;
    }
    if (audio == null && stream['Type'].toString().toLowerCase() == 'audio') {
      audio = stream;
    }
  }
  final videoRange = (video?['VideoRangeType'] ?? video?['VideoRange'] ?? '').toString();
  final audioProfile = audio?['Profile']?.toString() ?? '';
  final audioTitle = audio?['DisplayTitle']?.toString() ?? '';
  final hasDv = RegExp(r'dovi|dolby.?vision', caseSensitive: false).hasMatch(videoRange);
  final hasHdr = RegExp('hdr', caseSensitive: false).hasMatch(videoRange);
  final hasAtmos = RegExp('atmos', caseSensitive: false).hasMatch('$audioTitle $audioProfile');
  final height = video?['Height'] as int?;
  final resolution = versionFilename == null || versionFilename.isEmpty
      ? (height != null ? '${height}p' : null)
      : (RegExp(
          r'(?:^|[^0-9a-z])(2160p|1440p|1080p|1080i|720p|576p|480p|360p|240p|4k|8k|uhd)(?:[^0-9a-z]|$)',
          caseSensitive: false,
        ).firstMatch(versionFilename)?.group(1) ??
          (height != null ? '${height}p' : null));
  return [
    versionFilename,
    resolution,
    video?['Codec']?.toString(),
    video?['Profile']?.toString(),
    hasHdr ? videoRange : null,
    hasDv ? 'Dolby Vision' : null,
    audio?['Codec']?.toString(),
    audioProfile.isEmpty ? null : audioProfile,
    hasAtmos ? 'Dolby Atmos' : null,
    container,
  ].whereType<String>().where((part) => part.isNotEmpty).join(' ');
}

// ---------------------------------------------------------------------------
// Index store (Harbor index-store.ts on IndexedDB; here on SharedPreferences).
// ---------------------------------------------------------------------------

const _embyIndexCacheKey = 'harbor.emby.server.index.v3';

Future<Map<String, dynamic>> _embyIndexStore() async {
  final prefs = await SharedPreferences.getInstance();
  final text = prefs.getString(_embyIndexCacheKey);
  if (text == null || text.isEmpty) return {};
  try {
    final decoded = json.decode(text);
    return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
  } catch (_) {
    return {};
  }
}

Future<void> _saveEmbyIndexStore(Map<String, dynamic> store) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_embyIndexCacheKey, json.encode(store));
}

/// All indexed items, optionally for one connection (Harbor mediaServerItems).
Future<List<EmbyIndexItem>> embyIndexItems({String? connectionId}) async {
  final store = await _embyIndexStore();
  final items = <EmbyIndexItem>[];
  final connections = connectionId != null
      ? {connectionId: store[connectionId]}
      : store;
  for (final entry in connections.entries) {
    final payload = entry.value;
    if (payload is! Map) continue;
    final list = Map<String, dynamic>.from(payload)['items'];
    if (list is! List) continue;
    for (final item in list) {
      if (item is! Map) continue;
      items.add(
        EmbyIndexItem.fromJson(Map<String, dynamic>.from(item)),
      );
    }
  }
  return items;
}

/// Index items for a set of connected servers.
Future<List<EmbyIndexItem>> embyIndexItemsForServers(
  List<EmbyServerConfig> servers,
) async {
  final store = await _embyIndexStore();
  final items = <EmbyIndexItem>[];
  for (final server in servers) {
    final key = server.serverId.isEmpty ? server.url : server.serverId;
    final payload = store[key];
    if (payload is! Map) continue;
    final list = Map<String, dynamic>.from(payload)['items'];
    if (list is! List) continue;
    for (final item in list) {
      if (item is! Map) continue;
      items.add(
        EmbyIndexItem.fromJson(Map<String, dynamic>.from(item)),
      );
    }
  }
  return items;
}

Future<void> _putEmbyIndexItems(
  String connectionKey,
  List<EmbyIndexItem> items, {
  List<String> deletedItemIds = const [],
}) async {
  final store = await _embyIndexStore();
  final payload = store[connectionKey] is Map<String, dynamic>
      ? Map<String, dynamic>.from(store[connectionKey] as Map)
      : <String, dynamic>{};
  final existing = <String, EmbyIndexItem>{
    for (final item in (payload['items'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => EmbyIndexItem.fromJson(Map<String, dynamic>.from(e))))
      item.itemId: item,
  };
  for (final item in items) {
    existing[item.itemId] = item;
  }
  for (final id in deletedItemIds) {
    existing.remove(id);
  }
  final syncedAt = payload['syncedAt'] is int ? payload['syncedAt'] as int : 0;
  store[connectionKey] = {
    'items': [for (final item in existing.values) item.toJson()],
    'syncedAt': syncedAt,
  };
  await _saveEmbyIndexStore(store);
}

/// Harbor mediaServerCollections: every stored collection, per connection.
Future<List<EmbyIndexCollection>> embyIndexCollections(
  List<EmbyServerConfig> servers,
) async {
  final store = await _embyIndexStore();
  final out = <EmbyIndexCollection>[];
  for (final server in servers) {
    final key = server.serverId.isEmpty ? server.url : server.serverId;
    final payload = store[key];
    if (payload is! Map) continue;
    final list = Map<String, dynamic>.from(payload)['collections'];
    if (list is! List) continue;
    for (final entry in list.whereType<Map>()) {
      out.add(
        EmbyIndexCollection(
          connectionId: key,
          collectionId: entry['id']?.toString() ?? '',
          name: entry['name']?.toString() ?? 'Untitled',
          childCount: entry['childCount'] is num
              ? (entry['childCount'] as num).toInt()
              : null,
          posterTag: entry['posterTag']?.toString(),
        ),
      );
    }
  }
  return out;
}

/// The indexed Movie/Series items of a collection, resolved live from the
/// server (Harbor's collectionItemIds + item join).
Future<List<EmbyIndexItem>> embyIndexCollectionItems(
  EmbyServerConfig server,
  String collectionId,
) async {
  final client = EmbyClient(server);
  final ids = await _embyCollectionItemIds(client, collectionId);
  final key = server.serverId.isEmpty ? server.url : server.serverId;
  final items = await embyIndexItems(connectionId: key);
  final byId = {for (final item in items) item.itemId: item};
  return [
    for (final id in ids)
      if (byId[id] != null) byId[id]!,
  ];
}

/// Harbor's per-connection lastSyncedAt for the settings panel row.
Future<int> embyIndexSyncedAt(String connectionKey) async {
  final store = await _embyIndexStore();
  final payload = store[connectionKey];
  if (payload is! Map) return 0;
  return payload['syncedAt'] is int ? payload['syncedAt'] as int : 0;
}

/// Harbor removeMediaServerItems: drops a connection's whole index payload
/// (and its syncedAt) from the store.
Future<void> removeEmbyIndexConnection(String connectionKey) async {
  final store = await _embyIndexStore();
  if (!store.containsKey(connectionKey)) return;
  store.remove(connectionKey);
  await _saveEmbyIndexStore(store);
}

/// Moves a connection's whole index payload to a new key. Used when the
/// health probe re-finds a moved server: a URL-keyed connection keeps its
/// cached titles under the new origin.
Future<void> _rekeyEmbyIndexStore(String oldKey, String newKey) async {
  if (oldKey == newKey) return;
  final store = await _embyIndexStore();
  final payload = store[oldKey];
  if (payload == null) return;
  store.remove(oldKey);
  store[newKey] = payload;
  await _saveEmbyIndexStore(store);
}

Future<void> _setEmbyIndexSyncedAt(String connectionKey, int syncedAt) async {
  final store = await _embyIndexStore();
  final payload = store[connectionKey] is Map<String, dynamic>
      ? Map<String, dynamic>.from(store[connectionKey] as Map)
      : <String, dynamic>{};
  payload['syncedAt'] = syncedAt;
  store[connectionKey] = payload;
  await _saveEmbyIndexStore(store);
}

// ---------------------------------------------------------------------------
// Sync (Harbor sync.ts + jellyfin-emby.ts `synchronize`).
// ---------------------------------------------------------------------------

final Set<String> _embyIndexSyncing = <String>{};

class EmbySyncProgress {
  const EmbySyncProgress(this.message, {this.processed, this.total});
  final String message;
  final int? processed;
  final int? total;
}

/// Harbor fetchItemsPage fields — identity + playback + versions data.
const _embyIndexFields =
    'ProviderIds,MediaSources,RunTimeTicks,DateCreated,UserData,ParentId,'
    'SeriesId,IndexNumber,ParentIndexNumber,ProductionYear,Path,ImageTags';

Future<List<({String id, String name, String? collectionType})>>
    _embyIndexLibraries(EmbyClient client) async {
  final payload = await client.getJson('Users/${client.server.userId}/Views', {
    'UserId': client.server.userId,
  });
  final items = payload['Items'];
  if (items is! List) return const [];
  return items
      .whereType<Map<String, dynamic>>()
      .map((item) => (
        id: item['Id']?.toString() ?? '',
        name: item['Name']?.toString() ?? 'Library',
        collectionType: item['CollectionType']?.toString(),
      ))
      .where((library) => library.id.isNotEmpty)
      .toList(growable: false);
}

/// Harbor MediaServerCollection: the BoxSets of a server, with child count
/// and poster tag for the Collections pill/grid.
class EmbyIndexCollection {
  const EmbyIndexCollection({
    required this.connectionId,
    required this.collectionId,
    required this.name,
    this.childCount,
    this.posterTag,
  });

  final String connectionId;
  final String collectionId;
  final String name;
  final int? childCount;
  final String? posterTag;

  String get posterUrl {
    if (posterTag == null || posterTag!.isEmpty) return '';
    final connection = _embyServerForConnection(connectionId);
    if (connection == null) return '';
    return '${connection.url}/Items/$collectionId/Images/Primary'
        '?tag=${Uri.encodeComponent(posterTag!)}&maxHeight=600&quality=90';
  }
}

EmbyServerConfig? _embyServerForConnection(String connectionId) {
  for (final server in MediaSourceSettings().servers) {
    if ((server.serverId.isEmpty ? server.url : server.serverId) ==
        connectionId) {
      return server;
    }
  }
  return null;
}

/// Harbor's client.collections(): every BoxSet of the connection.
Future<List<EmbyIndexCollection>> _embyIndexCollections(
  EmbyClient client,
) async {
  final payload = await client.getJson(
    'Users/${client.server.userId}/Items',
    {
      'Recursive': 'true',
      'IncludeItemTypes': 'BoxSet',
      'Fields': 'ChildCount,ImageTags',
      'SortBy': 'SortName',
    },
  );
  final raw = payload['Items'];
  if (raw is! List) return const [];
  final connectionId =
      client.server.serverId.isEmpty ? client.server.url : client.server.serverId;
  return [
    for (final entry in raw.whereType<Map>())
      if ((entry['Id']?.toString() ?? '').isNotEmpty)
        EmbyIndexCollection(
          connectionId: connectionId,
          collectionId: entry['Id'].toString(),
          name: entry['Name']?.toString() ?? 'Untitled',
          childCount: entry['ChildCount'] is num
              ? (entry['ChildCount'] as num).toInt()
              : null,
          posterTag: ((entry['ImageTags'] as Map?)?['Primary'] ?? '')
              .toString(),
        ),
  ];
}

/// Harbor's collectionItemIds: the Movie/Series children of a collection.
Future<List<String>> _embyCollectionItemIds(
  EmbyClient client,
  String collectionId,
) async {
  final ids = <String>[];
  var start = 0;
  for (;;) {
    final payload = await client.getJson(
      'Users/${client.server.userId}/Items',
      {
        'ParentId': collectionId,
        'Recursive': 'false',
        'IncludeItemTypes': 'Movie,Series',
        'CollapseBoxSetItems': 'false',
        'StartIndex': '$start',
        'Limit': '500',
      },
    );
    final raw = payload['Items'];
    final rawList = raw is List ? raw : const <dynamic>[];
    for (final entry in rawList.whereType<Map>()) {
      final id = entry['Id']?.toString() ?? '';
      if (id.isNotEmpty) ids.add(id);
    }
    if (rawList.length < 500) break;
    start += rawList.length;
  }
  return ids;
}

Future<({List<EmbyIndexItem> items, int consumed, int total})>
    _embyIndexFetchPage(
  EmbyClient client,
  String libraryId,
  String libraryName,
  int start,
  int limit,
) async {
  final payload = await client.getJson('Users/${client.server.userId}/Items', {
    'ParentId': libraryId,
    'Recursive': 'true',
    // Index individual titles even when the server groups them into
    // collections. BoxSet replacements are not playable items.
    'IncludeItemTypes': 'Movie,Series,Season,Episode',
    'CollapseBoxSetItems': 'false',
    'Fields': _embyIndexFields,
    'StartIndex': '$start',
    'Limit': '$limit',
    'SortBy': 'SortName',
  });
  final raw = payload['Items'];
  final rawList = raw is List ? raw : const <dynamic>[];
  final total = (payload['TotalRecordCount'] as num?)?.toInt() ?? start;
  final items = rawList
      .whereType<Map<String, dynamic>>()
      .map(
        (entry) => _normalizedEmbyItem(
          client.server.serverId.isEmpty ? client.server.url : client.server.serverId,
          libraryId,
          libraryName,
          entry,
        ),
      )
      .whereType<EmbyIndexItem>()
      .toList(growable: false);
  return (items: items, consumed: rawList.length, total: total);
}

/// Sync one server: libraries -> paged item fetch -> stale sweep.
/// Harbor synchronizeMediaServerInner.
Future<int> synchronizeEmbyServer(
  EmbyServerConfig server, {
  void Function(EmbySyncProgress progress)? onProgress,
}) async {
  final connectionKey = server.serverId.isEmpty ? server.url : server.serverId;
  if (_embyIndexSyncing.contains(connectionKey)) return 0;
  _embyIndexSyncing.add(connectionKey);
  try {
    final client = EmbyClient(server);
    final libraries = await _embyIndexLibraries(client);
    var itemCount = 0;
    for (final library in libraries) {
      final libraryName = library.name;
      onProgress?.call(
        EmbySyncProgress('Syncing ${library.name}'),
      );
      final seen = <String>{};
      var start = 0;
      var processed = 0;
      var total = 0;
      var reachedEnd = false;
      while (!reachedEnd) {
        // Harbor: fetch one page to learn the total, then a few more at the
        // same time to cut the wall-clock time of a large library.
        final first = await _embyIndexFetchPage(
          client,
          library.id,
          libraryName,
          start,
          1000,
        );
        total = first.total;
        final pages = [first];
        if (first.items.length >= 1000) {
          final offsets = <int>[];
          for (var index = 1; index < 4; index += 1) {
            final offset = start + index * 1000;
            if (offset >= total) break;
            offsets.add(offset);
          }
          final rest = await Future.wait(
            offsets.map(
            (offset) => _embyIndexFetchPage(
              client,
              library.id,
              libraryName,
              offset,
              1000,
            ),
          ),
          );
          pages.addAll(rest);
        }
        final raw = pages.expand((page) => page.items).toList(growable: false);
        for (final item in raw) {
          seen.add(item.itemId);
        }
        itemCount += raw.length;
        await _putEmbyIndexItems(connectionKey, raw);
        final consumed = pages.fold<int>(0, (sum, page) => sum + page.consumed);
        processed += consumed;
        onProgress?.call(
          EmbySyncProgress(
            'Syncing ${library.name}',
            processed: processed,
            total: total,
          ),
        );
        // Advance by what the server actually returned. A batch with no items
        // at all ends the library; a short page keeps the index moving.
        if (consumed == 0 || processed >= total || consumed < 1000) {
          reachedEnd = true;
        } else {
          start += consumed;
        }
      }
      // Only sweep items the server no longer reports once pagination
      // actually reached the end of the library.
      final all = await embyIndexItems(connectionId: connectionKey);
      final stale = all
          .where((item) => item.libraryId == library.id && !seen.contains(item.itemId))
          .map((item) => item.itemId)
          .toList(growable: false);
      if (stale.isNotEmpty) {
        await _putEmbyIndexItems(
          connectionKey,
          const [],
          deletedItemIds: stale,
        );
        itemCount -= stale.length;
      }
    }
    // Harbor's post-sync repair: an episode row that arrived without provider
    // ids inherits its series' identity, so picker matching sees the same
    // tmdb/imdb ids the series has. Season/episode stay the episode's own.
    final allItems = await embyIndexItems(connectionId: connectionKey);
    final seriesById = <String, EmbyMediaIdentity>{
      for (final item in allItems.where((item) => item.kind == 'series'))
        item.itemId: item.identity,
    };
    final repaired = <EmbyIndexItem>[];
    for (final item in allItems) {
      if (item.kind != 'episode') continue;
      final parent = item.parentId == null ? null : seriesById[item.parentId];
      if (parent == null) continue;
      if (parent.tmdbId == item.identity.tmdbId &&
          parent.imdbId == item.identity.imdbId &&
          parent.tvdbId == item.identity.tvdbId) {
        continue;
      }
      repaired.add(
        EmbyIndexItem(
          connectionId: item.connectionId,
          libraryId: item.libraryId,
          libraryName: item.libraryName,
          itemId: item.itemId,
          kind: item.kind,
          title: item.title,
          identity: EmbyMediaIdentity(
            tmdbId: parent.tmdbId,
            imdbId: parent.imdbId,
            tvdbId: parent.tvdbId,
            season: item.identity.season,
            episode: item.identity.episode,
            episodeEnd: item.identity.episodeEnd,
          ),
          parentId: item.parentId,
          year: item.year,
          posterTag: item.posterTag,
          playbackPositionTicks: item.playbackPositionTicks,
          versions: item.versions,
        ),
      );
    }
    // Harbor's collections(): BoxSets ride the same sync, per connection.
    try {
      final collections = await _embyIndexCollections(client);
      final store = await _embyIndexStore();
      final payload = store[connectionKey] is Map<String, dynamic>
          ? Map<String, dynamic>.from(store[connectionKey] as Map)
          : <String, dynamic>{};
      payload['collections'] = [
        for (final collection in collections)
          {
            'id': collection.collectionId,
            'name': collection.name,
            'childCount': collection.childCount,
            'posterTag': collection.posterTag,
          },
      ];
      store[connectionKey] = payload;
      await _saveEmbyIndexStore(store);
    } catch (_) {
      // A server without collections keeps the titles synced.
    }
    await _setEmbyIndexSyncedAt(
      connectionKey,
      DateTime.now().millisecondsSinceEpoch,
    );
    return itemCount;
  } finally {
    _embyIndexSyncing.remove(connectionKey);
  }
}

/// Sync every connected server whose index is missing or older than maxAge.
/// Runs at app start and before the picker matches (Harbor background sync).
Future<void> ensureEmbyIndexFresh({
  Duration maxAge = const Duration(hours: 24),
  EmbyServerConfig? only,
}) async {
  final servers = MediaSourceSettings().servers
      .where((server) => server.isConnected)
      .where((server) => only == null || identical(server, only) || server.url == only.url)
      .toList(growable: false);
  if (servers.isEmpty) return;
  final store = await _embyIndexStore();
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final server in servers) {
    final key = server.serverId.isEmpty ? server.url : server.serverId;
    if (_embyIndexSyncing.contains(key)) continue;
    final payload = store[key] is Map<String, dynamic>
        ? Map<String, dynamic>.from(store[key] as Map)
        : null;
    final syncedAt = (payload?['syncedAt'] as num?)?.toInt() ?? 0;
    final hasItems = (payload?['items'] as List? ?? const []).isNotEmpty;
    if (hasItems && now - syncedAt < maxAge.inMilliseconds) continue;
    try {
      await synchronizeEmbyServer(server);
    } catch (_) {
      // A down server must never block the picker; the live fallback covers it.
    }
  }
}

// ---------------------------------------------------------------------------
// Selectors (Harbor selectors.ts `matchingServerItems`).
// ---------------------------------------------------------------------------

/// Index items whose identity matches a title identity, resolved for a movie
/// or one episode (season packs and multi-episode files included).
List<EmbyIndexItem> matchingEmbyIndexItems(
  List<EmbyIndexItem> items,
  EmbyMediaIdentity identity, {
  int? season,
  int? episode,
}) {
  final seriesById = <String, EmbyIndexItem>{
    for (final item in items.where((item) => item.kind == 'series'))
      '${item.connectionId}:${item.itemId}': item,
  };
  final candidates = items.where((item) {
    final parent = item.kind == 'episode' && item.parentId != null
        ? seriesById['${item.connectionId}:${item.parentId}']
        : null;
    final candidateIdentity = parent?.identity ?? item.identity;
    final identityMatch = _embyIdentityMatches(
      EmbyMediaIdentity(
        tmdbId: candidateIdentity.tmdbId,
        imdbId: candidateIdentity.imdbId,
        tvdbId: candidateIdentity.tvdbId,
      ),
      EmbyMediaIdentity(
        tmdbId: identity.tmdbId,
        imdbId: identity.imdbId,
        tvdbId: identity.tvdbId,
      ),
    );
    if (!identityMatch) return false;
    if (season != null || episode != null) return item.kind == 'episode';
    return item.kind == 'movie';
  }).toList(growable: false);
  if (season == null || episode == null) return candidates;
  final exact = candidates
      .where((item) => item.identity.season == season && item.identity.episode == episode)
      .toList(growable: false);
  final exactConnections = exact.map((item) => item.connectionId).toSet();
  final selected = candidates.where((item) {
    if (exactConnections.contains(item.connectionId)) return exact.contains(item);
    return _embySpanContains(item.identity.toJson(), season, episode) ||
        item.versions.any(
          (version) => _embySpanContains(
            {
              'season': version.season,
              'episode': version.episode,
              'episodeEnd': version.episodeEnd,
            },
            season,
            episode,
          ),
        );
  }).toList(growable: false);
  // Prefer exact episodes; season packs are the fallback within a connection.
  final ordered = <EmbyIndexItem>[...exact, ...selected.where((item) => !exact.contains(item))];
  return ordered;
}

/// Rebuild the minimal EmbyLibraryItem the picker rows and playback need.
EmbyLibraryItem embyIndexItemToLibraryItem(EmbyIndexItem item) {
  final type = item.kind == 'episode'
      ? 'Episode'
      : item.kind == 'series'
      ? 'Series'
      : 'Movie';
  final parent = item.kind == 'episode' ? item.parentId : null;
  final versions = item.versions;
  final rawSources = [for (final version in versions) version.rawSource];
  final firstEpisode = versions.where((version) => version.episode != null).firstOrNull;
  return EmbyLibraryItem(
    id: item.itemId,
    name: item.title,
    type: type,
    productionYear: item.year,
    primaryImageTag: item.posterTag ?? '',
    indexNumber: item.identity.episode ?? firstEpisode?.episode,
    parentIndexNumber: item.identity.season ?? firstEpisode?.season,
    userData: item.playbackPositionTicks > 0
        ? {
            'PlaybackPositionTicks': item.playbackPositionTicks,
          }
        : const {},
    raw: {
      'Id': item.itemId,
      'Name': item.title,
      'Type': type,
      'ProductionYear': item.year,
      'ProviderIds': {
        if (item.identity.tmdbId != null) 'Tmdb': item.identity.tmdbId,
        if (item.identity.imdbId != null && item.identity.imdbId!.isNotEmpty)
          'Imdb': item.identity.imdbId,
        if (item.identity.tvdbId != null) 'Tvdb': item.identity.tvdbId,
      },
      'ImageTags': item.posterTag == null ? const {} : {'Primary': item.posterTag},
      'UserData': item.playbackPositionTicks > 0
          ? {'PlaybackPositionTicks': item.playbackPositionTicks}
          : const {},
      if (parent != null) 'SeriesId': parent,
      'MediaSources': rawSources,
    },
  );
}

/// The picker identity for a title (Harbor use-bp-streams identity):
/// tmdb id from the TMDB item, imdb id from the video id (stripping the
/// optional `:season:episode` coordinates).
EmbyMediaIdentity embyPickerIdentity(MediaItem item, String videoId) {
  final imdb = videoId.trim().isEmpty ? null : videoId.trim().split(':').first;
  return EmbyMediaIdentity(
    tmdbId: item.id > 0 ? item.id : null,
    imdbId: imdb != null && imdb.startsWith('tt') ? imdb : null,
  );
}
