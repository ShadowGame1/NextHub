import 'package:flutter_test/flutter_test.dart';

import 'package:nexthub_core/nexthub_core.dart';

void main() {
  group('normalizeTitle (Harbor match.ts)', () {
    test('folds case, punctuation and a leading the', () {
      expect(normalizeTitle('The Walking Dead!'), 'walking dead');
      expect(normalizeTitle('  Hello,   World '), 'hello world');
    });
  });

  group('episodeMatches (Harbor match.ts)', () {
    const identity = EpisodeIdentity(
      showTitle: 'Slow Horses',
      season: 2,
      number: 3,
      name: 'Cleaning Up',
      airDate: '2022-12-09',
    );

    test('the episode tvdb id is exact and outranks everything', () {
      const candidate = EpisodeCandidate(
        number: 7,
        title: 'Something Else',
        tvdbId: 402101,
        airDate: '2020-01-01',
      );
      expect(
        episodeMatches(
          EpisodeIdentity(
            showTitle: 'X',
            season: 1,
            number: 1,
            episodeTvdbId: 402101,
          ),
          candidate,
        ),
        isTrue,
      );
    });

    test('conflicting ids for the same scheme never match', () {
      const candidate = EpisodeCandidate(number: 3, title: 'Cleaning Up', tvdbId: 999);
      expect(
        episodeMatches(
          EpisodeIdentity(
            showTitle: 'X',
            season: 2,
            number: 3,
            name: 'Cleaning Up',
            episodeTvdbId: 402101,
          ),
          candidate,
        ),
        isFalse,
      );
    });

    test('a distinctive title match lands inside and only inside the window', () {
      expect(
        episodeMatches(
          identity,
          const EpisodeCandidate(number: 5, title: 'Cleaning Up', airDate: '2022-12-11'),
        ),
        isTrue,
      );
      expect(
        episodeMatches(
          identity,
          const EpisodeCandidate(number: 5, title: 'Different Name', airDate: '2022-12-20'),
        ),
        isFalse,
      );
    });

    test('generic episode titles never match on title alone', () {
      expect(isDistinctiveTitle('Episode 4'), isFalse);
      expect(isDistinctiveTitle('Part 2'), isFalse);
      expect(isDistinctiveTitle('Part Two'), isTrue);
      expect(isDistinctiveTitle('Cleaning Up'), isTrue);
    });
  });

  group('findEpisodeInSeasons (Harbor match.ts)', () {
    test('renumbered season via exact tvdb id, discovered in season 3', () {
      const identity = EpisodeIdentity(
        showTitle: 'Show',
        season: 2,
        number: 3,
        episodeTvdbId: 402101,
      );
      final seasons = [
        const SeasonListing(number: 2, episodes: [EpisodeCandidate(number: 3, title: 'Wrong')]),
        const SeasonListing(
          number: 3,
          episodes: [EpisodeCandidate(number: 1, title: 'Right', tvdbId: 402101)],
        ),
      ];
      final hit = findExactEpisodeInSeasons(identity, seasons);
      expect(hit, (3, 1));
    });

    test('a date batch with several matches resolves to nothing', () {
      const identity = EpisodeIdentity(
        showTitle: 'Show',
        season: 1,
        number: 1,
        airDate: '2022-01-10',
      );
      final seasons = [
        const SeasonListing(number: 1, episodes: [
          EpisodeCandidate(number: 4, airDate: '2022-01-11'),
          EpisodeCandidate(number: 5, airDate: '2022-01-12'),
        ]),
      ];
      expect(findEpisodeInSeasons(identity, seasons), isNull);
    });

    test('a unique air-date match resolves', () {
      const identity = EpisodeIdentity(
        showTitle: 'Show',
        season: 1,
        number: 1,
        airDate: '2022-01-10',
      );
      final seasons = [
        const SeasonListing(number: 1, episodes: [
          EpisodeCandidate(number: 4, airDate: '2022-01-11'),
          EpisodeCandidate(number: 5, airDate: '2022-03-01'),
        ]),
      ];
      expect(findEpisodeInSeasons(identity, seasons), (1, 4));
    });
  });

  group('movieMatches (Harbor match.ts specials)', () {
    test('containment plus a year gate', () {
      const identity = EpisodeIdentity(
        showTitle: 'Show',
        season: 0,
        number: 5,
        name: 'Christmas Caper',
        airDate: '2020-06-01',
      );
      expect(
        movieMatches(
          identity,
          const MovieCandidate(ids: ExternalShowIds(trakt: 1), title: 'Show: Christmas Caper', year: 2020),
        ),
        isTrue,
      );
      expect(
        movieMatches(
          identity,
          const MovieCandidate(ids: ExternalShowIds(trakt: 1), title: 'Show: Christmas Caper', year: 1998),
        ),
        isFalse,
      );
      expect(
        movieMatches(
          identity,
          const MovieCandidate(ids: ExternalShowIds(trakt: 1), title: 'Unrelated', year: 2020),
        ),
        isFalse,
      );
    });
  });
}
