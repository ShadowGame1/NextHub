part of 'player.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Harbor power-user player tools, ported 1:1 from
// Harbor-1.0.3-beta/src/components/player:
//   stats-overlay.tsx · transport/aspect-menu.tsx · transport/chapter-menu.tsx
//   fullscreen-clock.tsx · sub-sync-bar.tsx
// ─────────────────────────────────────────────────────────────────────────────

/// stats-overlay.tsx — the mpv property set is identical, polled every second.
class _HarborMpvStats {
  double? videoBitrate;
  double? audioBitrate;
  double? frameDropDecoder;
  double? frameDropOutput;
  double? estimatedFps;
  String? videoCodec;
  String? audioCodec;
  String? hwdec;
  double? containerFps;
  double? cacheBufferingState;
  bool? muted;
}

class _PlayerStatsOverlay extends StatefulWidget {
  const _PlayerStatsOverlay({
    required this.player,
    required this.playback,
    required this.landscape,
  });

  final Player player;
  final ValueListenable<_PlaybackUiState> playback;
  final bool landscape;

  @override
  State<_PlayerStatsOverlay> createState() => _PlayerStatsOverlayState();
}

class _PlayerStatsOverlayState extends State<_PlayerStatsOverlay> {
  NativePlayer? _native;
  Timer? _timer;
  _HarborMpvStats _stats = _HarborMpvStats();

  @override
  void initState() {
    super.initState();
    _native = widget.player.platform! as NativePlayer;
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    final native = _native;
    if (native == null) return;
    Future<double?> num(String name) async {
      try {
        final raw = await native.getProperty(name);
        return double.tryParse(raw.trim());
      } catch (_) {
        return null;
      }
    }

    Future<String?> text(String name) async {
      try {
        final raw = await native.getProperty(name);
        final trimmed = raw.trim();
        return trimmed.isEmpty ? null : trimmed;
      } catch (_) {
        return null;
      }
    }

    final numbers = await Future.wait<double?>([
      num('video-bitrate'),
      num('audio-bitrate'),
      num('decoder-frame-drop-count'),
      num('frame-drop-count'),
      num('estimated-vf-fps'),
      num('container-fps'),
      num('cache-buffering-state'),
    ]);
    final texts = await Future.wait<String?>([
      text('video-codec'),
      text('audio-codec'),
      text('hwdec-current'),
      text('mute'),
    ]);
    if (!mounted) return;
    setState(() {
      _stats = _HarborMpvStats()
        ..videoBitrate = numbers[0]
        ..audioBitrate = numbers[1]
        ..frameDropDecoder = numbers[2]
        ..frameDropOutput = numbers[3]
        ..estimatedFps = numbers[4]
        ..containerFps = numbers[5]
        ..cacheBufferingState = numbers[6]
        ..videoCodec = texts[0]
        ..audioCodec = texts[1]
        ..hwdec = texts[2]
        ..muted = texts[3] == 'true';
    });
  }

  static String _formatBitrate(double bps) {
    if (bps >= 1000000) return '${(bps / 1000000).toStringAsFixed(2)} Mbps';
    if (bps >= 1000) return '${(bps / 1000).toStringAsFixed(0)} kbps';
    return '${bps.toStringAsFixed(0)} bps';
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.playback.value;
    final video = widget.player.state.videoParams;
    final audioTrack = state.audioTracks
        .where((track) => track.selected)
        .firstOrNull;
    final subTrack = state.subtitleTracks
        .where((track) => track.selected)
        .firstOrNull;
    final stats = _stats;
    final fps = stats.estimatedFps ?? stats.containerFps;
    final rows = <MapEntry<String, String>>[
      const MapEntry('Engine', 'libmpv'),
      MapEntry(
        'Resolution',
        video.w != null && video.h != null ? '${video.w}×${video.h}' : '—',
      ),
      if (fps != null) MapEntry('Frame rate', '${fps.toStringAsFixed(2)} fps'),
      if (stats.videoCodec != null)
        MapEntry('Video codec', stats.videoCodec!),
      if (stats.audioCodec != null)
        MapEntry('Audio codec', stats.audioCodec!),
      if (stats.hwdec != null) MapEntry('HW decode', stats.hwdec!),
      if (stats.videoBitrate != null)
        MapEntry('Video bitrate', _formatBitrate(stats.videoBitrate!)),
      if (stats.audioBitrate != null)
        MapEntry('Audio bitrate', _formatBitrate(stats.audioBitrate!)),
      if (stats.frameDropDecoder != null || stats.frameDropOutput != null)
        MapEntry(
          'Dropped (decode / vo)',
          '${stats.frameDropDecoder?.toStringAsFixed(0) ?? '—'} / '
              '${stats.frameDropOutput?.toStringAsFixed(0) ?? '—'}',
        ),
      if (stats.cacheBufferingState != null)
        MapEntry(
          'Cache buffering',
          '${stats.cacheBufferingState!.toStringAsFixed(0)}%',
        ),
      MapEntry(
        'Audio track',
        audioTrack == null
            ? '—'
            : (audioTrack.title.isNotEmpty
                  ? audioTrack.title
                  : audioTrack.language.isNotEmpty
                  ? audioTrack.language
                  : 'track ${audioTrack.id}'),
      ),
      MapEntry(
        'Subtitle track',
        subTrack == null
            ? 'Off'
            : (subTrack.title.isNotEmpty
                  ? subTrack.title
                  : subTrack.language.isNotEmpty
                  ? subTrack.language
                  : 'track ${subTrack.id}'),
      ),
      MapEntry('Speed', '${widget.player.state.rate.toStringAsFixed(2)}×'),
      MapEntry(
        'Volume',
        '${widget.player.state.volume.round()}%'
            '${stats.muted == true ? ' · muted' : ''}',
      ),
    ];
    final screenH = MediaQuery.sizeOf(context).height;
    final top = widget.landscape ? 96.0 : 132.0;
    final bottomInset = widget.landscape ? 120.0 : 170.0;
    return Positioned(
      top: top,
      left: 24,
      child: IgnorePointer(
        child: Container(
          width: 320,
          constraints: BoxConstraints(
            maxHeight: (screenH - top - bottomInset).clamp(180.0, 480.0),
          ),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xD90D0F14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .55),
                blurRadius: 50,
                offset: const Offset(0, 18),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Playback stats'.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                    color: Colors.white.withValues(alpha: .45),
                  ),
                ),
                const SizedBox(height: 8),
                for (final row in rows) ...[
                  const SizedBox(height: 2),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          row.key,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: .55),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Flexible(
                        child: Text(
                          row.value,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: Colors.white.withValues(alpha: .88),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// sub-sync-bar.tsx — identical step buttons, live value display, Done/X row.
class _HarborSubSyncBar extends StatefulWidget {
  const _HarborSubSyncBar({
    required this.delaySec,
    required this.initialDelaySec,
    required this.onDelay,
    required this.onClose,
    required this.landscape,
  });

  final double delaySec;
  final double initialDelaySec;
  final ValueChanged<double> onDelay;
  final VoidCallback onClose;
  final bool landscape;

  @override
  State<_HarborSubSyncBar> createState() => _HarborSubSyncBarState();
}

class _HarborSubSyncBarState extends State<_HarborSubSyncBar> {
  static const _idle = Duration(seconds: 12);
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    _bump();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }

  void _bump() {
    _idleTimer?.cancel();
    _idleTimer = Timer(_idle, () {
      if (mounted) widget.onClose();
    });
  }

  static double _round(double v) => (v * 100).roundToDouble() / 100;

  Widget _step(String label, double delta, {bool wide = false}) => InkWell(
    onTap: () {
      _bump();
      widget.onDelay(_round(widget.delaySec + delta));
    },
    borderRadius: BorderRadius.circular(6),
    child: Container(
      width: wide ? 56 : 48,
      height: 36,
      alignment: Alignment.center,
      child: Text(
        label,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: Colors.white.withValues(alpha: .62),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final dirty = _round(widget.delaySec) != _round(widget.initialDelaySec);
    final nonZero = widget.delaySec != 0;
    return Positioned(
      top: widget.landscape ? 64 : 96,
      left: 0,
      right: 0,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: heldMenuFill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: heldMenuRim, width: .5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .30),
                blurRadius: 48,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: raisedColor,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    _step('−0.5s', -0.5, wide: true),
                    _step('−0.1s', -0.1),
                    Container(
                      width: 96,
                      height: 40,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: raisedColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Center(
                            child: Text(
                              '${widget.delaySec >= 0 ? '+' : ''}${_round(widget.delaySec).toStringAsFixed(2)}s',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: nonZero
                                    ? cyanColor
                                    : Colors.white.withValues(alpha: .38),
                              ),
                            ),
                          ),
                          if (nonZero)
                            Positioned(
                              right: -2,
                              top: -2,
                              child: InkWell(
                                onTap: () {
                                  _bump();
                                  widget.onDelay(0);
                                },
                                customBorder: const CircleBorder(),
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                    color: raisedColor,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const HarborIcon(
                                    HarborIcons.restart_alt_rounded,
                                    size: 10,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _step('+0.1s', 0.1),
                    _step('+0.5s', 0.5, wide: true),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (dirty)
                InkWell(
                  onTap: () {
                    _bump();
                    widget.onDelay(widget.initialDelaySec);
                  },
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: raisedColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const HarborIcon(
                      HarborIcons.restart_alt_rounded,
                      size: 16,
                      color: Colors.white70,
                    ),
                  ),
                ),
              InkWell(
                onTap: widget.onClose,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: cyanColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      HarborIcon(HarborIcons.check_rounded, size: 16, color: Colors.black),
                      SizedBox(width: 6),
                      Text(
                        'Done',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: widget.onClose,
                customBorder: const CircleBorder(),
                child: Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  child: const HarborIcon(
                    HarborIcons.close_rounded,
                    size: 18,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Harbor crop modes (use-video-fill.tsx MODES minus zoom) — 1:1 ids.
const List<MapEntry<String, String>> _harborCropPresets = [
  MapEntry('fit', 'Fit'),
  MapEntry('fill', 'Fill'),
  MapEntry('stretch', 'Stretch'),
  MapEntry('16:9', '16:9'),
  MapEntry('4:3', '4:3'),
  MapEntry('21:9', '21:9'),
  MapEntry('1.85:1', '1.85:1'),
  MapEntry('original', '2.39:1'),
];

/// Harbor picture templates (mpv-panel/dials.tsx PICTURE_TEMPLATES) — 1:1.
const List<MapEntry<String, Map<String, String>>> _harborPictureTemplates = [
  MapEntry('Brighten dark movies', {'gamma': '12', 'brightness': '4'}),
  MapEntry('Punchier color', {'saturation': '15', 'contrast': '8'}),
  MapEntry('Easy on the eyes', {
    'brightness': '-4',
    'gamma': '-6',
    'saturation': '-5',
  }),
  MapEntry('Crisp (anime & cartoons)', {'sharpen': '0.6', 'saturation': '8'}),
];

const List<String> _harborPictureKeys = [
  'brightness',
  'contrast',
  'saturation',
  'gamma',
  'sharpen',
];

/// Shared access to player-page state for the Harbor tool dialogs.
class _HarborToolEnv {
  const _HarborToolEnv({
    required this.playback,
    required this.chapters,
    required this.chapterMarksEnabled,
    required this.onChapterMarksToggle,
    required this.fmtTime,
    required this.seek,
    required this.loadPrefs,
    required this.persistPictureTweaks,
    required this.applyPictureTweaks,
    required this.applyCropMode,
    required this.setEnhancedHdrToSdr,
    required this.nativeSurface,
  });

  final ValueListenable<_PlaybackUiState> playback;
  final List<SkipChapter> chapters;
  final bool chapterMarksEnabled;
  final ValueChanged<bool> onChapterMarksToggle;
  final String Function(Duration) fmtTime;
  final Future<void> Function(Duration) seek;
  final Future<Map<String, dynamic>> Function() loadPrefs;
  final Future<void> Function(Map<String, String>) persistPictureTweaks;
  final Future<void> Function(Map<String, String>) applyPictureTweaks;
  final Future<void> Function(String) applyCropMode;
  final Future<void> Function(bool) setEnhancedHdrToSdr;
  final bool nativeSurface;
}

/// transport/aspect-menu.tsx — the Picture menu, rebuilt with the subtitle
/// picker's visual language: header, filter-tab section tabs, pill presets,
/// and variant-style aspect ratio rows.
Future<void> showHarborPictureMenu(
  BuildContext context,
  _HarborToolEnv env,
) async {
  final storage = await env.loadPrefs();
  var tweaks = <String, String>{
    for (final key in _harborPictureKeys)
      key: (storage['picture_tweaks'] as Map<String, dynamic>?)?[key]
              ?.toString() ??
          '',
  };
  var cropMode = (storage['crop_mode'] as String?) ?? 'fit';
  var section = 'eq';
  if (!context.mounted) return;
  final size = MediaQuery.sizeOf(context);
  final isWide = size.width >= 720;
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) {
        Widget pictureTab(String label, String id, VoidCallback onTap) =>
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Material(
                color: section == id
                    ? cyanColor.withValues(alpha: .15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(99),
                child: InkWell(
                  onTap: onTap,
                  borderRadius: BorderRadius.circular(99),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: section == id
                            ? cyanColor.withValues(alpha: .30)
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: section == id
                            ? cyanColor
                            : Colors.white.withValues(alpha: .55),
                      ),
                    ),
                  ),
                ),
              ),
            );

        Widget presetPill(String label, Map<String, String> patch) {
          final selected =
              _harborPictureKeys.every(
                (key) => (patch[key] ?? '') == (tweaks[key] ?? ''),
              ) &&
              _harborPictureKeys.any((key) => (patch[key] ?? '').isNotEmpty);
          return Padding(
            padding: const EdgeInsets.only(right: 6, bottom: 6),
            child: Material(
              color: selected
                  ? cyanColor.withValues(alpha: .15)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
              child: InkWell(
                onTap: () {
                  tweaks = {
                    for (final key in _harborPictureKeys)
                      key: patch[key] ?? '',
                  };
                  unawaited(env.persistPictureTweaks(tweaks));
                  unawaited(env.applyPictureTweaks(tweaks));
                  setDialogState(() {});
                },
                borderRadius: BorderRadius.circular(99),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: selected
                          ? Colors.white.withValues(alpha: .12)
                          : Colors.white.withValues(alpha: .10),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? cyanColor
                          : Colors.white.withValues(alpha: .60),
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        Widget aspectRow(String label, String id, {String? trailing}) {
          final selected = cropMode == id;
          return Padding(
            padding: const EdgeInsets.fromLTRB(6, 1, 6, 1),
            child: Material(
              color: selected
                  ? cyanColor.withValues(alpha: .12)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                onTap: () {
                  cropMode = id;
                  unawaited(env.applyCropMode(cropMode));
                  setDialogState(() {});
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? cyanColor.withValues(alpha: .30)
                          : Colors.transparent,
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: selected
                              ? cyanColor
                              : Colors.white.withValues(alpha: .10),
                          shape: BoxShape.circle,
                        ),
                        child: selected
                            ? const HarborIcon(
                                HarborIcons.check_rounded,
                                size: 10,
                                color: Colors.white,
                              )
                            : null,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      if (trailing != null)
                        Text(
                          trailing,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                            color: Colors.white.withValues(alpha: .32),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final eqPane = ListView(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
          children: [
            if (env.nativeSurface)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                child: Text(
                  'Picture EQ needs the embedded renderer — on the native HDR '
                  'surface only Aspect ratio applies.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Colors.white.withValues(alpha: .45),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
              child: Text(
                'PRESETS',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: Colors.white.withValues(alpha: .32),
                ),
              ),
            ),
            Wrap(
              children: [
                for (final template in _harborPictureTemplates)
                  presetPill(template.key, template.value),
              ],
            ),
            for (final key in _harborPictureKeys)
              _harborTweakSlider(
                mpvKey: key,
                tweaks: tweaks,
                onChanged: (value) {
                  tweaks[key] = value == null
                      ? ''
                      : (key == 'sharpen'
                            ? value.toStringAsFixed(2)
                            : value.round().toString());
                  unawaited(env.persistPictureTweaks(tweaks));
                  unawaited(env.applyPictureTweaks(tweaks));
                  setDialogState(() {});
                },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
              child: ValueListenableBuilder<bool>(
                valueListenable: enhancedHdrToSdrNotifier,
                builder: (context, enabled, _) => SwitchListTile(
                  contentPadding: const EdgeInsets.fromLTRB(6, 0, 6, 0),
                  dense: true,
                  value: enabled,
                  onChanged: isPocoDeviceNotifier.value
                      ? null
                      : (value) async {
                          await env.setEnhancedHdrToSdr(value);
                          if (dialogContext.mounted) {
                            setDialogState(() {});
                          }
                        },
                  activeTrackColor: cyanColor,
                  secondary: HarborIcon(
                    HarborIcons.hdr_auto_rounded,
                    color: enabled
                        ? cyanColor
                        : Colors.white.withValues(alpha: .70),
                  ),
                  title: const Text(
                    'BT.2446a tone mapping',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    isPocoDeviceNotifier.value
                        ? 'Disabled here to preserve native HDR playback.'
                        : 'Use libplacebo for HDR-to-SDR conversion.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: .45),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );

        final aspectPane = ListView(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
              child: Text(
                'ASPECT RATIO',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                  color: Colors.white.withValues(alpha: .32),
                ),
              ),
            ),
            for (final preset in _harborCropPresets)
              aspectRow(
                preset.value,
                preset.key,
                trailing: preset.key == 'fit' ? 'DEFAULT' : null,
              ),
          ],
        );

        return subtitlePopupSurface(
          context,
          heightFactor: isWide ? .84 : .78,
          maxHeight: 720,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                child: Row(
                  children: [
                    const Text(
                      'Picture',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: 'Reset picture settings',
                      onPressed: () {
                        tweaks = {
                          for (final key in _harborPictureKeys) key: '',
                        };
                        unawaited(env.persistPictureTweaks(tweaks));
                        unawaited(env.applyPictureTweaks(tweaks));
                        setDialogState(() {});
                      },
                      icon: HarborIcon(
                        HarborIcons.restart_alt_rounded,
                        size: 18,
                        color: _harborPictureKeys.any(
                              (key) =>
                                  tweaks[key] != null &&
                                  tweaks[key]!.isNotEmpty,
                            )
                            ? cyanColor
                            : Colors.white.withValues(alpha: .55),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: HarborIcon(
                        HarborIcons.close_rounded,
                        size: 18,
                        color: Colors.white.withValues(alpha: .55),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: Colors.white.withValues(alpha: .07),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 7),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: Colors.white.withValues(alpha: .06),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    pictureTab('Picture EQ', 'eq', () {
                      section = 'eq';
                      setDialogState(() {});
                    }),
                    pictureTab('Aspect ratio', 'aspect', () {
                      section = 'aspect';
                      setDialogState(() {});
                    }),
                  ],
                ),
              ),
              Expanded(
                child: section == 'aspect' ? aspectPane : eqPane,
              ),
            ],
          ),
        );
      },
    ),
  );
}

Widget _harborTweakSlider({
  required String mpvKey,
  required Map<String, String> tweaks,
  required ValueChanged<double?> onChanged,
}) {
  final labels = {
    'brightness': 'Brightness',
    'contrast': 'Contrast',
    'saturation': 'Saturation',
    'gamma': 'Gamma',
    'sharpen': 'Sharpen',
  };
  final min = mpvKey == 'sharpen' ? 0.0 : -50.0;
  final max = mpvKey == 'sharpen' ? 2.0 : 50.0;
  const def = 0.0;
  final raw = tweaks[mpvKey];
  final active = raw != null && raw.isNotEmpty;
  final value = active ? (double.tryParse(raw) ?? def) : def;
  final valueText = active
      ? (mpvKey == 'sharpen' ? value.toStringAsFixed(2) : value.round().toString())
      : '0';
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                labels[mpvKey]!,
                style: TextStyle(
                  fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                  color: active ? Colors.white : Colors.white.withValues(alpha: .70),
                ),
              ),
            ),
            Text(valueText, style: TextStyle(color: cyanColor, fontSize: 12)),
            if (active)
              InkWell(
                onTap: () => onChanged(null),
                customBorder: const CircleBorder(),
                child: const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: HarborIcon(
                    HarborIcons.restart_alt_rounded,
                    size: 14,
                    color: Colors.white38,
                  ),
                ),
              ),
          ],
        ),
      ),
      Slider(
        value: value.clamp(min, max).toDouble(),
        min: min,
        max: max,
        divisions: mpvKey == 'sharpen' ? 40 : 100,
        activeColor: cyanColor,
        onChanged: (next) => onChanged(next),
      ),
    ],
  );
}

/// transport/chapter-menu.tsx — header, seekbar-marks toggle, numbered rows.
Future<void> showHarborChapterMenu(
  BuildContext context,
  _HarborToolEnv env,
) async {
  final ordered = [...env.chapters]
    ..sort((a, b) => a.startSec.compareTo(b.startSec));
  if (ordered.isEmpty) return;
  var showMarks = env.chapterMarksEnabled;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black54,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setDialogState) => subtitlePopupSurface(
        context,
        heightFactor: .7,
        maxHeight: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
              child: Row(
                children: [
                  const Text(
                    'Chapters',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${ordered.length}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.white.withValues(alpha: .40),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(dialogContext),
                    icon: const HarborIcon(HarborIcons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
            InkWell(
              onTap: () {
                showMarks = !showMarks;
                env.onChapterMarksToggle(showMarks);
                setDialogState(() {});
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.white12)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Show chapter marks on seekbar',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Colors.white.withValues(alpha: .60),
                        ),
                      ),
                    ),
                    Container(
                      width: 32,
                      height: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      decoration: BoxDecoration(
                        color: showMarks ? cyanColor : Colors.white24,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: showMarks
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: showMarks
                              ? const Color(0xFF0B0D12)
                              : Colors.white70,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: ValueListenableBuilder<_PlaybackUiState>(
                  valueListenable: env.playback,
                  builder: (context, state, _) {
                    final positionSec = state.position.inMilliseconds / 1000.0;
                    var activeIndex = -1;
                    for (var i = 0; i < ordered.length; i++) {
                      if (ordered[i].startSec <= positionSec + 0.25) {
                        activeIndex = i;
                      }
                    }
                    return Column(
                      children: [
                        for (var index = 0; index < ordered.length; index++)
                          Builder(
                            builder: (context) {
                              final isCurrent = index == activeIndex;
                              final chapter = ordered[index];
                              return InkWell(
                                onTap: () {
                                  Navigator.pop(dialogContext);
                                  unawaited(
                                    env.seek(
                                      Duration(
                                        milliseconds:
                                            (chapter.startSec * 1000).round(),
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? raisedColor
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 16,
                                        height: 16,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: isCurrent
                                              ? cyanColor
                                              : raisedColor,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          '${index + 1}',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: isCurrent
                                                ? const Color(0xFF0B0D12)
                                                : Colors.white54,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          chapter.title.isEmpty
                                              ? 'Chapter ${index + 1}'
                                              : chapter.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: isCurrent
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                            color: isCurrent
                                                ? Colors.white
                                                : Colors.white.withValues(
                                                    alpha: .60,
                                                  ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        env.fmtTime(
                                          Duration(
                                            milliseconds:
                                                (chapter.startSec * 1000)
                                                    .round(),
                                          ),
                                        ),
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: Colors.white.withValues(
                                            alpha: .40,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
