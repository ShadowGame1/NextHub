part of 'player.dart';

// ---------------------------------------------------------------------------
// Harbor language badges, ported from components/flag.tsx +
// components/dub-sub-pill.tsx + lib/streams/parser/parser-language.ts:
// - languages parsed from the stream name/description (tokens, flag emoji,
//   ISO pairs), the "Multi" grouping kept exactly
// - FlagStack renders the bundled Harbor flag SVGs
// - DubSubPill is gated on anime like Harbor (DUB/SUB/DUAL)
// ---------------------------------------------------------------------------

const _harborLangTokens = <String, String>{
  'ENG': 'English', 'ENGLISH': 'English',
  'ITA': 'Italian', 'ITALIAN': 'Italian',
  'RUS': 'Russian', 'RUSSIAN': 'Russian',
  'HIN': 'Hindi', 'HINDI': 'Hindi',
  'ESP': 'Spanish', 'SPA': 'Spanish', 'SPANISH': 'Spanish',
  'LAT': 'Spanish (Latin America)',
  'LATINO': 'Spanish (Latin America)',
  'LATAM': 'Spanish (Latin America)',
  'CASTELLANO': 'Spanish',
  'KOR': 'Korean', 'KOREAN': 'Korean',
  'JPN': 'Japanese', 'JAPANESE': 'Japanese', 'JAP': 'Japanese',
  'CHN': 'Chinese', 'CHI': 'Chinese', 'CHINESE': 'Chinese',
  'ZHO': 'Chinese', 'MAN': 'Chinese', 'MANDARIN': 'Chinese',
  'CANTONESE': 'Chinese',
  'POR': 'Portuguese', 'PORTUGUESE': 'Portuguese',
  'PTBR': 'Portuguese', 'DUBLADO': 'Portuguese',
  'GER': 'German', 'GERMAN': 'German', 'DEU': 'German',
  'FRA': 'French', 'FRENCH': 'French', 'FRE': 'French',
  'VFF': 'French', 'VFQ': 'French', 'VOSTFR': 'French',
  'TUR': 'Turkish', 'TURKISH': 'Turkish',
  'ARA': 'Arabic', 'ARABIC': 'Arabic',
  'TAM': 'Tamil', 'TAMIL': 'Tamil',
  'TEL': 'Telugu', 'TELUGU': 'Telugu',
  'CES': 'Czech', 'CZECH': 'Czech', 'CZE': 'Czech',
  'DAN': 'Danish', 'DANISH': 'Danish',
  'FIN': 'Finnish', 'FINNISH': 'Finnish',
  'HEB': 'Hebrew', 'HEBREW': 'Hebrew',
  'HUN': 'Hungarian', 'HUNGARIAN': 'Hungarian',
  'NLD': 'Dutch', 'DUTCH': 'Dutch', 'DUT': 'Dutch',
  'NOR': 'Norwegian', 'NORWEGIAN': 'Norwegian',
  'POL': 'Polish', 'POLISH': 'Polish',
  'RON': 'Romanian', 'ROM': 'Romanian', 'ROMANIAN': 'Romanian',
  'SWE': 'Swedish', 'SWEDISH': 'Swedish',
  'THA': 'Thai', 'THAI': 'Thai',
  'UKR': 'Ukrainian', 'UKRAINIAN': 'Ukrainian',
  'VIE': 'Vietnamese', 'VIETNAMESE': 'Vietnamese',
};

final RegExp _harborLangRx = RegExp(
  r'\b(ENG(?:LISH)?|ITA(?:LIAN)?|RUS(?:SIAN)?|HIN(?:DI)?|ESP|SPA(?:NISH)?|'
  r'LAT(?:INO|AM)?|CASTELLANO|KOR(?:EAN)?|JPN|JAPANESE|JAP|CHN|CHI(?:NESE)?|'
  r'ZHO|MAN(?:DARIN)?|CANTONESE|POR(?:TUGUESE)?|PTBR|DUBLADO|GER(?:MAN)?|DEU|'
  r'FRA|FRENCH|FRE|VFF|VFQ|VOSTFR|TUR(?:KISH)?|ARA(?:BIC)?|TAM(?:IL)?|'
  r'TEL(?:UGU)?|CES|CZECH|CZE|DAN(?:ISH)?|FIN(?:NISH)?|HEB(?:REW)?|'
  r'HUN(?:GARIAN)?|NLD|DUTCH|DUT|NOR(?:WEGIAN)?|POL(?:ISH)?|RON|ROM|'
  r'ROMANIAN|SWE(?:DISH)?|THA|THAI|UKR(?:AINIAN)?|VIE(?:TNAMESE)?|MULTI|DUAL)\b',
  caseSensitive: false,
);

const _harborFlagToLanguage = <String, String>{
  'US': 'English', 'GB': 'English', 'CA': 'English', 'AU': 'English',
  'NZ': 'English', 'IE': 'English',
  'ES': 'Spanish', 'MX': 'Spanish', 'AR': 'Spanish', 'CO': 'Spanish',
  'PE': 'Spanish', 'CL': 'Spanish',
  'IT': 'Italian',
  'DE': 'German', 'AT': 'German', 'CH': 'German',
  'FR': 'French', 'BE': 'French', 'LU': 'French',
  'JP': 'Japanese',
  'KR': 'Korean', 'KP': 'Korean',
  'CN': 'Chinese', 'HK': 'Chinese', 'TW': 'Chinese', 'SG': 'Chinese',
  'PT': 'Portuguese', 'BR': 'Portuguese',
  'RU': 'Russian', 'BY': 'Russian',
  'IN': 'Hindi', 'PK': 'Hindi',
  'SA': 'Arabic', 'AE': 'Arabic', 'EG': 'Arabic', 'IQ': 'Arabic',
  'JO': 'Arabic', 'KW': 'Arabic', 'LB': 'Arabic', 'MA': 'Arabic',
  'QA': 'Arabic', 'SY': 'Arabic', 'TN': 'Arabic',
  'IL': 'Hebrew', 'TR': 'Turkish', 'NL': 'Dutch', 'NO': 'Norwegian',
  'PL': 'Polish', 'RO': 'Romanian', 'MD': 'Romanian', 'SE': 'Swedish',
  'DK': 'Danish', 'FI': 'Finnish', 'CZ': 'Czech', 'HU': 'Hungarian',
  'TH': 'Thai', 'UA': 'Ukrainian', 'VN': 'Vietnamese',
  'GR': 'Greek', 'ID': 'Indonesian', 'MY': 'Malay', 'PH': 'Tagalog',
  'IR': 'Persian',
};

const _harborIsoPairToLanguage = <String, String>{
  'EN': 'English', 'GB': 'English', 'US': 'English', 'CA': 'English',
  'AU': 'English', 'NZ': 'English',
  'ES': 'Spanish', 'MX': 'Spanish', 'IT': 'Italian', 'DE': 'German',
  'FR': 'French', 'PT': 'Portuguese', 'BR': 'Portuguese', 'RU': 'Russian',
  'JA': 'Japanese', 'JP': 'Japanese', 'KO': 'Korean', 'KR': 'Korean',
  'ZH': 'Chinese', 'CN': 'Chinese', 'TW': 'Chinese', 'HK': 'Chinese',
  'HI': 'Hindi',
  'AR': 'Arabic', 'SA': 'Arabic', 'AE': 'Arabic', 'EG': 'Arabic',
  'TR': 'Turkish', 'NL': 'Dutch', 'PL': 'Polish', 'RO': 'Romanian',
  'SV': 'Swedish', 'SE': 'Swedish', 'DA': 'Danish', 'FI': 'Finnish',
  'CS': 'Czech', 'CZ': 'Czech', 'HU': 'Hungarian', 'TH': 'Thai',
  'UK': 'Ukrainian', 'UA': 'Ukrainian', 'VI': 'Vietnamese',
  'IL': 'Hebrew', 'HE': 'Hebrew', 'GR': 'Greek', 'ID': 'Indonesian',
  'MY': 'Malay', 'PH': 'Tagalog', 'IR': 'Persian', 'FA': 'Persian',
};

final RegExp _harborFlagEmojiRx = RegExp(
  '[\u{1F1E6}-\u{1F1FF}][\u{1F1E6}-\u{1F1FF}]',
  unicode: true,
);

final RegExp _harborIsoPairRx = RegExp(
  r'(?:^|[\.\-_\s\[(])(EN|FR|ES|IT|DE|PT|RU|JA|JP|KO|KR|ZH|CN|HI|AR|TR|NL|PL|'
  r'RO|SV|SE|DA|FI|CS|CZ|HU|TH|UK|UA|VI|GB|US|MX|BR|CA|AU|NZ|TW|HK|IL|HE|SA|AE|'
  r'EG|GR|ID|MY|PH|IR|FA)(?:[\.\-_\s\])]|$)',
  caseSensitive: false,
);

/// Harbor parseLanguages: concrete languages first; "Multi" only when there
/// are multiple concrete languages or the text says MULTI/DUAL.
List<String> parseStreamLanguages(String text) {
  final out = <String>{};
  for (final match in _harborLangRx.allMatches(text)) {
    final upper = match.group(0)!.toUpperCase();
    final mapped = _harborLangTokens[upper];
    if (mapped != null) {
      out.add(mapped);
    } else if (upper == 'MULTI' || upper == 'DUAL') {
      out.add('Multi');
    }
  }
  for (final match in _harborFlagEmojiRx.allMatches(text)) {
    final runes = match.group(0)!.runes.toList();
    if (runes.length < 2) continue;
    final code = String.fromCharCode(runes[0] - 0x1F1E6 + 65) +
        String.fromCharCode(runes[1] - 0x1F1E6 + 65);
    final language = _harborFlagToLanguage[code];
    if (language != null) out.add(language);
  }
  for (final match in _harborIsoPairRx.allMatches(text)) {
    final language = _harborIsoPairToLanguage[match.group(1)!.toUpperCase()];
    if (language != null) out.add(language);
  }
  final concrete = out.where((entry) => entry != 'Multi').toList();
  if (concrete.length > 1) return ['Multi', ...concrete];
  if (concrete.length == 1) return concrete;
  return out.contains('Multi') ? ['Multi'] : const [];
}

/// Harbor streamDubSub: anime-only DUB/SUB/DUAL from audio languages.
String? streamDubSub(List<String>? languages, bool isAnime) {
  if (!isAnime || languages == null || languages.isEmpty) return null;
  final langs = languages.map((entry) => entry.toLowerCase()).toList();
  bool has(List<String> set) => langs.any(
    (entry) => set.any((token) => entry == token || entry.contains(token)),
  );
  final hasEn = has(['english', 'eng', 'en']);
  final hasJa = has(['japanese', 'jpn', 'jp', 'ja']);
  if (hasEn && hasJa) return 'dual';
  if (hasEn) return 'dub';
  if (hasJa) return 'sub';
  return null;
}

const _harborFlagAssets = <String, String>{
  'English': 'assets/flags/flag-eng.svg',
  'Italian': 'assets/flags/flag-ita.svg',
  'Russian': 'assets/flags/flag-rus.svg',
  'Hindi': 'assets/flags/flag-hin.svg',
  'Spanish': 'assets/flags/flag-spa.svg',
  'Spanish (Latin America)': 'assets/flags/flag-spa.svg',
  'Korean': 'assets/flags/flag-kor.svg',
  'Japanese': 'assets/flags/flag-jpn.svg',
  'Chinese': 'assets/flags/flag-zho.svg',
  'Chinese (Simplified)': 'assets/flags/flag-zho.svg',
  'Portuguese': 'assets/flags/flag-por.svg',
  'Portuguese (Brazil)': 'assets/flags/flag-bra.svg',
  'German': 'assets/flags/flag-deu.svg',
  'French': 'assets/flags/flag-fra.svg',
  'Turkish': 'assets/flags/flag-tur.svg',
  'Arabic': 'assets/flags/flag-ara.svg',
  'Czech': 'assets/flags/flag-ces.svg',
  'Danish': 'assets/flags/flag-dan.svg',
  'Finnish': 'assets/flags/flag-fin.svg',
  'Hebrew': 'assets/flags/flag-heb.svg',
  'Hungarian': 'assets/flags/flag-hun.svg',
  'Dutch': 'assets/flags/flag-nld.svg',
  'Norwegian': 'assets/flags/flag-nor.svg',
  'Polish': 'assets/flags/flag-pol.svg',
  'Romanian': 'assets/flags/flag-ron.svg',
  'Swedish': 'assets/flags/flag-swe.svg',
  'Thai': 'assets/flags/flag-tha.svg',
  'Ukrainian': 'assets/flags/flag-ukr.svg',
  'Vietnamese': 'assets/flags/flag-vie.svg',
};

/// media_kit subtitle tracks carry ISO 639 codes ('eng', 'spa'); Harbor
/// resolves them to display names before the flag lookup.
const _harborLangNameFromCode = <String, String>{
  'en': 'English', 'eng': 'English',
  'it': 'Italian', 'ita': 'Italian',
  'ru': 'Russian', 'rus': 'Russian',
  'hi': 'Hindi', 'hin': 'Hindi',
  'es': 'Spanish', 'spa': 'Spanish',
  'es-419': 'Spanish (Latin America)', 'spa-419': 'Spanish (Latin America)',
  'es-la': 'Spanish (Latin America)',
  'ko': 'Korean', 'kor': 'Korean',
  'ja': 'Japanese', 'jpn': 'Japanese',
  'zh': 'Chinese', 'zho': 'Chinese', 'chi': 'Chinese',
  'pt': 'Portuguese', 'por': 'Portuguese',
  'pt-br': 'Portuguese (Brazil)', 'pob': 'Portuguese (Brazil)',
  'de': 'German', 'deu': 'German', 'ger': 'German',
  'fr': 'French', 'fra': 'French', 'fre': 'French',
  'tr': 'Turkish', 'tur': 'Turkish',
  'ar': 'Arabic', 'ara': 'Arabic',
  'cs': 'Czech', 'ces': 'Czech',
  'da': 'Danish', 'dan': 'Danish',
  'fi': 'Finnish', 'fin': 'Finnish',
  'he': 'Hebrew', 'heb': 'Hebrew',
  'hu': 'Hungarian', 'hun': 'Hungarian',
  'nl': 'Dutch', 'nld': 'Dutch', 'dut': 'Dutch',
  'no': 'Norwegian', 'nor': 'Norwegian',
  'pl': 'Polish', 'pol': 'Polish',
  'ro': 'Romanian', 'ron': 'Romanian',
  'sv': 'Swedish', 'swe': 'Swedish',
  'th': 'Thai', 'tha': 'Thai',
  'uk': 'Ukrainian', 'ukr': 'Ukrainian',
  'vi': 'Vietnamese', 'vie': 'Vietnamese',
  'el': 'Greek', 'ell': 'Greek', 'gre': 'Greek',
  'id': 'Indonesian', 'ind': 'Indonesian',
  'ms': 'Malay', 'msa': 'Malay', 'may': 'Malay',
  'tl': 'Tagalog', 'fil': 'Tagalog',
  'fa': 'Persian', 'fas': 'Persian', 'per': 'Persian',
  'ta': 'Tamil', 'tam': 'Tamil',
  'te': 'Telugu', 'tel': 'Telugu',
  'ml': 'Malayalam', 'mal': 'Malayalam',
  'kn': 'Kannada', 'kan': 'Kannada',
  'bn': 'Bengali', 'ben': 'Bengali',
  'mr': 'Marathi', 'mar': 'Marathi',
  'gu': 'Gujarati', 'guj': 'Gujarati',
  'pa': 'Punjabi', 'pan': 'Punjabi',
  'ur': 'Urdu', 'urd': 'Urdu',
  'ne': 'Nepali', 'nep': 'Nepali',
  'si': 'Sinhala', 'sin': 'Sinhala',
  'my': 'Burmese', 'bur': 'Burmese', 'mya': 'Burmese',
  'km': 'Khmer', 'khm': 'Khmer',
  'lo': 'Lao', 'lao': 'Lao',
  'ps': 'Pashto', 'pus': 'Pashto',
  'az': 'Azerbaijani', 'aze': 'Azerbaijani',
  'ka': 'Georgian', 'kat': 'Georgian',
  'hy': 'Armenian', 'hye': 'Armenian', 'arm': 'Armenian',
  'kk': 'Kazakh', 'kaz': 'Kazakh',
  'uz': 'Uzbek', 'uzb': 'Uzbek',
  'bg': 'Bulgarian', 'bul': 'Bulgarian',
  'sr': 'Serbian', 'srp': 'Serbian',
  'hr': 'Croatian', 'hrv': 'Croatian',
  'bs': 'Bosnian', 'bos': 'Bosnian',
  'sk': 'Slovak', 'slk': 'Slovak', 'slo': 'Slovak',
  'sl': 'Slovenian', 'slv': 'Slovenian',
  'lt': 'Lithuanian', 'lit': 'Lithuanian',
  'lv': 'Latvian', 'lav': 'Latvian',
  'et': 'Estonian', 'est': 'Estonian',
  'is': 'Icelandic', 'isl': 'Icelandic', 'ice': 'Icelandic',
  'ga': 'Irish', 'gle': 'Irish',
  'ca': 'Catalan', 'cat': 'Catalan',
  'eu': 'Basque', 'eus': 'Basque', 'baq': 'Basque',
  'gl': 'Galician', 'glg': 'Galician',
  'cy': 'Welsh', 'cym': 'Welsh', 'wel': 'Welsh',
  'mt': 'Maltese', 'mlt': 'Maltese',
  'sq': 'Albanian', 'sqi': 'Albanian', 'alb': 'Albanian',
  'mk': 'Macedonian', 'mkd': 'Macedonian', 'mac': 'Macedonian',
  'be': 'Belarusian', 'bel': 'Belarusian',
  'sw': 'Swahili', 'swa': 'Swahili',
  'am': 'Amharic', 'amh': 'Amharic',
  'af': 'Afrikaans', 'afr': 'Afrikaans',
  'ha': 'Hausa', 'hau': 'Hausa',
  'yo': 'Yoruba', 'yor': 'Yoruba',
  'ig': 'Igbo', 'ibo': 'Igbo',
  'zu': 'Zulu', 'zul': 'Zulu',
};

const _harborLangCountry = <String, String>{
  'Greek': 'gr',
  'Indonesian': 'id',
  'Malay': 'my',
  'Tagalog': 'ph',
  'Persian': 'ir',
  'Tamil': 'in',
  'Telugu': 'in',
};

/// Harbor DubSubPill: SUB / DUB / DUAL pill.
class HarborDubSubPill extends StatelessWidget {
  const HarborDubSubPill(this.kind, {this.size = 'sm'});

  final String kind; // 'sub' | 'dub' | 'dual'
  final String size;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (kind) {
      'sub' => (
        Colors.white.withValues(alpha: .10),
        Colors.white.withValues(alpha: .70),
        Colors.white.withValues(alpha: .14),
      ),
      'dub' => (
        cyanColor.withValues(alpha: .15),
        cyanColor,
        cyanColor.withValues(alpha: .35),
      ),
      _ => (
        const Color(0x2634D399),
        const Color(0xFF6EE7B7),
        const Color(0x4D34D399),
      ),
    };
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: size == 'md' ? 6 : 4,
        vertical: size == 'md' ? 2 : 1,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(color: border),
      ),
      child: Text(
        switch (kind) { 'sub' => 'SUB', 'dub' => 'DUB', _ => 'DUAL' },
        style: TextStyle(
          color: fg,
          fontSize: size == 'md' ? 10 : 9,
          fontWeight: FontWeight.w800,
          letterSpacing: .8,
          height: 1,
        ),
      ),
    );
  }
}

/// Harbor FlagStack: bundled flag SVGs, Multi chip, fallback ISO chips.
class HarborFlagStack extends StatelessWidget {
  const HarborFlagStack({required this.languages, this.max = 4, this.height = 14});

  final List<String> languages;
  final int max;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (languages.isEmpty) return const SizedBox.shrink();
    final shown = languages.take(max).toList(growable: false);
    final extra = languages.length - shown.length;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final language in shown)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: _HarborFlagChip(language: language, height: height),
          ),
        if (extra > 0)
          Text(
            '+$extra',
            style: TextStyle(
              color: Colors.white.withValues(alpha: .55),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }
}

class _HarborFlagChip extends StatelessWidget {
  const _HarborFlagChip({required this.language, required this.height});

  final String language;
  final double height;

  @override
  Widget build(BuildContext context) {
    final language =
        _harborLangNameFromCode[this.language.toLowerCase()] ?? this.language;
    Widget child;
    if (language == 'Multi') {
      child = Container(
        height: height + 2,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: cyanColor.withValues(alpha: .15),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: cyanColor.withValues(alpha: .35)),
        ),
        child: Text(
          'M',
          style: TextStyle(
            color: cyanColor,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
            height: 1,
          ),
        ),
      );
    } else if (_harborFlagAssets.containsKey(language)) {
      child = ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: SizedBox(
          height: height,
          width: height * 1.5,
          child: SvgPicture.asset(
            _harborFlagAssets[language]!,
            fit: BoxFit.cover,
            placeholderBuilder: (_) => _fallbackChip(),
          ),
        ),
      );
    } else if (_harborLangCountry.containsKey(language)) {
      child = _IsoFlagImage(
        countryCode: _harborLangCountry[language]!,
        height: height,
      );
    } else {
      child = _fallbackChip();
    }
    return child;
  }

  Widget _fallbackChip() => Container(
    height: height + 2,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(3),
      border: Border.all(color: Colors.white.withValues(alpha: .14)),
    ),
    child: Text(
      language.length <= 2
          ? language.toUpperCase()
          : language.substring(0, 2).toUpperCase(),
      style: TextStyle(
        color: Colors.white.withValues(alpha: .70),
        fontSize: 9,
        fontWeight: FontWeight.w700,
        letterSpacing: 1,
        height: 1,
      ),
    ),
  );
}

/// Fallback for languages without a bundled flag: flagcdn iso image
/// (Harbor FiFlag), cached by Flutter's image cache.
class _IsoFlagImage extends StatelessWidget {
  const _IsoFlagImage({required this.countryCode, required this.height});

  final String countryCode;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: height * 1.5,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(2),
      border: Border.all(color: Colors.white.withValues(alpha: .08)),
    ),
    child: Image.network(frameBuilder: harborImageFade(),
  
      'https://flagcdn.com/w40/${countryCode.toLowerCase()}.png',
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => ColoredBox(
        color: Colors.white.withValues(alpha: .10),
        child: Center(
          child: Text(
            countryCode.toUpperCase(),
            style: TextStyle(
              color: Colors.white.withValues(alpha: .70),
              fontSize: 8,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ),
      ),
    ),
  );
}
