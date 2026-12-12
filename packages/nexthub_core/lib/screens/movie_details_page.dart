part of 'screens.dart';

class MovieDetailsPage extends StatefulWidget {
  final MediaItem movie;
  final EmbyServerMatch? embyMatch;
  const MovieDetailsPage({super.key, required this.movie, this.embyMatch});

  @override
  State<MovieDetailsPage> createState() => _MovieDetailsPageState();
}

class _MovieDetailsPageState extends State<MovieDetailsPage> {
  bool isLoading = true;
  String overview = '';
  String rating = 'N/A';
  String imdbRating = 'N/A';
  String rottenTomatoesRating = '';
  // Empty until a real rating arrives — a placeholder would read as
  // wrong info (every unrated title showing PG-13).
  String contentRating = '';
  String runtimeStr = '';
  String releaseYear = '';
  String tagline = '';
  String directorName = '';
  String genresStr = '';
  String logoUrl = '';
  String fanartPosterUrl = '';
  String officialBackdropUrl = '';
  String fanartLogoUrl = '';
  String awardsText = '';
  bool isAwardWinner = false;
  List<CastItem> castList = [];
  List<MediaItem> similarMovies = [];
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
  String? imdbId;

  @override
  void initState() {
    super.initState();
    TorrentDownloadManager().entries.addListener(_onDownloadsChanged);
    FavoritesManager().revision.addListener(_onFavoritesChanged);
    isFavorite = FavoritesManager().isInFavorites(widget.movie.id);
    unawaited(FavoritesManager().load());
    imdbId = widget.movie.imdbId;
    _seedEmbyDetails();
    _fetchFullDetails();
    _resolveEmbyServerIcon();
  }

  void _seedEmbyDetails() {
    final item = widget.embyMatch?.item;
    if (item == null) return;
    overview = item.overview;
    rating = item.communityRating?.toStringAsFixed(1) ?? widget.movie.rating;
    contentRating = item.officialRating.isEmpty
        ? contentRating
        : item.officialRating;
    releaseYear = item.productionYear?.toString() ?? '';
    genresStr = item.genres.take(3).join(', ');
    tagline = item.raw['Tagline']?.toString() ?? '';
    imdbId = (item.raw['ProviderIds'] as Map?)?['Imdb']?.toString();
    final ticks = (item.raw['RunTimeTicks'] as num?)?.toInt() ?? 0;
    if (ticks > 0) {
      final minutes = Duration(microseconds: ticks ~/ 10).inMinutes;
      runtimeStr = '${minutes ~/ 60}h ${minutes % 60}m';
    }
  }

  void _onDownloadsChanged() {
    if (mounted) setState(() {});
  }

  void _onFavoritesChanged() {
    final next = FavoritesManager().isInFavorites(widget.movie.id);
    if (mounted && next != isFavorite) setState(() => isFavorite = next);
  }

  Future<void> _toggleFavorite() async {
    await FavoritesManager().load();
    if (!mounted) return;
    final removing = FavoritesManager().isInFavorites(widget.movie.id);
    FavoritesManager().toggleFavorites(widget.movie);
    showAppToast(
      context,
      removing ? 'Removed from Favorites.' : 'Added to Favorites.',
    );
  }

  String get _detailBackdrop {
    if (officialBackdropUrl.isNotEmpty) {
      return highestQualityTmdbBackdrop(officialBackdropUrl);
    }
    final supplied = highestQualityTmdbBackdrop(widget.movie.backdrop);
    return supplied.isNotEmpty ? supplied : widget.movie.poster;
  }

  @override
  void dispose() {
    TorrentDownloadManager().entries.removeListener(_onDownloadsChanged);
    FavoritesManager().revision.removeListener(_onFavoritesChanged);
    super.dispose();
  }

  Future<void> _fetchFullDetails() async {
    var movieId = widget.movie.hasTmdbId ? widget.movie.id : 0;
    if (movieId <= 0) {
      // Entries imported from a tracker or a torrent save reach the page
      // with no TMDB id — resolve once from the IMDb hint or title (Harbor
      // hydrates the meta identity before the page reads it).
      final resolution = await TmdbIdentity.forItem(
        widget.movie,
        imdbHint: widget.movie.imdbId,
      );
      movieId = resolution?.tmdbId ?? 0;
      imdbId = resolution?.imdbId ?? widget.movie.imdbId;
    }
    if (movieId <= 0 || tmdbApiKey.isEmpty) {
      if (overview.isEmpty) overview = widget.movie.overview;
      if ((rating == 'N/A' || rating.isEmpty) && widget.movie.rating != 'N/A') {
        rating = widget.movie.rating;
      }
      if (!widget.movie.hasTmdbId &&
          (imdbRating == 'N/A' || imdbRating.isEmpty) &&
          widget.movie.rating != 'N/A') {
        imdbRating = widget.movie.rating;
      }
      if (releaseYear.isEmpty && widget.movie.releaseDate.isNotEmpty) {
        releaseYear =
            RegExp(r'\b(?:19|20)\d{2}\b')
                .firstMatch(widget.movie.releaseDate)
                ?.group(0) ??
            '';
      }
      if (mounted) setState(() => isLoading = false);
      return;
    }
    if (fanartApiKeyNotifier.value.isNotEmpty) {
      unawaited(_loadFanartArtwork(movieId));
    }
    try {
      final responses = await Future.wait([
        http.get(
          Uri.parse(
            'https://api.themoviedb.org/3/movie/$movieId?api_key=$tmdbApiKey',
          ),
        ),
        http.get(
          Uri.parse(
            'https://api.themoviedb.org/3/movie/$movieId/credits?api_key=$tmdbApiKey',
          ),
        ),
        http.get(
          Uri.parse(
            'https://api.themoviedb.org/3/movie/$movieId/images?api_key=$tmdbApiKey&include_image_language=en,null',
          ),
        ),
        http.get(
          Uri.parse(
            'https://api.themoviedb.org/3/movie/$movieId/recommendations?api_key=$tmdbApiKey',
          ),
        ),
      ]);

      if (responses[0].statusCode == 200) {
        final data = json.decode(responses[0].body);
        final backdropPath = data['backdrop_path']?.toString() ?? '';
        officialBackdropUrl = backdropPath.isEmpty
            ? ''
            : 'https://image.tmdb.org/t/p/original$backdropPath';
        final tmdbOverview = data['overview'] as String?;
        overview = tmdbOverview != null && tmdbOverview.trim().isNotEmpty
            ? tmdbOverview
            : widget.movie.overview;
        final voteAverage = (data['vote_average'] as num?)?.toDouble() ?? 0.0;
        rating = voteAverage.toStringAsFixed(1);

        tagline = data['tagline'] ?? '';
        final time = data['runtime'] ?? 0;
        if (time > 0) runtimeStr = '${time ~/ 60}h ${time % 60}m';
        releaseYear = (data['release_date'] as String?)?.split('-')[0] ?? '';

        final genres = data['genres'] as List?;
        if (genres != null && genres.isNotEmpty) {
          genresStr = genres.map((e) => e['name']).take(3).join(', ');
        }

        imdbId = data['imdb_id'] as String?;
        // The TMDB fetch just gave us the real ids: retry the server
        // lookup with them when the first pass had to guess.
        _resolveEmbyServerIcon();
        if (imdbId != null &&
            imdbId!.isNotEmpty &&
            effectiveOmdbApiKey.isNotEmpty) {
          final omdbUrl = Uri.parse(
            'https://www.omdbapi.com/?apikey=$effectiveOmdbApiKey&i=$imdbId',
          );
          final omdbResponse = await http.get(omdbUrl);
          if (omdbResponse.statusCode == 200) {
            final omdbData = json.decode(omdbResponse.body);
            if (omdbData['imdbRating'] != null &&
                omdbData['imdbRating'] != 'N/A') {
              imdbRating = omdbData['imdbRating'];
            }
            if (omdbData['Rated'] != null && omdbData['Rated'] != 'N/A') {
              contentRating = omdbData['Rated'];
            }
            final ratingsList = omdbData['Ratings'] as List?;
            if (ratingsList != null) {
              for (var r in ratingsList) {
                if (r['Source'] == 'Rotten Tomatoes') {
                  rottenTomatoesRating = r['Value'] ?? '';
                }
              }
            }
            if (omdbData['Awards'] != null && omdbData['Awards'] != 'N/A') {
              final rawAwards = omdbData['Awards'] as String;
              if (rawAwards.contains('Won') ||
                  rawAwards.contains('Oscar') ||
                  rawAwards.contains('Emmy') ||
                  rawAwards.contains('Nominated')) {
                isAwardWinner = true;
                awardsText = rawAwards;
              }
            }
          }
        }
      }

      if (responses[1].statusCode == 200) {
        final creditsData = json.decode(responses[1].body);
        final cast = creditsData['cast'] as List?;
        if (cast != null) {
          castList = cast.take(12).map((e) => CastItem.fromJson(e)).toList();
        }
        final crew = creditsData['crew'] as List?;
        if (crew != null) {
          final director = crew.firstWhere(
            (e) => e['job'] == 'Director',
            orElse: () => null,
          );
          if (director != null) {
            directorName = director['name'] ?? '';
          }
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
          similarMovies = simResults
              .where((e) => e['poster_path'] != null)
              .map((e) => MediaItem.fromTmdbJson(e))
              .toList();
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() {
        if (overview.isEmpty) overview = widget.movie.overview;
        if (genresStr.isEmpty && widget.embyMatch == null) {
          genresStr = 'Science Fiction, Action, Adventure';
        }
        isLoading = false;
      });
    }
  }

  Future<void> _loadFanartArtwork(int movieId) async {
    final art = await MediaArtworkProviders.fanartMovie(
      fanartApiKeyNotifier.value,
      movieId,
    );
    if (!mounted || art == null) return;
    setState(() {
      fanartPosterUrl = art.poster ?? fanartPosterUrl;
      fanartLogoUrl = art.logo ?? fanartLogoUrl;
    });
  }

  Future<void> _downloadMovie() async {
    await openStremioStreamPicker(
      context,
      widget.movie,
      videoType: 'movie',
      videoId: imdbId,
      subtitleTrackId: selectedSubtitleTrackId,
      externalSubtitlePath: selectedExternalSubtitlePath,
      externalSubtitleName: selectedExternalSubtitleName,
      downloadMode: true,
    );
    if (mounted &&
        TorrentDownloadManager().hasMedia(widget.movie.id, isSeries: false)) {
      setState(() => isDownloaded = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailSections = <Widget Function()>[
      _buildUnifiedInfoCard,
      () => const SizedBox(height: 18),
      if (castList.isNotEmpty) _buildCastSection,
      () => const SizedBox(height: 18),
      if (similarMovies.isNotEmpty) _buildMoreLikeThisSection,
    ];
    return Scaffold(
      backgroundColor: backgroundColor,
      body: HeldPressRegion(
        // Harbor detail page-background right-click: the title's menu at the
        // press point, without lifting the page.
        capture: false,
        onLongPress: () =>
            unawaited(showMediaContextMenu(context, widget.movie)),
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

  Widget _buildTabletTvDetailsLayout() => TabletTvDetailsLayout(
    backdropUrl: _detailBackdrop,
    posterUrl: widget.movie.poster.isNotEmpty
        ? widget.movie.poster
        : fanartPosterUrl,
    logoUrl: logoUrl.isNotEmpty ? logoUrl : fanartLogoUrl,
    title: widget.movie.title,
    // The phone hero's bars and info boxes, in the tablet column.
    sourceBar: _buildHeroSourceBar(),
    infoCard: _buildUnifiedInfoCard(),
    // The phone's play pill + action circles row (same picker wiring as
    // LocalMediaPlaybackBar) — replaces the separate bar + toolbar pair.
    playbackBar: ValueListenableBuilder<List<WatchProgressEntry>>(
      valueListenable: WatchProgressManager().entries,
      builder: (context, progressEntries, _) => _buildTabletHeroActionRow(
        _heroPlayLabel(
          progressEntries,
          title: widget.movie.title,
          itemId: widget.movie.id,
        ),
        play: () => openStremioStreamPicker(
          context,
          widget.movie,
          videoType: 'movie',
          videoId: imdbId,
          subtitleTrackId: selectedSubtitleTrackId,
          externalSubtitlePath: selectedExternalSubtitlePath,
          externalSubtitleName: selectedExternalSubtitleName,
          preferredEmbyMatch: widget.embyMatch,
        ),
      ),
    ),
    actionsBar: const SizedBox.shrink(),
    // Cast & crew fills the dead space under the action row (as in the
    // approved mockup); MORE LIKE THIS stays below.
    inlineCast: castList.isNotEmpty ? _buildCastSection() : null,
    belowContent: [if (similarMovies.isNotEmpty) _buildMoreLikeThisSection()],
  );

  Widget _buildPlaybackBar() => LocalMediaPlaybackBar(
    item: widget.movie,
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
    onPlay: () => openStremioStreamPicker(
      context,
      widget.movie,
      videoType: 'movie',
      videoId: imdbId,
      subtitleTrackId: selectedSubtitleTrackId,
      externalSubtitlePath: selectedExternalSubtitlePath,
      externalSubtitleName: selectedExternalSubtitleName,
      preferredEmbyMatch: widget.embyMatch,
    ),
  );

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
                            _heroTitle(widget.movie.title),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: _heroTitle(widget.movie.title),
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
                  _heroPlayLabel(
                    progressEntries,
                    title: widget.movie.title,
                    itemId: widget.movie.id,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Harbor smartPlay: the CTA reads Resume with the exact next position
  /// when real progress exists on this title, Play otherwise.
  String _heroPlayLabel(
    List<WatchProgressEntry> entries, {
    required String title,
    required int itemId,
  }) {
    for (final entry in entries) {
      final seriesName = entry.seriesTitle?.toLowerCase();
      final matches =
          entry.item.title.toLowerCase() == title.toLowerCase() ||
          seriesName == title.toLowerCase() ||
          entry.item.id == itemId;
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
  /// runtime, genres — one fixed-height line, so async data never reflows.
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
  /// server whether it hosts this title, first by IMDb id, then by
  /// title (+ year when known). Icon-only: playback keeps the match the
  /// page was opened with.
  Future<void> _resolveEmbyServerIcon() async {
    if (widget.embyMatch != null || _resolvedEmbyMatch != null) return;
    await MediaSourceSettings().load();
    for (final server in MediaSourceSettings().servers) {
      if (!server.isConnected) continue;
      final client = EmbyClient(server);
      EmbyLibraryItem? item = await client.findMovie(
        title: widget.movie.title,
        imdbId: imdbId,
        year: releaseYear,
      );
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
    runtimeStr,
    ...genresStr.split(', ').take(3),
  ].where((label) => label.trim().isNotEmpty).toList();

  Widget _buildHeroSourceBar() {
    final hasLocal = LocalLibraryManager().findFor(widget.movie) != null;
    // Same check the download circle uses: the title lives in our
    // downloads when a torrent copy is on the device.
    final hasDownload = TorrentDownloadManager().hasMedia(
      widget.movie.id,
      isSeries: false,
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
                        item: widget.movie,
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
  Widget _buildHeroActionRow(String playLabel) => _heroActionRowBase(
    playLabel,
    play: () => openStremioStreamPicker(
      context,
      widget.movie,
      videoType: 'movie',
      videoId: imdbId,
      subtitleTrackId: selectedSubtitleTrackId,
      externalSubtitlePath: selectedExternalSubtitlePath,
      externalSubtitleName: selectedExternalSubtitleName,
      preferredEmbyMatch: widget.embyMatch,
    ),
  );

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
            TorrentDownloadManager().hasMedia(widget.movie.id, isSeries: false),
        onTap: _downloadMovie,
      ),
      circle(
        icon: isPlayed
            ? HarborUiIcons.markUnwatched
            : HarborUiIcons.markWatched,
        active: isPlayed,
        onTap: () {
          final next = !isPlayed;
          unawaited(WatchProgressManager().setWatched(widget.movie, on: next));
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
          openProjectTrailer(context, widget.movie, imdbId: imdbId),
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
                      children: [TextSpan(text: overview)],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              if (starringStr.isNotEmpty) ...[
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
                const SizedBox(height: 6),
              ],

              if (directorName.isNotEmpty)
                RichText(
                  text: TextSpan(
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Colors.white60,
                    ),
                    children: [
                      const TextSpan(
                        text: 'Director: ',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                      TextSpan(
                        text: directorName,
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
    final list = similarMovies.take(8).toList();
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
                  createSmoothRoute(MovieDetailsPage(movie: item)),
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
