part of 'player.dart';

// Subtitle pipeline: preferred-track matching, add-on subtitle loading,
// style application and the rendered overlay.
extension PlayerStateSubtitles on PlayerPageState {
  Future<void> _applySubtitleStyle() async {
    try {
      await _nativePlayer.setProperty(
        'sub-ass-override',
        _overrideEmbeddedStyles ? 'yes' : 'no',
      );
    } catch (_) {}
  }

  Future<String?> _resolveSubtitleVideoId() async {
    final supplied = widget.subtitleVideoId?.trim();
    final filename =
        widget.subtitleFileName ?? fileNameFromUrl(widget.mediaUrl ?? '');
    String? episodeSuffix() {
      if (!widget.item.isSeries || filename == null) return null;
      final match = RegExp(
        r'(?:^|[^a-z0-9])s(\d{1,2})[ ._-]*e(\d{1,3})(?:[^a-z0-9]|$)|(?:^|[^a-z0-9])(\d{1,2})x(\d{1,3})(?:[^a-z0-9]|$)',
        caseSensitive: false,
      ).firstMatch(filename);
      if (match == null) return null;
      final season = match.group(1) ?? match.group(3);
      final episode = match.group(2) ?? match.group(4);
      return season == null || episode == null ? null : '$season:$episode';
    }

    String appendEpisode(String id) {
      if (!widget.item.isSeries || id.contains(':')) return id;
      final suffix = episodeSuffix();
      return suffix == null ? id : '$id:$suffix';
    }

    if (supplied?.isNotEmpty == true) return appendEpisode(supplied!);
    if (widget.item.id <= 0) return null;

    try {
      final kind = widget.item.isSeries ? 'tv' : 'movie';
      final response = await http
          .get(
            Uri.https(
              'api.themoviedb.org',
              '/3/$kind/${widget.item.id}/external_ids',
              {'api_key': tmdbApiKey},
            ),
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final data = json.decode(response.body);
      if (data is! Map) return null;
      final imdbId = data['imdb_id']?.toString().trim();
      return imdbId == null || imdbId.isEmpty ? null : appendEpisode(imdbId);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _openSubtitlesHash(String? location) async {
    if (location == null || location.trim().isEmpty) return null;
    try {
      final uri = Uri.tryParse(location);
      final path = uri?.scheme == 'file'
          ? uri!.toFilePath()
          : (uri?.hasScheme == true && uri!.scheme.length > 1)
          ? null
          : location;
      if (path == null) return null;
      final file = File(path);
      final length = await file.length();
      if (length < 128 * 1024) return null;
      final handle = await file.open();
      try {
        final first = await handle.read(64 * 1024);
        await handle.setPosition(length - 64 * 1024);
        final last = await handle.read(64 * 1024);
        const mask32 = 0xFFFFFFFF;
        var low = length & mask32;
        var high = (length >> 32) & mask32;
        void addWords(Uint8List bytes) {
          for (var index = 0; index + 7 < bytes.length; index += 8) {
            final wordLow =
                bytes[index] |
                (bytes[index + 1] << 8) |
                (bytes[index + 2] << 16) |
                (bytes[index + 3] << 24);
            final wordHigh =
                bytes[index + 4] |
                (bytes[index + 5] << 8) |
                (bytes[index + 6] << 16) |
                (bytes[index + 7] << 24);
            final nextLow = low + wordLow;
            final carry = nextLow >> 32;
            low = nextLow & mask32;
            high = (high + wordHigh + carry) & mask32;
          }
        }

        addWords(first);
        addWords(last);
        return '${high.toRadixString(16).padLeft(8, '0')}${low.toRadixString(16).padLeft(8, '0')}';
      } finally {
        await handle.close();
      }
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadAddonSubtitles({bool force = false}) async {
    final current = _addonSubtitleState.value;
    if (current.loading && !force) return;
    final generation = ++_subtitleSearchGeneration;
    _addonSubtitleState.value = _AddonSubtitleUiState(
      loading: true,
      subtitles: current.subtitles,
      addonsQueried: current.addonsQueried,
    );
    try {
      final addonUrls = MediaSourceSettings().stremioAddons;
      if (addonUrls.isEmpty) {
        _addonSubtitleState.value = const _AddonSubtitleUiState(
          message: 'Add subtitle add-ons from the Add-ons page.',
        );
        return;
      }
      final videoId = await _resolveSubtitleVideoId();
      if (generation != _subtitleSearchGeneration || !mounted) return;
      if (videoId == null || videoId.isEmpty) {
        _addonSubtitleState.value = const _AddonSubtitleUiState(
          message: 'Could not identify this title for subtitle search.',
        );
        return;
      }
      final videoHash =
          widget.subtitleVideoHash ?? await _openSubtitlesHash(widget.mediaUrl);
      final report = await StremioAddonClient.getSubtitles(
        type:
            widget.subtitleType ?? (widget.item.isSeries ? 'series' : 'movie'),
        videoId: videoId,
        videoHash: videoHash,
        videoSize: widget.subtitleFileSize,
        filename:
            widget.subtitleFileName ??
            fileNameFromUrl(widget.mediaUrl ?? '') ??
            widget.item.title,
      ).timeout(const Duration(seconds: 16));
      if (generation != _subtitleSearchGeneration || !mounted) return;
      _addonSubtitleState.value = _AddonSubtitleUiState(
        subtitles: report.subtitles,
        addonsQueried: report.addonsQueried,
        errors: report.errors,
        message: report.subtitles.isEmpty
            ? report.errors.isEmpty
                  ? 'No add-on subtitles found.'
                  : 'Could not load subtitles from some add-ons.'
            : null,
      );
      // A remembered add-on subtitle for this title: re-select it the
      // moment the same offer comes back.
      final pendingId = _pendingRememberedAddonSubtitleId;
      if (pendingId.isNotEmpty && report.subtitles.isNotEmpty) {
        _pendingRememberedAddonSubtitleId = '';
        final rememberedOffer = report.subtitles
            .where((subtitle) => subtitle.selectionId == pendingId)
            .firstOrNull;
        if (rememberedOffer != null) {
          unawaited(_selectAddonSubtitle(rememberedOffer));
          return;
        }
      }
    } catch (error) {
      if (generation != _subtitleSearchGeneration || !mounted) return;
      _addonSubtitleState.value = _AddonSubtitleUiState(
        message: 'Could not load add-on subtitles: $error',
      );
    }
  }

  Future<void> _selectAddonSubtitle(StremioSubtitleOffer subtitle) async {
    final previous = _addonSubtitleState.value;
    _addonSubtitleState.value = _AddonSubtitleUiState(
      loading: previous.loading,
      subtitles: previous.subtitles,
      addonsQueried: previous.addonsQueried,
      errors: previous.errors,
      message: previous.message,
      downloadingSubtitleId: subtitle.selectionId,
    );
    try {
      final response = await http
          .get(Uri.parse(subtitle.url))
          .timeout(const Duration(seconds: 24));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw StateError(
          'Subtitle server returned HTTP ${response.statusCode}.',
        );
      }
      final bytes = response.bodyBytes;
      if (bytes.isEmpty || bytes.length > 24 * 1024 * 1024) {
        throw StateError('Subtitle file is empty or too large.');
      }
      final uri = Uri.parse(subtitle.url);
      var extension = uri.pathSegments.isEmpty
          ? ''
          : RegExp(
                  r'\.[a-z0-9]{2,5}$',
                  caseSensitive: false,
                ).firstMatch(uri.pathSegments.last)?.group(0) ??
                '';
      if (!const {
        '.srt',
        '.vtt',
        '.ass',
        '.ssa',
        '.smi',
        '.sub',
      }.contains(extension.toLowerCase())) {
        extension = '.srt';
      }
      final folder = Directory(
        '${Directory.systemTemp.path}${Platform.pathSeparator}nexthub_subtitles',
      );
      await folder.create(recursive: true);
      final file = File(
        '${folder.path}${Platform.pathSeparator}sub_${DateTime.now().microsecondsSinceEpoch}$extension',
      );
      await file.writeAsBytes(bytes, flush: true);
      await _player.setSubtitleTrack(
        SubtitleTrack.uri(
          Uri.file(file.path).toString(),
          title: '${subtitle.label} • ${subtitle.addonName}',
        ),
      );
      _preferredSubtitleApplied = true;
      _selectedAddonSubtitleId = subtitle.selectionId;
      // Remember this add-on subtitle for the title so the same choice
      // re-selects itself next time (and its language leads the global
      // preference order).
      final language = _canonicalSubtitleLanguage(subtitle.language);
      unawaited(
        rememberTitleSubtitleChoice(
          _subtitleMemoryKey,
          language: language,
          addonId: subtitle.selectionId,
        ),
      );
      unawaited(
        rememberSubtitleChoice(
          off: false,
          auto: false,
          language: language,
        ),
      );
      _refreshMediaKitState();
      _scheduleHide();
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not load subtitle: $error', error: true);
      }
    } finally {
      final state = _addonSubtitleState.value;
      if (mounted) {
        _addonSubtitleState.value = _AddonSubtitleUiState(
          loading: state.loading,
          subtitles: state.subtitles,
          addonsQueried: state.addonsQueried,
          errors: state.errors,
          message: state.message,
        );
      }
    }
  }
  Future<void> _loadSubtitlePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    var subtitleFontFamily = prefs.getString('subtitle_font_family');
    if (!(prefs.getBool('subtitle_font_default_migrated') ?? false)) {
      if (subtitleFontFamily == null || subtitleFontFamily == 'Default') {
        subtitleFontFamily = 'ThmanyahSerifText';
        await prefs.setString('subtitle_font_family', subtitleFontFamily);
      }
      await prefs.setBool('subtitle_font_default_migrated', true);
    }
    if (!mounted) return;
    setState(() {
      _subtitleFontSize = prefs.getDouble('subtitle_font_size') ?? 28;
      _subtitleFontFamily = subtitleFontFamily ?? 'ThmanyahSerifText';
      _customFontPath = prefs.getString('subtitle_custom_font_path');
      _customFontName = prefs.getString('subtitle_custom_font_name');
      _subtitleEffect = prefs.getString('subtitle_effect') ?? 'Box';
      _subtitleBackgroundOpacity =
          prefs.getDouble('subtitle_background_opacity') ?? .65;
      _subtitleCornerRadius = prefs.getDouble('subtitle_corner_radius') ?? 8;
      _subtitleEffectStrength =
          prefs.getDouble('subtitle_effect_strength') ?? 2;
      _subtitlePosition = prefs.getDouble('subtitle_position') ?? 7;
      _subtitleLineSpacing = prefs.getDouble('subtitle_line_spacing') ?? 1.35;
      _overrideEmbeddedStyles =
          prefs.getBool('subtitle_override_embedded_styles') ?? true;
      final alignment = prefs.getString('subtitle_alignment');
      if (alignment == 'Left' ||
          alignment == 'Center' ||
          alignment == 'Right') {
        _subtitleAlignment = alignment!;
      }
    });
    await _applySubtitleStyle();
  }
  TextAlign get _subtitleTextAlign => switch (_subtitleAlignment) {
    'Left' => TextAlign.left,
    'Right' => TextAlign.right,
    _ => TextAlign.center,
  };

  Alignment get _subtitleAlignmentValue => switch (_subtitleAlignment) {
    'Left' => Alignment.bottomLeft,
    'Right' => Alignment.bottomRight,
    _ => Alignment.bottomCenter,
  };

  List<Shadow> get _subtitleShadows {
    if (!_overrideEmbeddedStyles) return const [];
    final strength = _subtitleEffectStrength.clamp(0.5, 8).toDouble();
    return switch (_subtitleEffect) {
      'Edge' => [
        Shadow(color: Colors.black, blurRadius: strength, offset: Offset.zero),
      ],
      'Shadow' => [
        Shadow(
          color: Colors.black.withValues(alpha: .9),
          blurRadius: strength * 1.5,
          offset: Offset(strength * .6, strength),
        ),
      ],
      'Outline' => [
        for (final offset in const [
          Offset(-1, -1),
          Offset(0, -1),
          Offset(1, -1),
          Offset(-1, 0),
          Offset(1, 0),
          Offset(-1, 1),
          Offset(0, 1),
          Offset(1, 1),
        ])
          Shadow(
            color: Colors.black,
            blurRadius: strength * .35,
            offset: Offset(
              offset.dx * strength * .55,
              offset.dy * strength * .55,
            ),
          ),
      ],
      _ => const [],
    };
  }

  TextStyle _subtitleTextStyle() => TextStyle(
    fontFamily: _overrideEmbeddedStyles
        ? _subtitleTypeface(_subtitleFontFamily)
        : null,
    fontSize: _overrideEmbeddedStyles ? _subtitleFontSize : 28,
    height: _overrideEmbeddedStyles ? _subtitleLineSpacing : 1.35,
    color: Colors.white,
    fontWeight: FontWeight.w600,
    shadows: _subtitleShadows,
  );

  BoxDecoration _subtitleBoxDecoration() => BoxDecoration(
    color: _overrideEmbeddedStyles && _subtitleEffect == 'Box'
        ? Colors.black.withValues(alpha: _subtitleBackgroundOpacity)
        : Colors.transparent,
    borderRadius: BorderRadius.circular(
      _overrideEmbeddedStyles ? _subtitleCornerRadius : 0,
    ),
  );

  Future<void> _saveSubtitlePreference(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) {
      await prefs.setBool(key, value);
    } else if (value is double) {
      await prefs.setDouble(key, value);
    } else if (value is String) {
      await prefs.setString(key, value);
    }
  }

  Widget _buildSubtitleOverlay() => Positioned.fill(
    child: !_overrideEmbeddedStyles
        ? const SizedBox.shrink()
        : IgnorePointer(
            child: StreamBuilder<List<String>>(
              stream: _player.stream.subtitle,
              initialData: _player.state.subtitle,
              builder: (context, snapshot) {
                final lines = snapshot.data ?? const <String>[];
                final text = lines
                    .where((line) => line.trim().isNotEmpty)
                    .map((line) => line.trim())
                    .join('\n');
                if (text.isEmpty) return const SizedBox.shrink();
                final height = MediaQuery.sizeOf(context).height;
                return Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    24,
                    24,
                    height * (_subtitlePosition / 100),
                  ),
                  child: Align(
                    alignment: _subtitleAlignmentValue,
                    child: DecoratedBox(
                      decoration: _subtitleBoxDecoration(),
                      child: Padding(
                        padding:
                            _subtitleEffect == 'Box' && _overrideEmbeddedStyles
                            ? const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              )
                            : EdgeInsets.zero,
                        child: Text(
                          text,
                          textAlign: _subtitleTextAlign,
                          style: _subtitleTextStyle(),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
  );
}
