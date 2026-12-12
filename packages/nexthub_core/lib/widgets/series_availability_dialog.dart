import 'dart:async';
import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';

class SeriesAvailabilityEpisode {
  const SeriesAvailabilityEpisode({
    required this.season,
    required this.episode,
    required this.title,
    required this.source,
    this.quality = '',
    this.played = false,
  });

  final int season;
  final int episode;
  final String title;
  final String source;
  final String quality;
  final bool played;
}

Future<void> showSeriesAvailabilityDialog(
  BuildContext context, {
  required String title,
  required Future<List<SeriesAvailabilityEpisode>> Function() loadEpisodes,
}) async {
  final phone = MediaQuery.sizeOf(context).width < 600;
  if (phone) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .72),
      elevation: 24,
      clipBehavior: Clip.antiAlias,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        side: BorderSide(color: Color(0x8CD5B85A)),
      ),
      builder: (_) => FractionallySizedBox(
        heightFactor: .90,
        widthFactor: 1,
        child: _SeriesAvailabilityDialog(
          title: title,
          loadEpisodes: loadEpisodes,
        ),
      ),
    );
    return;
  }
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .72),
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 560,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * .82,
        ),
        child: _SeriesAvailabilityDialog(
          title: title,
          loadEpisodes: loadEpisodes,
        ),
      ),
    ),
  );
}

class _SeriesAvailabilityDialog extends StatefulWidget {
  const _SeriesAvailabilityDialog({
    required this.title,
    required this.loadEpisodes,
  });

  final String title;
  final Future<List<SeriesAvailabilityEpisode>> Function() loadEpisodes;

  @override
  State<_SeriesAvailabilityDialog> createState() =>
      _SeriesAvailabilityDialogState();
}

class _SeriesAvailabilityDialogState extends State<_SeriesAvailabilityDialog> {
  late final Future<List<SeriesAvailabilityEpisode>> _episodesFuture;
  int? _selectedSeason;

  @override
  void initState() {
    super.initState();
    _episodesFuture = widget.loadEpisodes();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    height: double.infinity,
    decoration: BoxDecoration(
      color: const Color(0xFF111116),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: const Color(0xFFD5B85A).withValues(alpha: .55)),
      boxShadow: const [
        BoxShadow(color: Colors.black54, blurRadius: 28, offset: Offset(0, 12)),
      ],
    ),
    child: FutureBuilder<List<SeriesAvailabilityEpisode>>(
      future: _episodesFuture,
      builder: (context, snapshot) {
        final episodes = snapshot.data ?? const <SeriesAvailabilityEpisode>[];
        final seasons =
            episodes.map((episode) => episode.season).toSet().toList()..sort();
        final selectedSeason = seasons.contains(_selectedSeason)
            ? _selectedSeason!
            : seasons.firstOrNull;
        final visible =
            selectedSeason == null
                  ? const <SeriesAvailabilityEpisode>[]
                  : episodes
                        .where((episode) => episode.season == selectedSeason)
                        .toList()
              ..sort((a, b) => a.episode.compareTo(b.episode));
        final maxEpisode = visible.fold<int>(
          0,
          (maximum, episode) => math.max(maximum, episode.episode),
        );
        final availableNumbers = visible
            .map((episode) => episode.episode)
            .toSet();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
              child: Row(
                children: [
                  if (episodes.isNotEmpty && episodes.first.source.isNotEmpty)
                    Container(
                      width: 42,
                      height: 54,
                      margin: const EdgeInsetsDirectional.only(end: 11),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: episodes.first.source.startsWith('http')
                          ? CachedNetworkImage(
                              imageUrl: episodes.first.source,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const ColoredBox(color: Colors.white10),
                            )
                          : const ColoredBox(color: Colors.white10),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          snapshot.connectionState == ConnectionState.waiting
                              ? 'Checking available episodes…'
                              : '${episodes.length} episodes available',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const HarborIcon(
                      HarborIcons.close_rounded,
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Colors.white12),
            if (snapshot.connectionState == ConnectionState.waiting)
              Expanded(
                child: Center(
                  child: CircularProgressIndicator(color: cyanColor),
                ),
              )
            else if (snapshot.hasError)
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Text(
                      'Could not load episode availability: ${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ),
                ),
              )
            else if (episodes.isEmpty)
              const Expanded(
                child: Center(
                  child: Text(
                    'No season or episode files found.',
                    style: TextStyle(color: Colors.white54),
                  ),
                ),
              )
            else
              Expanded(
                child: ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    16 + MediaQuery.viewPaddingOf(context).bottom + 96,
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .75),
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(
                          color: const Color(0xFFD5B85A).withValues(alpha: .3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'AVAILABILITY',
                            style: TextStyle(
                              color: Colors.white38,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.4,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const SizedBox(width: 46),
                                    for (var n = 1; n <= maxEpisode; n++)
                                      SizedBox(
                                        width: 25,
                                        child: Center(
                                          child: Text(
                                            '$n',
                                            style: const TextStyle(
                                              fontSize: 8,
                                              color: Colors.white38,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                for (final season in seasons)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 5),
                                    child: Row(
                                      children: [
                                        SizedBox(
                                          width: 46,
                                          child: Text(
                                            'S${season.toString().padLeft(2, '0')}',
                                            style: const TextStyle(
                                              fontSize: 8,
                                              color: Colors.white60,
                                            ),
                                          ),
                                        ),
                                        for (var n = 1; n <= maxEpisode; n++)
                                          SizedBox(
                                            width: 25,
                                            height: 20,
                                            child: Center(
                                              child:
                                                  availableNumbers.contains(
                                                        n,
                                                      ) &&
                                                      season == selectedSeason
                                                  ? const HarborIcon(
                                                      HarborIcons.circle,
                                                      size: 9,
                                                      color: Color(0xFFD5B85A),
                                                    )
                                                  : episodes.any(
                                                      (episode) =>
                                                          episode.season ==
                                                              season &&
                                                          episode.episode == n,
                                                    )
                                                  ? const HarborIcon(
                                                      HarborIcons.circle,
                                                      size: 9,
                                                      color: Color(0xFFD5B85A),
                                                    )
                                                  : const SizedBox.shrink(),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final season in seasons)
                          ChoiceChip(
                            label: Text(
                              'S${season.toString().padLeft(2, '0')}',
                            ),
                            selected: season == selectedSeason,
                            onSelected: (_) =>
                                setState(() => _selectedSeason = season),
                            visualDensity: VisualDensity.compact,
                            selectedColor: Colors.white,
                            labelStyle: TextStyle(
                              fontSize: 11,
                              color: season == selectedSeason
                                  ? Colors.black
                                  : Colors.white70,
                            ),
                            backgroundColor: Colors.white.withValues(
                              alpha: .04,
                            ),
                            side: BorderSide(
                              color: Colors.white.withValues(alpha: .15),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      selectedSeason == null
                          ? 'Episodes'
                          : 'Season $selectedSeason · E01 → E${maxEpisode.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                    const SizedBox(height: 7),
                    for (final episode in visible)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: episode.played
                              ? const Color(0xFF2A2618)
                              : Colors.white.withValues(alpha: .025),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: episode.played
                                ? const Color(0xFFD5B85A)
                                : Colors.white.withValues(alpha: .08),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black45,
                                borderRadius: BorderRadius.circular(7),
                                border: Border.all(color: Colors.white12),
                              ),
                              child: Text(
                                'E${episode.episode.toString().padLeft(2, '0')}',
                                style: const TextStyle(
                                  fontSize: 9,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    episode.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Row(
                                    children: [
                                      const HarborIcon(
                                        HarborIcons.play_arrow_rounded,
                                        size: 12,
                                        color: Colors.greenAccent,
                                      ),
                                      const SizedBox(width: 3),
                                      Expanded(
                                        child: Text(
                                          episode.source,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 9,
                                            color: Colors.white54,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (episode.quality.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white10,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  episode.quality,
                                  style: const TextStyle(
                                    fontSize: 9,
                                    color: Colors.white60,
                                  ),
                                ),
                              ),
                            if (episode.played) ...[
                              const SizedBox(width: 4),
                              const HarborIcon(
                                HarborIcons.check_circle_rounded,
                                size: 14,
                                color: Colors.greenAccent,
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}