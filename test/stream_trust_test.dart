// Ported validation cases from Harbor's tests/arabic-stream-trust.test.ts
// plus core trust-path checks.
import 'package:flutter_test/flutter_test.dart';
import 'package:nexthub_core/nexthub_core.dart';

ParsedStream _series(String title, String url, int videoSize) {
  return parseStreamFacts(
    ref: title,
    hasPlayableUrl: true,
    title: title,
    url: url,
    videoSize: videoSize,
  );
}

void main() {
  test('Arabic titles are compared as real words', () {
    expect(titleMatches('طالع نازل', 'طالع نازل', null, null), isTrue);
    expect(titleMatches('طالع نازل', 'مسلسل مختلف تماما', null, null), isFalse);
  });

  test('unknown cross-script titles are not assumed to match', () {
    expect(titleMatches('طالع نازل', 'Tale3 NazeI', null, null), isFalse);
    expect(titleMatches('When Nora Sees Us', 'حين لا يرانا أحد', null, null), isFalse);
    expect(titleMatches('Up and Down', 'تحت السن', null, null), isFalse);
  });

  test('verified Arabic alias allows a matching release but not an unrelated series', () {
    final releases = [
      _series('[H265][2160p][SHAHID][S01][2026] حين لا يرانا أحد',
          'https://example.org/right.m3u8', 2 * 1024 * 1024 * 1024),
      _series('[H265][2160p][SHAHID][S01][2026] تحت السن',
          'https://example.org/wrong.m3u8', 2 * 1024 * 1024 * 1024),
    ];
    final outcome = applyTrust(
      releases,
      const TrustOptions(
        kind: 'series',
        strict: true,
        expectedTitle: 'When No One Sees Us',
        expectedTitles: ['حين لا يرانا أحد'],
        expectedSeason: 1,
        expectedEpisode: 1,
        allowSeasonPacks: true,
      ),
    );
    expect(outcome.keep.length, 1);
    expect(outcome.rejected.length, 1);
    expect(outcome.rejected[0].reason, 'title-mismatch');
  });

  test('strict episode selection rejects season-only packs without file index', () {
    final release = _series('[H265][2160p][SHAHID][S01][2026] تحت السن',
        'https://example.org/season.m3u8', 2 * 1024 * 1024 * 1024);
    final outcome = applyTrust(
      [release],
      const TrustOptions(
        kind: 'series',
        strict: true,
        expectedTitle: 'Underage',
        expectedTitles: ['تحت السن'],
        expectedSeason: 1,
        expectedEpisode: 1,
        allowSeasonPacks: false,
      ),
    );
    expect(outcome.keep.length, 0);
    expect(outcome.rejected[0].reason, 'season-pack-not-episode');
  });

  test('cross-script results still reject clearly wrong season and episode', () {
    final streams = [
      _series('طالع نازل S01E01 720p HDTV', 'https://example.org/1.m3u8', 600 * 1024 * 1024),
      _series('طالع نازل S01E08 720p HDTV', 'https://example.org/8.m3u8', 600 * 1024 * 1024),
    ];
    final result = applyTrust(
      streams,
      const TrustOptions(
        kind: 'series',
        strict: true,
        expectedTitle: 'When Nora Sees Us',
        expectedTitles: ['طالع نازل'],
        expectedSeason: 1,
        expectedEpisode: 1,
      ),
    );
    expect(result.keep.length, 1);
    expect(result.rejected.length, 1);
    expect(result.rejected[0].reason, contains('episode-mismatch'));
  });

  test('trailer and extension blacklist rejects', () {
    final facts = [
      parseStreamFacts(
        ref: 't',
        hasPlayableUrl: true,
        title: 'Big Movie 2023 1080p WEB-DL TRAILER',
        url: 'https://x/trailer.mkv',
      ),
      parseStreamFacts(
        ref: 'e',
        hasPlayableUrl: true,
        filename: 'installer.exe',
        title: 'Big Movie 2023',
        url: 'https://x/file.exe',
      ),
      parseStreamFacts(
        ref: 'ok',
        hasPlayableUrl: true,
        title: 'Big Movie 2023 1080p WEB-DL DD5.1 H.264',
        filename: 'Big.Movie.2023.1080p.WEB-DL.DD5.1.H.264-EVO.mkv',
        url: 'https://x/big.mkv',
        videoSize: 2 * 1024 * 1024 * 1024,
      ),
    ];
    final outcome = applyTrust(
      facts,
      const TrustOptions(kind: 'movie', expectedTitle: 'Big Movie', expectedYear: 2023,
          releaseDate: '2023-02-01'),
    );
    expect(outcome.keep.length, 1);
    expect(outcome.rejected[0].reason, 'trailer-or-extra');
    expect(outcome.rejected[1].reason, 'suspicious-extension:.exe');
  });

  test('movie size floors flag stub 4K rips', () {
    final small = parseStreamFacts(
      ref: 's',
      hasPlayableUrl: true,
      title: 'Old Movie 2001 2160p BluRay x265',
      filename: 'Old.Movie.2001.2160p.BluRay.x265-RARBG.mkv',
      url: 'https://x/small.mkv',
      videoSize: 500 * 1024 * 1024,
    );
    final outcome = applyTrust(
      [small],
      const TrustOptions(kind: 'movie', expectedTitle: 'Old Movie', expectedYear: 2001),
    );
    expect(outcome.rejected[0].reason, 'movie-stub-too-small-for-4K');
    expect(outcome.keep, isEmpty);
  });

  test('older catalog uses the relaxed floor', () {
    final small = parseStreamFacts(
      ref: 's',
      hasPlayableUrl: true,
      title: 'Old Movie 2001 1080p BluRay x264',
      filename: 'Old.Movie.2001.1080p.BluRay.x264-RARBG.mkv',
      url: 'https://x/small.mkv',
      videoSize: 300 * 1024 * 1024,
    );
    final outcome = applyTrust(
      [small],
      const TrustOptions(kind: 'movie', expectedTitle: 'Old Movie', expectedYear: 2001),
    );
    // 300MB < 1.2GiB normal floor but > 250MB older floor.
    expect(outcome.keep.length, 1);
    expect(outcome.rejected, isEmpty);
  });

  test('sequel marker requires the numeral in the filename', () {
    final wrong = parseStreamFacts(
      ref: 'w',
      hasPlayableUrl: true,
      title: 'Fast Movie 2023 1080p BluRay x264',
      filename: 'Fast.Movie.2023.1080p.BluRay.x264-GRP.mkv',
      url: 'https://x/wrong.mkv',
      videoSize: 2 * 1024 * 1024 * 1024,
    );
    final outcome = applyTrust(
      [wrong],
      const TrustOptions(kind: 'movie', expectedTitle: 'Fast Movie II', expectedYear: 2023,
          releaseDate: '2020-01-01'),
    );
    expect(outcome.rejected[0].reason, 'filename-missing-sequel');
  });

  test('torrent with fileIdx keeps season packs that contain the episode', () {
    final pack = parseStreamFacts(
      ref: 'p',
      hasPlayableUrl: true,
      title: 'Show Name S01 1080p WEB-DL DD5.1 H.264',
      filename: 'Show.Name.S01.1080p.WEB-DL.DD5.1.H.264-GROUP.mkv',
      url: 'https://x/pack.mkv',
      videoSize: 20 * 1024 * 1024 * 1024,
      fileIdx: 3,
    );
    final outcome = applyTrust(
      [pack],
      const TrustOptions(kind: 'series', expectedTitle: 'Show Name', expectedSeason: 1,
          expectedEpisode: 4),
    );
    expect(outcome.keep.length, 1);
  });
}
