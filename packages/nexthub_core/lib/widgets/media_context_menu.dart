import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../addons/addons.dart';
import '../data/data.dart';
import '../focus/bp_keyboard_sheet.dart';
import '../library/library.dart';
import '../screens/screens.dart';
import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';
import '../theme/theme.dart';
import 'held_context_menu.dart';
import 'press_physics.dart';

enum _MediaContextAction {
  chooseSource,
  details,
  toggleWatchlist,
  toggleFavorites,
  addToList,
  markWatched,
  unmarkWatched,
  dropShow,
  download,
  removeContinueWatching,
}

/// Harbor's watched rows: the row that changes the current state shows, and
/// the unwatch row always carries the accent. An episode progress entry
/// scopes the mark to that episode.
List<SpringMenuItem> _watchedItems(MediaItem item, WatchProgressEntry? progress) {
  final episodeScope =
      progress?.seasonNumber != null || progress?.episodeNumber != null;
  final watched = WatchProgressManager().isWatched(
    item,
    seasonNumber: progress?.seasonNumber,
    episodeNumber: progress?.episodeNumber,
  );
  final watchLabel = episodeScope
      ? 'Mark episode as watched'
      : item.isSeries
      ? 'Mark released episodes as watched'
      : 'Mark as watched';
  return [
    if (!watched)
      SpringMenuItem(
        _MediaContextAction.markWatched,
        watchLabel,
        HarborUiIcons.markWatched,
      ),
    if (watched)
      const SpringMenuItem(
        _MediaContextAction.unmarkWatched,
        'Mark as unwatched',
        HarborUiIcons.markUnwatched,
        accent: true,
      ),
  ];
}

/// Harbor's DropShowConfirmModal, at its width and copy.
Future<bool?> _confirmDropShow(BuildContext context, String title) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.white.withValues(alpha: .08)),
      ),
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: appPaletteNotifier.value.danger.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: HarborIcon(
                    HarborIcons.block_rounded,
                    size: 18,
                    color: appPaletteNotifier.value.danger,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Drop show?',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '"$title" will be removed from Continue Watching.',
                        style: TextStyle(
                          fontSize: 11.5,
                          height: 1.5,
                          color: Colors.white.withValues(alpha: .55),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: .60),
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: appPaletteNotifier.value.danger,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                minimumSize: const Size(64, 36),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                'Drop show',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Harbor's My List submenu, over the signed-in user's Trakt lists, with its
/// create field and its toasts.
Future<void> _showTraktListSheet(BuildContext context, MediaItem item) async {
  final lists = await TraktService.instance.fetchUserLists();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: surfaceColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Add to list',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: appPaletteNotifier.value.ink,
              ),
            ),
            const SizedBox(height: 8),
            if (lists.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No lists yet. Create one below.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                ),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: lists.length,
                  itemBuilder: (listContext, index) {
                    final list = lists[index];
                    return ListTile(
                      dense: true,
                      title: Text(
                        list.name,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                      trailing: HarborIcon(
                        HarborIcons.add_rounded,
                        size: 18,
                        color: appPaletteNotifier.value.accent,
                      ),
                      onTap: () async {
                        final result = await TraktService.instance.addToList(
                          listTraktId: list.traktId,
                          tmdbId: item.id,
                          isSeries: item.isSeries,
                        );
                        if (!sheetContext.mounted) return;
                        Navigator.of(sheetContext).pop();
                        showAppToast(
                          context,
                          switch (result) {
                            'already' => 'Already in "${list.name}"',
                            'added' => 'Added to "${list.name}"',
                            _ => 'Could not add to "${list.name}".',
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            const SizedBox(height: 6),
            _TraktListCreateRow(item: item),
          ],
        ),
      ),
    ),
  );
}

/// Harbor's CreateListModal row: a name field and a create button.
class _TraktListCreateRow extends StatefulWidget {
  const _TraktListCreateRow({required this.item});

  final MediaItem item;

  @override
  State<_TraktListCreateRow> createState() => _TraktListCreateRowState();
}

class _TraktListCreateRowState extends State<_TraktListCreateRow> {
  final TextEditingController _controller = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _controller.text.trim();
    if (name.isEmpty || _busy) return;
    setState(() => _busy = true);
    final traktId = await TraktService.instance.createList(name);
    if (traktId == null) {
      if (mounted) {
        setState(() => _busy = false);
        showAppToast(context, 'The list could not be created.');
      }
      return;
    }
    final result = await TraktService.instance.addToList(
      listTraktId: traktId,
      tmdbId: widget.item.id,
      isSeries: widget.item.isSeries,
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    showAppToast(
      context,
      result == 'error' ? 'The list could not be created.' : 'Added to new list',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: BpTypedField(
            controller: _controller,
            style: const TextStyle(fontSize: 13, color: Colors.white),
            decoration: InputDecoration(
              hintText: 'New list name',
              hintStyle: TextStyle(
                fontSize: 13,
                color: Colors.white.withValues(alpha: .40),
              ),
              isDense: true,
              filled: true,
              fillColor: Colors.white.withValues(alpha: .05),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: .10)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: BorderSide(color: Colors.white.withValues(alpha: .10)),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
            ),
            onSubmitted: (_) => unawaited(_create()),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: appPaletteNotifier.value.accent,
            foregroundColor: Colors.black,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          onPressed: _busy ? null : () => unawaited(_create()),
          child: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text(
                  'Create',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
        ),
      ],
    );
  }
}

Future<void> showMediaContextMenu(
  BuildContext context,
  MediaItem item, {
  WatchProgressEntry? progress,
  VoidCallback? onDetails,
  String? videoType,
  String? videoId,
  String? serverSearchTitle,
  int? seasonNumber,
  int? episodeNumber,
}) async {
  await MyBoxManager().load();
  await WatchProgressManager().load();
  progress ??= WatchProgressManager().findForItem(item);
  final action = await showHeldContextMenu<_MediaContextAction>(
    context,
    items: [
      // Harbor's primary source leads on a Continue Watching card.
      if (progress != null) ...[
        const SpringMenuItem(
          _MediaContextAction.chooseSource,
          'Choose another source',
          HarborIcons.video_library_outlined,
        ),
        const SpringMenuItem(
          _MediaContextAction.removeContinueWatching,
          'Remove from Continue Watching',
          HarborIcons.close_rounded,
        ),
      ],
      const SpringMenuItem(
        _MediaContextAction.details,
        'View details',
        HarborIcons.info_outline_rounded,
      ),
      const SpringMenuItem(
        _MediaContextAction.download,
        'Download',
        HarborIcons.download_rounded,
      ),
      SpringMenuItem(
        _MediaContextAction.toggleWatchlist,
        MyBoxManager().isInBox(item.id)
            ? 'Remove from My Box'
            : 'Add to My Box',
        HarborUiIcons.addTo,
        accent: MyBoxManager().isInBox(item.id),
      ),
      SpringMenuItem(
        _MediaContextAction.toggleFavorites,
        FavoritesManager().isInFavorites(item.id)
            ? 'Remove from favorites'
            : 'Add to favorites',
        HarborUiIcons.favorite,
        accent: FavoritesManager().isInFavorites(item.id),
      ),
      if (TraktService.instance.isAuthenticated)
        const SpringMenuItem(
          _MediaContextAction.addToList,
          'Add to list',
          HarborUiIcons.list,
        ),
      // Harbor's watched-state pair: only the row that changes the current
      // state shows, and the unwatch row carries the accent.
      ..._watchedItems(item, progress),
      if (item.isSeries)
        const SpringMenuItem(
          _MediaContextAction.dropShow,
          'Drop show',
          HarborIcons.block_rounded,
          destructive: true,
        ),
    ],
  );
  if (action == null || !context.mounted) return;
  switch (action) {
    case _MediaContextAction.chooseSource:
      await _openContextStreamPicker(
        context,
        item,
        videoType: videoType,
        videoId: videoId,
        serverSearchTitle: serverSearchTitle,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
      );
    case _MediaContextAction.download:
      await _openContextStreamPicker(
        context,
        item,
        downloadMode: true,
        videoType: videoType,
        videoId: videoId,
        serverSearchTitle: serverSearchTitle,
        seasonNumber: seasonNumber,
        episodeNumber: episodeNumber,
      );
    case _MediaContextAction.details:
      if (onDetails != null) {
        onDetails();
      } else {
        Navigator.of(context).push(
          createSmoothRoute(
            item.isSeries
                ? SeriesDetailsPage(series: item)
                : MovieDetailsPage(movie: item),
          ),
        );
      }
    case _MediaContextAction.toggleWatchlist:
      await MyBoxManager().load();
      final wasSaved = MyBoxManager().isInBox(item.id);
      MyBoxManager().toggleBox(item);
      showAppToast(
        context,
        wasSaved ? 'Removed from My Box.' : 'Added to My Box.',
      );
    case _MediaContextAction.toggleFavorites:
      await FavoritesManager().load();
      final wasFavorite = FavoritesManager().isInFavorites(item.id);
      FavoritesManager().toggleFavorites(item);
      showAppToast(
        context,
        wasFavorite ? 'Removed from favorites.' : 'Added to favorites.',
      );
    case _MediaContextAction.addToList:
      await _showTraktListSheet(context, item);
    case _MediaContextAction.markWatched || _MediaContextAction.unmarkWatched:
      await WatchProgressManager().setWatched(
        item,
        on: action == _MediaContextAction.markWatched,
        seasonNumber: progress?.seasonNumber,
        episodeNumber: progress?.episodeNumber,
      );
    case _MediaContextAction.dropShow:
      final confirmed = await _confirmDropShow(context, item.title);
      if (confirmed != true || !context.mounted) return;
      await WatchProgressManager().dropShow(item);
      if (context.mounted) showAppToast(context, 'Dropped ${item.title}.');
    case _MediaContextAction.removeContinueWatching:
      // Harbor's dismissCw: the card leaves Continue Watching with a
      // dismissal checkpoint recorded, so tracker re-imports stay hidden
      // until the title moves forward again.
      if (progress != null) await CwDismissStore().dismiss(progress);
      if (context.mounted) {
        showAppToast(context, 'Removed from Continue Watching.');
      }
  }
}

Future<void> _openContextStreamPicker(
  BuildContext context,
  MediaItem item, {
  bool downloadMode = false,
  String? videoType,
  String? videoId,
  String? serverSearchTitle,
  int? seasonNumber,
  int? episodeNumber,
}) async {
  String? imdbId = videoId;
  if (imdbId == null || imdbId.isEmpty) {
    if (item.id > 0) {
      try {
        final type = item.isSeries ? 'tv' : 'movie';
        final response = await http
            .get(
              Uri.https(
                'api.themoviedb.org',
                '/3/$type/${item.id}/external_ids',
                {'api_key': tmdbApiKey},
              ),
            )
            .timeout(const Duration(seconds: 6));
        if (response.statusCode == 200) {
          final data = json.decode(response.body) as Map<String, dynamic>;
          imdbId = data['imdb_id']?.toString();
        }
      } catch (_) {}
    } else {
      // Add-on metas reach the menu with no id at all — resolve the
      // identity once (Harbor: the meta identity is never left empty).
      final resolution = await TmdbIdentity.forItem(item);
      imdbId = resolution?.imdbId;
    }
  }
  if (!context.mounted) return;
  final progress = WatchProgressManager().findForItem(item);
  await openStremioStreamPicker(
    context,
    item,
    videoType: videoType ?? (item.isSeries ? 'series' : 'movie'),
    videoId: imdbId,
    serverSearchTitle: serverSearchTitle ?? progress?.seriesTitle ?? item.title,
    serverSeasonNumber: seasonNumber ?? progress?.seasonNumber,
    serverEpisodeNumber: episodeNumber ?? progress?.episodeNumber,
    localEntry: LocalLibraryManager().findFor(item),
    downloadMode: downloadMode,
    initialPosition: progress == null
        ? Duration.zero
        : Duration(seconds: progress.positionSeconds),
    resumeFraction: progress?.remoteProgress,
    resumeProgress: progress,
    autoResumeSingleSource: progress != null,
  );
}