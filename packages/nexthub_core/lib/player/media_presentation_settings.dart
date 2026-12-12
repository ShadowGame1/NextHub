part of 'player.dart';

enum PosterCardStyle { poster, tv }

const int _mediaDisplayPreferencesVersion = 2;

class MediaDisplayPreferences {
  const MediaDisplayPreferences({
    this.cardStyle = PosterCardStyle.poster,
    this.size = 1,
    this.cornerRadius = 20,
    this.scoreCapsuleScale = 1.4,
    this.scoreAtBottom = true,
    this.imdbCards = true,
    this.imdbDetails = true,
    this.rottenCards = true,
    this.rottenDetails = true,
    this.audienceCards = false,
    this.audienceDetails = true,
    this.tmdbCards = false,
    this.tmdbDetails = true,
    this.metacriticCards = false,
    this.metacriticDetails = true,
    this.letterboxdCards = false,
    this.letterboxdDetails = true,
    this.traktCards = false,
    this.traktDetails = true,
    this.mdblistCards = false,
    this.mdblistDetails = true,
  });

  final PosterCardStyle cardStyle;
  final double size;
  final double cornerRadius;
  final double scoreCapsuleScale;
  final bool scoreAtBottom;
  final bool imdbCards;
  final bool imdbDetails;
  final bool rottenCards;
  final bool rottenDetails;
  final bool audienceCards;
  final bool audienceDetails;
  final bool tmdbCards;
  final bool tmdbDetails;
  final bool metacriticCards;
  final bool metacriticDetails;
  final bool letterboxdCards;
  final bool letterboxdDetails;
  final bool traktCards;
  final bool traktDetails;
  final bool mdblistCards;
  final bool mdblistDetails;

  /// Harbor wantBatchScores: any provider served by the MDBList batch call.
  bool get wantsMdblistBatch =>
      audienceCards ||
      audienceDetails ||
      metacriticCards ||
      metacriticDetails ||
      letterboxdCards ||
      letterboxdDetails ||
      traktCards ||
      traktDetails ||
      mdblistCards ||
      mdblistDetails;

  MediaDisplayPreferences copyWith({
    PosterCardStyle? cardStyle,
    double? size,
    double? cornerRadius,
    double? scoreCapsuleScale,
    bool? scoreAtBottom,
    bool? imdbCards,
    bool? imdbDetails,
    bool? rottenCards,
    bool? rottenDetails,
    bool? audienceCards,
    bool? audienceDetails,
    bool? tmdbCards,
    bool? tmdbDetails,
    bool? metacriticCards,
    bool? metacriticDetails,
    bool? letterboxdCards,
    bool? letterboxdDetails,
    bool? traktCards,
    bool? traktDetails,
    bool? mdblistCards,
    bool? mdblistDetails,
  }) => MediaDisplayPreferences(
    cardStyle: cardStyle ?? this.cardStyle,
    size: size ?? this.size,
    cornerRadius: cornerRadius ?? this.cornerRadius,
    scoreCapsuleScale: scoreCapsuleScale ?? this.scoreCapsuleScale,
    scoreAtBottom: scoreAtBottom ?? this.scoreAtBottom,
    imdbCards: imdbCards ?? this.imdbCards,
    imdbDetails: imdbDetails ?? this.imdbDetails,
    rottenCards: rottenCards ?? this.rottenCards,
    rottenDetails: rottenDetails ?? this.rottenDetails,
    audienceCards: audienceCards ?? this.audienceCards,
    audienceDetails: audienceDetails ?? this.audienceDetails,
    tmdbCards: tmdbCards ?? this.tmdbCards,
    tmdbDetails: tmdbDetails ?? this.tmdbDetails,
    metacriticCards: metacriticCards ?? this.metacriticCards,
    metacriticDetails: metacriticDetails ?? this.metacriticDetails,
    letterboxdCards: letterboxdCards ?? this.letterboxdCards,
    letterboxdDetails: letterboxdDetails ?? this.letterboxdDetails,
    traktCards: traktCards ?? this.traktCards,
    traktDetails: traktDetails ?? this.traktDetails,
    mdblistCards: mdblistCards ?? this.mdblistCards,
    mdblistDetails: mdblistDetails ?? this.mdblistDetails,
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': _mediaDisplayPreferencesVersion,
    'cardStyle': cardStyle.name,
    'size': size,
    'cornerRadius': cornerRadius,
    'scoreCapsuleScale': scoreCapsuleScale,
    'scoreAtBottom': scoreAtBottom,
    'imdbCards': imdbCards,
    'imdbDetails': imdbDetails,
    'rottenCards': rottenCards,
    'rottenDetails': rottenDetails,
    'audienceCards': audienceCards,
    'audienceDetails': audienceDetails,
    'tmdbCards': tmdbCards,
    'tmdbDetails': tmdbDetails,
    'metacriticCards': metacriticCards,
    'metacriticDetails': metacriticDetails,
    'letterboxdCards': letterboxdCards,
    'letterboxdDetails': letterboxdDetails,
    'traktCards': traktCards,
    'traktDetails': traktDetails,
    'mdblistCards': mdblistCards,
    'mdblistDetails': mdblistDetails,
  };

  factory MediaDisplayPreferences.fromJson(String? raw) {
    if (raw == null || raw.isEmpty) return const MediaDisplayPreferences();
    try {
      final map = json.decode(raw) as Map<String, dynamic>;
      final schemaVersion = (map['schemaVersion'] as num?)?.toInt() ?? 1;
      final oldSchema = schemaVersion < _mediaDisplayPreferencesVersion;
      final storedRadius = (map['cornerRadius'] as num?)?.toDouble();
      final storedCapsuleScale = (map['scoreCapsuleScale'] as num?)?.toDouble();
      return MediaDisplayPreferences(
        cardStyle: PosterCardStyle.values.firstWhere(
          (value) => value.name == map['cardStyle'],
          orElse: () => PosterCardStyle.poster,
        ),
        size: ((map['size'] as num?)?.toDouble() ?? 1)
            .clamp(.75, 1.3)
            .toDouble(),
        cornerRadius:
            ((storedRadius == null ||
                        (oldSchema && (storedRadius - 12).abs() < .001)
                    ? 20
                    : storedRadius))
                .clamp(0, 28)
                .toDouble(),
        scoreCapsuleScale:
            ((storedCapsuleScale == null ||
                        (oldSchema && (storedCapsuleScale - 1.12).abs() < .001)
                    ? 1.4
                    : storedCapsuleScale))
                .clamp(.85, 1.5)
                .toDouble(),
        scoreAtBottom: map['scoreAtBottom'] as bool? ?? true,
        imdbCards: map['imdbCards'] as bool? ?? true,
        imdbDetails: map['imdbDetails'] as bool? ?? true,
        rottenCards: map['rottenCards'] as bool? ?? true,
        rottenDetails: map['rottenDetails'] as bool? ?? true,
        audienceCards: map['audienceCards'] as bool? ?? false,
        tmdbCards: map['tmdbCards'] as bool? ?? false,
        tmdbDetails: map['tmdbDetails'] as bool? ?? true,
        metacriticCards: map['metacriticCards'] as bool? ?? false,
        metacriticDetails: map['metacriticDetails'] as bool? ?? true,
        letterboxdCards: map['letterboxdCards'] as bool? ?? false,
        letterboxdDetails: map['letterboxdDetails'] as bool? ?? true,
        traktCards: map['traktCards'] as bool? ?? false,
        traktDetails: map['traktDetails'] as bool? ?? true,
        mdblistCards: map['mdblistCards'] as bool? ?? false,
        mdblistDetails: map['mdblistDetails'] as bool? ?? true,
        audienceDetails: map['audienceDetails'] as bool? ?? true,
      );
    } catch (_) {
      return const MediaDisplayPreferences();
    }
  }
}

final ValueNotifier<MediaDisplayPreferences> mediaDisplayPreferencesNotifier =
    ValueNotifier(const MediaDisplayPreferences());
final ValueNotifier<List<String>> preferredSubtitleLanguagesNotifier =
    ValueNotifier<List<String>>(['Arabic', 'English']);

/// Remembered “subtitles off” default: applies to future playback until
/// the user picks a track or Auto again.
final ValueNotifier<bool> subtitleDefaultOffNotifier = ValueNotifier(false);
final ValueNotifier<String> mdblistApiKeyNotifier = ValueNotifier('');
final ValueNotifier<String> tvdbApiKeyNotifier = ValueNotifier('');
final ValueNotifier<String> fanartApiKeyNotifier = ValueNotifier('');
final ValueNotifier<String> rpdbApiKeyNotifier = ValueNotifier('');

/// A remembered subtitle choice for one title (movie, or a whole series).
class TitleSubtitleChoice {
  const TitleSubtitleChoice({
    this.off = false,
    this.language = '',
    this.addonId = '',
  });

  final bool off;
  final String language;
  final String addonId;

  Map<String, dynamic> toJson() => {
    't': DateTime.now().millisecondsSinceEpoch,
    if (off) 'off': true,
    if (language.isNotEmpty) 'lang': language,
    if (addonId.isNotEmpty) 'addon': addonId,
  };

  static TitleSubtitleChoice fromJson(Map<String, dynamic> json) =>
      TitleSubtitleChoice(
        off: json['off'] as bool? ?? false,
        language: json['lang'] as String? ?? '',
        addonId: json['addon'] as String? ?? '',
      );
}

final Map<String, TitleSubtitleChoice> _titleSubtitleChoices =
    <String, TitleSubtitleChoice>{};

TitleSubtitleChoice? titleSubtitleChoice(String key) =>
    _titleSubtitleChoices[key];

Future<void> rememberTitleSubtitleChoice(
  String key, {
  bool off = false,
  String language = '',
  String addonId = '',
}) async {
  if (key.isEmpty) return;
  _titleSubtitleChoices[key] = TitleSubtitleChoice(
    off: off,
    language: language,
    addonId: addonId,
  );
  final preferences = await SharedPreferences.getInstance();
  // Keep the newest 250 titles; the timestamp lives inside each entry.
  final pruned = _titleSubtitleChoices.entries.toList()
    ..sort((a, b) {
      final ta = (a.value.toJson()['t'] as int?) ?? 0;
      final tb = (b.value.toJson()['t'] as int?) ?? 0;
      return tb.compareTo(ta);
    });
  _titleSubtitleChoices
    ..clear()
    ..addEntries(pruned.take(250));
  await preferences.setString(
    'subtitle_choices_by_title',
    json.encode({
      for (final entry in _titleSubtitleChoices.entries)
        entry.key: entry.value.toJson(),
    }),
  );
}

/// Remember the user's subtitle pick globally: an off-default plus the
/// chosen language bumped to the front of the preference order.
Future<void> rememberSubtitleChoice({
  required bool off,
  required bool auto,
  String language = '',
}) async {
  final preferences = await SharedPreferences.getInstance();
  final nextOff = off && !auto;
  if (subtitleDefaultOffNotifier.value != nextOff) {
    subtitleDefaultOffNotifier.value = nextOff;
    await preferences.setBool('subtitle_default_off', nextOff);
  }
  if (auto || off || language.trim().isEmpty) return;
  final wanted = language.trim();
  final current = preferredSubtitleLanguagesNotifier.value;
  final match = current
      .where((entry) => entry.toLowerCase() == wanted.toLowerCase())
      .firstOrNull;
  if (match != null && current.first == match) return;
  await updatePreferredSubtitleLanguages([
    match ?? wanted,
    ...current.where((entry) => entry.toLowerCase() != wanted.toLowerCase()),
  ]);
}

final ValueNotifier<String> omdbApiKeyNotifier = ValueNotifier('');

String get effectiveOmdbApiKey => omdbApiKeyNotifier.value.trim();

Future<void> loadMediaPresentationPreferences(
  SharedPreferences preferences,
) async {
  final storedDisplayPreferences = preferences.getString(
    'media_display_preferences',
  );
  final displayPreferences = MediaDisplayPreferences.fromJson(
    storedDisplayPreferences,
  );
  mediaDisplayPreferencesNotifier.value = displayPreferences;
  final serializedDisplayPreferences = json.encode(displayPreferences.toJson());
  if (storedDisplayPreferences != serializedDisplayPreferences) {
    await preferences.setString(
      'media_display_preferences',
      serializedDisplayPreferences,
    );
  }
  mdblistApiKeyNotifier.value =
      preferences.getString('mdblist_api_key')?.trim() ?? '';
  omdbApiKeyNotifier.value =
      preferences.getString('omdb_api_key')?.trim() ?? '';
  tvdbApiKeyNotifier.value =
      preferences.getString('tvdb_api_key')?.trim() ?? '';
  fanartApiKeyNotifier.value =
      preferences.getString('fanart_api_key')?.trim() ?? '';
  rpdbApiKeyNotifier.value =
      preferences.getString('rpdb_api_key')?.trim() ?? '';
  final storedLanguages = preferences.getStringList('subtitle_language_order');
  preferredSubtitleLanguagesNotifier.value = _normalizeSubtitleLanguages(
    storedLanguages == null || storedLanguages.isEmpty
        ? const ['Arabic', 'English']
        : storedLanguages,
  );
  subtitleDefaultOffNotifier.value =
      preferences.getBool('subtitle_default_off') ?? false;
  _titleSubtitleChoices.clear();
  try {
    final storedChoices = preferences.getString('subtitle_choices_by_title');
    if (storedChoices != null && storedChoices.isNotEmpty) {
      final decoded = json.decode(storedChoices);
      if (decoded is Map) {
        decoded.forEach((key, value) {
          if (key is String && value is Map) {
            _titleSubtitleChoices[key] = TitleSubtitleChoice.fromJson(
              Map<String, dynamic>.from(value),
            );
          }
        });
      }
    }
  } catch (_) {}
  await StreamBadgeCatalog.load();
}

void setMediaDisplayPreferences(MediaDisplayPreferences next) {
  mediaDisplayPreferencesNotifier.value = next;
}

Future<void> saveMediaDisplayPreferences() async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setString(
    'media_display_preferences',
    json.encode(mediaDisplayPreferencesNotifier.value.toJson()),
  );
}

Future<void> updateMediaDisplayPreferences(MediaDisplayPreferences next) async {
  setMediaDisplayPreferences(next);
  await saveMediaDisplayPreferences();
}

Future<void> updateOmdbApiKey(String value) async {
  final normalized = value.trim();
  omdbApiKeyNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await preferences.remove('omdb_api_key');
  } else {
    await preferences.setString('omdb_api_key', normalized);
  }
  PosterRatingsService.clearCache();
}

Future<void> updateMdblistApiKey(String value) async {
  final normalized = value.trim();
  mdblistApiKeyNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await preferences.remove('mdblist_api_key');
  } else {
    await preferences.setString('mdblist_api_key', normalized);
  }
  PosterRatingsService.clearCache();
  mediaDisplayPreferencesNotifier.value = mediaDisplayPreferencesNotifier.value
      .copyWith();
}

Future<void> updateTvdbApiKey(String value) async {
  final normalized = value.trim();
  tvdbApiKeyNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await preferences.remove('tvdb_api_key');
  } else {
    await preferences.setString('tvdb_api_key', normalized);
  }
  MediaArtworkProviders.clearTvdbCache();
}

Future<void> updateFanartApiKey(String value) async {
  final normalized = value.trim();
  fanartApiKeyNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await preferences.remove('fanart_api_key');
  } else {
    await preferences.setString('fanart_api_key', normalized);
  }
  MediaArtworkProviders.clearFanartCache();
}

Future<void> updateRpdbApiKey(String value) async {
  final normalized = value.trim();
  rpdbApiKeyNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  if (normalized.isEmpty) {
    await preferences.remove('rpdb_api_key');
  } else {
    await preferences.setString('rpdb_api_key', normalized);
  }
}

Future<void> updatePreferredSubtitleLanguages(List<String> next) async {
  final normalized = _normalizeSubtitleLanguages(next);
  preferredSubtitleLanguagesNotifier.value = normalized;
  final preferences = await SharedPreferences.getInstance();
  await preferences.setStringList('subtitle_language_order', normalized);
}

List<String> _normalizeSubtitleLanguages(Iterable<String> values) {
  final seen = <String>{};
  return values
      .map((value) => value.trim())
      .where((value) => value.isNotEmpty && seen.add(value.toLowerCase()))
      .take(12)
      .toList(growable: false);
}

Future<void> _showRatingSourcesDialog(BuildContext context) async {
  final controller = TextEditingController(text: mdblistApiKeyNotifier.value);
  final omdbController = TextEditingController(text: omdbApiKeyNotifier.value);
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: const Color(0xFF22212D),
      title: const Text('Rating sources'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 12,
                  height: 1.45,
                ),
                children: [
                  const TextSpan(
                    text:
                        'IMDb uses Harbor’s IMDb-ID rating source first, then '
                        'IMDb data and OMDb fallbacks. Rotten Tomatoes critic '
                        'scores and Metascore come from OMDb matched by that '
                        'same IMDb ID — add your own free OMDb key (',
                  ),
                  extLinkSpan(
                    'omdbapi.com/apikey',
                    'https://www.omdbapi.com/apikey.aspx',
                    fontSize: 12,
                    color: cyanColor,
                  ),
                  const TextSpan(
                    text:
                        ') for reliable scores; the built-in key is rate '
                        'limited. Popcornmeter is the Rotten Tomatoes '
                        'audience score from MDBList; add your MDBList API '
                        'key at ',
                  ),
                  extLinkSpan(
                    'mdblist.com',
                    'https://mdblist.com/preferences/',
                    fontSize: 12,
                    color: cyanColor,
                  ),
                  const TextSpan(text: ' to show it.'),
                ],
              ),
            ),
            const SizedBox(height: 14),
            BpTypedField(
              controller: omdbController,
              decoration: const InputDecoration(
                labelText: 'OMDb API key',
                hintText: 'Optional — free at omdbapi.com/apikey',
                prefixIcon: HarborIcon(HarborIcons.key_rounded),
              ),
            ),
            const SizedBox(height: 12),
            BpTypedField(
              controller: controller,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'MDBList API key',
                hintText: 'Optional',
                prefixIcon: HarborIcon(HarborIcons.key_rounded),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Saved in this app on this device.',
              style: TextStyle(color: Colors.white38, fontSize: 10),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            await updateOmdbApiKey(omdbController.text);
            await updateMdblistApiKey(controller.text);
            if (dialogContext.mounted) Navigator.pop(dialogContext);
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
}

class MediaPresentationSettings extends StatelessWidget {
  const MediaPresentationSettings();

  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<MediaDisplayPreferences>(
    valueListenable: mediaDisplayPreferencesNotifier,
    builder: (context, preferences, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        settingsGroupLabel('POSTER CARDS'),
        const SizedBox(height: 8),
        settingsSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Row card style',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 3),
              const Text(
                'TV uses wide artwork for series. Poster keeps the classic portrait cards.',
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
              const SizedBox(height: 10),
              SegmentedButton<PosterCardStyle>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: PosterCardStyle.poster,
                    icon: HarborIcon(HarborIcons.rectangle_rounded),
                    label: Text('Poster'),
                  ),
                  ButtonSegment(
                    value: PosterCardStyle.tv,
                    icon: HarborIcon(HarborIcons.live_tv_rounded),
                    label: Text('TV'),
                  ),
                ],
                selected: {preferences.cardStyle},
                onSelectionChanged: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(cardStyle: value.first),
                ),
              ),
              const SizedBox(height: 10),
              _preferenceSlider(
                label: 'Size',
                value: preferences.size,
                min: .75,
                max: 1.3,
                divisions: 11,
                valueLabel: '${(preferences.size * 100).round()}%',
                onChanged: (value) => setMediaDisplayPreferences(
                  preferences.copyWith(size: value),
                ),
                onChangeEnd: (_) => saveMediaDisplayPreferences(),
              ),
              _preferenceSlider(
                label: 'Corner radius',
                value: preferences.cornerRadius,
                min: 0,
                max: 28,
                divisions: 14,
                valueLabel: '${preferences.cornerRadius.round()} px',
                onChanged: (value) => setMediaDisplayPreferences(
                  preferences.copyWith(cornerRadius: value),
                ),
                onChangeEnd: (_) => saveMediaDisplayPreferences(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        settingsGroupLabel('SCORES'),
        const SizedBox(height: 8),
        settingsSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose which ratings appear on cards and detail pages.',
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _showRatingSourcesDialog(context),
                  icon: const HarborIcon(HarborIcons.tune_rounded, size: 16),
                  label: const Text('Rating sources'),
                  style: TextButton.styleFrom(foregroundColor: cyanColor),
                ),
              ),
              const SizedBox(height: 5),
              const Row(
                children: [
                  Expanded(child: Text('RATING', style: _settingsLabelStyle)),
                  SizedBox(
                    width: 50,
                    child: Text(
                      'CARDS',
                      textAlign: TextAlign.center,
                      style: _settingsLabelStyle,
                    ),
                  ),
                  SizedBox(width: 8),
                  SizedBox(
                    width: 50,
                    child: Text(
                      'DETAILS',
                      textAlign: TextAlign.center,
                      style: _settingsLabelStyle,
                    ),
                  ),
                ],
              ),
              _ratingPreferenceRow(
                title: 'IMDb',
                asset: 'assets/harbor/ratings/imdb.png',
                cardValue: preferences.imdbCards,
                detailsValue: preferences.imdbDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(imdbCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(imdbDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'Rotten Tomatoes',
                leading: SvgPicture.asset(
                  'assets/harbor/ratings/tomato_fresh.svg',
                  width: 21,
                  height: 21,
                ),
                cardValue: preferences.rottenCards,
                detailsValue: preferences.rottenDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(rottenCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(rottenDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'Popcornmeter',
                leading: SvgPicture.asset(
                  'assets/harbor/ratings/popcorn.svg',
                  width: 19,
                  height: 19,
                  colorFilter: const ColorFilter.mode(
                    Colors.amber,
                    BlendMode.srcIn,
                  ),
                ),
                note: 'Rotten Tomatoes audience score via MDBList',
                cardValue: preferences.audienceCards,
                detailsValue: preferences.audienceDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(audienceCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(audienceDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'TMDB',
                leading: Text(
                  'TMDB',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.2,
                    color: Colors.white.withValues(alpha: .55),
                  ),
                ),
                cardValue: preferences.tmdbCards,
                detailsValue: preferences.tmdbDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(tmdbCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(tmdbDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'Metacritic',
                leading: Container(
                  width: 20,
                  height: 14,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981),
                    borderRadius: BorderRadius.circular(2.5),
                  ),
                  child: const Text(
                    '76',
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      color: Colors.white,
                      height: 1,
                    ),
                  ),
                ),
                note: 'Metascore via OMDb, batched through MDBList',
                cardValue: preferences.metacriticCards,
                detailsValue: preferences.metacriticDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(metacriticCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(metacriticDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'Letterboxd',
                asset: 'assets/harbor/ratings/letterboxd.png',
                cardValue: preferences.letterboxdCards,
                detailsValue: preferences.letterboxdDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(letterboxdCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(letterboxdDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'Trakt',
                asset: 'assets/harbor/ratings/trakt.svg',
                cardValue: preferences.traktCards,
                detailsValue: preferences.traktDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(traktCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(traktDetails: value),
                ),
              ),
              _ratingPreferenceRow(
                title: 'MDBList',
                asset: 'assets/harbor/ratings/mdblist.png',
                cardValue: preferences.mdblistCards,
                detailsValue: preferences.mdblistDetails,
                onCards: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(mdblistCards: value),
                ),
                onDetails: (value) => updateMediaDisplayPreferences(
                  preferences.copyWith(mdblistDetails: value),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Score position',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('Top')),
                      ButtonSegment(value: true, label: Text('Bottom')),
                    ],
                    selected: {preferences.scoreAtBottom},
                    onSelectionChanged: (value) =>
                        updateMediaDisplayPreferences(
                          preferences.copyWith(scoreAtBottom: value.first),
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _preferenceSlider(
                label: 'Rating capsule size',
                value: preferences.scoreCapsuleScale,
                min: .85,
                max: 1.5,
                divisions: 13,
                valueLabel: '${(preferences.scoreCapsuleScale * 100).round()}%',
                onChanged: (value) => setMediaDisplayPreferences(
                  preferences.copyWith(scoreCapsuleScale: value),
                ),
                onChangeEnd: (_) => saveMediaDisplayPreferences(),
              ),
              const SizedBox(height: 14),
              _ratingPreview(preferences),
            ],
          ),
        ),
      ],
    ),
  );
}

const _settingsLabelStyle = TextStyle(
  color: Colors.white38,
  fontSize: 9,
  fontWeight: FontWeight.w800,
  letterSpacing: .7,
);

Widget settingsGroupLabel(String text) => Text(
  text,
  style: const TextStyle(
    color: Colors.white54,
    letterSpacing: 1.5,
    fontSize: 11,
    fontWeight: FontWeight.w800,
  ),
);

Widget settingsSurface({required Widget child}) => Container(
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: Colors.white.withValues(alpha: .045),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: Colors.white.withValues(alpha: .08)),
  ),
  child: child,
);

Widget _preferenceSlider({
  required String label,
  required double value,
  required double min,
  required double max,
  required int divisions,
  required String valueLabel,
  required ValueChanged<double> onChanged,
  required ValueChanged<double> onChangeEnd,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        Text(valueLabel, style: TextStyle(color: cyanColor, fontSize: 11)),
      ],
    ),
    RemoteFocusSlider(
      builder: (focusNode) => Slider(
        focusNode: focusNode,
        min: min,
        max: max,
        divisions: divisions,
        value: value.clamp(min, max),
        activeColor: cyanColor,
        onChanged: onChanged,
        onChangeEnd: onChangeEnd,
      ),
    ),
  ],
);

Widget _ratingPreferenceRow({
  required String title,
  String? asset,
  Widget? leading,
  String? note,
  required bool cardValue,
  required bool detailsValue,
  required ValueChanged<bool> onCards,
  required ValueChanged<bool> onDetails,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 7),
  child: Row(
    children: [
      SizedBox(
        width: 27,
        height: 22,
        child:
            leading ??
            Image.asset(
              asset!,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const HarborIcon(
                HarborIcons.star_rounded,
                size: 18,
                color: Colors.amber,
              ),
            ),
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
            if (note != null)
              Text(
                note,
                style: const TextStyle(color: Colors.white38, fontSize: 9),
              ),
          ],
        ),
      ),
      SizedBox(
        width: 50,
        child: Switch.adaptive(
          value: cardValue,
          activeTrackColor: cyanColor,
          onChanged: onCards,
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 50,
        child: Switch.adaptive(
          value: detailsValue,
          activeTrackColor: cyanColor,
          onChanged: onDetails,
        ),
      ),
    ],
  ),
);

Widget _ratingPreview(MediaDisplayPreferences preferences) => Align(
  alignment: Alignment.centerRight,
  child: Container(
    width: 124,
    height: 174,
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: Colors.black45,
      borderRadius: BorderRadius.circular(15),
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              preferences.cornerRadius.clamp(0, 20).toDouble(),
            ),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFF557A84),
                    Color(0xFF22212D),
                    Color(0xFF09090D),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 2,
          bottom: preferences.scoreAtBottom ? 2 : null,
          top: preferences.scoreAtBottom ? null : 2,
          child: _RatingPreviewPill(preferences),
        ),
      ],
    ),
  ),
);

class _RatingPreviewPill extends StatelessWidget {
  const _RatingPreviewPill(this.preferences);
  final MediaDisplayPreferences preferences;

  @override
  Widget build(BuildContext context) => _RatingPill(
    imdb: preferences.imdbCards ? '7.4' : null,
    rotten: preferences.rottenCards ? '92%' : null,
    audience: preferences.audienceCards ? '91%' : null,
    scale: preferences.scoreCapsuleScale,
  );
}

/// Public wrapper: the settings shell hosts the subtitle-language block
/// as its own Harbor-style 'Subtitles' section.
class SubtitleLanguageSettings extends StatelessWidget {
  const SubtitleLanguageSettings();

  @override
  Widget build(BuildContext context) => const _SubtitleLanguageSettings();
}

class _SubtitleLanguageSettings extends StatelessWidget {
  const _SubtitleLanguageSettings();

  static const _availableLanguages = [
    'Arabic',
    'English',
    'French',
    'Spanish',
    'German',
    'Italian',
    'Portuguese',
    'Turkish',
    'Hindi',
    'Japanese',
    'Korean',
    'Chinese',
    'Russian',
    'Indonesian',
    'Malay',
    'Thai',
    'Urdu',
    'Persian',
    'Swahili',
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      settingsGroupLabel('SUBTITLE LANGUAGES'),
      const SizedBox(height: 8),
      settingsSurface(
        child: ValueListenableBuilder<List<String>>(
          valueListenable: preferredSubtitleLanguagesNotifier,
          builder: (context, languages, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Subtitles are searched and selected in this order.',
                style: TextStyle(color: Colors.white54, fontSize: 11),
              ),
              const SizedBox(height: 10),
              if (languages.isEmpty)
                const Text(
                  'Add your preferred languages.',
                  style: TextStyle(color: Colors.white38, fontSize: 11),
                )
              else
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: languages.length,
                  onReorder: (oldIndex, newIndex) {
                    final reordered = List<String>.of(languages);
                    if (newIndex > oldIndex) newIndex--;
                    final language = reordered.removeAt(oldIndex);
                    reordered.insert(newIndex, language);
                    updatePreferredSubtitleLanguages(reordered);
                  },
                  itemBuilder: (context, index) => Container(
                    key: ValueKey('subtitle-language-${languages[index]}'),
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .055),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .08),
                      ),
                    ),
                    child: Row(
                      children: [
                        Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 10,
                          ),
                        ),
                        const SizedBox(width: 9),
                        HarborIcon(
                          HarborIcons.closed_caption_rounded,
                          color: cyanColor,
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            languages[index],
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        ReorderableDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.all(5),
                            child: HarborIcon(
                              HarborIcons.drag_handle_rounded,
                              color: Colors.white54,
                              size: 18,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: () => updatePreferredSubtitleLanguages(
                            List<String>.of(languages)..removeAt(index),
                          ),
                          icon: const HarborIcon(
                            HarborIcons.close_rounded,
                            size: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 5),
              Builder(
                builder: (pillContext) => BouncyButton(
                  scaleFactor: .97,
                  onTap: () {
                    final remaining = _availableLanguages
                        .where((language) => !languages.contains(language))
                        .toList(growable: false);
                    if (remaining.isEmpty) return;
                    unawaited(
                      showHeldContextMenu<String>(
                        pillContext,
                        belowAnchor: true,
                        items: [
                          for (final language in remaining)
                            SpringMenuItem(
                              language,
                              language,
                              HarborIcons.translate_rounded,
                            ),
                        ],
                      ).then((language) {
                        if (language != null) {
                          updatePreferredSubtitleLanguages([
                            ...languages,
                            language,
                          ]);
                        }
                      }),
                    );
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HarborIcon(
                        HarborIcons.add_rounded,
                        color: cyanColor,
                        size: 17,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Add language',
                        style: TextStyle(
                          color: cyanColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class PosterRatingData {
  const PosterRatingData({
    this.imdb,
    this.rottenTomatoes,
    this.audience,
    this.imdbId,
    this.metacritic,
    this.letterboxd,
    this.trakt,
    this.mdblist,
  });
  final String? imdb;
  final String? rottenTomatoes;
  final String? audience;

  /// Resolved external id, kept for the details-page external links.
  final String? imdbId;

  /// Harbor CardBadge extras: raw numbers, formatted at the widget layer
  /// exactly like card-score-stack.tsx (letterboxd /2, trakt %, round …).
  final String? metacritic;
  final String? letterboxd;
  final String? trakt;
  final String? mdblist;
}

/// One MDBList batch row (Harbor MdblistScores).
class MdblistScores {
  const MdblistScores({
    this.audience,
    this.letterboxd,
    this.trakt,
    this.metacritic,
    this.score,
  });
  final String? audience;
  final String? letterboxd;
  final String? trakt;
  final String? metacritic;
  final String? score;

  bool get isEmpty =>
      audience == null &&
      letterboxd == null &&
      trakt == null &&
      metacritic == null &&
      score == null;
}

class PosterRatingsService {
  static final Map<String, PosterRatingData> _cache = {};
  static final Map<String, DateTime> _cacheTimes = {};
  static final Map<String, Future<PosterRatingData>> _inFlight = {};
  static final Map<String, Future<String?>> _harborImdbInFlight = {};
  static final Map<String, Future<String?>> _imdbApiInFlight = {};
  static final Map<String, String?> _harborImdbCache = {};
  static final Map<String, MdblistScores?> _audienceCache = {};
  static final Map<String, Completer<MdblistScores?>> _audiencePending = {};
  static final Map<String, ({String imdbId, bool isSeries})> _audienceQueue =
      {};
  static Timer? _audienceBatchTimer;
  static final List<Completer<void>> _requestQueue = [];
  static int _activeRequests = 0;

  static void clearCache() {
    _cache.clear();
    _cacheTimes.clear();
    _audienceCache.clear();
    _imdbIdCache.clear();
    _tmdbIdByTitleCache.clear();
  }

  // The external_ids hop is the slowest link in the chain; cache it per
  // item so repeat visits (and every poster surface) resolve instantly.
  static final Map<String, String?> _imdbIdCache = {};
  static final Map<String, int?> _tmdbIdByTitleCache = {};

  /// Harbor's prefetch pass (omdbPrefetch/mdblistCardPrefetch): warm the
  /// caches for a whole rail before its posters hit the screen.
  static void prefetch(Iterable<MediaItem> items) {
    var preferences = mediaDisplayPreferencesNotifier.value;
    final hasBatch =
        preferences.wantsMdblistBatch && mdblistApiKeyNotifier.value.isNotEmpty;
    for (final item in items) {
      if (item.title.trim().isEmpty) continue;
      if (item.id > 0) {
        unawaited(forItem(item, includeAudience: hasBatch));
      } else {
        unawaited(
          _tmdbIdByTitle(item).then((id) {
            if (id == null || id <= 0) return;
            unawaited(
              forItem(
                MediaItem(
                  id: id,
                  title: item.title,
                  meta: item.meta,
                  poster: item.poster,
                  backdrop: item.backdrop,
                  isSeries: item.isSeries,
                ),
                includeAudience: hasBatch,
              ),
            );
          }),
        );
      }
    }
  }

  static Future<int?> _tmdbIdByTitle(MediaItem item) {
    final key = '${item.isSeries ? 'tv' : 'movie'}|${item.title.toLowerCase()}';
    if (_tmdbIdByTitleCache.containsKey(key)) {
      return Future.value(_tmdbIdByTitleCache[key]);
    }
    return _inFlightTitle
        .putIfAbsent(key, () async {
          int? resolved;
          try {
            final response = await http
                .get(
                  Uri.https(
                    'api.themoviedb.org',
                    '/3/search/${item.isSeries ? 'tv' : 'movie'}',
                    {'api_key': tmdbApiKey, 'query': item.title},
                  ),
                )
                .timeout(const Duration(seconds: 7));
            if (response.statusCode == 200) {
              final data = json.decode(response.body) as Map<String, dynamic>;
              final results = data['results'] as List? ?? const [];
              for (final node in results.whereType<Map>()) {
                final name = (node['name'] ?? node['title'])?.toString() ?? '';
                if (name.toLowerCase() == item.title.toLowerCase()) {
                  resolved = (node['id'] as num?)?.toInt();
                  break;
                }
              }
              resolved ??= results.isNotEmpty
                  ? ((results.first as Map)['id'] as num?)?.toInt()
                  : null;
            }
          } catch (_) {}
          _tmdbIdByTitleCache[key] = resolved;
          return resolved;
        })
        .whenComplete(() => _inFlightTitle.remove(key));
  }

  static final Map<String, Future<int?>> _inFlightTitle = {};

  static Future<void> _acquireRequestSlot() async {
    if (_activeRequests < 8) {
      _activeRequests++;
      return;
    }
    final queued = Completer<void>();
    _requestQueue.add(queued);
    await queued.future;
  }

  static void _releaseRequestSlot() {
    if (_requestQueue.isNotEmpty) {
      _requestQueue.removeAt(0).complete();
    } else {
      _activeRequests--;
    }
  }

  static Future<PosterRatingData> forItem(
    MediaItem item, {
    bool includeAudience = true,
  }) {
    final title = item.title.trim();
    if (title.isEmpty) return Future.value(const PosterRatingData());
    final kind = item.isSeries ? 'series' : 'movie';
    final key = '$kind|${item.id}|${title.toLowerCase()}';
    final cacheKey = '$key|${includeAudience ? 'with-audience' : 'base'}';
    final cached = _cache[cacheKey];
    final cachedAt = _cacheTimes[cacheKey];
    if (cached != null && cachedAt != null) {
      final hasRating =
          cached.imdb != null ||
          cached.rottenTomatoes != null ||
          cached.audience != null;
      final ttl = hasRating
          ? const Duration(hours: 12)
          : const Duration(minutes: 3);
      if (DateTime.now().difference(cachedAt) < ttl) {
        return Future.value(cached);
      }
      _cache.remove(cacheKey);
      _cacheTimes.remove(cacheKey);
    }
    final pending = _inFlight[cacheKey];
    if (pending != null) return pending;
    final future = _fetch(item, includeAudience: includeAudience)
        .then((value) {
          if (_cache.length >= 400) {
            final oldestKey = _cache.keys.first;
            _cache.remove(oldestKey);
            _cacheTimes.remove(oldestKey);
          }
          _cache[cacheKey] = value;
          _cacheTimes[cacheKey] = DateTime.now();
          return value;
        })
        .whenComplete(() => _inFlight.remove(cacheKey));
    _inFlight[cacheKey] = future;
    return future;
  }

  static Future<PosterRatingData> _fetch(
    MediaItem item, {
    required bool includeAudience,
  }) async {
    String? imdbId;
    String? imdb;
    String? rotten;
    String? metacritic;
    String? resolvedImdbId;

    await _acquireRequestSlot();
    try {
      final kind = item.isSeries ? 'tv' : 'movie';
      try {
        // Items without a TMDB id (add-on metas, some local entries) resolve
        // by title search first — Harbor hydrates those the same way.
        var tmdbId = item.id > 0 ? item.id : await _tmdbIdByTitle(item) ?? 0;
        if (tmdbId > 0) {
          final idKey = '$kind|$tmdbId';
          if (_imdbIdCache.containsKey(idKey)) {
            imdbId = _imdbIdCache[idKey];
          } else {
            final idsResponse = await http
                .get(
                  Uri.https(
                    'api.themoviedb.org',
                    '/3/$kind/$tmdbId/external_ids',
                    {'api_key': tmdbApiKey},
                  ),
                )
                .timeout(const Duration(seconds: 7));
            if (idsResponse.statusCode == 200) {
              final ids = json.decode(idsResponse.body);
              if (ids is Map<String, dynamic>) {
                final value = ids['imdb_id']?.toString().trim();
                if (value != null && value.startsWith('tt')) imdbId = value;
              }
            }
            _imdbIdCache[idKey] = imdbId;
          }
        }
      } catch (_) {
        // Without the external ID, avoid title-only matches that can show a
        // score for a different edition or a similarly named title.
      }

      if (imdbId != null) {
        final harborFuture = _harborImdbRating(imdbId);
        // OMDb is only good for the tomato + metascore; when every toggle
        // that can show them is off, don't burn quota on it.
        final preferences = mediaDisplayPreferencesNotifier.value;
        final wantOmdb =
            preferences.rottenCards ||
            preferences.rottenDetails ||
            preferences.metacriticCards ||
            preferences.metacriticDetails;
        final omdbFuture = wantOmdb
            ? _omdbRatings(imdbId)
            : Future.value(const PosterRatingData());
        final harborRating = await harborFuture;
        final imdbApiFuture = harborRating == null
            ? _imdbApiRating(imdbId)
            : null;
        final omdbRatings = await omdbFuture;

        // Harbor displays its own IMDb-ID rating endpoint first, with OMDb
        // as a fallback. Its public IMDb data source is the next fallback, so
        // the same title keeps the same IMDb figure in both apps.
        final imdbApiRating = imdbApiFuture == null
            ? null
            : await imdbApiFuture;
        imdb = harborRating ?? imdbApiRating ?? omdbRatings.imdb;
        rotten = omdbRatings.rottenTomatoes;
        metacritic = omdbRatings.metacritic;
        resolvedImdbId = imdbId;
      }
    } catch (_) {
      // Keep any score already resolved; a failed ratings provider is optional.
    } finally {
      _releaseRequestSlot();
    }

    // MDBList batch (Harbor useMdblistCardScores): audience, letterboxd,
    // trakt, metacritic and the aggregate score in one call.
    MdblistScores? batch;
    if (includeAudience &&
        imdbId != null &&
        mdblistApiKeyNotifier.value.trim().isNotEmpty) {
      batch = await _audienceRating(imdbId, item.isSeries);
    }
    return PosterRatingData(
      imdb: imdb,
      rottenTomatoes: rotten,
      audience: batch?.audience,
      imdbId: resolvedImdbId,
      metacritic: batch?.metacritic ?? metacritic,
      letterboxd: batch?.letterboxd,
      trakt: batch?.trakt,
      mdblist: batch?.score,
    );
  }

  static Future<String?> _harborImdbRating(String imdbId) {
    if (!imdbId.startsWith('tt')) return Future.value(null);
    if (_harborImdbCache.containsKey(imdbId)) {
      return Future.value(_harborImdbCache[imdbId]);
    }
    return _harborImdbInFlight
        .putIfAbsent(imdbId, () async {
          try {
            final response = await http
                .get(
                  Uri.https('harborcommunity.site', '/api/imdb/title/$imdbId'),
                )
                .timeout(const Duration(seconds: 4));
            if (response.statusCode != 200) return null;
            final body = json.decode(response.body);
            final raw = body is Map ? body['rating'] : null;
            final value = raw is num ? raw.toDouble() : double.tryParse('$raw');
            if (value == null || value <= 0 || value > 10) return null;
            final rating = value.toStringAsFixed(1);
            _harborImdbCache[imdbId] = rating;
            return rating;
          } catch (_) {
            return null;
          }
        })
        .whenComplete(() => _harborImdbInFlight.remove(imdbId));
  }

  static Future<String?> _imdbApiRating(String imdbId) async {
    if (!imdbId.startsWith('tt')) return null;
    return _imdbApiInFlight
        .putIfAbsent(imdbId, () async {
          try {
            final response = await http
                .get(Uri.https('api.imdbapi.dev', '/titles/$imdbId'))
                .timeout(const Duration(seconds: 5));
            if (response.statusCode != 200) return null;
            final body = json.decode(response.body);
            final rating = body is Map && body['rating'] is Map
                ? (body['rating'] as Map)['aggregateRating']
                : null;
            final value = rating is num
                ? rating.toDouble()
                : double.tryParse('$rating');
            if (value == null || value <= 0 || value > 10) return null;
            return value.toStringAsFixed(1);
          } catch (_) {
            return null;
          }
        })
        .whenComplete(() => _imdbApiInFlight.remove(imdbId));
  }

  static String get _effectiveOmdbKey {
    return effectiveOmdbApiKey;
  }

  static Future<PosterRatingData> _omdbRatings(String imdbId) async {
    final apiKey = _effectiveOmdbKey;
    if (apiKey.isEmpty) return const PosterRatingData();
    try {
      final response = await http
          .get(
            Uri.https('www.omdbapi.com', '/', {'apikey': apiKey, 'i': imdbId}),
          )
          .timeout(const Duration(seconds: 7));
      if (response.statusCode != 200) return const PosterRatingData();
      final data = json.decode(response.body);
      if (data is! Map<String, dynamic> || data['Response'] == 'False') {
        return const PosterRatingData();
      }
      final rawImdb = data['imdbRating']?.toString();
      final imdbValue = double.tryParse(rawImdb ?? '');
      final imdb = imdbValue != null && imdbValue > 0 && imdbValue <= 10
          ? imdbValue.toStringAsFixed(1)
          : null;
      String? rotten;
      for (final raw in (data['Ratings'] as List? ?? const [])) {
        if (raw is Map && raw['Source'] == 'Rotten Tomatoes') {
          final score = _validatedPercent(raw['Value']?.toString());
          if (score != null) rotten = '$score%';
          break;
        }
      }
      final metascore = _validatedPercent(data['Metascore']?.toString());
      final metacritic = metascore?.toString();
      return PosterRatingData(
        imdb: imdb,
        rottenTomatoes: rotten,
        metacritic: metacritic,
        imdbId: data['imdbId']?.toString(),
      );
    } catch (_) {
      return const PosterRatingData();
    }
  }

  static int? _validatedPercent(String? raw) {
    if (raw == null) return null;
    final value = double.tryParse(raw.replaceAll('%', '').trim());
    return value != null && value >= 0 && value <= 100 ? value.round() : null;
  }

  static Future<MdblistScores?> _audienceRating(String imdbId, bool isSeries) {
    final key = '${isSeries ? 'show' : 'movie'}|$imdbId';
    if (_audienceCache.containsKey(key)) {
      return Future.value(_audienceCache[key]);
    }
    final completer = _audiencePending.putIfAbsent(
      key,
      () => Completer<MdblistScores?>(),
    );
    _audienceQueue[key] = (imdbId: imdbId, isSeries: isSeries);
    _audienceBatchTimer ??= Timer(
      const Duration(milliseconds: 90),
      _flushAudienceQueue,
    );
    return completer.future;
  }

  static Future<void> _flushAudienceQueue() async {
    _audienceBatchTimer = null;
    final batch = Map<String, ({String imdbId, bool isSeries})>.of(
      _audienceQueue,
    );
    _audienceQueue.clear();
    final apiKey = mdblistApiKeyNotifier.value.trim();

    for (final isSeries in [false, true]) {
      final entries = batch.entries
          .where((entry) => entry.value.isSeries == isSeries)
          .toList(growable: false);
      for (var start = 0; start < entries.length; start += 40) {
        final group = entries.skip(start).take(40).toList(growable: false);
        final scores = <String, MdblistScores?>{};
        var cacheable = false;
        if (apiKey.isNotEmpty) {
          try {
            final response = await http
                .post(
                  Uri.https(
                    'api.mdblist.com',
                    '/imdb/${isSeries ? 'show' : 'movie'}/',
                    {'apikey': apiKey},
                  ),
                  headers: const {'content-type': 'application/json'},
                  body: json.encode({
                    'ids': group.map((entry) => entry.value.imdbId).toList(),
                  }),
                )
                .timeout(const Duration(seconds: 8));
            if (response.statusCode == 200) {
              cacheable = true;
              final decoded = json.decode(response.body);
              final rows = decoded is List
                  ? decoded
                  : decoded is Map
                  ? (decoded['results'] as List? ?? const [])
                  : const [];
              for (final row in rows.whereType<Map>()) {
                final ids = row['ids'] is Map ? row['ids'] as Map : const {};
                final rawReturnedId =
                    row['imdbid'] ??
                    row['imdb_id'] ??
                    ids['imdb'] ??
                    (row['id']?.toString().startsWith('tt') == true
                        ? row['id']
                        : null);
                final returnedId = rawReturnedId?.toString();
                if (returnedId == null) continue;
                final ratings = row['ratings'] as List? ?? const [];
                var parsed = const MdblistScores();
                for (final rating in ratings.whereType<Map>()) {
                  final source = rating['source']
                      ?.toString()
                      .toLowerCase()
                      .replaceAll(RegExp(r'[^a-z]'), '');
                  final raw = rating['value']?.toString();
                  switch (source) {
                    case 'tomatoesaudience':
                    case 'popcorn':
                      parsed = MdblistScores(
                        audience: _validatedPercent(raw)?.toString(),
                        letterboxd: parsed.letterboxd,
                        trakt: parsed.trakt,
                        metacritic: parsed.metacritic,
                        score: parsed.score,
                      );
                    case 'letterboxd':
                      final value = double.tryParse(raw ?? '');
                      if (value != null && value > 0 && value <= 10) {
                        parsed = MdblistScores(
                          audience: parsed.audience,
                          letterboxd: value.toStringAsFixed(1),
                          trakt: parsed.trakt,
                          metacritic: parsed.metacritic,
                          score: parsed.score,
                        );
                      }
                    case 'trakt':
                      parsed = MdblistScores(
                        audience: parsed.audience,
                        letterboxd: parsed.letterboxd,
                        trakt: _validatedPercent(raw)?.toString(),
                        metacritic: parsed.metacritic,
                        score: parsed.score,
                      );
                    case 'metacritic':
                      final value = double.tryParse(raw ?? '');
                      if (value != null && value > 0 && value <= 100) {
                        parsed = MdblistScores(
                          audience: parsed.audience,
                          letterboxd: parsed.letterboxd,
                          trakt: parsed.trakt,
                          metacritic: value.round().toString(),
                          score: parsed.score,
                        );
                      }
                  }
                }
                // Harbor agg: positive(score_average, scoreaverage, score).
                final aggregate = double.tryParse(
                  '${row['score_average'] ?? row['scoreaverage'] ?? row['score'] ?? ''}',
                );
                if (aggregate != null && aggregate > 0 && aggregate <= 100) {
                  parsed = MdblistScores(
                    audience: parsed.audience,
                    letterboxd: parsed.letterboxd,
                    trakt: parsed.trakt,
                    metacritic: parsed.metacritic,
                    score: aggregate.round().toString(),
                  );
                }
                scores[returnedId] = parsed;
              }
            }
          } catch (_) {
            // MDBList is optional; never substitute the TMDB popularity score.
          }
        }
        for (final entry in group) {
          final value = scores[entry.value.imdbId];
          if (cacheable) _audienceCache[entry.key] = value;
          _audiencePending.remove(entry.key)?.complete(value);
        }
      }
    }
  }
}

class SeriesLogoService {
  static final Map<int, String?> _cache = {};
  static final Map<int, Future<String?>> _inFlight = {};

  static Future<String?> forItem(MediaItem item) {
    if (item.id <= 0) return Future.value(null);
    if (_cache.containsKey(item.id)) return Future.value(_cache[item.id]);
    return _inFlight.putIfAbsent(item.id, () async {
      String? logoUrl;
      await PosterRatingsService._acquireRequestSlot();
      try {
        final response = await http
            .get(
              Uri.https('api.themoviedb.org', '/3/tv/${item.id}/images', {
                'api_key': tmdbApiKey,
                'include_image_language': 'en,null',
              }),
            )
            .timeout(const Duration(seconds: 7));
        if (response.statusCode != 200) return null;
        final data = json.decode(response.body);
        if (data is! Map<String, dynamic>) return null;
        final logos = (data['logos'] as List? ?? [])
            .whereType<Map>()
            .map(Map<String, dynamic>.from)
            .where((logo) => logo['file_path'] is String)
            .toList();
        logos.sort((a, b) {
          final lang = (a['iso_639_1'] == 'en' ? 0 : 1).compareTo(
            b['iso_639_1'] == 'en' ? 0 : 1,
          );
          if (lang != 0) return lang;
          return ((b['width'] as num?)?.toInt() ?? 0).compareTo(
            (a['width'] as num?)?.toInt() ?? 0,
          );
        });
        final path = logos.firstOrNull?['file_path'] as String?;
        logoUrl = path == null
            ? null
            : 'https://image.tmdb.org/t/p/original$path';
        return logoUrl;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(item.id);
        _cache[item.id] = logoUrl;
        PosterRatingsService._releaseRequestSlot();
      }
    });
  }
}

class SeriesLogoArtwork extends StatelessWidget {
  const SeriesLogoArtwork({super.key, required this.item, this.maxHeight = 25});

  final MediaItem item;
  final double maxHeight;

  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
    future: SeriesLogoService.forItem(item),
    builder: (context, snapshot) {
      final logo = snapshot.data;
      if (logo != null && logo.isNotEmpty) {
        return CachedNetworkImage(
          imageUrl: logo,
          fit: BoxFit.contain,
          height: maxHeight,
          memCacheWidth: 500,
          memCacheHeight: 180,
          placeholder: (_, _) => _fallbackTitle(),
          errorWidget: (_, _, _) => _fallbackTitle(),
        );
      }
      return _fallbackTitle();
    },
  );

  Widget _fallbackTitle() => Text(
    item.title,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 12,
      fontWeight: FontWeight.w900,
      height: 1.0,
      shadows: [Shadow(color: Colors.black, blurRadius: 6)],
    ),
  );
}

class PosterRatingBadge extends StatelessWidget {
  const PosterRatingBadge({super.key, required this.item});
  final MediaItem item;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<MediaDisplayPreferences>(
        valueListenable: mediaDisplayPreferencesNotifier,
        builder: (context, preferences, _) {
          final hasBatch =
              preferences.wantsMdblistBatch &&
              mdblistApiKeyNotifier.value.isNotEmpty;
          final needsRatings =
              preferences.imdbCards ||
              preferences.rottenCards ||
              preferences.tmdbCards ||
              hasBatch;
          if (!needsRatings) {
            return const SizedBox.shrink();
          }
          final future = PosterRatingsService.forItem(
            item,
            includeAudience: hasBatch,
          );
          return FutureBuilder<PosterRatingData>(
            future: future,
            builder: (context, snapshot) {
              final data = snapshot.data ?? const PosterRatingData();
              final imdb = preferences.imdbCards ? data.imdb : null;
              final rotten = preferences.rottenCards
                  ? data.rottenTomatoes
                  : null;
              final tmdb = preferences.tmdbCards && item.voteAverage > 0
                  ? item.voteAverage.toStringAsFixed(1)
                  : null;
              final audience = hasBatch ? data.audience : null;
              final metacritic = hasBatch ? data.metacritic : null;
              final letterboxd = hasBatch ? data.letterboxd : null;
              final trakt = hasBatch ? data.trakt : null;
              final mdblist = hasBatch ? data.mdblist : null;
              if (imdb == null &&
                  rotten == null &&
                  tmdb == null &&
                  audience == null &&
                  metacritic == null &&
                  letterboxd == null &&
                  trakt == null &&
                  mdblist == null) {
                return const SizedBox.shrink();
              }
              return Positioned(
                right: 5,
                top: preferences.scoreAtBottom ? null : 5,
                bottom: preferences.scoreAtBottom ? 5 : null,
                child: _RatingPill(
                  imdb: imdb,
                  rotten: rotten,
                  audience: audience,
                  tmdb: tmdb,
                  metacritic: metacritic,
                  letterboxd: letterboxd,
                  trakt: trakt,
                  mdblist: mdblist,
                  scale: preferences.scoreCapsuleScale,
                ),
              );
            },
          );
        },
      );
}

/// One badge in the score stack — Harbor CardBadge's BadgeContent.
class _ScoreBadge {
  const _ScoreBadge(this.icon, this.label, {this.iconColor});
  final Widget icon;
  final String label;
  final Color? iconColor;
}

/// Harbor ScoreStack: a dark capsule at the poster corner showing up to 3
/// rating badges separated by faint middots, scaling down when more qualify.
class _RatingPill extends StatelessWidget {
  const _RatingPill({
    this.imdb,
    this.rotten,
    this.audience,
    this.tmdb,
    this.metacritic,
    this.letterboxd,
    this.trakt,
    this.mdblist,
    this.scale = 1,
  });
  final String? imdb;
  final String? rotten;
  final String? audience;
  final String? tmdb;
  final String? metacritic;
  final String? letterboxd;
  final String? trakt;
  final String? mdblist;
  final double scale;

  static String _round(String? value) {
    final parsed = double.tryParse(value ?? '');
    return parsed == null ? '' : parsed.round().toString();
  }

  static String _percent(String value) {
    final parsed = double.tryParse(value.replaceAll('%', '').trim());
    return parsed == null ? '' : '${parsed.round()}%';
  }

  @override
  Widget build(BuildContext context) {
    final badges =
        <_ScoreBadge>[
          if (imdb != null && imdb != 'N/A')
            _ScoreBadge(
              const _RatingLogo('assets/harbor/ratings/imdb.png', size: 12),
              imdb!,
            ),
          if (tmdb != null)
            _ScoreBadge(
              Text(
                'TMDB',
                style: TextStyle(
                  fontSize: 7 * scale,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.2,
                  color: Colors.white.withValues(alpha: .55),
                ),
              ),
              tmdb!,
            ),
          if (rotten != null)
            _ScoreBadge(
              _TomatoRatingLogo(rotten!, size: 12 * scale),
              _percent(rotten!),
            ),
          if (audience != null)
            _ScoreBadge(
              SvgPicture.asset(
                'assets/harbor/ratings/popcorn.svg',
                width: 12 * scale,
                height: 12 * scale,
                colorFilter: ColorFilter.mode(
                  (double.tryParse(audience ?? '') ?? 0) >= 60
                      ? appPaletteNotifier.value.accent
                      : Colors.white.withValues(alpha: .4),
                  BlendMode.srcIn,
                ),
                placeholderBuilder: (_) =>
                    Text('🍿', style: TextStyle(fontSize: 9 * scale)),
              ),
              _round(audience) + '%',
            ),
          if (metacritic != null)
            _ScoreBadge(_MetacriticChip(metacritic!, scale), ''),
          if (letterboxd != null)
            _ScoreBadge(
              const _RatingLogo(
                'assets/harbor/ratings/letterboxd.png',
                size: 11,
              ),
              (double.tryParse(letterboxd!) ?? 0) == 0
                  ? ''
                  : ((double.tryParse(letterboxd!) ?? 0) / 2).toStringAsFixed(
                      1,
                    ),
            ),
          if (trakt != null)
            _ScoreBadge(
              SvgPicture.asset(
                'assets/harbor/ratings/trakt.svg',
                width: 11 * scale,
                height: 11 * scale,
              ),
              _round(trakt) + '%',
            ),
          if (mdblist != null)
            _ScoreBadge(
              const _RatingLogo('assets/harbor/ratings/mdblist.png', size: 11),
              _round(mdblist),
            ),
        ]..removeWhere(
          (badge) => badge.label.isEmpty && badge.icon is! _MetacriticChip,
        );
    // Metacritic's value lives inside the chip; keep those badges.
    if (badges.isEmpty) return const SizedBox.shrink();

    final shown = badges.take(3).toList(growable: false);
    final stackScale = shown.length <= 3
        ? 1.0
        : shown.length == 4
        ? .88
        : shown.length == 5
        ? .78
        : .7;
    final effective = scale * stackScale;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Opacity(
        opacity: .96,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 5 * effective,
            vertical: 3 * effective,
          ),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .86),
            borderRadius: BorderRadius.circular(5 * effective),
            border: Border.all(color: Colors.white.withValues(alpha: .10)),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 4)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var index = 0; index < shown.length; index++) ...[
                if (index > 0)
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2.5 * effective),
                    child: Text(
                      '·',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .3),
                        fontSize: 8 * effective,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                _ScoreBadgeView(shown[index], effective),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreBadgeView extends StatelessWidget {
  const _ScoreBadgeView(this.badge, this.scale);
  final _ScoreBadge badge;
  final double scale;

  @override
  Widget build(BuildContext context) {
    if (badge.icon is _MetacriticChip) return badge.icon;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge.icon,
        SizedBox(width: 2.5 * scale),
        Text(
          badge.label,
          style: TextStyle(
            fontSize: 8.5 * scale,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            height: 1,
          ),
        ),
      ],
    );
  }
}

/// Harbor metacriticBand: emerald ≥61, amber ≥40, red below.
class _MetacriticChip extends StatelessWidget {
  const _MetacriticChip(this.value, this.scale, {this.tall = false});
  final String value;
  final double scale;
  final bool tall;

  @override
  Widget build(BuildContext context) {
    final accent = tall
        ? appPaletteNotifier.value.accent
        : const Color(0xFFE8CF8F);
    final chip = Container(
      padding: EdgeInsets.symmetric(horizontal: 7 * scale, vertical: 3 * scale),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent.withValues(alpha: .6)),
      ),
      child: Text(
        _RatingPill._round(value),
        style: TextStyle(
          fontSize: 10 * scale,
          fontWeight: FontWeight.w900,
          color: accent,
          height: 1,
        ),
      ),
    );
    if (!tall) return chip;
    return SizedBox(height: 22, child: Center(child: chip));
  }
}

class _TomatoRatingLogo extends StatelessWidget {
  const _TomatoRatingLogo(this.value, {required this.size});
  final String value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final score = PosterRatingsService._validatedPercent(value) ?? 100;
    return SvgPicture.asset(
      score >= 60
          ? 'assets/harbor/ratings/tomato_fresh.svg'
          : 'assets/harbor/ratings/tomato_rotten.svg',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}

class _RatingLogo extends StatelessWidget {
  const _RatingLogo(this.asset, {this.size = 12});
  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(2),
    child: Image.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const HarborIcon(
        HarborIcons.star_rounded,
        size: 11,
        color: Colors.amber,
      ),
    ),
  );
}

/// Harbor HeroRatings (views/detail/hero-ratings.tsx): a rounded-full
/// capsule of score items with tooltips and external links, one row per
/// enabled provider.
class DetailRatingMarks extends StatelessWidget {
  const DetailRatingMarks({
    super.key,
    required this.item,
    this.imdb,
    this.rottenTomatoes,
  });

  final MediaItem item;
  final String? imdb;
  final String? rottenTomatoes;

  static Future<void> _openLink(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Widget _item({
    required Widget icon,
    required String value,
    required String tooltip,
    String? sublabel,
    String? link,
  }) {
    final accent = appPaletteNotifier.value.accent;
    // Harbor consistency: every rating reads as the same outlined chip
    // shape the parental rating beside it uses — tinted fill, hairline
    // border, accent text.
    final content = Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .15),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: accent.withValues(alpha: .6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          icon,
          const SizedBox(width: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: accent,
              height: 1,
            ),
          ),
        ],
      ),
    );
    final wrapped = Tooltip(
      message: sublabel == null ? tooltip : '$tooltip · $sublabel',
      triggerMode: TooltipTriggerMode.longPress,
      child: content,
    );
    if (link == null) return wrapped;
    return Tooltip(
      message: sublabel == null ? tooltip : '$tooltip · $sublabel',
      triggerMode: TooltipTriggerMode.longPress,
      child: BouncyButton(
        scaleFactor: 1,
        onTap: () => unawaited(_openLink(link)),
        child: content,
      ),
    );
  }

  @override
  Widget build(
    BuildContext context,
  ) => ValueListenableBuilder<MediaDisplayPreferences>(
    valueListenable: mediaDisplayPreferencesNotifier,
    builder: (context, preferences, _) {
      final hasBatch =
          preferences.wantsMdblistBatch &&
          mdblistApiKeyNotifier.value.isNotEmpty;
      final needsScores =
          preferences.imdbDetails ||
          preferences.rottenDetails ||
          preferences.tmdbDetails ||
          hasBatch;
      if (!needsScores) return const SizedBox.shrink();
      return FutureBuilder<PosterRatingData>(
        future: PosterRatingsService.forItem(item, includeAudience: hasBatch),
        builder: (context, snapshot) {
          final data = snapshot.data ?? const PosterRatingData();
          final imdbId = data.imdbId;
          final kind = item.isSeries ? 'show' : 'movie';
          final items = <Widget>[];
          final primary = preferences.imdbDetails ? data.imdb ?? imdb : null;
          if (primary != null && primary != 'N/A') {
            items.add(
              _item(
                icon: const _RatingLogo(
                  'assets/harbor/ratings/imdb.png',
                  size: 14,
                ),
                value: primary,
                tooltip: 'IMDb',
                sublabel: 'Rating /10',
                link: imdbId == null
                    ? null
                    : 'https://www.imdb.com/title/$imdbId/',
              ),
            );
          }
          if (preferences.tmdbDetails && item.voteAverage > 0) {
            items.add(
              _item(
                icon: Text(
                  'TMDB',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -.2,
                    color: appPaletteNotifier.value.accent,
                  ),
                ),
                value: item.voteAverage.toStringAsFixed(1),
                tooltip: 'TMDB',
                sublabel: 'Rating /10',
              ),
            );
          }
          final rotten = preferences.rottenDetails
              ? data.rottenTomatoes ?? rottenTomatoes
              : null;
          // An empty score never renders as an icon-only chip: that
          // reads as missing info on the page.
          if (rotten != null && rotten.trim().isNotEmpty) {
            items.add(
              _item(
                icon: _TomatoRatingLogo(rotten, size: 15),
                value: _RatingPill._percent(rotten),
                tooltip: 'Rotten Tomatoes Critics',
                sublabel: 'Tomatometer',
              ),
            );
          }
          if (hasBatch && data.audience != null) {
            final score = double.tryParse(data.audience ?? '') ?? 0;
            items.add(
              _item(
                icon: SvgPicture.asset(
                  'assets/harbor/ratings/popcorn.svg',
                  width: 14,
                  height: 14,
                  colorFilter: ColorFilter.mode(
                    score >= 60
                        ? appPaletteNotifier.value.accent
                        : Colors.white.withValues(alpha: .4),
                    BlendMode.srcIn,
                  ),
                ),
                value: '${score.round()}%',
                tooltip: 'Rotten Tomatoes Audience',
                sublabel: 'Popcornmeter',
              ),
            );
          }
          if (hasBatch && data.letterboxd != null) {
            final score = double.tryParse(data.letterboxd ?? '') ?? 0;
            if (score > 0) {
              items.add(
                _item(
                  icon: const _RatingLogo(
                    'assets/harbor/ratings/letterboxd.png',
                    size: 13,
                  ),
                  value: (score / 2).toStringAsFixed(1),
                  tooltip: 'Letterboxd',
                  sublabel: 'Average /5',
                  link: imdbId == null
                      ? null
                      : 'https://letterboxd.com/imdb/$imdbId/',
                ),
              );
            }
          }
          if (data.metacritic != null) {
            items.add(
              Tooltip(
                message: 'Metacritic · Metascore',
                triggerMode: TooltipTriggerMode.longPress,
                child: _MetacriticChip(data.metacritic!, 1, tall: true),
              ),
            );
          }
          if (hasBatch && data.trakt != null) {
            items.add(
              _item(
                icon: SvgPicture.asset(
                  'assets/harbor/ratings/trakt.svg',
                  width: 13,
                  height: 13,
                ),
                value: '${(double.tryParse(data.trakt ?? '') ?? 0).round()}%',
                tooltip: 'Trakt',
                link: imdbId == null
                    ? null
                    : 'https://trakt.tv/search/imdb/$imdbId',
              ),
            );
          }
          if (hasBatch && data.mdblist != null) {
            items.add(
              _item(
                icon: const _RatingLogo(
                  'assets/harbor/ratings/mdblist.png',
                  size: 13,
                ),
                value: '${(double.tryParse(data.mdblist ?? '') ?? 0).round()}',
                tooltip: 'MDBList',
                link: imdbId == null
                    ? null
                    : 'https://mdblist.com/$kind/$imdbId',
              ),
            );
          }
          if (items.isEmpty) return const SizedBox.shrink();
          return Wrap(spacing: 6, runSpacing: 6, children: items);
        },
      );
    },
  );
}

class StreamBadgeRule {
  const StreamBadgeRule({
    required this.name,
    required this.groupId,
    required this.pattern,
  });

  final String name;
  final String groupId;
  final RegExp pattern;
}

class StreamBadgeCatalog {
  static const _ruleSpecs = <(String, String, String)>[
    ('4K', 'Resolution', r'(?<![A-Za-z0-9])(?:2160[pi]?|4k|uhd)(?![A-Za-z0-9])'),
    ('1080p', 'Resolution', r'(?<![A-Za-z0-9])(?:1080[pi]?|fhd|full[ ._-]?hd)(?![A-Za-z0-9])'),
    ('720p', 'Resolution', r'(?<![A-Za-z0-9])720[pi]?(?![A-Za-z0-9])'),
    ('Remux', 'Source', r'(?<![A-Za-z0-9])remux(?![A-Za-z0-9])'),
    ('BluRay', 'Source', r'(?<![A-Za-z0-9])(?:blu[ ._-]?ray|bdrip)(?![A-Za-z0-9])'),
    ('WEB-DL', 'Source', r'(?<![A-Za-z0-9])web[ ._-]?dl(?![A-Za-z0-9])'),
    ('WEBRip', 'Source', r'(?<![A-Za-z0-9])web[ ._-]?rip(?![A-Za-z0-9])'),
    ('Dolby Vision', 'Video', r'(?<![A-Za-z0-9])(?:dolby[ ._-]?vision|dovi|dv)(?![A-Za-z0-9])'),
    ('HDR10+', 'Video', r'(?<![A-Za-z0-9])(?:hdr10[ ._-]?plus|hdr10\+)(?![A-Za-z0-9])'),
    ('HDR10', 'Video', r'(?<![A-Za-z0-9])hdr10(?![A-Za-z0-9+])'),
    ('HDR', 'Video', r'(?<![A-Za-z0-9])hdr(?![A-Za-z0-9])'),
    ('AV1', 'Codec', r'(?<![A-Za-z0-9])av1(?![A-Za-z0-9])'),
    ('H.265', 'Codec', r'(?<![A-Za-z0-9])(?:h[ ._-]?265|hevc|x265)(?![A-Za-z0-9])'),
    ('H.264', 'Codec', r'(?<![A-Za-z0-9])(?:h[ ._-]?264|avc|x264)(?![A-Za-z0-9])'),
    ('DTS:X', 'Audio', r'(?<![A-Za-z0-9])dts[ ._-]?x(?![A-Za-z0-9])'),
    ('DTS-HD MA', 'Audio', r'(?<![A-Za-z0-9])dts[ ._-]?hd[ ._-]?(?:ma|master)(?![A-Za-z0-9])'),
    ('Atmos', 'Audio', r'(?<![A-Za-z0-9])(?:dolby[ ._-]?atmos|atmos)(?![A-Za-z0-9])'),
    ('TrueHD', 'Audio', r'(?<![A-Za-z0-9])true[ ._-]?hd(?![A-Za-z0-9])'),
    ('EAC3', 'Audio', r'(?<![A-Za-z0-9])(?:e[ ._-]?ac[ ._-]?3|ddp)(?![A-Za-z0-9])'),
    ('AAC', 'Audio', r'(?<![A-Za-z0-9])aac(?![A-Za-z0-9])'),
    ('7.1', 'Channels', r'(?<![0-9])7[ ._-]?1(?![0-9])'),
    ('5.1', 'Channels', r'(?<![0-9])5[ ._-]?1(?![0-9])'),
    ('Netflix', 'Service', r'(?<![A-Za-z0-9])netflix(?![A-Za-z0-9])'),
    ('Disney+', 'Service', r'(?<![A-Za-z0-9])disney[ ._-]?plus(?![A-Za-z0-9])'),
    ('Prime Video', 'Service', r'(?<![A-Za-z0-9])(?:amazon[ ._-]?prime|prime[ ._-]?video)(?![A-Za-z0-9])'),
    ('Apple TV+', 'Service', r'(?<![A-Za-z0-9])apple[ ._-]?tv[ ._-]?plus(?![A-Za-z0-9])'),
    ('Max', 'Service', r'(?<![A-Za-z0-9])max[ ._-]?web[ ._-]?dl(?![A-Za-z0-9])'),
    ('Hulu', 'Service', r'(?<![A-Za-z0-9])hulu(?![A-Za-z0-9])'),
    ('Peacock', 'Service', r'(?<![A-Za-z0-9])peacock(?![A-Za-z0-9])'),
    ('Paramount+', 'Service', r'(?<![A-Za-z0-9])paramount[ ._-]?plus(?![A-Za-z0-9])'),
  ];

  static List<StreamBadgeRule> _rules = const [];
  static final Map<String, List<StreamBadgeRule>> _matchCache = {};

  static Future<void> load() async {
    if (_rules.isNotEmpty) return;
    _rules = _ruleSpecs
        .map(
          (spec) => StreamBadgeRule(
            name: spec.$1,
            groupId: spec.$2,
            pattern: RegExp(spec.$3, caseSensitive: false),
          ),
        )
        .toList(growable: false);
  }

  static List<StreamBadgeRule> matching(String text, {int limit = 8}) {
    final key = text.toLowerCase();
    final cached = _matchCache[key];
    if (cached != null) return cached;
    final matches = <StreamBadgeRule>[];
    for (final rule in _rules) {
      try {
        if (rule.pattern.hasMatch(text)) {
          matches.add(rule);
          if (matches.length >= limit) break;
        }
      } catch (_) {}
    }
    if (_matchCache.length >= 600) _matchCache.remove(_matchCache.keys.first);
    _matchCache[key] = matches;
    return matches;
  }
}

class StreamBadgeStrip extends StatelessWidget {
  const StreamBadgeStrip({super.key, required this.text, this.limit = 8});
  final String text;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final badges = StreamBadgeCatalog.matching(text, limit: limit);
    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: badges
          .map(
            (badge) => Tooltip(
              message: '${badge.groupId.toUpperCase()} • ${badge.name}',
              child: _streamBadgePill(badge.name),
            ),
          )
          .toList(growable: false),
    );
  }
}

Widget _streamBadgePill(String name) => Container(
  width: 48,
  height: 19,
  alignment: Alignment.center,
  padding: const EdgeInsets.symmetric(horizontal: 3),
  decoration: BoxDecoration(
    color: Colors.white.withValues(alpha: .08),
    borderRadius: BorderRadius.circular(6),
    border: Border.all(color: Colors.white.withValues(alpha: .12)),
  ),
  child: Text(
    name,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w800),
  ),
);

double posterDisplayWidth(double width) =>
    width * mediaDisplayPreferencesNotifier.value.size;

double posterDisplayRadius([double fallback = 12]) =>
    mediaDisplayPreferencesNotifier.value.cornerRadius;

double posterDisplayAspectRatio(MediaItem item) =>
    mediaDisplayPreferencesNotifier.value.cardStyle == PosterCardStyle.tv &&
        item.isSeries
    ? 16 / 9
    : 2 / 3;

/// The seek-bar block lives in the Appearance group as Harbor's
/// 'Player layout' section.
class SeekBarSettingsSection extends StatefulWidget {
  const SeekBarSettingsSection();

  @override
  State<SeekBarSettingsSection> createState() => _SeekBarSettingsSectionState();
}

class _SeekBarSettingsSectionState extends State<SeekBarSettingsSection> {
  @override
  void initState() {
    super.initState();
    unawaited(loadSeekBarPrefs());
  }

  static const _colorPresets = <(String label, String value, Color swatch)>[
    ('Default', '', Color(0xFF9D4EDD)),
    ('White', '#FFFFFF', Color(0xFFFFFFFF)),
    ('Cyan', '#00BCD4', Color(0xFF00BCD4)),
    ('Red', '#EF5350', Color(0xFFEF5350)),
    ('Green', '#66BB6A', Color(0xFF66BB6A)),
    ('Orange', '#FFA726', Color(0xFFFFA726)),
    ('Pink', '#EC407A', Color(0xFFEC407A)),
    ('Blue', '#42A5F5', Color(0xFF42A5F5)),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        settingsGroupLabel('PLAYER SEEK BAR'),
        settingsSurface(
          child: ValueListenableBuilder<SeekBarPrefs>(
            valueListenable: seekBarPrefsNotifier,
            builder: (context, prefs, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _preferenceSlider(
                    label: 'Height',
                    value: prefs.height.clamp(3.0, 20.0),
                    min: 3,
                    max: 20,
                    divisions: 17,
                    valueLabel: '${prefs.height.round()} px',
                    onChanged: (v) => unawaited(
                      updateSeekBarPrefs(prefs.copyWith(height: v)),
                    ),
                    onChangeEnd: (_) {},
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Style',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: SeekBarStyle.values.map((style) {
                      final selected = prefs.style == style;
                      return ChoiceChip(
                        label: Text(_styleLabel(style)),
                        selected: selected,
                        onSelected: (_) => unawaited(
                          updateSeekBarPrefs(prefs.copyWith(style: style)),
                        ),
                        selectedColor: cyanColor.withValues(alpha: .25),
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: selected ? cyanColor : Colors.white24,
                        ),
                        backgroundColor: Colors.white.withValues(alpha: .04),
                        showCheckmark: false,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Color',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _colorPresets.map((preset) {
                      final selected =
                          prefs.color.toUpperCase() == preset.$2.toUpperCase();
                      return ChoiceChip(
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: preset.$3,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white24),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(preset.$1),
                          ],
                        ),
                        selected: selected,
                        onSelected: (_) => unawaited(
                          updateSeekBarPrefs(prefs.copyWith(color: preset.$2)),
                        ),
                        selectedColor: cyanColor.withValues(alpha: .25),
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: selected ? cyanColor : Colors.white24,
                        ),
                        backgroundColor: Colors.white.withValues(alpha: .04),
                        showCheckmark: false,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Progress fill',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(
                        width: 50,
                        child: Switch.adaptive(
                          value: prefs.fillEnabled,
                          activeTrackColor: cyanColor,
                          onChanged: (v) => unawaited(
                            updateSeekBarPrefs(prefs.copyWith(fillEnabled: v)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (prefs.fillEnabled) ...[
                    const SizedBox(height: 4),
                    _preferenceSlider(
                      label: 'Fill opacity',
                      value: prefs.fillOpacity.clamp(0.1, 0.85),
                      min: 0.1,
                      max: 0.85,
                      divisions: 15,
                      valueLabel: '${(prefs.fillOpacity * 100).round()}%',
                      onChanged: (v) => unawaited(
                        updateSeekBarPrefs(prefs.copyWith(fillOpacity: v)),
                      ),
                      onChangeEnd: (_) {},
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'Scrubber dot',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: SeekDotShape.values.map((shape) {
                      final selected = prefs.dotShape == shape;
                      return ChoiceChip(
                        label: Text(_dotShapeLabel(shape)),
                        selected: selected,
                        onSelected: (_) => unawaited(
                          updateSeekBarPrefs(prefs.copyWith(dotShape: shape)),
                        ),
                        selectedColor: cyanColor.withValues(alpha: .25),
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: selected ? cyanColor : Colors.white24,
                        ),
                        backgroundColor: Colors.white.withValues(alpha: .04),
                        showCheckmark: false,
                      );
                    }).toList(),
                  ),
                  if (prefs.dotShape != SeekDotShape.hidden) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Show dot on hover only',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        SizedBox(
                          width: 50,
                          child: Switch.adaptive(
                            value: prefs.dotHoverOnly,
                            activeTrackColor: cyanColor,
                            onChanged: (v) => unawaited(
                              updateSeekBarPrefs(
                                prefs.copyWith(dotHoverOnly: v),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    _preferenceSlider(
                      label: 'Dot size',
                      value: prefs.dotSize.clamp(8.0, 64.0),
                      min: 8,
                      max: 64,
                      divisions: 28,
                      valueLabel: '${prefs.dotSize.round()} px',
                      onChanged: (v) => unawaited(
                        updateSeekBarPrefs(prefs.copyWith(dotSize: v)),
                      ),
                      onChangeEnd: (_) {},
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Chapter markers',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      SizedBox(
                        width: 50,
                        child: Switch.adaptive(
                          value: prefs.chapters,
                          activeTrackColor: cyanColor,
                          onChanged: (v) => unawaited(
                            updateSeekBarPrefs(prefs.copyWith(chapters: v)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Time display',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: SeekTimeFormat.values.map((fmt) {
                      final selected = prefs.timeFormat == fmt;
                      return ChoiceChip(
                        label: Text(_timeFormatLabel(fmt)),
                        selected: selected,
                        onSelected: (_) => unawaited(
                          updateSeekBarPrefs(prefs.copyWith(timeFormat: fmt)),
                        ),
                        selectedColor: cyanColor.withValues(alpha: .25),
                        labelStyle: TextStyle(
                          color: selected ? Colors.white : Colors.white70,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: selected ? cyanColor : Colors.white24,
                        ),
                        backgroundColor: Colors.white.withValues(alpha: .04),
                        showCheckmark: false,
                      );
                    }).toList(),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  static String _styleLabel(SeekBarStyle style) => switch (style) {
    SeekBarStyle.flat => 'Flat',
    SeekBarStyle.glass => 'Glass',
    SeekBarStyle.pinstripe => 'Pinstripe',
    SeekBarStyle.rainbow => 'Rainbow',
  };

  static String _dotShapeLabel(SeekDotShape shape) => switch (shape) {
    SeekDotShape.circle => 'Circle',
    SeekDotShape.square => 'Square',
    SeekDotShape.hidden => 'Hidden',
  };

  static String _timeFormatLabel(SeekTimeFormat fmt) => switch (fmt) {
    SeekTimeFormat.startEnd => 'Elapsed / Total',
    SeekTimeFormat.remaining => 'Remaining',
  };
}

// ---------------------------------------------------------------------------
// Harbor useHarborEpisodeRatings: one call per series at
// /api/imdb/episodes/{tt} returns every "season:episode" IMDb score.
// ---------------------------------------------------------------------------

class EpisodeRatingsService {
  EpisodeRatingsService._();

  static final Map<String, Map<String, double>> _cache = {};
  static final Map<String, Future<Map<String, double>>> _inFlight = {};

  static void clearCache() => _cache.clear();

  /// Key format: "{season}:{episode}" (Harbor's map.get(`${season}:${episode}`)).
  static Future<Map<String, double>> forSeries(String imdbId) {
    final seriesTt = imdbId.trim();
    if (!seriesTt.startsWith('tt')) {
      return Future.value(const <String, double>{});
    }
    final cached = _cache[seriesTt];
    if (cached != null) return Future.value(cached);
    return _inFlight
        .putIfAbsent(seriesTt, () async {
          final map = <String, double>{};
          try {
            final response = await http
                .get(
                  Uri.https(
                    'harborcommunity.site',
                    '/api/imdb/episodes/$seriesTt',
                  ),
                )
                .timeout(const Duration(seconds: 6));
            if (response.statusCode == 200) {
              final body = json.decode(response.body);
              final ratings = body is Map ? body['ratings'] : null;
              if (ratings is Map) {
                for (final entry in ratings.entries) {
                  final value = double.tryParse('${entry.value}');
                  if (value != null && value > 0 && value <= 10) {
                    map['${entry.key}'] = value;
                  }
                }
              }
            }
          } catch (_) {}
          _cache[seriesTt] = map;
          return map;
        })
        .whenComplete(() => _inFlight.remove(seriesTt));
  }
}

/// Harbor EpisodeRatingBadge: the IMDb plate + a bold one-decimal value.
class EpisodeRatingBadge extends StatelessWidget {
  const EpisodeRatingBadge(this.value, {super.key, this.size = 1});
  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const _RatingLogo('assets/harbor/ratings/imdb.png', size: 13),
      SizedBox(width: 4 * size),
      Text(
        value.toStringAsFixed(1),
        style: TextStyle(
          fontSize: 12 * size,
          fontWeight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    ],
  );
}
