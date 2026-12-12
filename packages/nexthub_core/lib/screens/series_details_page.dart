part of 'screens.dart';

// One episode row of the season download picker, drawn exactly like the
// held-menu row: hairline separators, a press fill instead of a ripple, the
// E-number in the accent column and the label in the menu's ink.
class _HeldPickerRow extends StatefulWidget {
  const _HeldPickerRow({
    required this.value,
    required this.number,
    required this.title,
    required this.onTap,
  });

  final dynamic value;
  final dynamic number;
  final String title;
  final VoidCallback onTap;

  @override
  State<_HeldPickerRow> createState() => _HeldPickerRowState();
}

class _HeldPickerRowState extends State<_HeldPickerRow> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: _down ? heldMenuPressed : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 30,
                child: Text(
                  'E${widget.number}',
                  style: TextStyle(
                    inherit: false,
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .4,
                    color: heldMenuIcon,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    inherit: false,
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: heldMenuLabel,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SeriesDetailsPage extends StatefulWidget {
  final MediaItem series;
  final EmbyServerMatch? embyMatch;

  const SeriesDetailsPage({super.key, required this.series, this.embyMatch});

  @override
  State<SeriesDetailsPage> createState() => _SeriesDetailsPageState();
}

class _SeriesDetailsPageState extends State<SeriesDetailsPage> {
  int selectedSeason = 1;
  int totalSeasons = 1;
  int? seriesId;
  int? _tvdbSeriesId;
  String? imdbId;
  Map<String, double> _episodeRatings = const {};
  bool isLoadingEpisodes = true;
  List<dynamic> episodes = [];
  List<Map<String, dynamic>> _cinemetaEpisodes = const [];
  List<EmbyLibraryItem> _embySeasons = const [];
  String rating = 'N/A';
  String imdbRating = 'N/A';
  String rottenTomatoesRating = '';
  // Empty until a real rating arrives — a placeholder would read as
  // wrong info (every unrated title showing TV-MA).
  String contentRating = '';
  String releaseYear = '';
  String tagline = '';

  /// Harbor SeasonExplorer: poster per season, straight from the TMDB
  /// details payload we already fetch for the rest of the page.
  final Map<int, String> _tmdbSeasonPosters = {};
  String genresStr = '';

  /// The About overview: seeded from the catalog payload, enriched from
  /// the TMDB details fetch when the payload carries none.
  String seriesOverview = '';
  String logoUrl = '';
  String fanartPosterUrl = '';
  String officialBackdropUrl = '';
  String fanartLogoUrl = '';
  final Map<int, Map<int, TvdbEpisodeMetadata>> _tvdbEpisodesBySeason = {};
  String awardsText = '';
  bool isAwardWinner = false;
  List<CastItem> castList = [];
  List<MediaItem> similarSeries = [];
  bool isPlayed = false;
  bool isDownloaded = false;
  bool isFavorite = false;

  /// Harbor `titleHomeServers`: the server brand shows whenever a home
  /// server hosts this title — not only when the page was opened from
  /// that server's tab. Resolved against the configured servers when the
  /// page wasn't handed a match.
  EmbyServerMatch? _resolvedEmbyMatch;
  String? selectedSubtitleTrackId;
  String? selectedExternalSubtitlePath;
  String? selectedExternalSubtitleName;

  @override
  void initState() {
    super.initState();
    TorrentDownloadManager().entries.addListener(_onDownloadsChanged);
    FavoritesManager().revision.addListener(_onFavoritesChanged);
    isFavorite = FavoritesManager().isInFavorites(widget.series.id);
    unawaited(FavoritesManager().load());
    imdbId = widget.series.imdbId;
    seriesOverview = widget.series.overview;
    if (widget.series.rating != 'N/A') {
      rating = widget.series.rating;
      if (!widget.series.hasTmdbId) imdbRating = widget.series.rating;
    }
    releaseYear =
        RegExp(r'\b(?:19|20)\d{2}\b')
            .firstMatch(widget.series.releaseDate)
            ?.group(0) ??
        '';
    _fetchSeriesData();
    _resolveEmbyServerIcon();
  }

  void _onDownloadsChanged() {
    if (mounted) setState(() {});
  }

  void _onFavoritesChanged() {
    final next = FavoritesManager().isInFavorites(widget.series.id);
    if (mounted && next != isFavorite) setState(() => isFavorite = next);
  }

  Future<void> _toggleFavorite() async {
    await FavoritesManager().load();
    if (!mounted) return;
    final removing = FavoritesManager().isInFavorites(widget.series.id);
    FavoritesManager().toggleFavorites(widget.series);
    showAppToast(
      context,
      removing ? 'Removed from Favorites.' : 'Added to Favorites.',
    );
  }

  String get _detailBackdrop {
    if (officialBackdropUrl.isNotEmpty) {
      return highestQualityTmdbBackdrop(officialBackdropUrl);
    }
    final supplied = highestQualityTmdbBackdrop(widget.series.backdrop);
    return supplied.isNotEmpty ? supplied : widget.series.poster;
  }

  @override
  void dispose() {
    TorrentDownloadManager().entries.removeListener(_onDownloadsChanged);
    FavoritesManager().revision.removeListener(_onFavoritesChanged);
    super.dispose();
  }

  Future<void> _fetchSeriesData() async {
    _seedEmbyDetails();
    final embyItem = widget.embyMatch?.item;
    imdbId ??= widget.series.imdbId;
    var resolvedId = widget.series.hasTmdbId && widget.series.id > 0
        ? widget.series.id
        : embyItem?.tmdbId;
    if (resolvedId == null || resolvedId <= 0) {
      // Watch entries imported from a tracker arrive with no TMDB id —
      // resolve the identity once before the page reads it (Harbor hydrates
      // the meta the same way).
      final resolution = await TmdbIdentity.forItem(
        widget.series,
        imdbHint: imdbId,
      );
      resolvedId = resolution?.tmdbId;
      imdbId ??= resolution?.imdbId;
    }
    if (tmdbApiKey.isEmpty) {
      if (widget.embyMatch != null) {
        await _fetchSeasonEpisodes(1);
        unawaited(_fetchOmdbRating());
        return;
      }
      await _fetchCinemetaSeriesData();
      unawaited(_fetchOmdbRating());
      if (mounted) setState(() => isLoadingEpisodes = false);
      return;
    }
    if (resolvedId == null || resolvedId <= 0) {
      if (embyItem?.isSeries == true) {
        await _fetchSeasonEpisodes(1);
      }
      if (mounted) setState(() => isLoadingEpisodes = false);
      unawaited(_fetchOmdbRating());
      return;
    }
    try {
      // Search is unnecessary here: MediaItem.id already contains the TMDB id.
      seriesId = resolvedId;
      final responses = await Future.wait([
        http.get(
          Uri.https('api.themoviedb.org', '/3/tv/$seriesId', {
            'api_key': tmdbApiKey,
            'append_to_response': 'external_ids',
          }),
        ),
        http.get(
          Uri.https('api.themoviedb.org', '/3/tv/$seriesId/credits', {
            'api_key': tmdbApiKey,
          }),
        ),
        http.get(
          Uri.https('api.themoviedb.org', '/3/tv/$seriesId/images', {
            'api_key': tmdbApiKey,
            'include_image_language': 'en,null',
          }),
        ),
        http.get(
          Uri.https('api.themoviedb.org', '/3/tv/$seriesId/recommendations', {
            'api_key': tmdbApiKey,
          }),
        ),
      ]);

      if (responses[0].statusCode == 200) {
        final data = json.decode(responses[0].body);
        final backdropPath = data['backdrop_path']?.toString() ?? '';
        officialBackdropUrl = backdropPath.isEmpty
            ? ''
            : 'https://image.tmdb.org/t/p/original$backdropPath';
        final externalIds = data['external_ids'];
        if (externalIds is Map) {
          imdbId = externalIds['imdb_id']?.toString();
          _tvdbSeriesId = int.tryParse('${externalIds['tvdb_id'] ?? ''}');
          if (_tvdbSeriesId != null &&
              _tvdbSeriesId! > 0 &&
              fanartApiKeyNotifier.value.isNotEmpty) {
            unawaited(_loadFanartArtwork(_tvdbSeriesId!));
          }
        }
        // The TMDB fetch just gave us the real ids: retry the server
        // lookup with them when the first pass had to guess.
        _resolveEmbyServerIcon();
        if (imdbId != null && imdbId!.startsWith('tt')) {
          unawaited(
            EpisodeRatingsService.forSeries(imdbId!).then((ratings) {
              if (mounted && ratings.isNotEmpty) {
                setState(() => _episodeRatings = ratings);
              }
            }),
          );
        }
        totalSeasons = data['number_of_seasons'] ?? 1;
        final seasons = data['seasons'] as List?;
        if (seasons != null) {
          _tmdbSeasonPosters.addAll({
            for (final seasonData in seasons)
              if (seasonData['season_number'] != null &&
                  seasonData['poster_path'] != null)
                (seasonData['season_number'] as num).toInt():
                    'https://image.tmdb.org/t/p/w185${seasonData['poster_path']}',
          });
        }
        final voteAverage = (data['vote_average'] as num?)?.toDouble() ?? 0.0;
        rating = voteAverage.toStringAsFixed(1);

        tagline = data['tagline'] ?? '';
        final tmdbOverview = data['overview'] as String?;
        if (tmdbOverview != null && tmdbOverview.trim().isNotEmpty) {
          seriesOverview = tmdbOverview;
        }
        releaseYear = (data['first_air_date'] as String?)?.split('-')[0] ?? '';

        final genres = data['genres'] as List?;
        if (genres != null && genres.isNotEmpty) {
          genresStr = genres.map((e) => e['name']).take(3).join(', ');
        }
      }

      if (responses[1].statusCode == 200) {
        final creditsData = json.decode(responses[1].body);
        final cast = creditsData['cast'] as List?;
        if (cast != null) {
          castList = cast.take(12).map((e) => CastItem.fromJson(e)).toList();
        }
      }

      if (responses[2].statusCode == 200) {
        final imgData = json.decode(responses[2].body);
        final logos = imgData['logos'] as List?;
        if (logos != null && logos.isNotEmpty) {
          final englishLogo = logos.firstWhere(
            (e) => e['iso_639_1'] == 'en',
            orElse: () => logos.first,
          );
          if (englishLogo != null && englishLogo['file_path'] != null) {
            logoUrl =
                'https://image.tmdb.org/t/p/original${englishLogo['file_path']}';
          }
        }
      }

      if (responses[3].statusCode == 200) {
        final simData = json.decode(responses[3].body);
        final simResults = simData['results'] as List?;
        if (simResults != null) {
          similarSeries = simResults
              .where((e) => e['poster_path'] != null)
              .map((e) => MediaItem.fromTmdbJson(e, forceSeries: true))
              .toList();
        }
      }

      _fetchOmdbRating();
      _fetchSeasonEpisodes(1);
    } catch (_) {}

    if (mounted) setState(() => isLoadingEpisodes = false);
  }

  void _seedEmbyDetails() {
    final item = widget.embyMatch?.item;
    if (item == null) return;
    seriesOverview = item.overview.isEmpty ? seriesOverview : item.overview;
    rating = item.communityRating?.toStringAsFixed(1) ?? widget.series.rating;
    contentRating = item.officialRating.isEmpty
        ? contentRating
        : item.officialRating;
    releaseYear = item.productionYear?.toString() ?? '';
    genresStr = item.genres.take(3).join(', ');
    imdbId = (item.raw['ProviderIds'] as Map?)?['Imdb']?.toString();
    _tvdbSeriesId = int.tryParse(
      '${(item.raw['ProviderIds'] as Map?)?['Tvdb'] ?? ''}',
    );
    if (_tvdbSeriesId != null &&
        _tvdbSeriesId! > 0 &&
        fanartApiKeyNotifier.value.isNotEmpty) {
      unawaited(_loadFanartArtwork(_tvdbSeriesId!));
    }
    totalSeasons = (item.raw['ChildCount'] as num?)?.toInt() ?? totalSeasons;
  }

  Future<void> _ensureEmbySeasons() async {
    final match = widget.embyMatch;
    if (match == null || _embySeasons.isNotEmpty) return;
    final seasons = await EmbyClient(match.server).getSeasons(match.item.id);
    if (!mounted) return;
    setState(() {
      _embySeasons = seasons;
      totalSeasons = seasons.length;
      if (seasons.isNotEmpty &&
          !seasons.any((season) => season.indexNumber == selectedSeason)) {
        selectedSeason = seasons.first.indexNumber ?? 1;
      }
    });
  }

  Future<void> _fetchOmdbRating() async {
    final apiKey = effectiveOmdbApiKey;
    if (apiKey.isEmpty) return;
    try {
      final omdbParameters = <String, String>{'apikey': apiKey};
      if (imdbId != null && imdbId!.isNotEmpty) {
        omdbParameters['i'] = imdbId!;
      } else {
        omdbParameters['t'] = widget.series.title;
        omdbParameters['type'] = 'series';
      }
      final omdbUrl = Uri.https('www.omdbapi.com', '/', omdbParameters);
      final res = await http.get(omdbUrl);
      if (res.statusCode == 200) {
        final data = json.decode(res.body);
        if (data['imdbRating'] != null && data['imdbRating'] != 'N/A') {
          imdbRating = data['imdbRating'];
        }
        if (data['Rated'] != null && data['Rated'] != 'N/A') {
          contentRating = data['Rated'];
        }
        final ratingsList = data['Ratings'] as List?;
        if (ratingsList != null && mounted) {
          setState(() {
            for (var r in ratingsList) {
              if (r['Source'] == 'Rotten Tomatoes') {
                rottenTomatoesRating = r['Value'] ?? '';
              }
            }
          });
        }

        if (data['Awards'] != null && data['Awards'] != 'N/A') {
          final rawAwards = data['Awards'] as String;
          if (rawAwards.contains('Won') ||
              rawAwards.contains('Oscar') ||
              rawAwards.contains('Emmy') ||
              rawAwards.contains('Nominated')) {
            if (mounted) {
              setState(() {
                isAwardWinner = true;
                awardsText = rawAwards;
              });
            }
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _loadFanartArtwork(int tvdbId) async {
    final art = await MediaArtworkProviders.fanartSeries(
      fanartApiKeyNotifier.value,
      tvdbId,
    );
    if (!mounted || art == null) return;
    setState(() {
      fanartPosterUrl = art.poster ?? fanartPosterUrl;
      fanartLogoUrl = art.logo ?? fanartLogoUrl;
    });
  }

  Future<void> _enrichSeasonEpisodesWithTvdb(int seasonNumber) async {
    final apiKey = tvdbApiKeyNotifier.value.trim();
    if (apiKey.isEmpty || episodes.isEmpty) return;
    var tvdbId = _tvdbSeriesId;
    if ((tvdbId == null || tvdbId <= 0) && imdbId?.startsWith('tt') == true) {
      tvdbId = await MediaArtworkProviders.tvdbSeriesIdForImdb(apiKey, imdbId!);
      if (tvdbId != null && tvdbId > 0) _tvdbSeriesId = tvdbId;
    }
    if (tvdbId == null || tvdbId <= 0) return;
    if (!mounted) return;
    var tvdbEpisodes = _tvdbEpisodesBySeason[seasonNumber];
    if (tvdbEpisodes == null) {
      final languageCode = MediaArtworkProviders.tvdbLanguageCode(
        Localizations.localeOf(context).toLanguageTag(),
      );
      final results = await MediaArtworkProviders.tvdbEpisodes(
        apiKey: apiKey,
        seriesId: tvdbId,
        season: seasonNumber,
        languageCode: languageCode,
      );
      tvdbEpisodes = {for (final episode in results) episode.number: episode};
      _tvdbEpisodesBySeason[seasonNumber] = tvdbEpisodes;
    }
    if (!mounted || tvdbEpisodes.isEmpty) return;
    final enriched = episodes
        .map((raw) {
          final episode = Map<String, dynamic>.from(raw as Map);
          final number = int.tryParse('${episode['episode_number'] ?? ''}');
          final remote = number == null ? null : tvdbEpisodes![number];
          if (remote == null) return episode;
          final title = episode['name']?.toString().trim() ?? '';
          if (remote.name != null &&
              (title.isEmpty ||
                  RegExp(
                    r'^(episode|tba|tbd)\b',
                    caseSensitive: false,
                  ).hasMatch(title))) {
            episode['name'] = remote.name;
          }
          if ((episode['overview']?.toString().trim().isEmpty ?? true) &&
              remote.overview != null) {
            episode['overview'] = remote.overview;
          }
          if ((episode['still_path']?.toString().trim().isEmpty ?? true) &&
              (episode['still_url']?.toString().trim().isEmpty ?? true) &&
              remote.image != null) {
            episode['still_url'] = remote.image;
          }
          if ((episode['air_date']?.toString().trim().isEmpty ?? true) &&
              remote.aired != null) {
            episode['air_date'] = remote.aired;
          }
          if (episode['runtime'] == null && remote.runtime != null) {
            episode['runtime'] = remote.runtime;
          }
          return episode;
        })
        .toList(growable: false);
    if (mounted && selectedSeason == seasonNumber) {
      setState(() => episodes = enriched);
    }
  }

  Future<void> _fetchSeasonEpisodes(int seasonNum) async {
    setState(() => isLoadingEpisodes = true);

    final match = widget.embyMatch;
    if (match != null) {
      try {
        await _ensureEmbySeasons();
        final season = _embySeasons
            .where((value) => value.indexNumber == seasonNum)
            .firstOrNull;
        if (season == null) {
          if (mounted) {
            setState(() {
              episodes = [];
              isLoadingEpisodes = false;
            });
          }
          return;
        }
        final client = EmbyClient(match.server);
        final values = await client.getEpisodes(match.item.id, season.id);
        if (mounted) {
          setState(() {
            episodes = values
                .map(
                  (episode) => <String, dynamic>{
                    'emby_id': episode.id,
                    'name': episode.name,
                    'episode_number': episode.indexNumber ?? 0,
                    'season_number': episode.parentIndexNumber ?? seasonNum,
                    'overview': episode.overview,
                    'air_date': episode.raw['PremiereDate']?.toString() ?? '',
                    'runtime':
                        ((episode.raw['RunTimeTicks'] as num?)?.toInt() ?? 0) ~/
                        600000000,
                    'still_url': client.imageUri(episode).toString(),
                    'media_info': episode.mediaInfo,
                    'vote_average': episode.communityRating ?? 0,
                    'crew': const <dynamic>[],
                  },
                )
                .toList(growable: false);
            isLoadingEpisodes = false;
          });
          unawaited(_enrichSeasonEpisodesWithTvdb(seasonNum));
        }
        return;
      } catch (_) {
        if (mounted) setState(() => isLoadingEpisodes = false);
        return;
      }
    }
    if (_cinemetaEpisodes.isNotEmpty) {
      final seasonEpisodes = _cinemetaEpisodes
          .where((episode) => episode['season_number'] == seasonNum)
          .toList(growable: false);
      if (mounted) {
        setState(() {
          episodes = seasonEpisodes;
          isLoadingEpisodes = false;
        });
      }
      return;
    }
    if (seriesId == null) {
      if (mounted) setState(() => isLoadingEpisodes = false);
      return;
    }

    try {
      final epUrl = Uri.parse(
        'https://api.themoviedb.org/3/tv/$seriesId/season/$seasonNum?api_key=$tmdbApiKey',
      );
      final response = await http.get(epUrl);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (mounted) {
          setState(() {
            episodes = data['episodes'] ?? [];
            isLoadingEpisodes = false;
          });
          unawaited(_enrichSeasonEpisodesWithTvdb(seasonNum));
        }
        return;
      }
    } catch (_) {}

    if (mounted) setState(() => isLoadingEpisodes = false);
  }

  Future<void> _fetchCinemetaSeriesData() async {
    final id = imdbId ?? widget.series.imdbId;
    if (id == null || !RegExp(r'^tt\d+$').hasMatch(id)) return;
    try {
      final response = await http
          .get(Uri.https('v3-cinemeta.strem.io', '/meta/series/$id.json'))
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return;
      final decoded = json.decode(response.body);
      final meta = decoded is Map && decoded['meta'] is Map
          ? Map<String, dynamic>.from(decoded['meta'] as Map)
          : null;
      if (meta == null) return;
      final rawVideos = meta['videos'] as List? ?? const [];
      final videos = <Map<String, dynamic>>[];
      for (final raw in rawVideos.whereType<Map>()) {
        final season = int.tryParse('${raw['season'] ?? ''}');
        final number = int.tryParse('${raw['episode'] ?? ''}');
        if (season == null || number == null || season < 0 || number <= 0) {
          continue;
        }
        final thumbnail = raw['thumbnail']?.toString() ?? '';
        videos.add({
          'season_number': season,
          'episode_number': number,
          'name':
              (raw['title'] ?? raw['name'])?.toString() ?? 'Episode $number',
          'overview': (raw['overview'] ?? raw['description'])?.toString() ?? '',
          'air_date': raw['released']?.toString() ?? '',
          'still_path': '',
          'still_url': thumbnail,
          if (raw['runtime'] != null) 'runtime': raw['runtime'],
        });
      }
      final seasons = videos
          .map((episode) => episode['season_number'] as int)
          .where((season) => season > 0)
          .toSet();
      final score = double.tryParse(meta['imdbRating']?.toString() ?? '') ?? 0;
      final releaseInfo = meta['releaseInfo']?.toString() ?? '';
      final year = RegExp(r'\b(?:19|20)\d{2}\b')
          .firstMatch(releaseInfo)
          ?.group(0);
      final genres = meta['genres'] as List?;
      if (!mounted) return;
      setState(() {
        imdbId = id;
        if (seriesOverview.isEmpty) {
          seriesOverview = meta['description']?.toString() ?? '';
        }
        if (score > 0) {
          rating = score.toStringAsFixed(1);
          imdbRating = rating;
        }
        if (year != null) releaseYear = year;
        if (genres != null && genresStr.isEmpty) {
          genresStr = genres
              .map((genre) => genre.toString())
              .take(3)
              .join(', ');
        }
        _cinemetaEpisodes = videos;
        totalSeasons = seasons.isEmpty
            ? 1
            : seasons.reduce((a, b) => a > b ? a : b);
        episodes = videos
            .where((episode) => episode['season_number'] == selectedSeason)
            .toList(growable: false);
      });
    } catch (_) {}
  }

  void _openEpisodeDetailsSheet(dynamic ep) {
    HapticFeedback.mediumImpact();
    final episodeSheet = EpisodeDetailsSheet(
      episode: ep,
      seasonNumber: selectedSeason,
      seriesTitle: widget.series.title,
      series: widget.series,
      backdrop: _detailBackdrop,
      seriesLogoUrl: logoUrl,
      imdbId: imdbId,
    );
    if (tabletTvDetailsLayoutApplies(
      context,
      tabletTvDetailsLayoutNotifier.value,
    )) {
      showDialog<void>(
        context: context,
        // Stay in the nested navigator: the floating rail stays visible.
        useRootNavigator: false,
        barrierColor: Colors.black.withValues(alpha: .72),
        builder: (dialogContext) {
          final size = MediaQuery.sizeOf(dialogContext);
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 30,
              vertical: 24,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: SizedBox(
                width: size.width - 60,
                height: size.height - 48,
                child: EpisodeDetailsSheet(
                  episode: ep,
                  seasonNumber: selectedSeason,
                  seriesTitle: widget.series.title,
                  series: widget.series,
                  backdrop: _detailBackdrop,
                  seriesLogoUrl: logoUrl,
                  imdbId: imdbId,
                  wideLayout: true,
                ),
              ),
            ),
          );
        },
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => episodeSheet,
    );
  }

  Future<void> _downloadSeriesEpisode() async {
    if (episodes.isEmpty || imdbId == null || imdbId!.isEmpty) {
      showAppToast(
        context,
        'Open an episode with an available source first.',
        error: true,
      );
      return;
    }
    // The held-menu surface at the picker's own size: the frosted plate,
    // rim, hairline dividers and press-fill rows of the long-press menu.
    final episode = await showDialog<dynamic>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: .30),
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: HeldMenuSurface(
          radius: 22,
          child: SizedBox(
            width: 420,
            height: (MediaQuery.sizeOf(dialogContext).height * .55)
                .clamp(240.0, 500.0)
                .toDouble(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                // The menu header, in the held menu's label style.
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                  child: Text(
                    'Download from Season $selectedSeason',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      inherit: false,
                      fontFamily: 'ThmanyahSerifText',
                      decoration: TextDecoration.none,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: heldMenuLabel,
                    ),
                  ),
                ),
                Divider(height: 1, thickness: .6, color: heldMenuSeparator),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < episodes.length; i++) ...[
                          if (i > 0)
                            Divider(
                              height: 1,
                              thickness: .6,
                              color: heldMenuSeparator,
                            ),
                          _HeldPickerRow(
                            value: episodes[i],
                            number: episodes[i]['episode_number'] ?? i + 1,
                            title: () {
                              final name = episodes[i]['name']
                                  ?.toString()
                                  .trim();
                              return name?.isNotEmpty == true
                                  ? name!
                                  : 'Episode ${episodes[i]['episode_number'] ?? i + 1}';
                            }(),
                            onTap: () =>
                                Navigator.pop(dialogContext, episodes[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (episode == null || !mounted) return;
    final rawNumber = episode['episode_number'] ?? 1;
    final episodeNumber = int.tryParse('$rawNumber') ?? 1;
    final videoId = '${imdbId!}:$selectedSeason:$episodeNumber';
    final name = episode['name']?.toString().trim();
    final episodeItem = MediaItem(
      id: widget.series.id,
      title: name?.isNotEmpty == true ? name! : 'Episode $episodeNumber',
      meta: widget.series.meta,
      poster: widget.series.poster,
      backdrop: _detailBackdrop,
      isSeries: true,
      overview: episode['overview']?.toString() ?? widget.series.overview,
      rating: widget.series.rating,
      releaseDate: episode['air_date']?.toString() ?? widget.series.releaseDate,
      voteAverage:
          (episode['vote_average'] as num?)?.toDouble() ??
          widget.series.voteAverage,
    );
    await openStremioStreamPicker(
      context,
      episodeItem,
      videoType: 'series',
      videoId: videoId,
      localEntry: LocalLibraryManager().findEpisode(
        widget.series.title,
        selectedSeason,
        episodeNumber,
        airDate: episode['air_date']?.toString(),
      ),
      downloadMode: true,
    );
    if (mounted && TorrentDownloadManager().hasWatchKey(videoId)) {
      setState(() => isDownloaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailSections = <Widget Function()>[
      _buildUnifiedInfoCard,
      () => const SizedBox(height: 24),
      _buildSeasonsAndEpisodesSection,
      () => const SizedBox(height: 26),
      if (castList.isNotEmpty) _buildCastSection,
      () => const SizedBox(height: 26),
      if (similarSeries.isNotEmpty) _buildMoreLikeThisSection,
    ];
    return Scaffold(
      backgroundColor: backgroundColor,
      body: HeldPressRegion(
        // Harbor detail page-background right-click: the title's menu at the
        // press point, without lifting the page.
        capture: false,
        onLongPress: () =>
            unawaited(showMediaContextMenu(context, widget.series)),
        child: Stack(
          children: [
            Positioned(
              top: -100,
              right: -100,
              child: GlowOrb(color: violetColor, size: 320),
            ),
            Positioned(
              top: 700,
              left: -140,
              child: GlowOrb(color: cyanColor, size: 320),
            ),
            Positioned(
              bottom: 100,
              right: -120,
              child: GlowOrb(color: pinkColor, size: 280),
            ),

            Positioned.fill(
              child: ValueListenableBuilder<bool>(
                valueListenable: tabletTvDetailsLayoutNotifier,
                builder: (context, enabled, _) {
                  if (tabletTvDetailsLayoutApplies(context, enabled)) {
                    return _buildTabletTvDetailsLayout();
                  }
                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _buildHeroHeader()),
                      SliverPadding(
                        // Content footer clears the floating nav in its tallest
                        // state (expanded bar + docked mini).
                        padding: EdgeInsets.fromLTRB(
                          16,
                          18,
                          16,
                          harborBottomInset(context) + 12,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (_, index) => detailSections[index](),
                            childCount: detailSections.length,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),

            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: buildTopBlurHeader(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabletTvDetailsLayout() {
    final backdrop = _detailBackdrop;
    return TabletTvDetailsLayout(
      backdropUrl: backdrop,
      posterUrl: widget.series.poster.isNotEmpty
          ? widget.series.poster
          : fanartPosterUrl,
      logoUrl: logoUrl.isNotEmpty ? logoUrl : fanartLogoUrl,
      title: widget.series.title,
      // The phone hero's bars and info boxes, in the tablet column.
      sourceBar: _buildHeroSourceBar(),
      infoCard: _buildUnifiedInfoCard(),
      // The phone's play pill + action circles row (same picker wiring as
      // LocalMediaPlaybackBar) — replaces the separate bar + toolbar pair.
      playbackBar: ValueListenableBuilder<List<WatchProgressEntry>>(
        valueListenable: WatchProgressManager().entries,
        builder: (context, progressEntries, _) => _buildTabletHeroActionRow(
          _heroPlayLabel(progressEntries, title: widget.series.title),
          play: _playHeroSeriesEpisode(),
        ),
      ),
      actionsBar: const SizedBox.shrink(),
      // Cast & crew sits in the old dead space under the action row;
      // episodes and MORE LIKE THIS stay below.
      inlineCast: castList.isNotEmpty ? _buildCastSection() : null,
      belowContent: [
        _buildSeasonsAndEpisodesSection(),
        if (similarSeries.isNotEmpty) const SizedBox(height: 26),
        if (similarSeries.isNotEmpty) _buildMoreLikeThisSection(),
      ],
    );
  }

  Widget _buildPlaybackBar() => LocalMediaPlaybackBar(
    item: widget.series,
    providedInfo: widget.embyMatch?.item.mediaInfo,
    onSubtitleSelected: (id) => setState(() {
      selectedSubtitleTrackId = id;
      selectedExternalSubtitlePath = null;
      selectedExternalSubtitleName = null;
    }),
    onExternalSubtitleSelected: (file) => setState(() {
      selectedSubtitleTrackId = null;
      selectedExternalSubtitlePath = file['path'] as String?;
      selectedExternalSubtitleName = file['fileName'] as String?;
    }),
    onPlay: () {
      final target = _heroSeriesEpisode;
      openStremioStreamPicker(
        context,
        widget.series,
        videoType: 'series',
        videoId: target.videoId,
        serverSearchTitle: widget.series.title,
        serverSeasonNumber: target.season,
        serverEpisodeNumber: target.episode,
        subtitleTrackId: selectedSubtitleTrackId,
        externalSubtitlePath: selectedExternalSubtitlePath,
        externalSubtitleName: selectedExternalSubtitleName,
      );
    },
  );

  /// Harbor smartPlay: Play on a series never queries the bare series
  /// id — addons return no streams without an episode suffix. Resolve
  /// the episode the way Harbor's play flow does: the resume entry's
  /// season/episode when progress exists, the first episode of the
  /// loaded season otherwise, and the coords ride along for the home
  /// server match.
  ({String videoId, int? season, int? episode}) get _heroSeriesEpisode {
    final base = imdbId ?? '';
    final entry = WatchProgressManager().findForItem(widget.series);
    int? season = entry?.seasonNumber;
    int? episode = entry?.episodeNumber;
    if (season == null || episode == null) {
      final resumeId = entry?.videoId ?? '';
      if (resumeId.contains(':')) {
        final parts = resumeId.split(':');
        if (parts.length >= 3) {
          season ??= int.tryParse(parts[parts.length - 2]);
          episode ??= int.tryParse(parts[parts.length - 1]);
        }
      }
    }
    if (season == null || episode == null) {
      // No progress: start from the first episode of Season 1, the way
      // Harbor's next-up resolves when nothing is watched.
      if (episodes.isNotEmpty) {
        for (final ep in episodes) {
          final rawSeason = ep['season_number'] ?? 1;
          final epSeason = int.tryParse('$rawSeason') ?? 1;
          if (epSeason != 1) continue;
          final rawEp = ep['episode_number'] ?? 1;
          episode = int.tryParse('$rawEp') ?? 1;
          season = 1;
          break;
        }
      }
      season ??= 1;
      episode ??= 1;
    }
    return (
      videoId: base.isEmpty ? base : '$base:$season:$episode',
      season: season,
      episode: episode,
    );
  }

  Widget _buildHeroHeader() {
    // Harbor detail hero (views/detail.tsx): the backdrop at its native
    // 16:9 — never cropped — with the title plate flowing beneath it,
    // dressed in our glass and palette.
    final backdrop = _detailBackdrop;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (backdrop.isNotEmpty)
                CachedNetworkImage(
                  imageUrl: backdrop,
                  fit: BoxFit.cover,
                  memCacheWidth: 1000,
                  errorWidget: (_, __, ___) =>
                      ColoredBox(color: backgroundColor),
                )
              else
                ColoredBox(color: backgroundColor),
              Positioned.fill(
                // Harbor left fade: keeps the plate readable over busy art.
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        backgroundColor.withValues(alpha: .85),
                        backgroundColor.withValues(alpha: 0),
                      ],
                      stops: const [0, .55],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 72,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        backgroundColor.withValues(alpha: 0),
                        backgroundColor,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Tagline slot: reserved height, so TMDB landing never shifts.
              SizedBox(
                height: 17,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    tagline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: .55),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // TitlePlate: fixed 62px slot, logo bottom-left like Harbor's.
              SizedBox(
                height: 62,
                width: double.infinity,
                child: (logoUrl.isNotEmpty || fanartLogoUrl.isNotEmpty)
                    ? CachedNetworkImage(
                        imageUrl: logoUrl.isNotEmpty ? logoUrl : fanartLogoUrl,
                        fit: BoxFit.contain,
                        alignment: Alignment.centerLeft,
                        memCacheWidth: 700,
                        errorWidget: (_, __, ___) =>
                            _heroTitle(widget.series.title),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _heroTitle(widget.series.title),
                      ),
              ),
              const SizedBox(height: 12),
              const SizedBox(height: 12),
              const SizedBox(height: 14),
              _buildHeroSourceBar(),
              const SizedBox(height: 12),
              ValueListenableBuilder<List<WatchProgressEntry>>(
                valueListenable: WatchProgressManager().entries,
                builder: (context, progressEntries, _) => _buildHeroActionRow(
                  _heroPlayLabel(progressEntries, title: widget.series.title),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Harbor smartPlay: the CTA reads Resume with the exact next episode
  /// when real progress exists on this series, Play otherwise.
  String _heroPlayLabel(
    List<WatchProgressEntry> entries, {
    required String title,
  }) {
    for (final entry in entries) {
      final seriesName = entry.seriesTitle?.toLowerCase();
      final matches =
          seriesName == title.toLowerCase() ||
          entry.item.title.toLowerCase() == title.toLowerCase();
      if (!matches) continue;
      if (entry.progress <= .01 || entry.progress >= .98) break;
      final season = entry.seasonNumber ?? 0;
      final episode = entry.episodeNumber ?? 0;
      if (season > 0 && episode > 0) {
        return 'Resume S$season E$episode';
      }
      return 'Resume';
    }
    return 'Play';
  }

  /// Harbor hero pills (canvas/85 capsules) in our glass: year, rating,
  /// genres — one fixed-height line, so async data never reflows.
  Widget _heroPills(List<String> labels) {
    // Only real content renders — a blank placeholder pill read as an
    // empty circle between the year and the runtime.
    final visibleLabels = labels
        .map((label) => label.trim())
        .where((label) => label.isNotEmpty)
        .toList(growable: false);
    return SizedBox(
      height: 28,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: visibleLabels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final label = visibleLabels[i];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withValues(alpha: .14)),
            ),
            child: Center(
              widthFactor: 1,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: .8),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _heroTitle(String title) => Text(
    title,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.left,
    style: const TextStyle(
      fontSize: 38,
      height: 1.02,
      letterSpacing: -.5,
      fontWeight: FontWeight.w900,
      color: Colors.white,
    ),
  );

  /// Harbor's availability pills, gathered into the glass bar with the
  /// ratings: the LocalLibraryBrand logo when the title is in local
  /// storage (`inLocalLibrary` in Harbor), the colored server brand when
  /// a home server hosts it (`titleHomeServers`), both when both.
  /// Harbor `titleHomeServers` semantics: ask every connected home
  /// server whether it hosts this series — by IMDb id when known, then
  /// by title (+ year when known). Icon-only: playback keeps the match
  /// the page was opened with.
  Future<void> _resolveEmbyServerIcon() async {
    if (widget.embyMatch != null || _resolvedEmbyMatch != null) return;
    await MediaSourceSettings().load();
    for (final server in MediaSourceSettings().servers) {
      if (!server.isConnected) continue;
      final client = EmbyClient(server);
      EmbyLibraryItem? item;
      final candidates = await client.getItems(
        includeItemTypes: 'Series',
        searchTerm: widget.series.title,
        limit: 30,
      );
      if (!mounted) return;
      final normalizedImdb = imdbId?.toLowerCase().trim();
      if (normalizedImdb != null && normalizedImdb.isNotEmpty) {
        item = candidates
            .where(
              (candidate) =>
                  (candidate.raw['ProviderIds'] as Map?)?['Imdb']
                      ?.toString()
                      .toLowerCase() ==
                  normalizedImdb,
            )
            .firstOrNull;
      }
      if (item == null) {
        final exact = candidates
            .where(
              (candidate) =>
                  candidate.name.toLowerCase().trim() ==
                  widget.series.title.toLowerCase().trim(),
            )
            .toList();
        item = exact.length == 1 ? exact.first : null;
      }
      if (!mounted) return;
      if (item == null) continue;
      final matched = item;
      setState(
        () =>
            _resolvedEmbyMatch = EmbyServerMatch(server: server, item: matched),
      );
      return;
    }
  }

  /// The pill labels the old hero pill row showed — now they live
  /// inside the source bar and scroll with the ratings.
  List<String> get heroPillLabels => [
    // only real labels render — no blank capsules
    releaseYear,
    contentRating,
    ...genresStr.split(', ').take(3),
  ].where((label) => label.trim().isNotEmpty).toList();

  Widget _buildHeroSourceBar() {
    final hasLocal = LocalLibraryManager().findFor(widget.series) != null;
    // Same check the download circle uses: the title lives in our
    // downloads when a torrent copy is on the device.
    final hasDownload = TorrentDownloadManager().hasMedia(
      widget.series.id,
      isSeries: true,
    );
    final hasServer = widget.embyMatch != null || _resolvedEmbyMatch != null;
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: AdaptiveBackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
          ),
          child: Row(
            children: [
              // Harbor's LocalVersionBadges: the green downloaded check
              // when a downloaded copy is on the device.
              if (hasDownload) ...[
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: const Color(0xE6101018),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.greenAccent.withValues(alpha: .75),
                    ),
                  ),
                  child: const HarborIcon(
                    HarborIcons.download_done_rounded,
                    color: Colors.greenAccent,
                    size: 12,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (hasLocal) ...[
                // The Library tab's Local glyph + label, exactly as the
                // user picked it.
                HarborIcon(
                  'hard-drive',
                  size: 17,
                  color: Colors.white.withValues(alpha: .85),
                ),
                const SizedBox(width: 4),
                Text(
                  'Local',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Colors.white.withValues(alpha: .85),
                  ),
                ),
              ],
              if (hasLocal && hasServer) const SizedBox(width: 8),
              if (hasServer)
                const HarborLogo(HarborServiceLogos.emby, size: 18),
              if (hasLocal || hasServer) const SizedBox(width: 12),
              // The pill row moved in: year, genres and runtime ride the
              // same glass bar as the availability icons and ratings. No
              // scrolling — the row scales down to fit naturally.
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      for (final label in heroPillLabels.take(3))
                        Container(
                          margin: const EdgeInsets.only(right: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          height: 22,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .07),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .16),
                            ),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              label,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      const SizedBox(width: 4),
                      DetailRatingMarks(
                        item: widget.series,
                        imdb: imdbRating,
                        rottenTomatoes: rottenTomatoesRating,
                      ),
                      // No real rating from any source: no chip at all.
                      if (contentRating.isNotEmpty) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          height: 22,
                          decoration: BoxDecoration(
                            color: appPaletteNotifier.value.accent.withValues(
                              alpha: .15,
                            ),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: appPaletteNotifier.value.accent.withValues(
                                alpha: .6,
                              ),
                            ),
                          ),
                          child: Center(
                            widthFactor: 1,
                            child: Text(
                              contentRating,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: appPaletteNotifier.value.accent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Harbor action row: Play — reading Resume with the exact next position
  /// when progress exists — with the supporting circles beside it.
  Widget _buildHeroActionRow(String playLabel) =>
      _heroActionRowBase(playLabel, play: _playHeroSeriesEpisode());

  VoidCallback _playHeroSeriesEpisode() {
    final target = _heroSeriesEpisode;
    return () => openStremioStreamPicker(
      context,
      widget.series,
      videoType: 'series',
      videoId: target.videoId,
      serverSearchTitle: widget.series.title,
      serverSeasonNumber: target.season,
      serverEpisodeNumber: target.episode,
      subtitleTrackId: selectedSubtitleTrackId,
      externalSubtitlePath: selectedExternalSubtitlePath,
      externalSubtitleName: selectedExternalSubtitleName,
    );
  }

  /// The phone hero's play pill, extracted so the tablet column can
  /// reuse the identical pill with the mockup arrangement.
  Widget _heroPlayPill(String playLabel, {required VoidCallback play}) =>
      BouncyButton(
        onTap: play,
        child: SizedBox(
          width: 150,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: .18),
                  blurRadius: 12,
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const HarborIcon(
                  HarborIcons.play_arrow_rounded,
                  color: Colors.black,
                  size: 25,
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      playLabel,
                      maxLines: 1,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
              ],
            ),
          ),
        ),
      );

  /// Shared: the phone hero keeps its spread circles + pill-right
  /// arrangement, built from the same pill and circles.
  Widget _heroActionRowBase(String playLabel, {required VoidCallback play}) {
    return Row(
      children: [
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: _heroActionCircles(),
          ),
        ),
        const SizedBox(width: 12),
        _heroPlayPill(playLabel, play: play),
      ],
    );
  }

  /// The tablet column's compact row — exactly the approved mockup:
  /// Play pill left, action circles right with tight 10px gaps.
  Widget _buildTabletHeroActionRow(
    String playLabel, {
    required VoidCallback play,
  }) {
    final children = <Widget>[_heroPlayPill(playLabel, play: play)];
    for (final c in _heroActionCircles()) {
      children.add(const SizedBox(width: 10));
      children.add(c);
    }
    return Row(children: children);
  }

  Widget _buildQuickActionToolbar() {
    // Harbor action row: supporting actions as Harbor's icon circles,
    // blown out in our glass. Every handler stays exactly as wired.
    return Wrap(spacing: 10, children: _heroActionCircles());
  }

  List<Widget> _heroActionCircles() {
    final accent = appPaletteNotifier.value.accent;
    Widget circle({
      required String icon,
      required VoidCallback onTap,
      bool active = false,
      Color? activeColor,
    }) => BouncyButton(
      onTap: onTap,
      // Follows the app's glass material setting like every other glass
      // surface (liquid glass / lightweight blur / solid fill).
      child: BitActionCircleGlass(
        active: active,
        activeColor: activeColor ?? accent,
        child: HarborIcon(
          icon,
          size: 20,
          color: active ? (activeColor ?? accent) : Colors.white70,
        ),
      ),
    );
    return [
      circle(
        icon: isDownloaded
            ? HarborIcons.file_download_done_rounded
            : HarborIcons.arrow_downward_rounded,
        active:
            isDownloaded ||
            TorrentDownloadManager().hasMedia(widget.series.id, isSeries: true),
        onTap: _downloadSeriesEpisode,
      ),
      circle(
        icon: isPlayed
            ? HarborUiIcons.markUnwatched
            : HarborUiIcons.markWatched,
        active: isPlayed,
        onTap: () {
          final next = !isPlayed;
          unawaited(WatchProgressManager().setWatched(widget.series, on: next));
          setState(() => isPlayed = next);
        },
      ),
      circle(
        icon: HarborIcons.star_rounded,
        active: isFavorite,
        onTap: () => unawaited(_toggleFavorite()),
      ),
      circle(
        icon: HarborUiIcons.trailer,
        onTap: () => unawaited(
          openProjectTrailer(context, widget.series, imdbId: imdbId),
        ),
      ),
    ];
  }

  Widget _buildUnifiedInfoCard() {
    final starringStr = castList.take(3).map((e) => e.name).join(', ');

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: AdaptiveBackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.07),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isAwardWinner) ...[
                RemoteActionFocus(
                  onActivate: () {},
                  borderRadius: BorderRadius.circular(8),
                  child: GestureDetector(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 2),
                          child: HarborIcon(
                            HarborIcons.emoji_events_rounded,
                            color: Color(0xFFFFD700),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RichText(
                            text: TextSpan(
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFFFD700),
                                height: 1.35,
                              ),
                              children: [TextSpan(text: awardsText)],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              RemoteActionFocus(
                onActivate: () {},
                borderRadius: BorderRadius.circular(8),
                child: GestureDetector(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.5,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                      children: [TextSpan(text: _aboutOverview)],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (starringStr.isNotEmpty)
                RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.white60,
                    ),
                    children: [
                      const TextSpan(
                        text: 'Starring: ',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                      TextSpan(
                        text: starringStr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The About copy: the TMDB-enriched overview, falling back to whatever
  /// the catalog or library payload carried — never an empty section.
  String get _aboutOverview {
    if (seriesOverview.trim().isNotEmpty) return seriesOverview;
    return widget.series.overview;
  }

  /// Harbor's formatAirDate: "Jan 20, 2008".
  String _formatAirDate(String iso) {
    final date = DateTime.tryParse(iso);
    if (date == null) return iso;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  Widget _buildSeasonsAndEpisodesSection() {
    final scale = tabletTvOrOptimizedMediaScale(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SEASONS & EPISODES',
          style: TextStyle(
            fontSize: 10.5 * scale,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.4,
            color: const Color(0xFFD9B96C),
          ),
        ),
        SizedBox(height: 14 * scale),
        // Harbor SeasonExplorer: one poster card per season, active season
        // outlined in the palette accent. Falls back to glass chips when
        // the posters aren't available (Emby library seasons, no TMDB art).
        if (_embySeasons.isEmpty && _tmdbSeasonPosters.isNotEmpty)
          SizedBox(
            height: 156 * scale,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              itemCount: _tmdbSeasonPosters.length,
              itemBuilder: (_, index) {
                final seasonNum = _tmdbSeasonPosters.keys.elementAt(index);
                final selected = selectedSeason == seasonNum;
                final accent = appPaletteNotifier.value.accent;
                return BouncyButton(
                  onTap: () {
                    setState(() => selectedSeason = seasonNum);
                    _fetchSeasonEpisodes(seasonNum);
                  },
                  child: SizedBox(
                    width: 90 * scale,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 2 / 3,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: selected
                                    ? accent
                                    : Colors.white.withValues(alpha: .18),
                                width: selected ? 2 : 1,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                selected ? 10 : 11,
                              ),
                              child: CachedNetworkImage(
                                imageUrl: _tmdbSeasonPosters[seasonNum]!,
                                fit: BoxFit.cover,
                                memCacheWidth: 400,
                                errorWidget: (_, __, ___) =>
                                    Container(color: raisedColor),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(height: 6 * scale),
                        Text(
                          'Season $seasonNum',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5 * scale,
                            fontWeight: selected
                                ? FontWeight.w800
                                : FontWeight.w500,
                            color: selected
                                ? accent
                                : Colors.white.withValues(alpha: .75),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          )
        else
          SizedBox(
            height: 38 * scale,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              // Nested list: kill the inherited system-inset sliver padding
              // that was pushing the chips row out of its 38px box.
              padding: EdgeInsets.zero,
              itemCount: _embySeasons.isEmpty
                  ? totalSeasons
                  : _embySeasons.length,
              itemBuilder: (_, index) {
                final seasonNum = _embySeasons.isEmpty
                    ? index + 1
                    : _embySeasons[index].indexNumber ?? index + 1;
                final selected = selectedSeason == seasonNum;
                return BouncyButton(
                  onTap: () {
                    setState(() => selectedSeason = seasonNum);
                    _fetchSeasonEpisodes(seasonNum);
                  },
                  child: Container(
                    margin: EdgeInsets.only(right: 10 * scale),
                    padding: EdgeInsets.symmetric(
                      horizontal: 18 * scale,
                      vertical: 9 * scale,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: selected
                          ? violetColor
                          : Colors.white.withValues(alpha: 0.08),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: selected ? 0.3 : 0.1,
                        ),
                      ),
                    ),
                    child: Text(
                      'Season $seasonNum',
                      style: TextStyle(
                        fontSize: 12 * scale,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        SizedBox(height: 16 * scale),
        isLoadingEpisodes
            ? Column(
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: EdgeInsets.only(bottom: 12 * scale),
                      child: Container(
                        height: 80 * scale,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                        ),
                        child: Row(
                          children: [
                            SizedBox(width: 10 * scale),
                            Container(
                              width: 95 * scale,
                              height: 60 * scale,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.07),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            SizedBox(width: 12 * scale),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  FractionallySizedBox(
                                    widthFactor: .45,
                                    child: Container(
                                      height: 10 * scale,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.09,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: 7 * scale),
                                  FractionallySizedBox(
                                    widthFactor: .8,
                                    child: Container(
                                      height: 8 * scale,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            SizedBox(width: 12 * scale),
                          ],
                        ),
                      ),
                    ),
                ],
              )
            : episodes.isEmpty
            ? const Text(
                'No episodes found.',
                style: TextStyle(color: Colors.white54),
              )
            : ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                // Nested list: zero padding — the default sliver padding
                // carried the status-bar inset and left a dead gap
                // between the season chips and the first row.
                padding: EdgeInsets.zero,
                itemCount: episodes.length,
                separatorBuilder: (_, __) => SizedBox(height: 12 * scale),
                itemBuilder: (_, i) {
                  final ep = episodes[i];
                  final epNum = ep['episode_number'] ?? (i + 1);
                  final epTitle = ep['name'] ?? 'Episode $epNum';
                  final stillPath = ep['still_path'];
                  final stillUrl = ep['still_url']?.toString();
                  final epImage = stillUrl?.isNotEmpty == true
                      ? stillUrl!
                      : stillPath != null
                      ? 'https://image.tmdb.org/t/p/w780$stillPath'
                      : _detailBackdrop;
                  final epRuntime = ep['runtime'] != null
                      ? '${ep['runtime']}m'
                      : '';
                  final airDateStr = ep['air_date']?.toString() ?? '';
                  // Harbor episode-row hairline: how far we are into this
                  // exact season/episode of this series.
                  double epFraction = 0;
                  final seasonNumI = int.tryParse('$selectedSeason') ?? 0;
                  final epNumI = int.tryParse('$epNum') ?? i + 1;
                  for (final entry in WatchProgressManager().entries.value) {
                    if (entry.seasonNumber == seasonNumI &&
                        entry.episodeNumber == epNumI &&
                        (entry.seriesTitle?.toLowerCase() ==
                                widget.series.title.toLowerCase() ||
                            entry.item.title.toLowerCase() ==
                                widget.series.title.toLowerCase())) {
                      epFraction = entry.progress.clamp(0.0, 1.0);
                      break;
                    }
                  }

                  return BouncyButton(
                    onTap: () => _openEpisodeDetailsSheet(ep),
                    onLongPress: () {
                      final episodeNumber = int.tryParse('$epNum') ?? i + 1;
                      final name = epTitle.toString();
                      final still = epImage;
                      final episodeItem = MediaItem(
                        id: widget.series.id,
                        title: widget.series.title,
                        meta:
                            'EPISODE • ${widget.series.title} S${selectedSeason.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}',
                        poster: still,
                        backdrop: still,
                        isSeries: true,
                        overview: ep['overview']?.toString() ?? '',
                        releaseDate: ep['air_date']?.toString() ?? '',
                      );
                      unawaited(
                        showMediaContextMenu(
                          context,
                          episodeItem,
                          videoType: 'series',
                          videoId: imdbId == null
                              ? null
                              : '$imdbId:${selectedSeason}:$episodeNumber',
                          serverSearchTitle: widget.series.title,
                          seasonNumber: selectedSeason,
                          episodeNumber: episodeNumber,
                          onDetails: () => _openEpisodeDetailsSheet(ep),
                        ),
                      );
                    },
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: AdaptiveBackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                        child: Stack(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.1),
                                ),
                              ),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: SizedBox(
                                      width: 95 * scale,
                                      height: 60 * scale,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          CachedNetworkImage(
                                            imageUrl: epImage,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, __, ___) =>
                                                Container(
                                                  color: Colors.white10,
                                                ),
                                          ),
                                          // Harbor row badge: the episode
                                          // number rides the still's corner.
                                          Positioned(
                                            top: 4 * scale,
                                            left: 4 * scale,
                                            child: Container(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 4 * scale,
                                                vertical: 1 * scale,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.black.withValues(
                                                  alpha: .72,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                      4 * scale,
                                                    ),
                                              ),
                                              child: Text(
                                                '$epNum',
                                                style: TextStyle(
                                                  fontSize: 8.5 * scale,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (epFraction >= .98)
                                            Positioned(
                                              top: 4 * scale,
                                              right: 4 * scale,
                                              child: Container(
                                                width: 15 * scale,
                                                height: 15 * scale,
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFF3FB379)
                                                      .withValues(alpha: .28),
                                                  shape: BoxShape.circle,
                                                ),
                                                child: HarborIcon(
                                                  HarborIcons.check_rounded,
                                                  size: 9 * scale,
                                                  color: const Color(
                                                    0xFF3FB379,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  SizedBox(width: 12 * scale),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Harbor episode row: the name
                                        // carries the row; the meta line
                                        // carries S/E, runtime, air date.
                                        Text(
                                          '$epTitle',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13.5 * scale,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        SizedBox(height: 4 * scale),
                                        Text(
                                          'S$selectedSeason E$epNum${epRuntime.isEmpty ? '' : ' · $epRuntime'}${airDateStr.isEmpty ? '' : ' · ${_formatAirDate(airDateStr)}'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10 * scale,
                                            color: Colors.white54,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (_episodeRatings['$selectedSeason:$epNum']
                                      case final episodeRating?) ...[
                                    EpisodeRatingBadge(
                                      episodeRating,
                                      size: scale,
                                    ),
                                    SizedBox(width: 8 * scale),
                                  ],
                                  HarborIcon(
                                    HarborIcons.chevron_right_rounded,
                                    color: Colors.white38,
                                    size: 20 * scale,
                                  ),
                                ],
                              ),
                            ),
                            if (epFraction > 0 && epFraction < .98)
                              Positioned(
                                left: 10,
                                right: 10,
                                bottom: 0,
                                child: Container(
                                  height: 2.5,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .16),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                  alignment: Alignment.centerLeft,
                                  child: FractionallySizedBox(
                                    widthFactor: epFraction,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFE8CF8F),
                                        borderRadius: BorderRadius.circular(2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      ],
    );
  }

  Widget _buildCastSection() {
    // A cast entry without a name renders as a nameless gray card — that
    // reads as missing info. Skip them.
    final namedCast = castList
        .where((actor) => actor.name.trim().isNotEmpty)
        .toList(growable: false);
    final scale = tabletTvOrOptimizedMediaScale(context);
    final cardWidth = 100 * scale;
    final imageHeight = 135 * scale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'CAST & CREW',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.4,
            color: Color(0xFFD9B96C),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 195 * scale,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: namedCast.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final actor = namedCast[i];
              return BouncyButton(
                onTap: () {},
                // Harbor cast-card right-click (kind "person"): share the profile.
                onLongPress: () => unawaited(
                  showPersonContextMenu(
                    context,
                    tmdbId: actor.id,
                    name: actor.name,
                  ),
                ),
                child: SizedBox(
                  width: cardWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: actor.profilePath.isNotEmpty
                            ? CachedNetworkImage(
                                imageUrl: actor.profilePath,
                                height: imageHeight,
                                width: cardWidth,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => Container(
                                  height: imageHeight,
                                  color: raisedColor,
                                ),
                              )
                            : Container(
                                height: 135,
                                color: raisedColor,
                                child: const HarborIcon(
                                  HarborIcons.person_rounded,
                                  color: Colors.white38,
                                ),
                              ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        actor.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11 * scale,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        actor.character,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5 * scale,
                          color: Colors.white54,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMoreLikeThisSection() {
    final list = similarSeries.take(8).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'MORE LIKE THIS',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w900,
            letterSpacing: 2.4,
            color: Color(0xFFD9B96C),
          ),
        ),
        const SizedBox(height: 14),
        GridView.builder(
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: list.length,
          gridDelegate: responsivePosterGridDelegate(
            context,
            phoneCrossAxisCount: 4,
            crossAxisSpacing: 8,
            mainAxisSpacing: 14,
            childAspectRatio: 0.52,
          ),
          itemBuilder: (_, i) {
            final item = list[i];
            return BouncyButton(
              onTap: () {
                Navigator.pushReplacement(
                  context,
                  createSmoothRoute(SeriesDetailsPage(series: item)),
                );
              },
              onLongPress: () => unawaited(showMediaContextMenu(context, item)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            mediaDisplayPreferencesNotifier.value.cornerRadius,
                          ),
                          child: item.poster.isNotEmpty
                              ? ProviderArtworkImage(
                                  item: item,
                                  fallbackUrl: item.poster,
                                  fit: BoxFit.cover,
                                )
                              : Container(color: raisedColor),
                        ),
                        PosterRatingBadge(item: item),
                      ],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10 * tabletTvOrOptimizedMediaScale(context),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.releaseDate.isNotEmpty
                        ? item.releaseDate.split('-')[0]
                        : '',
                    style: TextStyle(
                      fontSize: 7.5 * tabletTvOrOptimizedMediaScale(context),
                      color: Colors.white54,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}
