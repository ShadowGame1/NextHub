part of 'addons.dart';

// Stream picker: offer filtering, dedupe, trust options and scoring.
extension _StreamPickerScoring on StremioStreamPickerSheetState {
  /// Harbor matchesFacets: every selected dim must match.
  bool _matchesFacets(
    StremioStreamOffer offer,
    Map<String, String?> facet, [
    String? except,
  ]) {
    for (final dim in StremioStreamPickerSheetState._facetOrder.keys) {
      if (dim == except) continue;
      final selected = facet[dim];
      if (selected == null || selected == 'all') continue;
      if (_facetValue(offer, dim) != selected) return false;
    }
    return true;
  }

  /// Harbor filter-builder/badge-maps.ts facetBadge.
  String? _facetBadge(String dimKey, String value) => switch (dimKey) {
    'Resolution' => switch (value) {
      '4K' => '4k-uhd',
      '1080p' => '1080p',
      '720p' => '720p',
      'SD' => 'sd',
      _ => null,
    },
    'Source' => switch (value) {
      'Remux' => 'remux',
      'BluRay' => 'bluray',
      'WEB-DL' => 'webdl',
      'WEBRip' => 'webrip',
      'HDTV' => 'hdtv',
      'CAM' => 'cam',
      _ => null,
    },
    'Codec' => switch (value) {
      'HEVC' => 'hevc',
      'AV1' => 'av1',
      _ => null,
    },
    'Audio' => switch (value) {
      'Atmos' => 'atmos',
      'TrueHD' => 'truehd',
      'DTS-HD' => 'dts-hd-ma',
      'DTS' => 'dts',
      'DD+' => 'ddp',
      _ => null,
    },
    'HDR' => value == 'HDR' ? 'hdr' : null,
    _ => null,
  };

  String? _offerReleaseGroup(String name) {
    final dash = name.lastIndexOf('-');
    if (dash < 0 || dash == name.length - 1) return null;
    final cleaned = name
        .substring(dash + 1)
        .replaceAll(RegExp(r'\[^A-Za-z0-9]\\'), '')
        .toUpperCase();
    return cleaned.isEmpty ? null : cleaned;
  }

  /// Harbor scoreStream port - identical weights so the source ordering
  /// matches Harbor 100% (debrid caching does not apply in Nexthub).
  int _offerScore(StremioStreamOffer offer) {
    final facts = _factsForOffer(offer);
    final upper = '${offer.name}\n${offer.description}\n${offer.filename ?? ''}'
        .toUpperCase();
    final direct = !offer.isTorrent && (offer.url?.isNotEmpty ?? false);
    var score = 0;

    if (direct) score += 29; // Harbor: direct url + prelinked-url

    switch (facts.resolution) {
      case '4K' || '8K':
        score += 25;
      case '1080p':
        score += 20;
      case '720p':
        score += 8;
      case '480p':
        score += 2;
      default:
        break; // Harbor resolutionPoints: SD/1440p -> 0
    }

    final hdr = facts.hdr?.toUpperCase() ?? '';
    if (hdr.isNotEmpty) score += hdr.contains('DOLBY VISION') ? 6 : 5;

    final codec = facts.codec?.toUpperCase() ?? '';
    if (codec.contains('HEVC') ||
        codec.contains('265') ||
        codec.contains('AV1')) {
      score += 1;
    }

    final audio = facts.audio?.toUpperCase() ?? '';
    if (audio.contains('ATMOS')) {
      score += 3;
    } else if (audio.contains('TRUEHD')) {
      score += 2;
    } else if (audio.contains('DTS-HD MA')) {
      score += 2;
    } else if (audio.contains('DD+') || audio.contains('EAC3')) {
      score += 1;
    }
    if (RegExp(r'\b7[\.,]?1\b|\b5[\.,]?1\b\\').hasMatch(upper)) {
      score += 2;
    }

    final seeders = facts.seeders;
    if (seeders != null) {
      if (seeders > 0) {
        score += (seeders ~/ 10).clamp(0, 10);
      } else if (offer.isTorrent) {
        score -= 28; // zero-seeders-stale-meta -20 + zero-seeders-soft -8
      }
    }

    final group = _offerReleaseGroup(offer.name);
    if (group != null && StremioStreamPickerSheetState._harborTrustedGroups.contains(group)) score += 2;

    final source = facts.source?.toUpperCase() ?? '';
    if (source.contains('REMUX') || source.contains('BDREMUX')) score += 3;
    if (RegExp(r'\bHD\s?CAM\b|\bCAM\b\\').hasMatch(upper)) {
      score -= 80;
    } else if (RegExp(r'\bHDTS\b|\bTELESYNC\b|\bTS\b\\').hasMatch(upper)) {
      score -= 60;
    } else if (RegExp(r'\bTELECINE\b|\bTC\b\\').hasMatch(upper)) {
      score -= 50;
    } else if (RegExp(r'\bSCREENER\b|\bSCR\b\\').hasMatch(upper)) {
      score -= 40;
    }

    if (RegExp(r'\bPROPER\b\\').hasMatch(upper)) score += 1;
    if (RegExp(r'\bREPACK\b\\').hasMatch(upper)) score += 2;

    // Harbor trustedAddonPoints
    final addonName = offer.addonName.toLowerCase();
    if (RegExp(r'mediafusion|comet').hasMatch(addonName)) {
      score += 8;
    } else if (RegExp(r'torrentio|easynews').hasMatch(addonName)) {
      score += 4;
    }

    // Harbor addonPriorityPoints
    final addonOrder = MediaSourceSettings().stremioAddons;
    for (var i = 0; i < addonOrder.length && i < 4; i++) {
      final host =
          RegExp(r'^(?:https?:\\/\\?)([^\\/\\?]+)\\')
              .firstMatch(addonOrder[i])
              ?.group(1)
              ?.toLowerCase() ??
          addonOrder[i];
      final stem = host.startsWith('www.')
          ? host.substring(4).split('.')[0]
          : host.split('.')[0];
      if (stem.isNotEmpty && addonName.contains(stem)) {
        score += 12 - i * 4;
        break;
      }
    }

    // Harbor playabilityPenalty
    if (audio.contains('DTS')) score -= 6;
    if (audio.contains('TRUEHD')) score -= 4;
    if (codec.contains('AV1')) score -= 2;
    final filename = (offer.filename ?? '').toLowerCase();
    if (filename.endsWith('.mkv') &&
        (audio.contains('DTS') || audio.contains('TRUEHD'))) {
      score -= 3;
    }
    if (filename.endsWith('.avi') || filename.endsWith('.wmv')) score -= 8;

    // Harbor freshTheatricalAdjust (corpus is not tracked in Nexthub)
    final isSeries = widget.videoType == 'series' || widget.item.isSeries;
    final releaseDate = widget.item.releaseDate;
    final released =
        DateTime.tryParse(releaseDate) ??
        (releaseDate.isNotEmpty
            ? DateTime.tryParse('${releaseDate}T00:00:00')
            : null);
    if (!isSeries && released != null) {
      final days = DateTime.now().difference(released).inDays;
      if (days < 150) {
        final isTheater = RegExp(
          r'\b(?:CAM|HDCAM|TSRIP|TELESYNC|HDTS|TELECINE|TC|SCR)\b\\',
        ).hasMatch(upper);
        final claimsHighQuality =
            source.contains('WEB-DL') ||
            source.contains('WEBRIP') ||
            source.contains('HDRIP') ||
            source.contains('REMUX') ||
            source.contains('BLURAY') ||
            facts.resolution == '1080p' ||
            facts.resolution == '4K';
        if (isTheater) {
          if (days < 14) score += 25;
        } else if (claimsHighQuality && days < 30) {
          final isRemuxOrBluray =
              source.contains('REMUX') || source.contains('BLURAY');
          if (isRemuxOrBluray && days < 14) {
            score -= 55;
          } else if (days < 0) {
            score -= 35;
          } else {
            score -= 10;
          }
        }
      }
    }

    return score;
  }

  /// The resolver's rows: grouped with the device/home-server sources at the
  /// top of the picker, never down in the torrent section.
  bool _isDirectServerOffer(StremioStreamOffer offer) =>
      offer.url != null &&
      !offer.isTorrent &&
      DirectSourceResolver.serverNames.contains(offer.addonName);

  List<StremioStreamOffer> get _visibleOffers {
    final memoKey = Object.hash(
      identityHashCode(_report),
      widget.downloadMode,
      streamFilterLevelNotifier.value,
    );
    if (memoKey == _visibleOffersMemoKey) return _visibleOffersMemo;
    final offers = (_report?.offers ?? const <StremioStreamOffer>[])
        .where((offer) => !widget.downloadMode || offer.isTorrent)
        .toList();
    var visible = _dedupeOffers(offers);
    // Direct-server rows come from our own resolver chain (not third-party
    // add-on output), so Harbor's add-on trust rules don't apply to them —
    // strict mode would otherwise reject them on title-mismatch because
    // their label ("Vidsrc — Direct stream") never matches the media title.
    final directRows = visible.where(_isDirectServerOffer).toList();
    final addonRows = visible
        .where((offer) => !_isDirectServerOffer(offer))
        .toList();
    final level = streamFilterLevelNotifier.value;
    if (level != 'off') {
      final trust = _trustOptions(strict: level == 'strict');
      final parsed = <ParsedStream>[
        for (final offer in addonRows)
          parseStreamFacts(
            ref: offer,
            hasPlayableUrl: offer.url != null || offer.isTorrent,
            title: offer.description,
            name: offer.name,
            filename: offer.filename,
            videoSize: offer.videoSize,
            url: offer.url,
            isTorrent: offer.isTorrent,
            fileIdx: offer.fileIdx,
          ),
      ];
      final outcome = applyTrust(parsed, trust);
      final rescued = rescueCorroboratedLeaks(outcome.rejected, trust);
      addonRows.clear();
      addonRows.addAll([
        for (final stream in outcome.keep) stream.ref as StremioStreamOffer,
        ...[for (final stream in rescued) stream.ref as StremioStreamOffer],
      ]);
    }
    visible = [...directRows, ...addonRows];
    // Harbor rankAndPick: best score first, stable ties in arrival order.
    final originalOrder = <StremioStreamOffer, int>{
      for (var index = 0; index < visible.length; index++)
        visible[index]: index,
    };
    final scores = <StremioStreamOffer, int>{
      for (final offer in visible) offer: _offerScore(offer),
    };
    final directRank = {
      for (final offer in visible) offer: _isDirectServerOffer(offer) ? 1 : 0,
    };
    visible.sort((left, right) {
      final directDelta = directRank[right]!.compareTo(directRank[left]!);
      if (directDelta != 0) return directDelta;
      final byScore = scores[right]!.compareTo(scores[left]!);
      if (byScore != 0) return byScore;
      return originalOrder[left]!.compareTo(originalOrder[right]!);
    });
    _visibleOffersMemoKey = memoKey;
    _visibleOffersMemo = visible;
    return visible;
  }

  /// Harbor mergeAndDedupe scoped per addon: identical playback endpoints
  /// inside one addon collapse; different addons keep their own rows.
  List<StremioStreamOffer> _dedupeOffers(List<StremioStreamOffer> offers) {
    final seen = <String, StremioStreamOffer>{};
    for (final offer in offers) {
      final identity = streamKey(
        url: offer.url,
        requestHeaders: offer.headers,
        infoHash: offer.infoHash,
        fileIdx: offer.fileIdx,
        fileMustInclude: offer.fileMustInclude,
      );
      final key = '${offer.addonName} $identity';
      final prior = seen[key];
      if (prior == null) {
        seen[key] = offer;
      } else if (offer.sources.isNotEmpty) {
        // Harbor merges sources onto the prior entry.
        prior.sources = [
          ...{...prior.sources, ...offer.sources},
        ];
      }
    }
    return seen.values.toList();
  }

  /// Harbor episode-pipeline-input.ts trust block, sourced from the picker's
  /// item. expectedTitles (alternate/anime titles) are not carried yet.
  TrustOptions _trustOptions({required bool strict}) {
    final isSeries = widget.videoType == 'series' || widget.item.isSeries;
    final releaseDate = widget.item.releaseDate;
    final year = releaseDate.length >= 4
        ? int.tryParse(releaseDate.substring(0, 4))
        : null;
    return TrustOptions(
      kind: isSeries ? 'series' : 'movie',
      expectedTitle: widget.item.title,
      // Harbor feeds Cinemeta's language-independent meta.name into the
      // pipeline; the localized (Arabic) item title never matches release
      // names, so the original/English titles ride along as candidates.
      expectedTitles: [
        if (widget.item.originalTitle.isNotEmpty) widget.item.originalTitle,
        if (_trustEnglishTitle != null) _trustEnglishTitle!,
      ],
      expectedYear: year,
      releaseDate: releaseDate.isNotEmpty ? releaseDate : null,
      expectedSeason: widget.serverSeasonNumber,
      expectedEpisode: widget.serverEpisodeNumber,
      strict: strict,
      allowSeasonPacks: !strict,
      allowSizeOutliers: !strict,
      isAnime: false,
    );
  }
}
