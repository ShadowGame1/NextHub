part of 'player.dart';

// ---------------------------------------------------------------------------
// Harbor media-server progress-sync, ported from lib/media-server/
// progress-sync.ts + jellyfin-emby.ts (reportProgress / setWatched):
// - while ANY source plays (torrent / direct / local), progress is fanned out
//   to every connected Emby server that contains this title (identity match
//   through the index)
// - watched is pushed when the runtime ends or 90% is reached
// - server connections control it with writeProgress / fanOut flags
// ---------------------------------------------------------------------------

const int _progressSyncMinDurationSec = 150;
const Duration _progressSyncInterval = Duration(seconds: 15);

/// Harbor targets(): every (server, item) pair whose library holds this
/// title, honouring the per-connection writeProgress / fanOut flags.
Future<List<({EmbyServerConfig server, EmbyIndexItem item})>>
embyProgressSyncTargets(
  MediaItem item,
  String videoId, {
  List<EmbyServerConfig>? serversOverride,
}) async {
  final servers = (serversOverride ?? MediaSourceSettings().servers)
      .where(
        (server) => server.isConnected && server.writeProgress && server.fanOut,
      )
      .toList(growable: false);
  if (servers.isEmpty) return const [];
  try {
    final identity = embyPickerIdentity(item, videoId);
    int? season;
    int? episode;
    final trimmed = videoId.trim();
    if (trimmed.contains(':')) {
      final parts = trimmed.split(':');
      if (parts.length >= 3) {
        season = int.tryParse(parts[parts.length - 2]);
        episode = int.tryParse(parts[parts.length - 1]);
      }
    }
    final indexed = await embyIndexItemsForServers(servers);
    final byConnection = <String, List<EmbyIndexItem>>{};
    for (final entry in indexed) {
      byConnection.putIfAbsent(entry.connectionId, () => []).add(entry);
    }
    final targets = <({EmbyServerConfig server, EmbyIndexItem item})>[];
    for (final server in servers) {
      final key = server.serverId.isEmpty ? server.url : server.serverId;
      final serverItems = byConnection[key] ?? const <EmbyIndexItem>[];
      if (serverItems.isEmpty) continue;
      // Harbor: same title across every library, exact episode coverage.
      final matched = matchingEmbyIndexItems(
        serverItems,
        identity,
        season: season,
        episode: episode,
      );
      for (final match in matched) {
        targets.add((server: server, item: match));
      }
    }
    return targets;
  } catch (_) {
    return const [];
  }
}

/// Harbor report(): position progress or the watched flag to one server.
Future<void> embyProgressSyncReport({
  required EmbyServerConfig server,
  required EmbyIndexItem item,
  required Duration position,
  required Duration duration,
  required bool watched,
  required bool paused,
}) async {
  try {
    final client = EmbyClient(server);
    if (watched) {
      // Harbor setWatched(true): Users/{id}/PlayedItems/{itemId} POST.
      await client.postJson(
        'Users/${Uri.encodeComponent(server.userId)}/PlayedItems/${item.itemId}',
      );
      return;
    }
    // Harbor reportProgress: Sessions/Playing/Progress with ItemId +
    // PositionTicks (no play session needed).
    await client.postJson(
      'Sessions/Playing/Progress',
      body: {
        'ItemId': item.itemId,
        'PositionTicks': position.inMicroseconds * 10,
        'IsPaused': paused,
      },
    );
  } catch (_) {}
}

/// Harbor report(): position progress or the watched flag to all servers.
Future<void> embyProgressSyncReportAll({
  required List<({EmbyServerConfig server, EmbyIndexItem item})> targets,
  required Duration position,
  required Duration duration,
  required bool watched,
  required bool paused,
}) async {
  if (targets.isEmpty) return;
  await Future.wait([
    for (final target in targets)
      embyProgressSyncReport(
        server: target.server,
        item: target.item,
        position: position,
        duration: duration,
        watched: watched,
        paused: paused,
      ),
  ]);
}
