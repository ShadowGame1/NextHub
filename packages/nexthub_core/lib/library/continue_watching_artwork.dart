part of 'library.dart';

final Map<String, Future<List<String>>> _continueArtworkSearchCache = {};

class ContinueWatchingArtwork extends StatefulWidget {
  const ContinueWatchingArtwork({required this.progress, required this.width});

  final WatchProgressEntry progress;
  final int width;

  @override
  State<ContinueWatchingArtwork> createState() =>
      _ContinueWatchingArtworkState();
}

class _ContinueWatchingArtworkState extends State<ContinueWatchingArtwork> {
  List<String> _resolvedCandidates = const [];

  @override
  void initState() {
    super.initState();
    _resolveMissingArtwork();
  }

  @override
  void didUpdateWidget(covariant ContinueWatchingArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.progress.item.id != widget.progress.item.id ||
        oldWidget.progress.item.title != widget.progress.item.title) {
      _resolvedCandidates = const [];
      _resolveMissingArtwork();
    }
  }

  Future<void> _resolveMissingArtwork() async {
    final item = widget.progress.item;
    // CW cards show TMDB art ONLY — Stremio (metahub/addon) posters are
    // portrait and the 16:9 card crops them to a sliver. The card's own
    // artwork (Emby's served image) is the single non-TMDB exception below.
    final candidates = <String>[
      if (item.backdrop.isNotEmpty && !_looksPortrait(item.backdrop))
        item.backdrop,
    ];
    final searchTitle =
        item.isSeries && widget.progress.seriesTitle?.trim().isNotEmpty == true
        ? widget.progress.seriesTitle!.trim()
        : item.title.trim();
    if (searchTitle.isNotEmpty) {
      final type = item.isSeries ? 'tv' : 'movie';
      final key = '$type:${searchTitle.toLowerCase()}';
      final fallbackFuture = _continueArtworkSearchCache.putIfAbsent(
        key,
        () async {
          try {
            // Identity first: an imdb hint resolves exactly through the
            // language-free /find, a localized title through TmdbIdentity's
            // original-title fallback — every title gets TMDB art.
            final resolution = await TmdbIdentity.forItem(
              item,
              imdbHint: widget.progress.catalogVideoId,
            );
            final tmdbId = resolution?.tmdbId ?? 0;
            if (tmdbId > 0) {
              final detail = await http
                  .get(
                    Uri.parse(
                      'https://api.themoviedb.org/3/$type/$tmdbId'
                      '?api_key=$tmdbApiKey',
                    ),
                  )
                  .timeout(const Duration(seconds: 6));
              if (detail.statusCode == 200) {
                final data = json.decode(detail.body);
                final backdrop = data['backdrop_path']?.toString();
                final poster = data['poster_path']?.toString();
                return <String>[
                  if (backdrop?.startsWith('/') == true)
                    'https://image.tmdb.org/t/p/w780$backdrop',
                  if (poster?.startsWith('/') == true)
                    'https://image.tmdb.org/t/p/w500$poster',
                ];
              }
            }
            // Last resort: raw title search.
            final uri = Uri.https('api.themoviedb.org', '/3/search/$type', {
              'api_key': tmdbApiKey,
              'query': searchTitle,
              if (item.releaseDate.length >= 4)
                'year': item.releaseDate.substring(0, 4),
            });
            final response = await http
                .get(uri)
                .timeout(const Duration(seconds: 6));
            if (response.statusCode != 200) return const <String>[];
            final data = json.decode(response.body) as Map<String, dynamic>;
            final first = (data['results'] as List? ?? const [])
                .whereType<Map<String, dynamic>>()
                .firstOrNull;
            final backdrop = first?['backdrop_path']?.toString();
            final poster = first?['poster_path']?.toString();
            return <String>[
              if (backdrop?.startsWith('/') == true)
                'https://image.tmdb.org/t/p/w780$backdrop',
              if (poster?.startsWith('/') == true)
                'https://image.tmdb.org/t/p/w500$poster',
            ];
          } catch (_) {
            return const <String>[];
          }
        },
      );
      candidates.addAll(await fallbackFuture);
    }
    if (mounted) {
      setState(() => _resolvedCandidates = candidates.toSet().toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.progress.item;
    final stored = <String>[
      if (item.backdrop.isNotEmpty && !_looksPortrait(item.backdrop))
        item.backdrop,
    ];
    // Continue-watching cards are 16:9 and never show Stremio poster art —
    // portrait metahub/addon posters crop to a sliver. Stored landscape art
    // (Emby, TMDB) first, then the identity-resolved TMDB art below.
    final candidates = <String>[...stored, ..._resolvedCandidates]
        .toSet()
        .toList(growable: false);
    if (candidates.isEmpty) return ColoredBox(color: surfaceColor);
    return _ContinueWatchingArtworkCandidate(
      progress: widget.progress,
      candidates: candidates,
      width: widget.width,
    );
  }

  /// Portrait Stremio/poster artwork links: Cinemeta metahub posters and the
  /// poster-size variants some add-ons serve. Known-landscape URLs (TMDB
  /// backdrop paths, Emby image endpoints) are never matched.
  static bool _looksPortrait(String url) {
    final lower = url.toLowerCase();
    return lower.contains('metahub.space/poster') ||
        RegExp(r'/poster/(medium|small)(/|$)').hasMatch(lower);
  }
}

class _ContinueWatchingArtworkCandidate extends StatefulWidget {
  const _ContinueWatchingArtworkCandidate({
    required this.progress,
    required this.candidates,
    required this.width,
  });

  final WatchProgressEntry progress;
  final List<String> candidates;
  final int width;

  @override
  State<_ContinueWatchingArtworkCandidate> createState() =>
      _ContinueWatchingArtworkCandidateState();
}

class _ContinueWatchingArtworkCandidateState
    extends State<_ContinueWatchingArtworkCandidate> {
  int _index = 0;

  @override
  void didUpdateWidget(covariant _ContinueWatchingArtworkCandidate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.candidates.join('|') != widget.candidates.join('|')) {
      _index = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_index >= widget.candidates.length) {
      return ColoredBox(color: surfaceColor);
    }
    final url = widget.candidates[_index];
    void onError() {
      if (mounted) setState(() => _index++);
    }

    if (widget.progress.sourceType == 'emby' && _index == 0) {
      return Image.network(frameBuilder: harborImageFade(),
  
        url,
        headers: widget.progress.headers,
        fit: BoxFit.cover,
        cacheWidth: widget.width,
        errorBuilder: (_, __, ___) {
          WidgetsBinding.instance.addPostFrameCallback((_) => onError());
          return ColoredBox(color: surfaceColor);
        },
      );
    }
    return CachedNetworkImage(
      imageUrl: url,
      fit: BoxFit.cover,
      memCacheWidth: widget.width,
      fadeInDuration: const Duration(milliseconds: 160),
      placeholder: (_, __) => ColoredBox(color: surfaceColor),
      errorWidget: (_, __, ___) {
        WidgetsBinding.instance.addPostFrameCallback((_) => onError());
        return ColoredBox(color: surfaceColor);
      },
    );
  }
}

/// Harbor's Continue Watching dismiss control: the small circle with an X at
/// the artwork's top-right (continue-card.tsx), at the touch-friendly size
/// the card's hit area allows. Tap = dismissCw: the card leaves the row and
/// its saved position is cleared, but only moving forward can bring it back.
class CwDismissButton extends StatelessWidget {
  const CwDismissButton({required this.progress, required this.size});

  final WatchProgressEntry progress;
  final double size;

  @override
  Widget build(BuildContext context) {
    return BouncyButton(
      scaleFactor: .9,
      onTap: () => unawaited(CwDismissStore().dismiss(progress)),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: surfaceColor.withValues(alpha: .85),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: .12),
            width: 1,
          ),
        ),
        child: HarborIcon(
          HarborIcons.close_rounded,
          size: size * .6,
          color: Colors.white70,
        ),
      ),
    );
  }
}
