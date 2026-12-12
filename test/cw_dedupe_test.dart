// Continue-watching dedupe: identity-key merge plus the title/year fallback
// sweep that collapses remote imports (Stremio/Trakt) with no ids or year.
import 'package:flutter_test/flutter_test.dart';
import 'package:nexthub_core/nexthub_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  WatchProgressEntry movieEntry({
    String key = 'k1',
    required String title,
    int tmdbId = 0,
    String releaseDate = '',
    String? videoId,
    required int position,
    int duration = 7200,
    required int updatedAt,
  }) => WatchProgressEntry(
    key: key,
    item: MediaItem(
      id: tmdbId,
      title: title,
      meta: 'MOVIE',
      poster: '',
      backdrop: '',
      isSeries: false,
      releaseDate: releaseDate,
    ),
    sourceType: 'direct',
    sourceUrl: 'u',
    positionSeconds: position,
    durationSeconds: duration,
    updatedAt: updatedAt,
    videoId: videoId,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // WatchProgressManager is a singleton — drop whatever a previous test
    // left in the notifier before each case.
    WatchProgressManager().entries.value = const [];
  });

  test('entries sharing an identity key collapse into the newest', () async {
    final a = movieEntry(
      key: 'a',
      title: 'Dune',
      tmdbId: 42,
      releaseDate: '2021-10-01',
      videoId: 'tmdb:movie:42',
      position: 600,
      updatedAt: 1000,
    );
    final b = movieEntry(
      key: 'b',
      title: 'Dune',
      tmdbId: 42,
      releaseDate: '2021-10-01',
      videoId: 'tmdb:movie:42',
      position: 900,
      updatedAt: 2000,
    );
    final manager = WatchProgressManager();
    await manager.update(
      key: a.key,
      item: a.item,
      sourceType: a.sourceType,
      sourceUrl: a.sourceUrl,
      position: Duration(seconds: a.positionSeconds),
      duration: Duration(seconds: a.durationSeconds),
      videoId: a.videoId,
    );
    await manager.update(
      key: b.key,
      item: b.item,
      sourceType: b.sourceType,
      sourceUrl: b.sourceUrl,
      position: Duration(seconds: b.positionSeconds),
      duration: Duration(seconds: b.durationSeconds),
      videoId: b.videoId,
    );
    expect(manager.entries.value.length, 1);
    expect(manager.entries.value.first.positionSeconds, 900);
  });

  test('remote import without ids or year merges with the catalog entry', () async {
    // Catalog play: TMDB id + year, videoId is a tmdb id.
    final catalog = movieEntry(
      key: 'catalog',
      title: 'Alien',
      tmdbId: 348,
      releaseDate: '1979-05-25',
      videoId: 'tmdb:movie:348',
      position: 1200,
      updatedAt: 1000,
    );
    // Stremio import: no TMDB id, no release year — the key sets never
    // intersect; only the title sweep can join them.
    final remote = WatchProgressEntry(
      key: 'stremio:tt0090605',
      item: MediaItem(
        id: 0,
        title: 'Alien',
        meta: 'MOVIE',
        poster: '',
        backdrop: '',
        isSeries: false,
      ),
      sourceType: 'stremio',
      sourceUrl: '',
      positionSeconds: 3000,
      durationSeconds: 7200,
      updatedAt: 5000,
      videoId: 'tt0090605',
      catalogVideoId: 'tt0090605',
    );
    final manager = WatchProgressManager();
    await manager.update(
      key: catalog.key,
      item: catalog.item,
      sourceType: catalog.sourceType,
      sourceUrl: catalog.sourceUrl,
      position: Duration(seconds: catalog.positionSeconds),
      duration: Duration(seconds: catalog.durationSeconds),
      videoId: catalog.videoId,
    );
    await manager.importRemoteEntry(remote);
    expect(
      manager.entries.value.length,
      1,
      reason: 'same movie via catalog and remote import must be one card',
    );
  });

  test('different years keep separate cards', () async {
    final old = movieEntry(
      key: 'dune84',
      title: 'Dune',
      tmdbId: 81,
      releaseDate: '1984-12-14',
      videoId: 'tmdb:movie:81',
      position: 600,
      updatedAt: 1000,
    );
    final manager = WatchProgressManager();
    await manager.update(
      key: old.key,
      item: old.item,
      sourceType: old.sourceType,
      sourceUrl: old.sourceUrl,
      position: Duration(seconds: old.positionSeconds),
      duration: Duration(seconds: old.durationSeconds),
      videoId: old.videoId,
    );
    final remake = movieEntry(
      key: 'dune21',
      title: 'Dune',
      tmdbId: 438631,
      releaseDate: '2021-10-22',
      videoId: 'tmdb:movie:438631',
      position: 600,
      updatedAt: 2000,
    );
    await manager.update(
      key: remake.key,
      item: remake.item,
      sourceType: remake.sourceType,
      sourceUrl: remake.sourceUrl,
      position: Duration(seconds: remake.positionSeconds),
      duration: Duration(seconds: remake.durationSeconds),
      videoId: remake.videoId,
    );
    expect(manager.entries.value.length, 2);
  });
}
