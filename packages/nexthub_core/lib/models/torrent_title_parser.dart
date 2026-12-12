/// 1:1 Dart port of `parse-torrent-title` 3.0.1, the exact release-name parser
/// Harbor's stream pipeline runs before its trust filter
/// (package/src/parser.js + src/handlers.js).
///
/// Semantics preserved exactly:
///  - every handler matches against the FULL title, never a narrowed slice;
///  - each handler's match index narrows `endOfTitle` (index 0 is falsy in
///    the original `if (matchIndex && ...)` and therefore never narrows);
///  - the first value for a key wins, later differing values collect into
///    `<name>list`;
///  - `skipIfAlreadyFound` bails before matching when a value already exists;
///  - the title is the `cleanTitle` of the slice before the earliest match.
library;

/// The parse result: the original returns a plain object; keep the map plus
/// the cleaned title and expose typed getters for the fields trust reads.
class TorrentTitle {
  final Map<String, Object?> values = {};
  late String title;

  Object? operator [](String name) => values[name];

  String? get group => values['group'] as String?;
  int? get year => values['year'] as int?;
  int? get season => values['season'] as int?;
  int? get episode => values['episode'] as int?;
  String? get resolution => values['resolution'] as String?;
  String? get container => values['container'] as String?;
  bool proper() => values['proper'] == true;
  bool repack() => values['repack'] == true;
  bool hardcoded() => values['hardcoded'] == true;
  bool remux() => values['remux'] == true;
  bool extended() => values['extended'] == true;
  bool unrated() => values['unrated'] == true;
  bool theatrical() => values['theatrical'] == true;
  bool uncut() => values['uncut'] == true;
  bool remastered() => values['remastered'] == true;
  bool criterion() => values['criterion'] == true;
  bool openmatte() => values['openmatte'] == true;
}

class _RegExpHandler {
  _RegExpHandler(this.name, this.pattern, {this.value, String? type, this.skip = false}) {
    final lower = (type ?? 'string').toLowerCase();
    if (lower == 'lowercase') {
      transform = (input) => input.toLowerCase();
    } else if (lower.startsWith('bool')) {
      transform = (_) => true;
    } else if (lower.startsWith('int')) {
      transform = parseIntPrefix;
    } else if (lower.startsWith('float')) {
      transform = parseFloatPrefix;
    } else {
      transform = (input) => input;
    }
  }

  final String name;
  final RegExp pattern;
  final Object? value;
  final bool skip;
  late final Object? Function(String input) transform;

  /// Returns the match index (JS truthiness: 0 never narrows the title).
  int? apply(String title, Map<String, Object?> result) {
    if (result.containsKey(name) && result[name] != null && skip) return null;
    final match = pattern.firstMatch(title);
    if (match == null) return null;
    final rawMatch = match.group(0)!;
    // JS `match[1]` is undefined when the pattern has no capture group; Dart
    // throws for group(1), so guard on the declared group count.
    final cleanMatch = match.groupCount >= 1 ? match.group(1) : null;
    // JS `cleanMatch || rawMatch`: an empty-string group is falsy.
    final picked = (cleanMatch != null && cleanMatch.isNotEmpty) ? cleanMatch : rawMatch;
    final resolved = value ?? transform(picked);
    if (!skip && result.containsKey(name) && result[name] != resolved) {
      final existing = (result['$name' 'list'] as List<Object?>?) ?? const <Object?>[];
      final merged = <Object?>{...existing, result[name]!, resolved}.toList();
      result['${name}list'] = merged;
    }
    if (!result.containsKey(name)) result[name] = resolved;
    return match.start;
  }
}

/// parseInt semantics: leading whitespace, optional sign, digits up to the
/// first non-digit (NaN → null; the parser's int handlers only ever capture
/// digit runs, so behavior is identical).
final RegExp _intPrefixRx = RegExp(r'^\s*([+-]?\d+)');

int? parseIntPrefix(String input) {
  final match = _intPrefixRx.firstMatch(input);
  return match == null ? null : int.tryParse(match.group(1)!);
}

final RegExp _floatPrefixRx = RegExp(r'^\s*([+-]?(?:\d+(?:\.\d*)?|\.\d+))');

double? parseFloatPrefix(String input) {
  final match = _floatPrefixRx.firstMatch(input);
  return match == null ? null : double.tryParse(match.group(1)!);
}

String _cleanTitle(String rawTitle) {
  var cleaned = rawTitle.replaceFirst(RegExp(r'^\.+'), '');
  cleaned = cleaned.replaceFirst(RegExp(r'\.+$'), '');
  if (!cleaned.contains(' ') && cleaned.contains('.')) {
    cleaned = cleaned.replaceAll('.', ' ');
  }
  cleaned = cleaned.replaceAll('_', ' ');
  cleaned = cleaned.replaceFirst(RegExp(r'([(_]|- )$'), '').trim();
  return cleaned;
}

typedef _FnHandler = void Function(Map<String, Object?> result);

class TorrentTitleParser {
  final List<_RegExpHandler> _handlers = [];
  final List<_FnHandler Function()> _fnSlots = [];

  void addRegExp(String name, RegExp pattern, {Object? value, String? type, bool skip = false}) {
    _handlers.add(_RegExpHandler(name, pattern, value: value, type: type, skip: skip));
  }

  void addFunction(void Function(Map<String, Object?> result) fn) {
    _fnSlots.add(() => fn);
  }

  TorrentTitle parse(String title) {
    final result = <String, Object?>{};
    var endOfTitle = title.length;
    for (final handler in _handlers) {
      final matchIndex = handler.apply(title, result);
      if (matchIndex != null && matchIndex > 0 && matchIndex < endOfTitle) {
        endOfTitle = matchIndex;
      }
    }
    // The two cleanup handlers never narrow the title (JS returns undefined);
    // run them after the regex handlers, in order, for the result mutation.
    for (final slot in _fnSlots) {
      slot()(result);
    }
    final parsed = TorrentTitle()
      ..values.addAll(result)
      ..title = _cleanTitle(title.substring(0, endOfTitle));
    return parsed;
  }
}

TorrentTitleParser _buildDefaultParser() {
  final parser = TorrentTitleParser();

  // Year
  parser.addRegExp(
    'year',
    RegExp(r'[^a-zA-Z0-9](?!^)[([]?((?:19[0-9]|20[012])[0-9])[)\]]?'),
    type: 'integer',
  );

  // Resolution
  parser.addRegExp('resolution', RegExp(r'([0-9]{3,4}[pi])', caseSensitive: false),
      type: 'lowercase');
  parser.addRegExp('resolution', RegExp(r'\b(4k)', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('resolution', RegExp(r'FHD|\b1080\b', caseSensitive: false), value: '1080p');
  parser.addRegExp('resolution', RegExp(r'UHD', caseSensitive: false), value: '4k');

  // Extended
  parser.addRegExp('extended', RegExp(r'EXTENDED(?:[\s.]CUT)?', caseSensitive: false),
      type: 'boolean');

  // Theatrical
  parser.addRegExp('theatrical', RegExp(r'Theatrical(?:[. ]Cut)?'), type: 'boolean');

  // Uncut
  parser.addRegExp('uncut', RegExp(r'.+\bUNCUT\b', caseSensitive: false), type: 'boolean');

  // Open Matte
  parser.addRegExp('openmatte', RegExp(r'OPEN[. ]MATTE', caseSensitive: false), type: 'boolean');

  // Downscaled
  parser.addRegExp('downscaled', RegExp(r'\bDS4K\b', caseSensitive: false), value: '4k');

  // Hybrid
  parser.addRegExp('hybrid', RegExp(r'\bhybrid(\b|\d)', caseSensitive: false), type: 'boolean');

  // Convert
  parser.addRegExp('convert', RegExp(r'CONVERT'), type: 'boolean');

  // Hardcoded
  parser.addRegExp('hardcoded', RegExp(r'HC|HARDCODED'), type: 'boolean');

  // Remux
  parser.addRegExp('remux', RegExp(r'REMUX', caseSensitive: false), type: 'boolean');

  // Proper
  parser.addRegExp('proper', RegExp(r'\b(?:REAL.)?PROPER\b', caseSensitive: false),
      type: 'boolean');

  // Repack
  parser.addRegExp('repack', RegExp(r'REPACK|RERIP', caseSensitive: false), type: 'boolean');

  // Internal
  parser.addRegExp('internal', RegExp(r'\b[iI]NTERNAL\b'), type: 'boolean');

  // Retail
  parser.addRegExp('retail', RegExp(r'\bRetail\b', caseSensitive: false), type: 'boolean');

  // Remastered
  parser.addRegExp('remastered', RegExp(r'\bRemaster(?:ed)?\b', caseSensitive: false),
      type: 'boolean');

  // Unrated
  parser.addRegExp('unrated', RegExp(r'\bunrated|uncensored\b', caseSensitive: false),
      type: 'boolean');

  // Extras
  parser.addRegExp(
    'extras',
    RegExp(
      r'(?<=\b[12]\d{3}\b).*(\b|\.)\b(Extras?|Bonus|Extended[ ._-]Clip|Special Feature[s]?)\b',
      caseSensitive: false,
    ),
    type: 'boolean',
  );

  // Criterion
  parser.addRegExp('criterion', RegExp(r'\bCriterion\b'), type: 'boolean');

  // Region
  parser.addRegExp('region', RegExp(r'(?:\b|[Dd](?:vd|VD))(R[0-9])'));

  // Container
  parser.addRegExp('container', RegExp(r'\b(MKV|AVI|MP4)\b', caseSensitive: false),
      type: 'lowercase');

  // Source
  parser.addRegExp('source', RegExp(r'\b(?:HD-?)?CAM\b'), type: 'lowercase');
  parser.addRegExp(
      'source', RegExp(r'\b(?:HD-?)?T(?:ELE)?S(?:YNC)?\b', caseSensitive: false),
      value: 'telesync');
  parser.addRegExp('source', RegExp(r'\bHD-?Rip\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bBRRip\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp(
      'source', RegExp(r'\bBDRip|BluRayRip\b', caseSensitive: false), value: 'bdrip');
  parser.addRegExp('source', RegExp(r'\bDVDRip\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bDVD(?:R[0-9])?\b', caseSensitive: false), value: 'dvd');
  parser.addRegExp('source', RegExp(r'\bDVDscr\b'), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\b(?:HD-?)?TVRip\b', caseSensitive: false),
      type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bTC\b'), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bPPVRip\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bR5\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bVHSSCR\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp(
      'source', RegExp(r'((?:\bBlu-?Ray)|((?:\b|\d)BR))\b', caseSensitive: false),
      value: 'bluray');
  parser.addRegExp(
      'source', RegExp(r'\bWEB(?:-?DL)?\b(?!-?RIP)', caseSensitive: false), value: 'web-dl');
  parser.addRegExp('source', RegExp(r'\bWEB-?Rip\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp(
      'source', RegExp(r'\b(?:DL|WEB|BD|BR)MUX\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\b(DivX|XviD)\b'), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'HDTV', caseSensitive: false), type: 'lowercase');
  parser.addRegExp(
      'source', RegExp(r'\bIMAX[. -]Enhanced\b', caseSensitive: false), value: 'imax-enhanced');
  parser.addRegExp('source', RegExp(r'\bIMAX\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bHDDVD\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bNTSC\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('source', RegExp(r'\bPAL\b', caseSensitive: false), type: 'lowercase');

  // Service
  parser.addRegExp('service', RegExp(r'\bAMZN|Amazon\b', caseSensitive: false), value: 'AMZN');
  parser.addRegExp('service', RegExp(r'\bAUBC\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bATVP\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bBNGE\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bDLWP\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bDSCP\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bDSNP\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bFDNG\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bHULU\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bH?MAX\b'), value: 'HMAX');
  parser.addRegExp(
      'service', RegExp(r'\b(?<!DTS-HD[\s\-\.])MA\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\b(NFLX|NF|Netflix)\b', caseSensitive: false),
      value: 'NFLX');
  parser.addRegExp('service', RegExp(r'\biT(?:unes)\b'), value: 'iT');
  parser.addRegExp('service', RegExp(r'\bPCOK\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bROKU\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bSKST\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('service', RegExp(r'\bSTAN\b', caseSensitive: false), type: 'uppercase');

  // Codec
  parser.addRegExp('codec', RegExp(r'h[-. ]?265|hevc', caseSensitive: false), value: 'h265');
  parser.addRegExp('codec', RegExp(r'h[-. ]?264|avc', caseSensitive: false), value: 'h264');
  parser.addRegExp(
      'codec', RegExp(r'dvix|mpeg2|divx|xvid|x[-. ]?26[45]', caseSensitive: false),
      type: 'lowercase');
  parser.addFunction((result) {
    final codec = result['codec'];
    if (codec is String) {
      // JS `.replace(/[ .-]/, "")`: strips the first separator only.
      result['codec'] = codec.replaceFirst(RegExp(r'[ .-]'), '');
    }
  });

  // Color
  parser.addRegExp('color', RegExp(r'\bHDR(?:10)?\b', caseSensitive: false), value: 'HDR');
  parser.addRegExp('color', RegExp(r'\bSDR\b', caseSensitive: false), type: 'uppercase');
  parser.addRegExp('color', RegExp(r'\b(?:DV|DoVi|Dolby\sVision)\b', caseSensitive: false),
      value: 'DV');

  // Audio
  parser.addRegExp('audio', RegExp(r'\bATMOS\b|DA\d', caseSensitive: false), value: 'atmos');
  parser.addRegExp('audio', RegExp(r'MD|MP3|mp3|FLAC|TrueHD'), type: 'lowercase');
  parser.addRegExp('audio', RegExp(r'\bDD-EX(\b|\d)', caseSensitive: false), value: 'dd-ex');
  parser.addRegExp('audio', RegExp(r'\bDD(?:\+|P)|EAC-?3', caseSensitive: false), value: 'ddp');
  parser.addRegExp(
      'audio', RegExp(r'\b(DD(?!-EX)(?:\b|\d)|AC-?3)', caseSensitive: false), value: 'dd');
  parser.addRegExp('audio', RegExp(r'AAC(?:[. ]?2[. ]0)?'), value: 'aac');
  parser.addRegExp('audio', RegExp(r'DTS-ES', caseSensitive: false), type: 'lowercase');
  parser.addRegExp(
      'audio', RegExp(r'DTS-HD[\s-.]?(MA|Master Audio)', caseSensitive: false),
      value: 'dts-hd-ma');
  parser.addRegExp('audio', RegExp(r'DTS(?:[- ]?HD)', caseSensitive: false),
      value: 'dts-hd', skip: true);
  parser.addRegExp('audio', RegExp(r'DTS'), value: 'dts', skip: true);

  // Channels
  parser.addRegExp('channels', RegExp(r'\d+[.\s](?:1|0)\b', caseSensitive: false));
  parser.addRegExp('channels', RegExp(r'2(?:ch)'), value: 2.0);
  parser.addRegExp('channels', RegExp(r'6(?:ch)'), value: 5.1);
  parser.addRegExp('channels', RegExp(r'8(?:ch)'), value: 7.1);
  parser.addFunction((result) {
    final channels = result['channels'];
    if (channels is String) {
      final parsed = double.tryParse(channels.replaceFirst(' ', '.'));
      if (parsed != null) result['channels'] = parsed;
    }
  });

  // Bit depth
  parser.addRegExp('bitdepth', RegExp(r'\b(8|10|12|16|24)[-\s.]?bits?\b', caseSensitive: false),
      type: 'integer');

  // Sample Rate
  parser.addRegExp('samplerate', RegExp(r'\b((?:\d+)(?:\.\d+)?)[-\s.]?kHz?\b', caseSensitive: false),
      type: 'float');

  // Group
  parser.addRegExp(
      'group',
      RegExp(
        r'-[ ([]*(?:\w+[ \][)]+)?(\w+(?:\.\w+)?(?<!\.mkv|\.mp4))[)\]]?(?:\.(?:mkv|mp4))?$',
        caseSensitive: false,
      ));

  // Encoder
  parser.addRegExp(
      'encoder',
      RegExp(
        r'-[ ([]*(?:(\w+)[ \][)]+)\w+(?:\.\w+)?(?<!\.mkv|\.mp4)[)\]]?(?:\.(?:mkv|mp4))?$',
        caseSensitive: false,
      ));

  // Season
  parser.addRegExp('season', RegExp(r'([0-9]{1,2})xall', caseSensitive: false), type: 'integer');
  parser.addRegExp('season', RegExp(r'S([0-9]{1,2}) ?E[0-9]{1,2}', caseSensitive: false),
      type: 'integer');
  parser.addRegExp('season', RegExp(r'([0-9]{1,2})x[0-9]{1,2}'), type: 'integer');
  parser.addRegExp(
      'season', RegExp(r'(?:Saison|Season)[. _-]?([0-9]{1,2})', caseSensitive: false),
      type: 'integer');
  parser.addRegExp('season', RegExp(r'\bS([0-9]{1,2})(?![0-9])', caseSensitive: false),
      type: 'integer');

  // Episode
  parser.addRegExp('episode', RegExp(r'S[0-9]{1,2} ?E([0-9]{1,5})', caseSensitive: false),
      type: 'integer');
  parser.addRegExp('episode', RegExp(r'[0-9]{1,2}x([0-9]{1,5})'), type: 'integer');
  parser.addRegExp('episode', RegExp(r'[ée]p(?:isode)?[. _-]?([0-9]{1,5})', caseSensitive: false),
      type: 'integer');

  // Language
  parser.addRegExp('language', RegExp(r'\bMULTi(?:Lang|-audio|-VF2)?\b', caseSensitive: false),
      value: 'multi');
  parser.addRegExp('language', RegExp(r'Dual(?:[- ]Audio)?|[ .]DL[ .]', caseSensitive: false),
      value: 'dual');
  parser.addRegExp('language', RegExp(r'\bRUS\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bUKR\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bJPN\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bENG(?:LISH)?\b', caseSensitive: false), value: 'eng');
  parser.addRegExp('language', RegExp(r'\bNL\b'), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bNORDiC\b'), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bViETNAM\b'), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bFLEMISH\b'), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bGERMAN\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bDUBBED\b'), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bNORDIC\b', caseSensitive: false), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bRoSubbed\b', caseSensitive: false), value: 'romanian');
  parser.addRegExp('language', RegExp(r'\b(ITA(?:LIAN)?|iTA(?:LiAN)?)\b'), value: 'ita');
  parser.addRegExp('language', RegExp(r'\bFR(?:ENCH)?\b'), type: 'lowercase');
  parser.addRegExp('language', RegExp(r'\bTruefrench|VF(?:[FI])\b', caseSensitive: false),
      type: 'lowercase');
  parser.addRegExp(
      'language', RegExp(r'\bVOST(?:(?:F(?:R)?)|A)?|SUBFRENCH\b', caseSensitive: false),
      type: 'lowercase');

  return parser;
}

final TorrentTitleParser defaultTorrentTitleParser = _buildDefaultParser();

TorrentTitle parseTorrentTitle(String title) => defaultTorrentTitleParser.parse(title);
