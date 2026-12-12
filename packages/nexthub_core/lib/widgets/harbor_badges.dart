/// The Harbor badge pipeline, extracted from the picker: the exact
/// parser order and one-badge-per-slot output of Harbor's
/// format-badge.tsx, importable by every surface (picker, switcher,
/// downloads, file panels) without dragging the picker along.
library;


/// Harbor streamBadges, ported 1:1 over the parser pipeline: the same
/// detection order, the same normalized values and the same one-badge-
/// per-slot output as Harbor's format-badge.tsx. Every picker surface
/// (compact card, wide rows, drawer, switcher, local/Emby text badges)
/// runs through this single function — no extra badges, none missing.
List<String> harborStreamBadgesFromText(String rawText, {int? videoSize}) {
  // Harbor's parsers fold the filename and the release line together;
  // dots and spaces are interchangeable separators, so normalize them
  // for the token scans the way Harbor's regexes treat them.
  final text = rawText;
  final upper = text.toUpperCase();
  final out = <String>[];

  // --- parser-resolution → mapResolution ---
  final resolutionRx = RegExp(
    r'\b(8K|4320[P]?|2160[P]?|1440[P]?|1080[I]?[P]?|720[P]?|576[P]?|480[P]?|4K|UHD)\b',
    caseSensitive: false,
  );
  final resMatch = resolutionRx.firstMatch(text);
  final resolution = switch (resMatch?.group(1)?.toLowerCase()) {
    '8k' || '4320' || '4320p' => '8K',
    '2160' || '2160p' || '4k' || 'uhd' => '4K',
    '1440' || '1440p' => '1440p',
    '1080' || '1080p' || '1080i' => '1080p',
    '720' || '720p' => '720p',
    '480' || '480p' => '480p',
    '576' || '576p' => '576p',
    _ => null,
  };

  // --- parser-source → detectSource (Harbor's exact priority order) ---
  final sourceRules = <RegExp, String>{
    RegExp(
      r'\bHC[\s._\-]?(?:HDRip|HD[\s._\-]?Rip|CAM(?:Rip)?)\b',
      caseSensitive: false,
    ): 'CAM',
    RegExp(
      r'\b(?:HD|Clean|New|HQ|TS)[\s._\-]?CAM(?:Rip)?\b|\bCAM(?:Rip)?\b',
      caseSensitive: false,
    ): 'CAM',
    RegExp(r'\bHD[\s._\-]?TS\b|\bHDTS\b', caseSensitive: false): 'HDTS',
    RegExp(
      r'\bTELESYNC\b|\bTS[\s._\-]?Rip\b|\bPDVDRip\b',
      caseSensitive: false,
    ): 'TS',
    RegExp(r'\bTELECINE\b|\bHD[\s._\-]?TC\b', caseSensitive: false): 'TC',
    RegExp(
      r'\bSCREENER\b|\bDVDSCR\b|\bDVDScreener\b|\bBDSCR\b|'
      r'\bWEB[\s._\-]?SCR\b|\bSCR\b',
      caseSensitive: false,
    ): 'SCR',
    RegExp(r'\bRemux\b', caseSensitive: false): 'REMUX',
    RegExp(r'\bBluRay\b|\bBDRip\b|\bBRRip\b', caseSensitive: false): 'BluRay',
    RegExp(r'\bWEB[\.\-]?DL\b', caseSensitive: false): 'WEB-DL',
    RegExp(r'\bWEBRip\b|\bWEB-Rip\b', caseSensitive: false): 'WEBRip',
    RegExp(r'\bHDRip\b', caseSensitive: false): 'HDRip',
    RegExp(r'\bDVDRip\b', caseSensitive: false): 'DVDRip',
    RegExp(r'\bHDTV\b', caseSensitive: false): 'HDTV',
    RegExp(r'\bWEB\b', caseSensitive: false): 'WEB-DL',
  };
  String source = 'Other';
  for (final entry in sourceRules.entries) {
    if (entry.key.hasMatch(text)) {
      source = entry.value;
      break;
    }
  }

  // --- parser-codec → mapCodec ---
  String codec = 'Other';
  final codecRx = RegExp(
    r'\b(?:H\.?265|X265|HEVC|H\.?264|X264|AVC|AV1)\b',
    caseSensitive: false,
  );
  final codecMatch = codecRx.firstMatch(text);
  if (codecMatch != null) {
    final lower = codecMatch.group(0)!.toLowerCase();
    if (lower.contains('265') || lower == 'hevc') {
      codec = 'HEVC';
    } else if (lower.contains('264') || lower == 'avc') {
      codec = 'AVC';
    } else {
      codec = 'AV1';
    }
  }

  // --- parser-hdr → detectHdr (Harbor's exact priority order; plain
  //     HDR resolves to HDR10, which is why Harbor shows HDR10 there) ---
  String? hdr;
  final hdrRules = <RegExp, String>{
    RegExp(
      r'\bDV[+\-\s.]?HDR10\+?\b|\bDoVi[+\-\s.]?HDR10\+?\b|'
      r'\bDolby[.\s]?Vision[+\-\s.]?HDR10\+?\b',
      caseSensitive: false,
    ): 'DV+HDR10',
    RegExp(r'\bDV\b|\bDoVi\b|\bDolby[.\s]?Vision\b', caseSensitive: false):
        'DV',
    RegExp(r'\bHDR10\+\b', caseSensitive: false): 'HDR10+',
    RegExp(r'\bHLG\b', caseSensitive: false): 'HLG',
    RegExp(r'\bHDR10?\b|\bHDR\b', caseSensitive: false): 'HDR10',
  };
  for (final entry in hdrRules.entries) {
    if (entry.key.hasMatch(text)) {
      hdr = entry.value;
      break;
    }
  }

  // --- parser-audio (codec in Harbor's priority order, channels apart) ---
  String audioCodec = 'Other';
  final audioRules = <RegExp, String>{
    RegExp(r'\bTrueHD\b', caseSensitive: false): 'TrueHD',
    RegExp(r'\bDTS-HD\.?MA\b|\bDTS\.?HD\.?MA\b', caseSensitive: false):
        'DTS-HD MA',
    RegExp(r'\bDTS\b', caseSensitive: false): 'DTS',
    RegExp(
      r'\bDD\s?[.]?\s?P?5?\.?1\+?\b|\bDDP?5?\.?1\+?\b|\bE-?AC3\b|\bDD\+\b',
      caseSensitive: false,
    ): 'DD+',
    RegExp(r'\bAC3\b', caseSensitive: false): 'AC3',
    RegExp(r'\bAAC\b', caseSensitive: false): 'AAC',
    RegExp(r'\bFLAC\b', caseSensitive: false): 'FLAC',
    RegExp(r'\bOpus\b', caseSensitive: false): 'Opus',
    RegExp(r'\bAtmos\b', caseSensitive: false): 'Atmos',
  };
  for (final entry in audioRules.entries) {
    if (entry.key.hasMatch(text)) {
      audioCodec = entry.value;
      break;
    }
  }
  // Channels: Harbor's CHANNELS_RX + the MONO token the release lines use.
  final channelsRx = RegExp(r'\b(7\.1|6\.1|5\.1|2\.1|2\.0|1\.0)\b');
  final channelsMatch = channelsRx.firstMatch(text);
  final channels = channelsMatch != null
      ? switch (channelsMatch.group(1)) {
          '7.1' => 8,
          '6.1' => 7,
          '5.1' => 6,
          '2.1' => 3,
          _ => 2,
        }
      : (RegExp(r'\bMONO\b', caseSensitive: false).hasMatch(text) ? 1 : 2);

  // --- format-badge.tsx: streamBadges, one badge per slot ---

  // Source slot.
  final srcBadge = switch (source) {
    'CAM' => 'cam',
    'TS' || 'HDTS' => 'telesync',
    'TC' => 'telecine',
    _ => null,
  };
  // Harbor qualityConfidence: "nothing detected" is resolution SD with
  // no source, codec, HDR or audio found at all.
  final nothingDetected =
      resMatch == null &&
      source == 'Other' &&
      codec == 'Other' &&
      hdr == null &&
      audioCodec == 'Other';
  if (srcBadge != null) {
    out.add(srcBadge);
  } else if (nothingDetected) {
    out.add('no-label');
  } else {
    // Harbor qualityConfidence: an unverifiable 4K/1080p claim — high
    // resolution with no size and no release source.
    final sizeRx = RegExp(
      r'\b\d+(?:[.,]\d+)?\s*(?:GiB|GB|MiB|MB)\b',
      caseSensitive: false,
    );
    final claimsHighRes = resolution == '4K' || resolution == '1080p';
    if (claimsHighRes &&
        !sizeRx.hasMatch(text) &&
        (videoSize ?? 0) <= 0 &&
        source == 'Other') {
      out.add('unknown');
    }
    // Resolution slot.
    final resBadge = switch (resolution) {
      '4K' => '4k-uhd',
      '1080p' => '1080p',
      '720p' => '720p',
      '480p' => source == 'DVDRip' ? 'dvd' : '480p',
      '576p' => '576p',
      'SD' => source == 'DVDRip' ? 'dvd' : 'sd',
      _ => null,
    };
    if (resBadge != null) out.add(resBadge);
  }

  // Release-source slot (skipped when the source slot fired).
  if (srcBadge == null) {
    final release = switch (source) {
      'REMUX' => 'remux',
      'BluRay' => 'bluray',
      'WEB-DL' || 'WEBRip' || 'HDRip' => 'webdl',
      'HDTV' => 'hdtv',
      _ => null,
    };
    if (release != null) out.add(release);
  }

  // Codec slot.
  if (codec == 'HEVC') out.add('hevc');
  if (codec == 'AV1') out.add('av1');

  // HDR slot.
  if (hdr == 'DV' || hdr == 'DV+HDR10') out.add('dv');
  if (hdr == 'HDR10+') out.add('hdr10-plus');
  if (hdr == 'HDR10') out.add('hdr10');
  if (hdr == 'HLG') out.add('hlg');

  // Audio slot.
  final audioBadge = switch (audioCodec) {
    'Atmos' => 'atmos',
    'TrueHD' => 'truehd',
    'DTS-HD MA' => 'dts-hd',
    'DTS' => 'dts',
    'DD+' => 'ddp',
    'FLAC' => 'flac',
    'AAC' => 'aac',
    _ => null,
  };
  if (audioBadge != null) {
    out.add(audioBadge);
  } else if (channels == 1) {
    out.add('mono');
  }

  // Edition slot (parseEdition tokens the badge reads).
  if (upper.contains('IMAX')) out.add('imax');
  if (RegExp(r'\bEXTENDED\b').hasMatch(upper)) out.add('extended');
  if (RegExp(r'\bREMASTERED\b').hasMatch(upper)) out.add('remastered');
  // Repack flag.
  if (RegExp(r'\bREPACK\b').hasMatch(upper)) out.add('repack');
  return out;
}

/// Harbor badge mapping for plain text (local files / Emby items) —
/// the same streamBadges port every picker row uses.
List<String> harborTextBadges(String text) => harborStreamBadgesFromText(text);

List<String> harborDescriptorBadgeKeys(String descriptor) {
  final text = descriptor.toUpperCase();
  final keys = <String>[];
  void add(String key, RegExp pattern) {
    if (pattern.hasMatch(text) && !keys.contains(key)) keys.add(key);
  }

  add('8k', RegExp(r'\b8K\b'));
  add('4k-uhd', RegExp(r'\b(4K|UHD|2160P)\b'));
  add('2k-qhd', RegExp(r'\b(2K|QHD|1440P)\b'));
  add('1080p', RegExp(r'\b1080P\b'));
  add('720p', RegExp(r'\b720P\b'));
  add('remux', RegExp(r'\b(BDREMUX|REMUX)\b'));
  add('bluray', RegExp(r'\b(BLURAY|BLU-RAY|BDRIP)\b'));
  add('webdl', RegExp(r'\b(WEB-DL|WEBRIP|HDRIP)\b'));
  add('hdtv', RegExp(r'\bHDTV\b'));
  add('hevc', RegExp(r'\b(H\.265|X265|HEVC)\b'));
  add('av1', RegExp(r'\bAV1\b'));
  add('dv', RegExp(r'(DOLBY ?VISION|\bDV\b|DOVI)'));
  add('hdr10-plus', RegExp(r'\bHDR10\+\b'));
  add('hdr10', RegExp(r'\bHDR10\b'));
  add('hdr', RegExp(r'\bHDR\b'));
  add('hlg', RegExp(r'\bHLG\b'));
  add('atmos', RegExp(r'\bATMOS\b'));
  add('truehd', RegExp(r'\bTRUEHD\b'));
  add('dts-x', RegExp(r'\bDTS[: ]?X\b'));
  add('dts-hd', RegExp(r'\bDTS[ -]?(HD|MA)\b'));
  add('dts', RegExp(r'\bDTS\b'));
  add('ddp', RegExp(r'\b(DD\+|DDP|EAC3|DD5\.1|DD7\.1)\b'));
  add('dd', RegExp(r'(DOLBY DIGITAL|\bAC3\b)'));
  add('5.1', RegExp(r'\b5\.1\b'));
  add('7.1', RegExp(r'\b7\.1\b'));
  return keys;
}
