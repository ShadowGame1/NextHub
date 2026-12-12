import 'package:flutter_test/flutter_test.dart';
import 'package:nexthub_core/nexthub_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Real epoch timestamps: the store's activity rule compares against the
  // wall clock (Harbor stamps dismissal time with Date.now()).
  final now = DateTime.now().millisecondsSinceEpoch;

  WatchProgressEntry entry({
    String key = 'k1',
    int season = 1,
    int episode = 3,
    int position = 600,
    int duration = 1800,
    int updatedAt = -1,
    String videoId = 'tt123:1:3',
    String sourceType = 'torrent',
  }) => WatchProgressEntry(
    key: key,
    item: MediaItem(
      id: 7,
      title: 'Show',
      meta: 'EPISODE • Show S01E03',
      poster: '',
      backdrop: '',
      isSeries: true,
    ),
    sourceType: sourceType,
    sourceUrl: 'u',
    positionSeconds: position,
    durationSeconds: duration,
    updatedAt: updatedAt == -1 ? now - 5000 : updatedAt,
    videoId: videoId,
    seasonNumber: season,
    episodeNumber: episode,
  );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Fresh instances read SharedPreferences at load(); the singleton keeps
    // state across tests, so reset what we can by reassigning entries.
    WatchProgressManager().entries.value = [];
  });

  test('dismiss records the checkpoint and clears the position', () async {
    final store = CwDismissStore();
    await store.load();
    final e = entry();
    WatchProgressManager().entries.value = [e];

    expect(store.isDismissed(e), isFalse);
    await store.dismiss(e);

    // The position is cleared (Harbor clears the resume entry).
    expect(WatchProgressManager().entries.value, isEmpty);
    // The dismissal checkpoint now hides the entry…
    expect(store.isDismissed(e), isTrue);
    // …including under its source-scoped key variant.
    final reimport = entry();
    expect(store.isDismissed(reimport), isTrue);
  });

  test('newer watch activity lifts the dismissal', () async {
    final store = CwDismissStore();
    await store.load();
    await store.dismiss(entry());

    // Same episode, but watched again after the dismissal.
    final again = entry(updatedAt: now + 2000, position: 300);
    expect(store.isDismissed(again), isFalse);
  });

  test('a further-watched position on the same episode lifts it', () async {
    final store = CwDismissStore();
    await store.load();
    // Dismissed at 600/1800 = .33
    await store.dismiss(entry());

    // Stale copy with an older timestamp but further position.
    final further = entry(position: 1200);
    expect(store.isDismissed(further), isFalse);
  });

  test('an episode ahead of the dismissed one lifts it', () async {
    final store = CwDismissStore();
    await store.load();
    await store.dismiss(entry());

    final next = entry(episode: 4, videoId: 'tt123:1:4');
    expect(store.isDismissed(next), isFalse);
  });

  test('a stale copy reporting an earlier episode stays hidden', () async {
    final store = CwDismissStore();
    await store.load();
    await store.dismiss(entry());

    final stale = entry(episode: 2, videoId: 'tt123:1:2');
    expect(store.isDismissed(stale), isTrue);
  });

  test('an undecidable episode change counts as ahead (lifted)', () async {
    final store = CwDismissStore();
    await store.load();
    await store.dismiss(entry());

    // No parseable season/episode in the new video id → ahead == null →
    // Harbor lifts the dismissal (the source changed un-decidably).
    final unclear = entry(videoId: 'tt123:other', season: 1, episode: 3);
    expect(store.isDismissed(unclear), isFalse);
  });
}
