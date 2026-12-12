part of 'screens.dart';

class EpisodeDetailsSheet extends StatefulWidget {
  final dynamic episode;
  final int seasonNumber;
  final String seriesTitle;
  final MediaItem series;
  final String backdrop;
  final String seriesLogoUrl;
  final String? imdbId;
  final bool wideLayout;

  const EpisodeDetailsSheet({
    super.key,
    required this.episode,
    required this.seasonNumber,
    required this.seriesTitle,
    required this.series,
    required this.backdrop,
    this.seriesLogoUrl = '',
    this.imdbId,
    this.wideLayout = false,
  });

  @override
  State<EpisodeDetailsSheet> createState() => _EpisodeDetailsSheetState();
}

class _EpisodeDetailsSheetState extends State<EpisodeDetailsSheet> {
  bool isPlayed = false;

  /// "2025-04-06" → "Apr 6, 2025" for the Harbor detail meta line.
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

  bool isDownloaded = false;
  bool isFavorite = false;
  String? _selectedSubtitleTrackId;
  String? _externalSubtitlePath;
  String? _externalSubtitleName;

  @override
  void initState() {
    super.initState();
    TorrentDownloadManager().entries.addListener(_onDownloadsChanged);
    FavoritesManager().revision.addListener(_onFavoritesChanged);
    isFavorite = FavoritesManager().isInFavorites(widget.series.id);
    unawaited(FavoritesManager().load());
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

  Widget _trailerActionButton({int? episodeNumber}) => Tooltip(
    message: 'Trailer',
    child: BouncyButton(
      onTap: () => unawaited(
        openProjectTrailer(
          context,
          widget.series,
          imdbId: widget.imdbId,
          seasonNumber: widget.seasonNumber,
          episodeNumber: episodeNumber,
        ),
      ),
      child: BitActionCircleGlass(
        size: 40,
        child: HarborIcon(HarborUiIcons.trailer, size: 18),
      ),
    ),
  );

  @override
  void dispose() {
    TorrentDownloadManager().entries.removeListener(_onDownloadsChanged);
    FavoritesManager().revision.removeListener(_onFavoritesChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final epNum = widget.episode['episode_number'] ?? 1;
    final episodeNumber = int.tryParse(epNum.toString()) ?? 1;
    final apiEpisodeTitle = widget.episode['name']?.toString().trim();
    final epTitle = apiEpisodeTitle?.isNotEmpty == true
        ? apiEpisodeTitle!
        : 'Episode $epNum';
    final stillUrl = widget.episode['still_url']?.toString();
    final stillPath = widget.episode['still_path'];
    final epImage = stillUrl?.isNotEmpty == true
        ? stillUrl!
        : stillPath != null
        ? 'https://image.tmdb.org/t/p/w780$stillPath'
        : widget.backdrop;
    final epOverview = widget.episode['overview']?.isNotEmpty == true
        ? widget.episode['overview']
        : 'No overview available for this episode.';
    final epRuntime = widget.episode['runtime'] != null
        ? '${widget.episode['runtime']} min'
        : '45 min';
    final airDate = widget.episode['air_date'] ?? '';
    final voteAvg = (widget.episode['vote_average'] as num?)?.toDouble() ?? 0.0;
    final voteStr = voteAvg > 0 ? voteAvg.toStringAsFixed(1) : '';
    final localEpisode = LocalLibraryManager().findEpisode(
      widget.seriesTitle,
      widget.seasonNumber,
      episodeNumber,
      airDate: airDate.toString(),
    );
    final episodeItem = MediaItem(
      id: widget.series.id,
      title: epTitle,
      meta:
          'EPISODE • ${widget.seriesTitle} S${widget.seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}',
      poster: epImage,
      backdrop: epImage,
      isSeries: true,
      overview: epOverview.toString(),
      rating: voteStr.isEmpty ? 'N/A' : voteStr,
      releaseDate: airDate.toString(),
      voteAverage: voteAvg,
    );

    String directorName = '';
    final crew = widget.episode['crew'] as List?;
    if (crew != null && crew.isNotEmpty) {
      final dir = crew.firstWhere(
        (e) => e['job'] == 'Director' || e['department'] == 'Directing',
        orElse: () => null,
      );
      if (dir != null) {
        directorName = dir['name'] ?? '';
      }
    }

    if (widget.wideLayout) {
      return TabletTvDetailsLayout(
        backdropUrl: widget.backdrop,
        posterUrl: epImage,
        posterAspectRatio: 16 / 9,
        logoUrl: widget.seriesLogoUrl,
        title: epTitle,
        sourceBar: _buildEpisodeSourceBar(
          epNum: epNum,
          episodeNumber: episodeNumber,
          epRuntime: epRuntime,
          airDate: airDate.toString(),
          voteStr: voteStr,
          localEpisode: localEpisode,
        ),
        infoCard: _buildEpisodeInfoBox(
          overview: epOverview.toString(),
          directorName: directorName,
        ),
        playbackBar: _buildEpisodeActionRow(
          epTitle,
          episodeNumber,
          episodeItem,
          localEpisode: localEpisode,
          wide: true,
        ),
        actionsBar: const SizedBox.shrink(),
        topActions: IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
          style: IconButton.styleFrom(
            backgroundColor: Colors.black.withValues(alpha: .42),
            foregroundColor: Colors.white,
          ),
          icon: const HarborIcon(HarborIcons.close_rounded),
        ),
      );
    }

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: AdaptiveBackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          padding: EdgeInsets.fromLTRB(
            16,
            6,
            16,
            // Clear the floating nav — expanded with the mini docked.
            harborBottomInset(context) + 12,
          ),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 10),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white30,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ColoredBox(
                    color: Colors.black,
                    child: CachedNetworkImage(
                      imageUrl: epImage,
                      width: double.infinity,
                      fit: BoxFit.contain,
                      errorWidget: (_, __, ___) =>
                          const ColoredBox(color: Colors.white10),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              _buildEpisodeSourceBar(
                epNum: epNum,
                episodeNumber: episodeNumber,
                epRuntime: epRuntime,
                airDate: airDate,
                voteStr: voteStr,
                localEpisode: localEpisode,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      epTitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        height: 1.1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _trailerActionButton(episodeNumber: episodeNumber),
                ],
              ),
              const SizedBox(height: 10),
              _buildEpisodeInfoBox(
                overview: epOverview.toString(),
                directorName: directorName,
              ),
              const SizedBox(height: 14),
              _buildEpisodeActionRow(
                epTitle,
                episodeNumber,
                episodeItem,
                localEpisode: localEpisode,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _episodeChip(String label, {bool gold = false, bool accent = false}) =>
      Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: gold
              ? Colors.white.withValues(alpha: .12)
              : accent
              ? appPaletteNotifier.value.accent.withValues(alpha: .15)
              : Colors.white.withValues(alpha: .09),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: accent
                ? appPaletteNotifier.value.accent.withValues(alpha: .6)
                : Colors.white.withValues(alpha: .14),
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: gold
                ? const Color(0xFFE8CF8F)
                : accent
                ? appPaletteNotifier.value.accent
                : Colors.white.withValues(alpha: .9),
          ),
        ),
      );

  /// The episode's source bar — the same glass pill as the detail pages:
  /// meta chips (S/E, runtime, air date), the IMDb/TMDb ratings and the
  /// local-copy badge in one bar.
  Widget _buildEpisodeSourceBar({
    required num epNum,
    required int episodeNumber,
    required String epRuntime,
    required String airDate,
    required String voteStr,
    required LocalVideoEntry? localEpisode,
  }) {
    final chips = <Widget>[
      _episodeChip('S${widget.seasonNumber} E$epNum', gold: true),
      _episodeChip(epRuntime),
      if (airDate.isNotEmpty) _episodeChip(_formatAirDate(airDate)),
    ];
    if (widget.imdbId != null) {
      chips.add(
        FutureBuilder<Map<String, double>>(
          future: EpisodeRatingsService.forSeries(widget.imdbId!),
          builder: (context, snapshot) {
            final ratings = snapshot.data ?? const <String, double>{};
            final value = ratings['${widget.seasonNumber}:$episodeNumber'];
            if (value == null) return const SizedBox.shrink();
            return _episodeChip('IMDb ${value.toStringAsFixed(1)}', gold: true);
          },
        ),
      );
    }
    if (voteStr.isNotEmpty) {
      chips.add(_episodeChip('TMDb $voteStr', accent: true));
    }
    final chipRow = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final c in chips) ...[
            if (c != chips.first) const SizedBox(width: 8),
            c,
          ],
        ],
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: AdaptiveBackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .07),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Colors.white.withValues(alpha: .15)),
          ),
          child: Row(
            children: [
              Expanded(child: chipRow),
              if (localEpisode != null) ...[
                const SizedBox(width: 8),
                Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Color(0xFF1E9E5A),
                    shape: BoxShape.circle,
                  ),
                  child: const HarborIcon(
                    HarborIcons.file_download_done_rounded,
                    color: Colors.white,
                    size: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The episode's unified info box — storyline (full text) + crew, the
  /// same glass card the detail pages use.
  Widget _buildEpisodeInfoBox({
    required String overview,
    required String directorName,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: AdaptiveBackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'EPISODE STORYLINE',
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
                color: Colors.white54,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              overview,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: Colors.white.withValues(alpha: .85),
              ),
            ),
            if (directorName.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                  children: [
                    const TextSpan(text: 'Directed by '),
                    TextSpan(
                      text: directorName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  /// The episode's compact action row — Play pill + icon circles with the
  /// tight gaps, same arrangement as the detail pages.
  Widget _buildEpisodeActionRow(
    String epTitle,
    int episodeNumber,
    MediaItem episodeItem, {
    required LocalVideoEntry? localEpisode,
    bool wide = false,
  }) {
    final watchKey = widget.imdbId == null
        ? ''
        : '${widget.imdbId}:${widget.seasonNumber}:$episodeNumber';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BouncyButton(
          onTap: () => _playEpisode(epTitle, episodeNumber),
          onLongPress: () => unawaited(
            showMediaContextMenu(
              context,
              episodeItem,
              progress: WatchProgressManager().findForItem(episodeItem),
              videoType: 'series',
              videoId: watchKey.isEmpty ? null : watchKey,
              serverSearchTitle: widget.seriesTitle,
              seasonNumber: widget.seasonNumber,
              episodeNumber: episodeNumber,
              onDetails: () => showDialog<void>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  backgroundColor: surfaceColor,
                  title: Text(epTitle),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Close'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('More info'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: .2),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                HarborIcon(
                  HarborUiIcons.playFilled,
                  color: Colors.black,
                  size: 22,
                ),
                SizedBox(width: 5),
                Text(
                  'Play',
                  style: TextStyle(
                    color: Colors.black,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        BouncyButton(
          onTap: _downloadEpisode,
          child: BitActionCircleGlass(
            size: 44,
            active:
                isDownloaded || TorrentDownloadManager().hasWatchKey(watchKey),
            child: HarborIcon(
              isDownloaded
                  ? HarborIcons.file_download_done_rounded
                  : HarborIcons.arrow_downward_rounded,
              size: 19,
            ),
          ),
        ),
        const SizedBox(width: 10),
        BouncyButton(
          onTap: () {
            final next = !isPlayed;
            unawaited(
              WatchProgressManager().setWatched(
                widget.series,
                on: next,
                seasonNumber: widget.seasonNumber,
                episodeNumber: episodeNumber,
              ),
            );
            setState(() => isPlayed = next);
          },
          child: BitActionCircleGlass(
            size: 44,
            active: isPlayed,
            child: HarborIcon(
              isPlayed
                  ? HarborUiIcons.markUnwatched
                  : HarborUiIcons.markWatched,
              size: 19,
            ),
          ),
        ),
        const SizedBox(width: 10),
        BouncyButton(
          onTap: () => unawaited(_toggleFavorite()),
          child: BitActionCircleGlass(
            size: 44,
            active: isFavorite,
            child: HarborIcon(HarborIcons.star_rounded, size: 19),
          ),
        ),
        const SizedBox(width: 10),
        if (wide) ...[
          const SizedBox(width: 10),
          _trailerActionButton(
            episodeNumber:
                int.tryParse('${widget.episode['episode_number'] ?? 1}') ?? 1,
          ),
          const SizedBox(width: 10),
          BouncyButton(
            onTap: () {},
            child: BitActionCircleGlass(
              active: localEpisode != null,
              activeColor: Colors.greenAccent,
              child: HarborIcon(HarborUiIcons.library, size: 19),
            ),
          ),
        ],
        if (!wide) ...[
          const SizedBox(width: 10),
          // The media-info bar's subtitle control, as a circle: same track
          // picker, with the selection dot.
          BitActionCircleGlass(
            size: 44,
            child: LocalMediaInfoBar(
              key: ValueKey('ep-subs-$episodeNumber'),
              item: widget.series,
              localEntry: localEpisode,
              useProvidedEntry: true,
              providedInfo: widget.episode['media_info'] as LocalMediaInfo?,
              onSubtitleSelected: (id) => setState(() {
                _selectedSubtitleTrackId = id;
                _externalSubtitlePath = null;
                _externalSubtitleName = null;
              }),
              onExternalSubtitleSelected: (file) => setState(() {
                _externalSubtitlePath = file['path'] as String?;
                _externalSubtitleName = file['fileName'] as String?;
                _selectedSubtitleTrackId = null;
              }),
              iconOnly: true,
            ),
          ),
        ],
      ],
    );
  }

  /// The wide layout's tight circles row — the actions bar's tiles as
  /// compact circles, no spread.
  Widget _buildWideCirclesRow(LocalVideoEntry? localEpisode) => Wrap(
    spacing: 10,
    runSpacing: 8,
    children: [
      BouncyButton(
        onTap: _downloadEpisode,
        child: BitActionCircleGlass(
          active:
              isDownloaded ||
              TorrentDownloadManager().hasWatchKey(
                widget.imdbId == null
                    ? ''
                    : '${widget.imdbId}:${widget.seasonNumber}:${widget.episode['episode_number'] ?? 1}',
              ),
          child: HarborIcon(
            isDownloaded
                ? HarborIcons.file_download_done_rounded
                : HarborIcons.arrow_downward_rounded,
            size: 19,
          ),
        ),
      ),
      BouncyButton(
        onTap: () => setState(() => isPlayed = !isPlayed),
        child: BitActionCircleGlass(
          active: isPlayed,
          child: HarborIcon(
            isPlayed ? HarborUiIcons.markUnwatched : HarborUiIcons.markWatched,
            size: 19,
          ),
        ),
      ),
      BouncyButton(
        onTap: () => unawaited(_toggleFavorite()),
        child: BitActionCircleGlass(
          active: isFavorite,
          child: HarborIcon(HarborIcons.star_rounded, size: 19),
        ),
      ),
      _trailerActionButton(
        episodeNumber:
            int.tryParse('${widget.episode['episode_number'] ?? 1}') ?? 1,
      ),
      BouncyButton(
        onTap: () {},
        child: BitActionCircleGlass(
          active: localEpisode != null,
          activeColor: Colors.greenAccent,
          child: HarborIcon(HarborUiIcons.library, size: 19),
        ),
      ),
    ],
  );

  Widget _buildWideInfoCard({
    required String epNum,
    required String epTitle,
    required String epRuntime,
    required String airDate,
    required String directorName,
    required String voteStr,
    required String epOverview,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(24),
    child: AdaptiveBackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: .15)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              epTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'S${widget.seasonNumber} E$epNum  •  $epRuntime${airDate.isNotEmpty ? '  •  $airDate' : ''}',
              style: const TextStyle(
                fontSize: 12,
                color: Colors.white60,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (directorName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Directed by $directorName',
                style: TextStyle(
                  fontSize: 11,
                  color: cyanColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (voteStr.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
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
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        HarborIcon(
                          HarborIcons.star_rounded,
                          size: 14,
                          color: appPaletteNotifier.value.accent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'TMDb $voteStr',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: appPaletteNotifier.value.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              epOverview,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: Colors.white.withValues(alpha: .84),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildWideActionsBar(LocalVideoEntry? localEpisode) => ClipRRect(
    borderRadius: BorderRadius.circular(26),
    child: AdaptiveBackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .07),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _quickActionIcon(
              icon: isDownloaded
                  ? HarborIcons.file_download_done_rounded
                  : HarborIcons.arrow_downward_rounded,
              label: 'Download',
              active:
                  isDownloaded ||
                  TorrentDownloadManager().hasWatchKey(
                    widget.imdbId == null
                        ? ''
                        : '${widget.imdbId}:${widget.seasonNumber}:${widget.episode['episode_number'] ?? 1}',
                  ),
              onTap: _downloadEpisode,
            ),
            _quickActionIcon(
              icon: isPlayed
                  ? HarborUiIcons.markUnwatched
                  : HarborUiIcons.markWatched,
              label: 'Played',
              active: isPlayed,
              onTap: () => setState(() => isPlayed = !isPlayed),
            ),
            _quickActionIcon(
              icon: HarborIcons.star_rounded,
              label: 'Favorites',
              active: isFavorite,
              onTap: () => unawaited(_toggleFavorite()),
            ),
            _quickActionIcon(
              icon: HarborUiIcons.trailer,
              label: 'Trailer',
              onTap: () => unawaited(
                openProjectTrailer(
                  context,
                  widget.series,
                  imdbId: widget.imdbId,
                  seasonNumber: widget.seasonNumber,
                  episodeNumber: int.tryParse(
                    '${widget.episode['episode_number'] ?? 1}',
                  ),
                ),
              ),
            ),
            _quickActionIcon(
              icon: HarborUiIcons.library,
              label: 'Local',
              active: localEpisode != null,
              activeColor: Colors.greenAccent,
              onTap: () {},
            ),
          ],
        ),
      ),
    ),
  );

  void _playEpisode(String epTitle, int episodeNumber) {
    final local = LocalLibraryManager().findEpisode(
      widget.seriesTitle,
      widget.seasonNumber,
      episodeNumber,
      airDate: widget.episode['air_date']?.toString(),
    );
    final navigator = Navigator.of(context);
    final playerItem = MediaItem(
      id: widget.series.id,
      title: epTitle,
      meta:
          '${widget.series.meta} • EPISODE • ${widget.seriesTitle} S${widget.seasonNumber.toString().padLeft(2, '0')}E${episodeNumber.toString().padLeft(2, '0')}',
      poster: widget.series.poster,
      backdrop: widget.series.backdrop,
      isSeries: true,
      overview: widget.series.overview,
      rating: widget.series.rating,
      releaseDate: widget.series.releaseDate,
      voteAverage: widget.series.voteAverage,
    );
    final navigatorContext = navigator.context;
    navigator.pop();
    unawaited(
      openStremioStreamPicker(
        navigatorContext,
        playerItem,
        videoType: 'series',
        videoId: widget.imdbId == null
            ? null
            : '${widget.imdbId}:${widget.seasonNumber}:$episodeNumber',
        serverSearchTitle: widget.seriesTitle,
        serverSeasonNumber: widget.seasonNumber,
        serverEpisodeNumber: episodeNumber,
        localEntry: local,
        subtitleTrackId: _selectedSubtitleTrackId,
        externalSubtitlePath: _externalSubtitlePath,
        externalSubtitleName: _externalSubtitleName,
      ),
    );
  }

  Future<void> _downloadEpisode() async {
    final episodeNumber =
        int.tryParse('${widget.episode['episode_number'] ?? 1}') ?? 1;
    final title = widget.episode['name']?.toString().trim();
    final item = MediaItem(
      id: widget.series.id,
      title: title?.isNotEmpty == true ? title! : 'Episode $episodeNumber',
      meta: widget.series.meta,
      poster: widget.series.poster,
      backdrop: widget.series.backdrop,
      isSeries: true,
      overview:
          widget.episode['overview']?.toString() ?? widget.series.overview,
      rating: widget.series.rating,
      releaseDate:
          widget.episode['air_date']?.toString() ?? widget.series.releaseDate,
      voteAverage:
          (widget.episode['vote_average'] as num?)?.toDouble() ??
          widget.series.voteAverage,
    );
    final videoId = widget.imdbId == null
        ? null
        : '${widget.imdbId}:${widget.seasonNumber}:$episodeNumber';
    await openStremioStreamPicker(
      context,
      item,
      videoType: 'series',
      videoId: videoId,
      localEntry: LocalLibraryManager().findEpisode(
        widget.seriesTitle,
        widget.seasonNumber,
        episodeNumber,
        airDate: widget.episode['air_date']?.toString(),
      ),
      downloadMode: true,
    );
    if (mounted &&
        videoId != null &&
        TorrentDownloadManager().hasWatchKey(videoId)) {
      setState(() => isDownloaded = true);
    }
  }

  Widget _quickActionIcon({
    required String icon,
    required String label,
    required VoidCallback onTap,
    bool active = false,
    Color? activeColor,
  }) {
    return BouncyButton(
      onTap: onTap,
      child: Column(
        children: [
          HarborIcon(
            icon,
            color: active
                ? (activeColor ?? const Color(0xFFE8CF8F))
                : Colors.white70,
            size: 20,
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              color: active
                  ? (activeColor ?? const Color(0xFFE8CF8F))
                  : Colors.white60,
              fontWeight: active ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
