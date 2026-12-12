part of 'player.dart';

// Harbor power-user tools: picture EQ/crop, chapter marks, stats overlay
// and the sub-sync delay bar.
extension PlayerStateTools on PlayerPageState {
  /// ── Harbor power-user tools (1:1 port) ──────────────────────────────────

  Future<Map<String, dynamic>> _loadToolPrefsMap() async {
    final prefs = await SharedPreferences.getInstance();
    var tweaks = <String, dynamic>{};
    final stored = prefs.getString('picture_tweaks');
    if (stored != null && stored.isNotEmpty) {
      try {
        final decoded = jsonDecode(stored);
        if (decoded is Map) {
          tweaks = decoded.map((key, value) => MapEntry(key.toString(), value));
        }
      } catch (_) {}
    }
    return {
      'picture_tweaks': tweaks,
      'crop_mode': prefs.getString('crop_mode') ?? 'fit',
    };
  }

  Future<void> _loadPlayerToolPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    Map<String, String> tweaks = {};
    final stored = prefs.getString('picture_tweaks');
    if (stored != null) {
      try {
        final decoded = jsonDecode(stored);
        if (decoded is Map) {
          tweaks = decoded.map(
            (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
          );
        }
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _pictureTweaks = tweaks;
      _cropMode = prefs.getString('crop_mode') ?? 'fit';
      _chapterMarksEnabled = prefs.getBool('seek_bar_chapters') ?? true;
    });
    // The chapter list may already be loaded (playback can start before the
    // prefs resolve) — re-apply the saved seekbar-marks toggle either way.
    if (_skipChaptersLoaded) {
      _skipChapterMarks.value = _chapterMarksEnabled
          ? _skipChapters
                .map((chapter) => chapter.startSec)
                .toList(growable: false)
          : const <double>[];
    }
    await _applyPersistedPictureSettings();
  }

  /// Harbor use-video-fill: crop + picture tweaks apply once playback opens.
  Future<void> _applyPersistedPictureSettings() async {
    await _applyPictureTweaks(_pictureTweaks);
    await _applyCropMode(_cropMode);
  }

  Future<void> _persistPictureTweaks(Map<String, String> tweaks) async {
    final prefs = await SharedPreferences.getInstance();
    final active = {
      for (final entry in tweaks.entries)
        if (entry.value.isNotEmpty) entry.key: entry.value,
    };
    await prefs.setString(
      'picture_tweaks',
      active.isEmpty ? '' : jsonEncode(active),
    );
    if (!mounted) return;
    setState(() => _pictureTweaks = tweaks);
  }

  /// Harbor bridge: setVideoEq + PICTURE_TEMPLATES patches, mpv keys 1:1.
  Future<void> _applyPictureTweaks(Map<String, String> tweaks) async {
    try {
      for (final key in _harborPictureKeys) {
        final raw = tweaks[key] ?? '';
        final value = raw.isEmpty ? '0' : raw;
        await _nativePlayer.setProperty(key, value);
      }
    } catch (_) {}
  }

  /// Harbor use-video-fill MODES. On the native mediacodec_embed surface the
  /// mpv panscan / aspect-override properties are ignored, so the presets
  /// scale the SurfaceView itself instead (fit / fill / stretch / fixed ratio).
  Future<void> _applyCropMode(String modeId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('crop_mode', modeId);
      if (!mounted) return;
      setState(() => _cropMode = modeId);
      if (_useNativeAndroidSurface) {
        String mode;
        double? ratio;
        switch (modeId) {
          case 'fill':
            mode = 'fill';
            ratio = _nativeVideoAspectRatio;
          case 'stretch':
            mode = 'stretch';
          case '16:9':
            mode = 'ratio';
            ratio = 16 / 9;
          case '4:3':
            mode = 'ratio';
            ratio = 4 / 3;
          case '21:9':
            mode = 'ratio';
            ratio = 21 / 9;
          case '1.85:1':
            mode = 'ratio';
            ratio = 1.85;
          case 'original':
            mode = 'ratio';
            ratio = 2.39;
          default:
            mode = 'fit';
        }
        await PlayerPageState._mpvSurfaceChannel.invokeMethod<void>('setSurfaceScaleMode', {
          'mode': mode,
          if (ratio != null) 'ratio': ratio,
        });
        return;
      }
      var panscan = '0';
      var aspect = '-1';
      var keepaspect = 'yes';
      switch (modeId) {
        case 'fill':
          panscan = '1';
        case 'stretch':
          keepaspect = 'no';
        case '16:9':
          aspect = '16:9';
        case '4:3':
          aspect = '4:3';
        case '21:9':
          aspect = '21:9';
        case '1.85:1':
          aspect = '1.85:1';
        case 'original':
          aspect = '2.39:1';
      }
      await _nativePlayer.setProperty('panscan', panscan);
      await _nativePlayer.setProperty('video-aspect-override', aspect);
      await _nativePlayer.setProperty('keepaspect', keepaspect);
    } catch (_) {}
  }

  void _onChapterMarksToggle(bool enabled) {
    unawaited(
      SharedPreferences.getInstance().then(
        (prefs) => prefs.setBool('seek_bar_chapters', enabled),
      ),
    );
    setState(() => _chapterMarksEnabled = enabled);
    _skipChapterMarks.value = enabled
        ? _skipChapters
              .map((chapter) => chapter.startSec)
              .toList(growable: false)
        : const <double>[];
  }

  _HarborToolEnv get _harborToolEnv => _HarborToolEnv(
    playback: _playback,
    chapters: _skipChapters,
    chapterMarksEnabled: _chapterMarksEnabled,
    onChapterMarksToggle: _onChapterMarksToggle,
    fmtTime: _time,
    seek: _seek,
    loadPrefs: _loadToolPrefsMap,
    persistPictureTweaks: _persistPictureTweaks,
    applyPictureTweaks: _applyPictureTweaks,
    applyCropMode: _applyCropMode,
    setEnhancedHdrToSdr: _setEnhancedHdrToSdr,
    nativeSurface: _useNativeAndroidSurface,
  );

  Future<void> _showPictureMenu() =>
      showHarborPictureMenu(context, _harborToolEnv);

  Future<void> _showChapterMenu() =>
      showHarborChapterMenu(context, _harborToolEnv);

  void _toggleStatsOverlay() =>
      setState(() => _statsOverlayVisible = !_statsOverlayVisible);

  /// Harbor sub-sync store open(): seed the bar from the live mpv delay.
  Future<void> _openSubSyncBar() async {
    var current = 0.0;
    try {
      final raw = await _nativePlayer.getProperty('sub-delay');
      current = double.tryParse(raw.trim()) ?? 0.0;
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _subtitleDelaySec = current;
      _subtitleDelayInitialSec = current;
      _subSyncOpen = true;
      _controlsVisible = true;
    });
    _scheduleHide();
  }

  void _onSubtitleDelay(double seconds) {
    setState(() => _subtitleDelaySec = seconds);
    unawaited(
      _nativePlayer
          .setProperty('sub-delay', seconds.toString())
          .catchError((_) {}),
    );
  }

  void _closeSubSyncBar() {
    if (!mounted) return;
    setState(() => _subSyncOpen = false);
    if (_returnToSettingsPanelAfterSubSync) {
      _returnToSettingsPanelAfterSubSync = false;
      unawaited(_showPlayerSettingsPanel());
    }
  }
}
