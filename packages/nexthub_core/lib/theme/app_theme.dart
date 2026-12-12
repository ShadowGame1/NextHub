part of 'theme.dart';

// TMDB is optional. A blank key uses keyless catalog metadata and disables
// TMDB-only enrichment until the user supplies a key in Settings.
final ValueNotifier<String> tmdbApiKeyOverrideNotifier = ValueNotifier('');

String get tmdbApiKey => tmdbApiKeyOverrideNotifier.value.trim();

Future<void> loadTmdbApiKeyOverride() async {
  final preferences = await SharedPreferences.getInstance();
  tmdbApiKeyOverrideNotifier.value =
      preferences.getString('tmdb_api_key')?.trim() ?? '';
}

Future<void> updateTmdbApiKeyOverride(String value) async {
  final normalized = value.trim();
  tmdbApiKeyOverrideNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await preferences.remove('tmdb_api_key');
  } else {
    await preferences.setString('tmdb_api_key', normalized);
  }
  PosterRatingsService.clearCache();
}

enum SortOption { defaultSort, newest, oldest, ratingTmdb, ratingOmdb }
