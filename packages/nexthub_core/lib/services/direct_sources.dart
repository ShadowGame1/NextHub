library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dbg_log.dart';

/// Direct "servers" — the 7movies model. Each server is a resolver embed that
/// only hands out its stream to a real browser (one-time tokens, in-page JS
/// decoders, bot checks), so plain HTTP scraping fails at the last hop. We do
/// what the site does: run the embed in a headless WebView, capture the media
/// URL the player requests (m3u8/mp4), and hand it to mpv. No torrents.
///
/// Results are cached per title for a few minutes so re-opening the picker
/// does not re-run the whole chain.

class DirectSourceOffer {
  const DirectSourceOffer({
    required this.url,
    required this.server,
    required this.referer,
  });
  final String url;
  final String server;
  final String referer;
}

/// User switch, persisted. The direct rows land in the same picker as the
/// add-on/torrent rows; turning them off restores the old behavior.
final ValueNotifier<bool> directSourcesEnabledNotifier = ValueNotifier(true);

const String _directSourcesPrefsKey = 'direct_sources_enabled';

Future<void> loadDirectSourcesPreference() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    directSourcesEnabledNotifier.value =
        prefs.getBool(_directSourcesPrefsKey) ?? true;
  } catch (_) {}
}

Future<void> setDirectSourcesEnabled(bool enabled) async {
  directSourcesEnabledNotifier.value = enabled;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_directSourcesPrefsKey, enabled);
  } catch (_) {}
}

class DirectSourceResolver {
  DirectSourceResolver._();
  static final DirectSourceResolver instance = DirectSourceResolver._();

  static const _cacheKey = 'direct_source_cache_v2';
  static const _cacheTtl = Duration(minutes: 10);
  static const _perServerTimeout = Duration(seconds: 26);
  static const _settledWindow = Duration(seconds: 2);

  /// The mobile UA the embed players expect; also reused as the playback
  /// User-Agent so the CDN sees the same client that resolved the URL.
  static const _userAgent =
      'Mozilla/5.0 (Linux; Android 13; SM-G991B) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

  /// Playback shares the resolver's UA so CDNs that pin the client see the
  /// same fingerprint that fetched the playlist.
  static String get userAgentForPlayback => _userAgent;

  /// The row labels the resolver produces, for picker grouping.
  static const List<String> serverNames = [
    'Vidsrc',
    'Vidsrc.su',
    'Auto',
    '2Embed',
    'Multi',
  ];

  static const List<({String id, String name, String movie, String tv})>
  _servers = [
(
      id: 'vidsrc',
      name: 'Vidsrc',
      movie: 'https://vidsrc.sh/embed/movie/{imdb}',
      tv: 'https://vidsrc.sh/embed/tv/{imdb}/{s}-{e}',
    ),
(
      id: 'vidsrcsu',
      name: 'Vidsrc.su',
      movie: 'https://vidsrc.su/embed/movie/{imdb}',
      tv: 'https://vidsrc.su/embed/tv/{imdb}/{s}-{e}',
    ),
(
      id: 'vixsrc',
      name: 'VixSrc',
      movie: 'https://vixsrc.to/movie/{imdb}',
      tv: 'https://vixsrc.to/tv/{imdb}/{s}/{e}',
    ),
(
      id: 'vidfast',
      name: 'VidFast',
      movie: 'https://vidfast.pro/movie/{tmdb}?autoPlay=true',
      tv: 'https://vidfast.pro/tv/{tmdb}/{s}/{e}?autoPlay=true',
    ),
(
      id: 'vidlink',
      name: 'VidLink',
      movie: 'https://vidlink.pro/movie/{tmdb}?autoplay=true',
      tv: 'https://vidlink.pro/tv/{tmdb}/{s}/{e}?autoplay=true',
    ),
(
      id: 'moviesapi',
      name: 'MoviesAPI',
      movie: 'https://moviesapi.to/movie/{tmdb}',
      tv: 'https://moviesapi.to/tv/{tmdb}/{s}/{e}',
    ),
    // --- tier B: long tail, only runs when tier A produced nothing.
(
      id: 'autoembed',
      name: 'Auto',
      movie: 'https://autoembed.pro/embed/movie/{tmdb}',
      tv: 'https://autoembed.pro/embed/tv/{tmdb}?s={s}&e={e}',
    ),
(
      id: '2embed',
      name: '2Embed',
      movie: 'https://www.2embed.cc/embed/{imdb}',
      tv: 'https://www.2embed.cc/embedtv/{imdb}&s={s}&e={e}',
    ),
(
      id: 'multiembed',
      name: 'Multi',
      movie: 'https://multiembed.mov/?video_id={imdb}',
      tv: 'https://multiembed.mov/?video_id={imdb}&s={s}&e={e}',
    ),
(
      id: 'vidy',
      name: 'Vidy',
      movie: 'https://www.vidy.st/movie/{tmdb}',
      tv: 'https://www.vidy.st/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'vidzee',
      name: 'VidZee',
      movie: 'https://player.vidzee.wtf/embed/movie/{tmdb}',
      tv: 'https://player.vidzee.wtf/embed/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'cno',
      name: 'CNO',
      movie: 'https://cno.to/watch/{tmdb}',
      tv: 'https://cno.to/watch/show/{tmdb}/{s}/{e}',
    ),
(
      id: 'vidcore',
      name: 'VidCore',
      movie: 'https://vidcore.org/embed/movie/{tmdb}',
      tv: 'https://vidcore.org/embed/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'videasy',
      name: 'Videasy',
      movie: 'https://player.videasy.net/movie/{tmdb}',
      tv: 'https://player.videasy.net/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'vidnest',
      name: 'VidNest',
      movie: 'https://vidnest.fun/movie/{tmdb}',
      tv: 'https://vidnest.fun/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'vsembed',
      name: 'VSEmbed',
      movie: 'https://vsembed.ru/embed/movie/{tmdb}',
      tv: 'https://vsembed.ru/embed/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'nontongo',
      name: 'NontonGo',
      movie: 'https://www.nontongo.win/embed/movie/{tmdb}',
      tv: 'https://www.nontongo.win/embed/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'yapgrid',
      name: 'YapGrid',
      movie: 'https://yapgrid.com/embed/movie/{tmdb}',
      tv: 'https://yapgrid.com/embed/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'mappletv',
      name: 'MappleTv',
      movie: 'https://mappletv.uk/watch/movie/{tmdb}',
      tv: 'https://mappletv.uk/watch/tv/{tmdb}-{s}-{e}',
    ),
(
      id: 'embed123',
      name: '123Embed',
      movie: 'https://play2.123embed.net/movie/{tmdb}',
      tv: 'https://play2.123embed.net/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'vidapi',
      name: 'VidApi',
      movie: 'https://vidapi.qzz.io/movie/{tmdb}',
      tv: 'https://vidapi.qzz.io/tv/{tmdb}/{s}/{e}',
    ),
(
      id: 'cinesrc',
      name: 'CineSrc',
      movie: 'https://cinesrc.st/embed/movie/{tmdb}',
      tv: 'https://cinesrc.st/embed/tv/{tmdb}?s={s}&e={e}',
    ),
(
      id: 'autoembedco',
      name: 'AutoEmbed.co',
      movie: 'https://autoembed.co/movie/tmdb/{tmdb}',
      tv: 'https://autoembed.co/tv/tmdb/{tmdb}-{s}-{e}',
    ),
(
      id: 'cineverse',
      name: 'CineVerse',
      movie: 'https://rozgarlelo.modiplay.xyz/embed/tmdb/movie?id={tmdb}',
      tv: 'https://rozgarlelo.modiplay.xyz/embed/tmdb/tv?id={tmdb}&s={s}&e={e}',
    ),
(
      id: 'wave',
      name: 'Wave',
      movie: 'https://wavembed.lol/movie/{tmdb}',
      tv: 'https://wavembed.lol/tv/{tmdb}/{s}/{e}',
    ),
    ];

  final LinkedHashMap<String, _DirectCacheEntry> _memory = LinkedHashMap();
  HeadlessInAppWebView? _headless;
  String? _loadReferer;
  bool _headlessBusy = false;
  void Function(String mediaUrl, String pageUrl)? _captureSink;
  bool _loaded = false;

  /// Resolves direct offers for a title. Best-effort: a server that fails
  /// (bot check, dead host, expired token) just yields nothing — never
  /// blocks the other servers or the picker.
  Future<List<DirectSourceOffer>> resolve({
    required String videoType,
    required String imdbId,
    required String tmdbId,
    int? season,
    int? episode,
    List<String>? onlyServers,
    void Function(List<DirectSourceOffer> offers)? onProgress,
  }) async {
    if (!directSourcesEnabledNotifier.value) return const [];
    final isTv = videoType == 'series';
    final seasonNum = isTv ? (season ?? 1) : 0;
    final episodeNum = isTv ? (episode ?? 1) : 0;
    final key =
        '$videoType|${imdbId.isEmpty ? tmdbId : imdbId}|$seasonNum|$episodeNum';
    mdblog('DS resolve begin key=$key');

    await _loadPersisted();
    final fresh = _memory[key];
    if (fresh != null &&
        DateTime.now().millisecondsSinceEpoch - fresh.at <
            _cacheTtl.inMilliseconds) {
      _memory.remove(key);
      _memory[key] = fresh;
      mdblog('DS resolve cache-hit offers=${fresh.offers.length}');
      return fresh.offers;
    }

    final servers = _servers
        .where(
          (server) => onlyServers == null || onlyServers.contains(server.id),
        )
        .toList();
    final offers = <DirectSourceOffer>[];
    final seenHosts = <String>{};
    for (final server in servers) {
      final template = isTv ? server.tv : server.movie;
      // A server keyed on an id we don't have would load a junk page — the
      // autoplay script clicks play gates on whatever renders there, which
      // could start playback in the background. Skip instead.
      if (template.contains('{imdb}') && imdbId.isEmpty) continue;
      if (template.contains('{tmdb}') && tmdbId.isEmpty) continue;
      final pageUrl = template
          .replaceAll('{imdb}', imdbId)
          .replaceAll('{tmdb}', tmdbId)
          .replaceAll('{s}', '$seasonNum')
          .replaceAll('{e}', '$episodeNum');
      final captured = await _runServer(server, pageUrl).timeout(
        _perServerTimeout,
        onTimeout: () => const <DirectSourceOffer>[],
      );
      mdblog('DS server ${server.id} captured=${captured.length}');
      onProgress?.call(List<DirectSourceOffer>.unmodifiable(offers));
      // Efficiency: the long tail (tier B embeds) only matters when the
      // fast servers found nothing.
      if (server.id == 'vidfast' && offers.isNotEmpty) break;
      for (final offer in captured) {
        final host = Uri.tryParse(offer.url)?.host ?? offer.url;
        // hls.js fetches the master playlist and then the variant — one row
        // per server host is enough (the player follows the playlist).
        if (!seenHosts.add(host)) continue;
        offers.add(offer);
      }
      // More hosts = more quality options in the Direct tab. The chain is
      // live-updating, so a longer run no longer blocks the picker.
      if (offers.length >= 8) break;
    }

    mdblog('DS resolve done key=$key offers=${offers.map((o) => '${o.server}:${Uri.tryParse(o.url)?.host}').join(' | ')}');
    // A failed round (bot check, expired token) must not poison the cache:
    // only successful captures are remembered.
    if (offers.isNotEmpty) {
      _memory[key] = _DirectCacheEntry(
        at: DateTime.now().millisecondsSinceEpoch,
        offers: List<DirectSourceOffer>.unmodifiable(offers),
      );
      while (_memory.length > 40) {
        _memory.remove(_memory.keys.first);
      }
      unawaited(_persist());
    }
    return List<DirectSourceOffer>.unmodifiable(offers);
  }

  /// MoviesAPI/VidSpark: `GET /api/vidora/v1/{movie|tv}/...` returns the
  /// direct signed HLS url in `sources[].url`. Needs the player key header
  /// plus the site's own Referer/Origin, or it answers Forbidden.
  static const String _moviesapiKey = String.fromEnvironment(
    'MOVIESAPI_KEY',
  );

  /// VidLink: `enc-dec.app/api/enc-vidlink?text={tmdb}` → `vidlink.pro/api/b/
  /// {movie|tv}/{enc}[/{s}/{e}]` → `stream.qualities` holds one direct MP4
  /// per quality (360/480/720/1080…). Each quality becomes its own offer so
  /// the picker shows VidLink 1080p / 720p / … rows.
  Future<List<DirectSourceOffer>> _unwrapVidlink(String pageUrl) async {
    try {
      final uri = Uri.parse(pageUrl);
      final segs = List.of(uri.pathSegments);
      final isTv = segs.isNotEmpty && segs.first == 'tv';
      final id = segs.length >= 2 ? segs[1] : '';
      if (id.isEmpty) return const [];
      String suffix = '';
      if (isTv && segs.length >= 4) suffix = '/${segs[2]}/${segs[3]}';
      final encResponse = await http
          .get(
            Uri.parse('https://enc-dec.app/api/enc-vidlink?text=$id'),
            headers: {'User-Agent': _userAgent},
          )
          .timeout(const Duration(seconds: 10));
      if (encResponse.statusCode != 200) return const [];
      final encData = jsonDecode(encResponse.body);
      final enc = encData is Map ? encData['result']?.toString() ?? '' : '';
      if (enc.isEmpty) return const [];
      final route = isTv ? 'tv' : 'movie';
      final response = await http
          .get(
            Uri.parse('https://vidlink.pro/api/b/$route/$enc$suffix'),
            headers: {
              'User-Agent': _userAgent,
              'Origin': 'https://vidlink.pro',
              'Referer': 'https://vidlink.pro/',
            },
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return const [];
      final data = jsonDecode(response.body);
      final stream = data is Map ? data['stream'] : null;
      final qualities = stream is Map ? stream['qualities'] : null;
      if (qualities is! Map || qualities.isEmpty) return const [];
      final offers = <DirectSourceOffer>[];
      for (final entry in qualities.entries) {
        final node = entry.value;
        if (node is! Map) continue;
        final url = node['url']?.toString() ?? '';
        if (!url.startsWith('http')) continue;
        final quality = entry.key.toString();
        final label = RegExp(r'^\d+$').hasMatch(quality) ? '$quality' : quality;
        offers.add(
          DirectSourceOffer(
            url: url,
            server: 'VidLink $label',
            referer: 'https://vidlink.pro/',
          ),
        );
      }
      return offers;
    } catch (_) {
      return const [];
    }
  }

  Future<List<DirectSourceOffer>> _unwrapMoviesapi(String pageUrl) async {
    try {
      final uri = Uri.parse(pageUrl);
      // pageUrl: https://moviesapi.to/movie/{tmdb} or /tv/{tmdb}/{s}/{e}
      final segs = List.of(uri.pathSegments);
      final isTv = segs.isNotEmpty && segs.first == 'tv';
      final id = segs.isEmpty ? '' : segs.removeAt(0);
      if (id.isEmpty) return const [];
      final apiPath = isTv && segs.length >= 3
          ? '/v1/tv/$id/${segs[0]}/${segs[1]}'
          : '/v1/movie/$id';
      final request = await HttpClient()
          .getUrl(Uri.parse('https://moviesapi.to/api/vidora$apiPath'));
      final headers = request.headers;
      headers.set('x-player-key', _moviesapiKey);
      headers.set(HttpHeaders.userAgentHeader, _userAgent);
      headers.set(HttpHeaders.refererHeader, pageUrl);
      headers.set('Origin', 'https://moviesapi.to');
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      final body = await response.transform(utf8.decoder).join();
      final data = jsonDecode(body);
      if (data is! Map || data['result'] != true) return const [];
      final sources = data['sources'];
      if (sources is! List || sources.isEmpty) return const [];
      final first = sources.first;
      if (first is! Map) return const [];
      final streamUrl = first['url']?.toString() ?? '';
      if (!streamUrl.startsWith('http')) return const [];
      return [
        DirectSourceOffer(url: streamUrl, server: 'MoviesAPI', referer: pageUrl),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<List<DirectSourceOffer>> _runServer(
    ({String id, String name, String movie, String tv}) server,
    String pageUrl,
  ) async {
    // vidsrc: unwrap in Dart. The wrapper's play gate lives in a cross-origin
    // iframe Android user scripts can never reach, but the landing HTML
    // carries the real player URL (player.php, autoplay on). Loading that
    // player page directly works ONLY with the landing page as Referer —
    // without it the server answers 404.
    var url = pageUrl;
    if (server.id == 'vidlink') {
      // VidLink's browserless API: multi-quality direct MP4s in one call.
      final offers = await _unwrapVidlink(pageUrl);
      if (offers.isNotEmpty) return offers;
    }
    if (server.id == 'moviesapi') {
      // VidSpark/Vidora API — a plain JSON call in Dart first; when the
      // site's bot filter blocks the Dart client, the webview flow below
      // fetches the same API from inside the page (DSVIDORA).
      final offers = await _unwrapMoviesapi(pageUrl);
      if (offers.isNotEmpty) return offers;
    }
    if (server.id == 'vidsrc') {
      final unwrapped = await _unwrapVidsrc(pageUrl);
      if (unwrapped != null) {
        url = unwrapped.$1;
        _loadReferer = unwrapped.$2;
      } else {
        _loadReferer = pageUrl;
      }
    } else {
      _loadReferer = pageUrl;
    }
    if (_headlessBusy) return const [];
    try {
      await _ensureHeadless();
    } catch (_) {
      return const [];
    }
    final headless = _headless;
    if (headless == null) return const [];

    _headlessBusy = true;
    mdblog('DS run ${server.id} url=$url');
    final collected = <String, String>{};
    var completer = Completer<List<DirectSourceOffer>>();
    Timer? settleTimer;

    void settle() {
      final pending = completer;
      if (pending.isCompleted) return;
      settleTimer?.cancel();
      final offers = <DirectSourceOffer>[];
      final pageReferer = url;
      collected.forEach((mediaUrl, _) {
        offers.add(
          DirectSourceOffer(
            url: mediaUrl,
            server: server.name,
            referer: pageReferer,
          ),
        );
      });
      pending.complete(offers);
    }

    void onCapture(String mediaUrl, String pageUrl) {
      // Stop playback the moment the playlist is captured — the player only
      // needed to fetch it; the hidden browser must never stream the video.
      if (collected.isEmpty) {
        final controller = headless.webViewController;
        if (controller != null) {
          unawaited(
            controller.evaluateJavascript(
              source:
                  'try{document.querySelectorAll("video").forEach(function(v)'
                  '{try{v.pause()}catch(e){}})}catch(e){}',
            ),
          );
        }
      }
      final uri = Uri.tryParse(mediaUrl);
      if (uri == null) return;
      final path = uri.path.toLowerCase();
      final isMedia =
          path.endsWith('.m3u8') ||
          path.endsWith('.mp4') ||
          path.endsWith('.mpd') ||
          path.endsWith('.mkv') ||
          path.contains('/playlist') ||
          // vidsrc player hosts serve the direct stream as /pl/<id>?token=...
          // (an MP4 playlist stream; the /content/…/page-N.html seek pages
          // and .vtt subtitles ride the same host and must not match).
          (path.contains('/pl/') &&
              !path.contains('/content/') &&
              !path.endsWith('.html') &&
              !path.endsWith('.vtt'));
      if (!isMedia) return;
      collected[mediaUrl] = pageUrl;
      // Give the player a moment to also fetch the variant playlist; if no
      // further media request arrives, settle with what we have.
      settleTimer?.cancel();
      settleTimer = Timer(_settledWindow, settle);
    }

    _captureSink = onCapture;
    try {
      final controller = headless.webViewController;
      if (controller == null) return const [];
      final referer = _loadReferer;
      await controller.loadUrl(
        urlRequest: URLRequest(
          url: WebUri(url),
          headers: {
            'User-Agent': _userAgent,
            if (referer != null && referer.isNotEmpty) 'Referer': referer,
          },
        ),
      );
      // Bounded: without a capture the settle timer never arms, and only
      // the caller's timeout would fire — leaving this function hanging on
      // the completer forever with _headlessBusy stuck true, which silently
      // killed every later server.
      final offers = await completer.future.timeout(
        const Duration(seconds: 20),
        onTimeout: () => const <DirectSourceOffer>[],
      );
      // Leave the settle window behind before the next server reuses the
      // webview, so a late variant fetch does not pollute the next capture.
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return offers;
    } catch (_) {
      return const [];
    } finally {
      settleTimer?.cancel();
      _captureSink = null;
      _headlessBusy = false;
      // Hard-stop everything the embed may still be playing before the
      // webview is reused (or dropped) — the hidden browser must never
      // stream behind the picker.
      final stopController = headless.webViewController;
      if (stopController != null) {
        await stopController
            .evaluateJavascript(source: _pauseAllScript)
            .catchError((_) {})
            .timeout(const Duration(seconds: 3), onTimeout: () {});
      }
    }
  }

  /// vidsrc unwrapping: vs_src.php hands a one-time landing token; the
  /// landing HTML embeds the real player URL. Returns (playerUrl, referer)
  /// — the player page must be loaded with the landing URL as Referer.
  Future<(String, String)?> _unwrapVidsrc(String embedPageUrl) async {
    try {
      final uri = Uri.parse(embedPageUrl);
      final segs = uri.pathSegments;
      // /embed/tv/{imdb}/{s}-{e} → vs_src.php?type=tv&id={imdb}&s=&e=
      // The app's video ids may carry a ':s:e' suffix (ttX:1:1) — strip it
      // and use it for the season/episode when no {s}-{e} segment follows.
      final marker = segs.indexOf('tv') >= 0 ? 'tv' : (segs.indexOf('movie') >= 0 ? 'movie' : '');
      final type = marker.isEmpty ? (uri.path.contains('/tv/') ? 'tv' : 'movie') : marker;
      final rest = marker.isEmpty
          ? segs
          : segs.skip(segs.indexOf(marker) + 1).toList();
      String idPart = rest.isNotEmpty ? rest.first : '';
      String extra = '';
      String seasonSuffix = '';
      if (idPart.contains(':')) {
        final pieces = idPart.split(':');
        idPart = pieces.first;
        if (pieces.length >= 3) seasonSuffix = pieces[2];
      }
      if (type == 'tv') {
        if (rest.length >= 2) {
          final m = RegExp(r'(\d+)(?:-(\d*))?').firstMatch(rest[1]);
          if (m != null) {
            final e = m.group(2);
            extra = '&s=${m.group(1)}&e=${(e == null || e.isEmpty) ? '1' : e}';
          }
        } else if (seasonSuffix.isNotEmpty) {
          extra = '&s=$seasonSuffix&e=1';
        }
      }
      if (idPart.isEmpty) return null;
      final response = await http
          .get(
            Uri.parse(
              'https://vidsrc.sh/vs_src.php?type=$type&id=$idPart$extra',
            ),
            headers: {
              'User-Agent': _userAgent,
              'Referer': embedPageUrl,
            },
          )
          .timeout(const Duration(seconds: 12));
      mdblog('DS unwrap vs_src ${response.statusCode} len=${response.body.length}');
      if (response.statusCode != 200) return null;
      final src = RegExp(
        r'"src"\s*:\s*"([^"]+)"',
      ).firstMatch(response.body)?.group(1);
      if (src == null || src.isEmpty) return null;
      // One HTTP hop into the landing page (same token — the landing is not
      // the single-use resource; it freely exposes playerUrl in its CFG).
      final landing = await http
          .get(
            Uri.parse(src),
            headers: {
              'User-Agent': _userAgent,
              'Referer': 'https://vidsrc.sh/',
            },
          )
          .timeout(const Duration(seconds: 12));
        mdblog('DS unwrap landing ${landing.statusCode} len=${landing.body.length}');
      if (landing.statusCode != 200) return (src, 'https://vidsrc.sh/');
      final playerPath = RegExp(
        r'"playerUrl"\s*:\s*"([^"]+)"',
      ).firstMatch(landing.body)?.group(1);
      mdblog('DS unwrap landing ok playerPath=${playerPath == null ? 'none' : 'found'}');
      if (playerPath == null || playerPath.isEmpty) return (src, 'https://vidsrc.sh/');
      final host = Uri.parse(src).host;
      final path = playerPath.replaceAll('\u0026', '&');
      final player = Uri.parse(src).scheme +
          '://' +
          host +
          (path.startsWith('/') ? path : '/$path');
      return (player, src);
    } catch (_) {
      return null;
    }
  }

  /// Runs in every frame after a server's capture settles: hard-stops any
  /// media the embed may have started, so the hidden browser sits silent
  /// between servers and never streams behind the picker.
  static const String _pauseAllScript = '''
(function(){
  try {
    var m = document.querySelectorAll('video,audio');
    for (var i = 0; i < m.length; i++) {
      try { m[i].pause(); } catch(e){}
      try { m[i].muted = true; } catch(e){}
    }
  } catch(e){}
})();
''';

  static const String _autoplayUserScript = '''
(function(){
  if (window.__dsAuto) return;
  window.__dsAuto = true;
  // MoviesAPI/VidSpark: the vidora API is a plain fetch inside the page —
  // fetch it here (browser TLS + cookies) and report it; Dart-side clients
  // get blocked by the site's bot filter.
  try {
    if (/moviesapi\.to/.test(location.host)) {
      var mseg = location.pathname.split('/').filter(Boolean);
      var path = null;
      if (mseg[0] === 'movie' && mseg[1]) path = '/v1/movie/' + mseg[1];
      if (mseg[0] === 'tv' && mseg.length >= 4) path = '/v1/tv/' + mseg[1] + '/' + mseg[2] + '/' + mseg[3];
      if (path) {
        fetch('/api/vidora' + path, { headers: { 'x-player-key': '3a67e8866ae1d2bb9e81fe7f73315a56eb3bdf5e3e755c7554c8be6910aa6b13' } })
          .then(function(r) { return r.json(); })
          .then(function(j) {
            try {
              var u = j && j.sources && j.sources[0] && j.sources[0].url;
              if (u) console.log('DSVIDORA ' + u);
            } catch (e) {}
          })
          .catch(function(e) {});
      }
    }
  } catch (e) {}
  // Report the stream-data API's verdict as seen inside the page (the
  // embedded 403/200 envelope is invisible to resource observers).
  try {
    var of = window.fetch;
    if (of && /player/.test(location.href)) {
      window.fetch = function(u, o) {
        var p = of.apply(this, arguments);
        try {
          if (String(u).indexOf('api.php') > -1) {
            p.then(function(r) {
              try {
                r.clone().json().then(function(j) {
                  console.log('DSAPI ' + JSON.stringify(j).substring(0, 400));
                });
              } catch (e) {}
            });
          }
        } catch (e) {}
        return p;
      };
    }
  } catch (e) {}
  var n = 0;
  var t = setInterval(function(){
    n++;
    try {
      var vs = document.querySelectorAll('video');
      for (var i = 0; i < vs.length; i++) {
        var v = vs[i];
        // The headless browser must never be heard: mute unconditionally,
        // including ad videos an unlucky click may have started.
        try { v.muted = true; } catch(e){}
        try { v.volume = 0; } catch(e){}
        // One play pulse per element: playback is only needed to trigger
        // the playlist fetch — pause it for good after two seconds so the
        // hidden browser never streams the actual video (data + background
        // noise). The pulse never repeats: an element that autoplayed on
        // its own gets the same one-shot pause treatment.
        if (!v.__dsPulsed) {
          v.__dsPulsed = true;
          try { if (v.paused) v.play(); } catch(e){}
          setTimeout(function(){ try { v.pause(); } catch(e){} }, 2000);
        }
      }
      var as = document.querySelectorAll('audio');
      for (var k = 0; k < as.length; k++) {
        try { as[k].muted = true; } catch(e){}
        try { as[k].volume = 0; } catch(e){}
        try { as[k].pause(); } catch(e){}
      }
      var gates = document.querySelectorAll(
        '.jw-gate,#landingLoad,.vjs-big-play-button,#bigPlay,[class*="play"],[id*="play"]'
      );
      for (var j = 0; j < gates.length; j++) {
        // Click each gate exactly once — re-clicking re-arms playback and
        // keeps the hidden browser streaming behind the picker.
        if (gates[j].__dsClicked) continue;
        gates[j].__dsClicked = true;
        try { gates[j].click(); } catch(e){}
      }
    } catch (e) {}
    if (n > 25) clearInterval(t);
  }, 800);
})();
''';

  Future<void> _ensureHeadless() async {
    if (_headless != null) return;
    final headless = HeadlessInAppWebView(
      initialSize: Size(800, 450),
      initialSettings: InAppWebViewSettings(
        javaScriptEnabled: true,
        userAgent: _userAgent,
        mediaPlaybackRequiresUserGesture: false,
        transparentBackground: false,
        useHybridComposition: true,
        supportMultipleWindows: false,
      ),
      initialUrlRequest: URLRequest(url: WebUri('about:blank')),
      initialUserScripts: UnmodifiableListView<UserScript>([
        // Play gates (e.g. vidsrc's landing bigPlay) live in cross-origin
        // IFRAMEs the main-frame JS can never reach, and evaluateJavascript
        // only touches the main frame. Run the click loop in EVERY frame via
        // a document-end user script: it clicks every play gate / video in
        // its own frame until playback starts.
        UserScript(
          source: _autoplayUserScript,
          forMainFrameOnly: false,
          injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        ),
      ]),
      onLoadStart: (controller, url) {
        mdblog('DS loadStart ${url?.host}${url?.path}');
      },
      onLoadStop: (controller, url) {
        mdblog('DS loadStop ${url?.host}${url?.path}');
      },
      onReceivedError: (controller, req, err) {
        mdblog('DS err ${err.description} url=${req.url.host}');
      },
      onReceivedHttpError: (controller, req, resp) {
        final u = req.url;
        mdblog('DS http ${resp.statusCode} main=${req.isForMainFrame} ${u.host}${u.path}');
      },
      onConsoleMessage: (controller, msg) {
        final m = msg.message;
        if (m.startsWith('DSAPI') || m.contains('DSAPI')) {
          mdblog('DS js $m');
        }
        if (m.startsWith('DSVIDORA')) {
          final streamUrl = m.replaceFirst('DSVIDORA ', '').trim();
          mdblog('DS vidora $streamUrl');
          _captureSink?.call(streamUrl, _loadReferer ?? streamUrl);
        }
      },
      onLoadResource: (controller, resource) {
        final sink = _captureSink;
        final url = resource.url;
        if (url != null) {
          final full = url.toString();
          final lower = full.toLowerCase();
          if (lower.contains('api.php') ||
              lower.contains('generate.php') ||
              lower.contains('/pl/') ||
              lower.contains('.m3u8') ||
              lower.contains('wasm')) {
            mdblog('DS full $full');
          }
        }
        if (sink == null || url == null) return;
        sink(url.toString(), url.toString());
      },
      shouldOverrideUrlLoading: (controller, action) async {
        final sink = _captureSink;
        final url = action.request.url.toString();
        final lower = url.toLowerCase();
        // Embed pages redirect the top frame to ad/redirect domains
        // (streamingnow.mov, pyppo.com, …) — the headless browser then plays
        // whatever lands there. Only the stream-host family may navigate.
        final host = Uri.tryParse(url)?.host ?? '';
        final allowed = host.isEmpty ||
            host.contains('vidsrc') ||
            host.contains('vidfast') ||
            host.contains('autoembed') ||
            host.contains('2embed') ||
            host.contains('multiembed') ||
            host.contains('vidlink') ||
            host.contains('moviesapi') ||
            host.contains('vixsrc') ||
            host.contains('vidzee') ||
            host.contains('vidy.') ||
            host.contains('vidcore') ||
            host.contains('videasy') ||
            host.contains('vidnest') ||
            host.contains('vsembed') ||
            host.contains('nontongo') ||
            host.contains('yapgrid') ||
            host.contains('mappletv') ||
            host.contains('123embed') ||
            host.contains('vidapi') ||
            host.contains('cinesrc') ||
            host.contains('cno.to') ||
            host.contains('modiplay') ||
            host.contains('cloudflare') ||
            host.contains('google') ||
            host.contains('cloudfront') ||
            host.contains('streambox') ||
            host.contains('goldenkite') ||
            host.contains('stormhive') ||
            host.contains('peakpine') ||
            host.contains('flooderrr') ||
            host.contains('hakunaymatata') ||
            host.contains('paretocdn') ||
            host.contains('dragonballzfans') ||
            host.contains('saffronandsky') ||
            host.contains('firandfable') ||
            host.contains('oakenorchard') ||
            host.contains('fernandfeather') ||
            host.contains('stellarconductornexus') ||
            host.endsWith('challenges.cloudflare.com');
        if (!allowed && action.isForMainFrame == true) {
          mdblog('DS blocked nav $host');
          return NavigationActionPolicy.CANCEL;
        }
        // Some embeds navigate the top frame to the media URL instead of
        // fetching it — capture those too, then keep the page.
        if (sink != null &&
            (lower.endsWith('.m3u8') ||
                lower.endsWith('.mp4') ||
                lower.endsWith('.mpd') ||
                ((Uri.tryParse(url)?.path.contains('/pl/') ?? false) &&
                    !lower.endsWith('.html') &&
                    !lower.endsWith('.vtt') &&
                    !lower.contains('/content/')))) {
          sink(url, url);
          return NavigationActionPolicy.CANCEL;
        }
        return NavigationActionPolicy.ALLOW;
      },
    );
    await headless.run();
    _headless = headless;
  }

  // ---------------------------------------------------------------------------
  // Persistence — resolved offers survive an app restart for the cache TTL.
  // ---------------------------------------------------------------------------

  Future<void> _loadPersisted() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final node in decoded) {
        if (node is! Map) continue;
        final key = node['key']?.toString() ?? '';
        final at = (node['at'] as num?)?.toInt() ?? 0;
        if (key.isEmpty || now - at > _cacheTtl.inMilliseconds) continue;
        final offers = <DirectSourceOffer>[];
        final rawOffers = node['offers'];
        if (rawOffers is List) {
          for (final offerNode in rawOffers) {
            if (offerNode is! Map) continue;
            final url = offerNode['url']?.toString() ?? '';
            if (url.isEmpty) continue;
            offers.add(
              DirectSourceOffer(
                url: url,
                server: offerNode['server']?.toString() ?? 'Direct',
                referer: offerNode['referer']?.toString() ?? '',
              ),
            );
          }
        }
        _memory[key] = _DirectCacheEntry(
          at: at,
          offers: List<DirectSourceOffer>.unmodifiable(offers),
        );
      }
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final entries = <Map<String, dynamic>>[];
      for (final entry in _memory.entries) {
        if (now - entry.value.at > _cacheTtl.inMilliseconds) continue;
        entries.add({
          'key': entry.key,
          'at': entry.value.at,
          'offers': [
            for (final offer in entry.value.offers)
              {
                'url': offer.url,
                'server': offer.server,
                'referer': offer.referer,
              },
          ],
        });
      }
      await prefs.setString(_cacheKey, jsonEncode(entries));
    } catch (_) {}
  }
}

class _DirectCacheEntry {
  const _DirectCacheEntry({required this.at, required this.offers});
  final int at;
  final List<DirectSourceOffer> offers;
}

/// Loopback HLS-rewriting proxy for direct-source streams.
///
/// Hosts like the vidsrc player pool serve HLS whose every level (master →
/// media → segments) uses relative paths; the per-session ?token= lives only
/// on the captured URL. ffmpeg/mpv resolve relative refs against the
/// playlist base WITHOUT carrying the query over, so raw playback 403s at
/// the first segment. This proxy rewrites every playlist level on the fly:
/// each ref is resolved against its parent URL, the parent's query (the
/// token) is appended when the ref has none, and the rewritten absolute URL
/// is handed back pointing INTO the proxy itself — so every hop (and every
/// segment byte) flows through the same loopback server with the offer's
/// User-Agent/Referer stamped on the upstream request.
class DirectSourceProxy {
  DirectSourceProxy._();
  static final DirectSourceProxy instance = DirectSourceProxy._();

  HttpServer? _server;
  final HttpClient _client = HttpClient();
  final Map<int, Map<String, String>> _headerSets = {};
  int _nextHeaderSet = 0;

  /// Rewrites [url] (a captured media URL) into a proxy URL that mpv can
  /// play end-to-end. [referer] and the shared playback UA are attached to
  /// every upstream request made through this stream.
  Future<String> register(String url, String referer) async {
    final base = await ensureStarted();
    final id = _nextHeaderSet++;
    _headerSets[id] = {
      'User-Agent': DirectSourceResolver.userAgentForPlayback,
      if (referer.isNotEmpty) 'Referer': referer,
    };
    return '$base/ds/hls?g=$id&u=${Uri.encodeComponent(url)}';
  }

  /// Fetches a proxied master playlist and returns one (url, label) pair per
  /// variant, each pointing at the proxied variant playlist. Empty when the
  /// master could not be read or carries no variants.
  static Future<List<(String, String)>> variantRows(String proxied) async {
    // MP4/direct-file streams have no master playlist — the 8s probe would
    // always burn itself out.
    final path = Uri.tryParse(proxied)?.path.toLowerCase() ?? '';
    if (path.endsWith('.mp4') || path.endsWith('.mkv') || path.endsWith('.ts')) {
      return const [];
    }
    try {
      final response = await http
          .get(Uri.parse(proxied))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return const [];
      final out = <(String, String)>[];
      String? res;
      for (final raw in response.body.split('\n')) {
        final line = raw.trim();
        if (line.startsWith('#EXT-X-STREAM-INF')) {
          final m = RegExp(
            r'RESOLUTION=(\d+)x(\d+)',
          ).firstMatch(line);
          res = m == null ? null : _resLabel(m.group(1)!, m.group(2)!);
        } else if (line.isNotEmpty && !line.startsWith('#')) {
          out.add((line, res ?? 'auto'));
          res = null;
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  static String _resLabel(String w, String h) {
    final height = int.tryParse(h) ?? 0;
    final width = int.tryParse(w) ?? 0;
    // Widescreen masters report the visible height (800 for 1080p content).
    final eff = height > width ? height : (height * 4 ~/ 3);
    if (eff >= 1600) return '2160p';
    if (eff >= 1000) return '1080p';
    if (eff >= 650) return '720p';
    if (eff >= 450) return '480p';
    return '360p';
  }

  Future<String> ensureStarted() async {
    final existing = _server;
    if (existing != null) return 'http://127.0.0.1:${existing.port}';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server = server;
    server.listen(
      (request) {
        unawaited(_handle(request));
      },
      onError: (Object _) {},
      cancelOnError: false,
    );
    return 'http://127.0.0.1:${server.port}';
  }

  Future<void> _handle(HttpRequest request) async {
    final upstream = Uri.tryParse(request.uri.queryParameters['u'] ?? '');
    final headerSet =
        _headerSets[int.tryParse(request.uri.queryParameters['g'] ?? '') ?? -1];
    if (upstream == null ||
        !upstream.hasScheme ||
        upstream.host.isEmpty ||
        headerSet == null) {
      request.response.statusCode = 400;
      await request.response.close();
      return;
    }
    StreamSubscription<List<int>>? sub;
    try {
      final clientReq = await _client.openUrl('GET', upstream);
      headerSet.forEach(clientReq.headers.set);
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) clientReq.headers.set(HttpHeaders.rangeHeader, range);
      final clientRes = await clientReq.close();

      // One subscription drives everything — re-listening a
      // single-subscription response throws, which is what made the first
      // cut of this proxy 502 every request. Playlists always begin with
      // #EXTM at byte 0, so the first chunk (≥5 bytes) decides the mode;
      // everything after either accumulates (playlist, small) or pipes
      // straight to the client (segments, unbounded).
      final response = request.response;
      final head = BytesBuilder(copy: true);
      var playlist = false;
      var started = false;
      final done = Completer<void>();
      sub = clientRes.listen(
        (chunk) {
          if (!started) {
            head.add(chunk);
            if (head.length < 5) return;
            final peek = String.fromCharCodes(head.toBytes().take(5));
            final mime = clientRes.headers.contentType?.toString() ?? '';
            if (peek == '#EXTM' || mime.contains('mpegurl')) {
              playlist = true;
              started = true;
              return;
            }
            started = true;
            response.statusCode = clientRes.statusCode;
            for (final name in const [
              HttpHeaders.contentTypeHeader,
              HttpHeaders.contentLengthHeader,
              HttpHeaders.contentRangeHeader,
              HttpHeaders.acceptRangesHeader,
            ]) {
              final value = clientRes.headers.value(name);
              if (value != null) response.headers.set(name, value);
            }
            response.add(head.takeBytes());
            return;
          }
          if (playlist) {
            head.add(chunk);
          } else {
            response.add(chunk);
          }
        },
        onDone: () {
          unawaited(
            _finish(request, clientRes, head, playlist, started, upstream,
                    headerSet)
                .whenComplete(done.complete),
          );
        },
        onError: (Object error) {
          if (!done.isCompleted) done.complete();
        },
        cancelOnError: false,
      );
      await done.future;
    } catch (_) {
      try {
        request.response.statusCode = 502;
        await request.response.close();
      } catch (_) {}
    }
  }

  Future<void> _finish(
    HttpRequest request,
    HttpClientResponse upstream,
    BytesBuilder head,
    bool playlist,
    bool started,
    Uri upstreamUrl,
    Map<String, String> headerSet,
  ) async {
    final response = request.response;
    try {
      if (!started) {
        // Empty upstream body — mirror the status and close.
        response.statusCode = upstream.statusCode;
        await response.close();
        return;
      }
      if (!playlist) {
        await response.close();
        return;
      }
      final body = utf8.decode(head.takeBytes(), allowMalformed: true);
      final port = _server!.port;
      final rewritten = _rewritePlaylist(body, upstreamUrl, headerSet, port);
      response.statusCode = 200;
      response.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/vnd.apple.mpegurl',
      );
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      response.add(utf8.encode(rewritten));
      await response.close();
    } catch (_) {
      try {
        response.statusCode = 502;
        await response.close();
      } catch (_) {}
    }
  }

  /// Rewrites every playlist ref (entries and URI="" attributes) into a
  /// proxy URL carrying the resolved absolute target and this stream's
  /// header-set id. The parent's query (the token) is appended to refs that
  /// resolve without one.
  String _rewritePlaylist(
    String body,
    Uri base,
    Map<String, String> headerSet,
    int port,
  ) {
    final parentQuery = base.hasQuery ? base.query : '';
    final proxyId = _idOf(headerSet);
    final lines = body.split('\n');
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trimRight();
      if (line.isEmpty) continue;
      if (!line.startsWith('#')) {
        final ref = line.trim();
        if (ref.isEmpty) continue;
        var abs = base.resolve(ref);
        if (!abs.hasQuery && parentQuery.isNotEmpty) {
          abs = abs.replace(query: parentQuery);
        }
        lines[i] = _proxyUrl(abs, proxyId, port);
      } else if (line.startsWith('#EXT-X-KEY') ||
          line.startsWith('#EXT-X-MAP') ||
          line.startsWith('#EXT-X-MEDIA') ||
          line.startsWith('#EXT-X-I-FRAME-STREAM-INF')) {
        line = line.replaceAllMapped(
          RegExp('URI="([^"]+)"'),
          (match) {
            final ref = match.group(1)!;
            try {
              var abs = base.resolve(ref);
              if (!abs.hasQuery && parentQuery.isNotEmpty) {
                abs = abs.replace(query: parentQuery);
              }
              return 'URI="${_proxyUrl(abs, proxyId, port)}"';
            } catch (_) {
              return match.group(0)!;
            }
          },
        );
        lines[i] = line;
      }
    }
    return lines.join('\n');
  }

  int _idOf(Map<String, String> headerSet) {
    for (final entry in _headerSets.entries) {
      if (identical(entry.value, headerSet)) return entry.key;
    }
    return -1;
  }

  String _proxyUrl(Uri target, int id, int port) {
    return 'http://127.0.0.1:$port/ds/hls?g=$id&u=${Uri.encodeComponent(target.toString())}';
  }
}
