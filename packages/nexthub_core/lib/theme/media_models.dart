part of 'theme.dart';

class MediaItem {
  final int id;

  /// False for keyless catalog items whose [id] is only a stable local key.
  final bool hasTmdbId;

  /// External IMDb identity used by Stremio catalogs and stream add-ons.
  final String? imdbId;
  final String title;

  /// TMDB original_title/original_name (language-independent). Torrent
  /// release names are keyed on this, not on the localized title.
  final String originalTitle;
  final String meta;
  final String poster;
  final String backdrop;
  final bool isSeries;
  final String overview;
  final String rating;
  final String releaseDate;
  final double voteAverage;

  const MediaItem({
    required this.id,
    this.hasTmdbId = true,
    this.imdbId,
    required this.title,
    this.originalTitle = '',
    required this.meta,
    required this.poster,
    required this.backdrop,
    this.isSeries = false,
    this.overview = '',
    this.rating = 'N/A',
    this.releaseDate = '',
    this.voteAverage = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'hasTmdbId': hasTmdbId,
    if (imdbId != null) 'imdbId': imdbId,
    'title': title,
    'originalTitle': originalTitle,
    'meta': meta,
    'poster': poster,
    'backdrop': backdrop,
    'isSeries': isSeries,
    'overview': overview,
    'rating': rating,
    'releaseDate': releaseDate,
    'voteAverage': voteAverage,
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] as int? ?? 0,
    hasTmdbId: json['hasTmdbId'] as bool? ?? true,
    imdbId: json['imdbId'] as String?,
    title: json['title'] as String? ?? 'Untitled',
    originalTitle: json['originalTitle'] as String? ?? '',
    meta: json['meta'] as String? ?? '',
    poster: json['poster'] as String? ?? '',
    backdrop: json['backdrop'] as String? ?? '',
    isSeries: json['isSeries'] as bool? ?? false,
    overview: json['overview'] as String? ?? '',
    rating: json['rating'] as String? ?? 'N/A',
    releaseDate: json['releaseDate'] as String? ?? '',
    voteAverage: (json['voteAverage'] as num?)?.toDouble() ?? 0,
  );

  factory MediaItem.fromTmdbJson(
    Map<String, dynamic> json, {
    bool forceSeries = false,
  }) {
    final isTv =
        forceSeries ||
        (json['media_type'] == 'tv') ||
        (json['title'] == null && json['name'] != null);
    final title = (isTv ? json['name'] : json['title']) ?? 'Untitled';
    final relDate =
        (isTv ? json['first_air_date'] : json['release_date']) as String? ?? '';
    final year = relDate.isNotEmpty ? relDate.split('-')[0] : '';
    final posterPath = json['poster_path'] as String?;
    final backdropPath = json['backdrop_path'] as String?;
    final vote = (json['vote_average'] as num?)?.toDouble() ?? 0.0;

    return MediaItem(
      id: json['id'] ?? 0,
      title: title,
      originalTitle:
          (json['original_title'] ?? json['original_name']) as String? ?? '',
      meta: isTv ? 'SERIES • $year' : 'MOVIE • $year',
      poster: posterPath != null
          ? 'https://image.tmdb.org/t/p/w780$posterPath'
          : '',
      backdrop: backdropPath != null
          ? 'https://image.tmdb.org/t/p/original$backdropPath'
          : '',
      isSeries: isTv,
      overview: json['overview'] ?? '',
      rating: vote.toStringAsFixed(1),
      releaseDate: relDate,
      voteAverage: vote,
    );
  }

  factory MediaItem.fromCinemetaJson(
    Map<String, dynamic> json, {
    bool? forceSeries,
  }) {
    final externalId = (json['id'] ?? json['imdb_id'])?.toString().trim() ?? '';
    final idMatch = RegExp(r'^tt(\d+)$').firstMatch(externalId);
    final localId = int.tryParse(idMatch?.group(1) ?? '') ?? 0;
    final isTv = forceSeries ?? json['type']?.toString() == 'series';
    final title = (json['name'] ?? json['title'])?.toString() ?? 'Untitled';
    final releaseInfo = json['releaseInfo']?.toString() ?? '';
    final yearMatch = RegExp(r'\b(?:19|20)\d{2}\b').firstMatch(releaseInfo);
    final year = yearMatch?.group(0) ?? '';
    final score = double.tryParse(json['imdbRating']?.toString() ?? '') ?? 0;
    final poster = json['poster']?.toString() ?? '';
    final background =
        (json['background'] ?? json['backdrop'])?.toString() ?? '';

    return MediaItem(
      id: localId,
      hasTmdbId: false,
      imdbId: idMatch == null ? null : externalId,
      title: title,
      originalTitle: title,
      meta: '${isTv ? 'SERIES' : 'MOVIE'}${year.isEmpty ? '' : ' • $year'}',
      poster: poster,
      backdrop: background,
      isSeries: isTv,
      overview: json['description']?.toString() ?? '',
      rating: score > 0 ? score.toStringAsFixed(1) : 'N/A',
      releaseDate: releaseInfo,
      voteAverage: score,
    );
  }
}

class PosterArtworkImage extends StatefulWidget {
  const PosterArtworkImage({
    super.key,
    required this.item,
    required this.fit,
    this.alignment = Alignment.center,
    this.memCacheWidth = 1200,
    this.fadeInDuration = const Duration(milliseconds: 300),
  });

  final MediaItem item;
  final BoxFit fit;
  final Alignment alignment;
  final int memCacheWidth;
  final Duration fadeInDuration;

  @override
  State<PosterArtworkImage> createState() => _PosterArtworkImageState();
}

class _PosterArtworkImageState extends State<PosterArtworkImage> {
  @override
  Widget build(BuildContext context) {
    final posterUrl = widget.item.poster;
    if (posterUrl.isEmpty) return ColoredBox(color: backgroundColor);
    return CachedNetworkImage(
      imageUrl: posterUrl,
      fit: widget.fit,
      alignment: widget.alignment,
      memCacheWidth: widget.memCacheWidth,
      fadeInDuration: widget.fadeInDuration,
      placeholder: (_, __) => ColoredBox(color: backgroundColor),
      errorWidget: (_, __, ___) => ColoredBox(color: backgroundColor),
    );
  }
}

class CastItem {
  final int id;
  final String name;
  final String character;
  final String profilePath;

  CastItem({
    required this.id,
    required this.name,
    required this.character,
    required this.profilePath,
  });

  factory CastItem.fromJson(Map<String, dynamic> json) {
    final profile = json['profile_path'] as String?;
    return CastItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] ?? '',
      character: json['character'] ?? '',
      profilePath: profile != null
          ? 'https://image.tmdb.org/t/p/w500$profile'
          : '',
    );
  }
}

List<MediaItem> applySorting(List<MediaItem> list, SortOption currentSort) {
  List<MediaItem> sorted = List.from(list);
  switch (currentSort) {
    case SortOption.newest:
      sorted.sort((a, b) => b.releaseDate.compareTo(a.releaseDate));
      break;
    case SortOption.oldest:
      sorted.sort((a, b) => a.releaseDate.compareTo(b.releaseDate));
      break;
    case SortOption.ratingTmdb:
    case SortOption.ratingOmdb:
      sorted.sort((a, b) => b.voteAverage.compareTo(a.voteAverage));
      break;
    case SortOption.defaultSort:
      break;
  }
  return sorted;
}

void openSortModal(
  BuildContext context,
  SortOption currentSort,
  Function(SortOption) onSelected,
) {
  HapticFeedback.mediumImpact();
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: surfaceColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
    ),
    builder: (context) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                'Sort Content By ⚡',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  color: cyanColor,
                ),
              ),
            ),
            const Divider(color: Colors.white12),
            _sortTile(
              context,
              'Default Order',
              SortOption.defaultSort,
              currentSort,
              onSelected,
            ),
            _sortTile(
              context,
              'Release Date: Newest First 📅',
              SortOption.newest,
              currentSort,
              onSelected,
            ),
            _sortTile(
              context,
              'Release Date: Oldest First 📜',
              SortOption.oldest,
              currentSort,
              onSelected,
            ),
            _sortTile(
              context,
              'Highest Rating ⭐',
              SortOption.ratingTmdb,
              currentSort,
              onSelected,
            ),
          ],
        ),
      );
    },
  );
}
