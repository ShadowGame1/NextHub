import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' hide Image;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../addons/addons.dart';
import '../data/data.dart';
import '../focus/bp_keyboard_sheet.dart';
import '../focus/remote_action_focus.dart';
import '../library/library.dart';
import '../player/player.dart';
import '../settings/settings.dart';
import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';
import '../theme/theme.dart';
import '../widgets/bit_floating_nav.dart';
import '../widgets/held_context_menu.dart';
import '../widgets/media_context_menu.dart';

part 'calendar_page.dart';
part 'catalog_pages.dart';
part 'episode_details_sheet.dart';
part 'movie_details_page.dart';
part 'series_details_page.dart';

String highestQualityTmdbBackdrop(String url) {
  if (url.isEmpty) return url;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host.toLowerCase() != 'image.tmdb.org') return url;
  return url.replaceFirst(
    RegExp(r'/t/p/(?:w\d+|h\d+|original)/'),
    '/t/p/original/',
  );
}

/// Opens the best trailer listed by TMDB, prioritizing official English
/// YouTube trailers, and falls back to the IMDb video gallery.
Future<void> openProjectTrailer(
  BuildContext context,
  MediaItem item, {
  String? imdbId,
  int? seasonNumber,
  int? episodeNumber,
}) async {
  var tmdbId = item.id;
  var resolvedImdbId = imdbId?.trim();
  if (tmdbId <= 0) {
    final identity = await TmdbIdentity.forItem(item, imdbHint: resolvedImdbId);
    tmdbId = identity?.tmdbId ?? 0;
    resolvedImdbId = identity?.imdbId ?? resolvedImdbId;
  } else if (resolvedImdbId == null || resolvedImdbId.isEmpty) {
    try {
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/${item.isSeries ? 'tv' : 'movie'}/$tmdbId/external_ids',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) resolvedImdbId = decoded['imdb_id']?.toString();
      }
    } catch (_) {}
  }

  Uri? trailerUri;
  if (tmdbId > 0) {
    final base = item.isSeries ? 'tv' : 'movie';
    final videoPaths = <String>[
      if (item.isSeries && (seasonNumber ?? 0) > 0 && (episodeNumber ?? 0) > 0)
        '/3/tv/$tmdbId/season/$seasonNumber/episode/$episodeNumber/videos',
      '/3/$base/$tmdbId/videos',
    ];
    for (final path in videoPaths) {
      try {
        final response = await http
            .get(Uri.https('api.themoviedb.org', path, {'api_key': tmdbApiKey}))
            .timeout(const Duration(seconds: 8));
        if (response.statusCode != 200) continue;
        final decoded = jsonDecode(response.body);
        final videos = decoded is Map
            ? (decoded['results'] as List? ?? const [])
                  .whereType<Map>()
                  .where(
                    (video) =>
                        video['site']?.toString().toLowerCase() == 'youtube' &&
                        video['type']?.toString().toLowerCase() == 'trailer' &&
                        (video['key']?.toString().trim().isNotEmpty ?? false),
                  )
                  .toList()
            : <Map>[];
        videos.sort((a, b) {
          int rank(Map video) =>
              (video['official'] == true ? 4 : 0) +
              (video['iso_639_1']?.toString().toLowerCase() == 'en' ? 2 : 0) +
              (video['iso_3166_1']?.toString().toUpperCase() == 'US' ? 1 : 0);
          return rank(b).compareTo(rank(a));
        });
        if (videos.isNotEmpty) {
          trailerUri = Uri.https('www.youtube.com', '/watch', {
            'v': videos.first['key'].toString(),
          });
          break;
        }
      } catch (_) {}
    }
  }

  final imdb = resolvedImdbId ?? '';
  trailerUri ??= RegExp(r'^tt\d+$').hasMatch(imdb)
      ? Uri.https('www.imdb.com', '/title/$imdb/videogallery/')
      : null;
  if (trailerUri != null) {
    try {
      if (await launchUrl(trailerUri, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
  }
  if (context.mounted) showAppToast(context, 'No trailer is available.');
}

/// Uses the user's RPDB key for catalog artwork, with the original provider
/// image as a seamless fallback when RPDB has no match or is unavailable.
class ProviderArtworkImage extends StatelessWidget {
  const ProviderArtworkImage({
    super.key,
    required this.item,
    required this.fallbackUrl,
    required this.fit,
    this.memCacheWidth,
    this.memCacheHeight,
    this.backdrop = false,
  });

  final MediaItem item;
  final String fallbackUrl;
  final BoxFit fit;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final bool backdrop;

  Widget _fallback() => fallbackUrl.isEmpty
      ? ColoredBox(color: raisedColor)
      : CachedNetworkImage(
          imageUrl: fallbackUrl,
          fit: fit,
          memCacheWidth: memCacheWidth,
          memCacheHeight: memCacheHeight,
          placeholder: (_, __) => ColoredBox(color: raisedColor),
          errorWidget: (_, __, ___) => ColoredBox(color: raisedColor),
        );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: rpdbApiKeyNotifier,
    builder: (context, apiKey, _) {
      final rpdbUrl = MediaArtworkProviders.rpdbPosterUrl(
        apiKey,
        item,
        backdrop: backdrop,
      );
      if (rpdbUrl == null || fallbackUrl.isEmpty) return _fallback();
      return CachedNetworkImage(
        imageUrl: rpdbUrl,
        fit: fit,
        memCacheWidth: memCacheWidth,
        memCacheHeight: memCacheHeight,
        placeholder: (_, __) => ColoredBox(color: raisedColor),
        errorWidget: (_, __, ___) => _fallback(),
      );
    },
  );
}
