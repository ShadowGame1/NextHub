/// The torrent release-facts extractor: TorrentReleaseFacts parses a
/// release line (title · description · filename) into the plain fields
/// the badge system, tier logic and ranking read. UI-free on purpose —
/// importable by any module without dragging the picker along.
library;

/// Harbor's parsed release facts, flattened to plain strings.
class TorrentReleaseFacts {
  const TorrentReleaseFacts({
    required this.resolution,
    required this.source,
    required this.codec,
    required this.hdr,
    required this.audio,
    required this.languages,
    required this.seeders,
    required this.size,
    required this.unrated,
  });

  final String? resolution;
  final String? source;
  final String? codec;
  final String? hdr;
  final String? audio;
  final String? languages;
  final int? seeders;
  final String? size;
  final bool unrated;

  List<String> get badges => [
    if (resolution != null) resolution!,
    if (source != null) source!,
    if (codec != null) codec!,
    if (hdr != null) hdr!,
    if (audio != null) audio!,
    if (unrated) 'UNRATED',
  ];

  factory TorrentReleaseFacts.fromText(String text) {
    String? firstMatch(RegExp expression, [String? replacement]) {
      final match = expression.firstMatch(text);
      if (match == null) return null;
      return replacement ?? match.group(1)?.trim() ?? match.group(0)?.trim();
    }

    final rawResolution = firstMatch(
      RegExp(
        r'\b(4320p?|2160p?|1440p?|1080p?|720p?|480p?|8k|4k)\b',
        caseSensitive: false,
      ),
    );
    final resolution = switch (rawResolution?.toLowerCase()) {
      '4320' || '4320p' || '8k' => '8K',
      '2160' || '2160p' || '4k' => '4K',
      '1440' || '1440p' => '1440p',
      '1080' || '1080p' => '1080p',
      '720' || '720p' => '720p',
      '480' || '480p' => '480p',
      _ => rawResolution,
    };
    final source = firstMatch(
      RegExp(
        r'\b(BDRemux|BluRay|Blu-Ray|UHD|WEB-DL|WEBRip|WEB|HDTV|DVDRip)\b',
        caseSensitive: false,
      ),
    )?.toUpperCase().replaceAll('BLU-RAY', 'BLURAY');
    final codec = firstMatch(
      RegExp(
        r'\b(AV1|H\.?265|x265|HEVC|H\.?264|x264|AVC)\b',
        caseSensitive: false,
      ),
    );
    final normalizedCodec = codec == null
        ? null
        : RegExp(r'(?:265|x265|hevc)', caseSensitive: false).hasMatch(codec)
        ? 'H.265 HEVC'
        : RegExp(r'(?:264|x264|avc)', caseSensitive: false).hasMatch(codec)
        ? 'H.264 AVC'
        : 'AV1';
    final hdr = firstMatch(
      RegExp(
        r'\b(Dolby Vision|DV|HDR10\+|HDR10|HDR|HLG)(?=$|[^A-Za-z0-9_])',
        caseSensitive: false,
      ),
    )?.toUpperCase().replaceAll('DV', 'Dolby Vision');
    final audio = firstMatch(
      RegExp(
        r'\b(Dolby Atmos|TrueHD|DTS-HD(?:\.MA)?|DTS|EAC3|DDP?\+?|AAC|7\.1|5\.1)\b',
        caseSensitive: false,
      ),
    );
    final languages = RegExp(
      r'\b(EN|GB|AR|ES|MX|FR|DE|IT|PT|BR|JA|KO|ZH|RU)\b',
      caseSensitive: false,
    ).allMatches(text).map((match) => match.group(1)!.toUpperCase()).toSet();
    final seederMatch = RegExp(
      r'(?:👤|seed(?:er)?s?)[^\d]{0,12}(\d+)',
      caseSensitive: false,
    ).firstMatch(text);
    final size = firstMatch(
      RegExp(
        r'(\b\d+(?:[.,]\d+)?\s*(?:GiB|GB|MiB|MB)\b)',
        caseSensitive: false,
      ),
    );

    return TorrentReleaseFacts(
      resolution: resolution,
      source: source,
      codec: normalizedCodec,
      hdr: hdr,
      audio: audio,
      languages: languages.isEmpty ? null : languages.join(' • '),
      seeders: int.tryParse(seederMatch?.group(1) ?? ''),
      size: size,
      unrated: RegExp(r'\bunrated\b', caseSensitive: false).hasMatch(text),
    );
  }
}
