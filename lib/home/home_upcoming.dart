part of 'home.dart';

// Up Next / upcoming episodes loading (Trakt).
extension _HomeUpcoming on _NextHubHomeState {
  void _ensureUpcomingLoaded() {
    if (_upcomingLoadAttempted) return;
    _upcomingLoadAttempted = true;
    unawaited(_loadUpcomingEpisodes());
  }

  Future<void> _loadUpcomingEpisodes() async {
    if (!TraktService.instance.isAuthenticated) return;
    if (_upcomingLoading) return;
    _upcomingLoading = true;
    try {
      final rows = await TraktService.instance.fetchCalendarShows(days: 10);
      final today = DateTime.now();
      final horizon = today.add(const Duration(days: 7));
      final entries = <CalendarEntry>[];
      for (final row in rows) {
        final episode = row['episode'] as Map<String, dynamic>?;
        final show = row['show'] as Map<String, dynamic>?;
        if (episode == null || show == null) continue;
        final aired = DateTime.tryParse(row['first_aired']?.toString() ?? '');
        if (aired == null || aired.isBefore(today)) continue;
        if (aired.isAfter(horizon)) continue;
        final ids = show['ids'] as Map<String, dynamic>?;
        entries.add(
          CalendarEntry(
            isShow: true,
            title: show['title']?.toString() ?? '',
            airDate: row['first_aired']?.toString() ?? '',
            tmdbId: (ids?['tmdb'] as num?)?.toInt() ?? 0,
            season: (episode['season'] as num?)?.toInt(),
            episode: (episode['number'] as num?)?.toInt(),
            episodeTitle: episode['title']?.toString(),
            year: (show['year'] as num?)?.toInt(),
          ),
        );
      }
      entries.sort((a, b) => a.airDate.compareTo(b.airDate));
      if (!mounted) return;
      setState(() => _upcomingEntries = entries.take(20).toList());
      unawaited(_loadUpcomingPosters());
    } catch (_) {
    } finally {
      _upcomingLoading = false;
    }
  }

  Future<void> _loadUpcomingPosters() async {
    for (final entry in _upcomingEntries) {
      if (_upcomingPosters.containsKey(entry.tmdbId)) continue;
      String? poster;
      if (entry.tmdbId > 0) {
        try {
          final response = await http
              .get(
                Uri.https('api.themoviedb.org', '/3/tv/${entry.tmdbId}', {
                  'api_key': tmdbApiKey,
                }),
              )
              .timeout(const Duration(seconds: 10));
          if (response.statusCode == 200) {
            final decoded = json.decode(response.body);
            final path = decoded['poster_path']?.toString();
            if (path != null && path.isNotEmpty) {
              poster = 'https://image.tmdb.org/t/p/w185$path';
            }
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _upcomingPosters[entry.tmdbId] = poster);
    }
  }
}
