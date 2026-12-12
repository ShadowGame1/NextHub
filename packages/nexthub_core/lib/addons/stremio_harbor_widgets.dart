part of 'addons.dart';

// Harbor stream-picker widgets: cinematic loader, resume card, badges, layout settings.

/// Harbor CinematicLoader: the show's logo (or title) pulsing over
/// "SEARCHING STREAMS" while the addon pipeline runs.
class HarborCinematicLoader extends StatefulWidget {
  const HarborCinematicLoader({required this.item, this.logoUrl});

  final MediaItem item;
  final String? logoUrl;

  @override
  State<HarborCinematicLoader> createState() => _HarborCinematicLoaderState();
}

class _HarborCinematicLoaderState extends State<HarborCinematicLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasLogo = widget.logoUrl?.isNotEmpty == true;
    return FadeTransition(
      opacity: Tween<double>(
        begin: .45,
        end: .95,
      ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 20),
        child: Column(
          children: [
            SizedBox(
              height: 120,
              child: Center(
                child: hasLogo
                    ? Image.network(
                        widget.logoUrl!,
                        height: 110,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Text(
                          widget.item.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.5,
                            color: Colors.white,
                          ),
                        ),
                      )
                    : Text(
                        widget.item.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.5,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'SEARCHING STREAMS',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: 5,
                color: Colors.white38,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum HarborResumeDecision { resume, startOver }

class _HarborResumeCard extends StatelessWidget {
  const _HarborResumeCard({required this.item, required this.entry});

  final MediaItem item;
  final WatchProgressEntry entry;

  String _clock(int seconds) {
    final duration = Duration(seconds: seconds);
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);
    final secs = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) return '$hours:${minutes.toString().padLeft(2, '0')}:$secs';
    return '$minutes:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final fraction = entry.progress.clamp(0.0, 1.0);
    final accent = appPaletteNotifier.value.accent;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: HeldMenuSurface(
          radius: 22,
          child: Container(
            width: 430,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PICK UP WHERE YOU LEFT OFF',
                  style: TextStyle(
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 2.2,
                    color: Colors.white.withValues(alpha: .5),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.2,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${_clock(entry.positionSeconds)} of '
                  '${entry.durationSeconds > 0 ? _clock(entry.durationSeconds) : '?'} '
                  'watched (${(fraction * 100).round()}%).',
                  style: TextStyle(
                    fontFamily: 'ThmanyahSerifText',
                    decoration: TextDecoration.none,
                    color: Colors.white.withValues(alpha: .72),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: Container(
                    height: 3,
                    color: Colors.white.withValues(alpha: .14),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: fraction,
                      child: Container(color: accent),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: BouncyButton(
                        onTap: () =>
                            Navigator.pop(context, HarborResumeDecision.resume),
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            color: accent,
                            borderRadius: BorderRadius.circular(23),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const HarborIcon(
                                HarborIcons.play_arrow_rounded,
                                color: Colors.black,
                                size: 18,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Resume from ${_clock(entry.positionSeconds)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'ThmanyahSerifText',
                                    decoration: TextDecoration.none,
                                    color: Colors.black,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: BouncyButton(
                        onTap: () => Navigator.pop(
                          context,
                          HarborResumeDecision.startOver,
                        ),
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(23),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: .32),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              HarborIcon(
                                HarborIcons.restart_alt_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                              const SizedBox(width: 6),
                              const Flexible(
                                child: Text(
                                  'Start Over',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'ThmanyahSerifText',
                                    decoration: TextDecoration.none,
                                    color: Colors.white,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Harbor badge strip computed from plain text (filename based) — reused
/// wherever the app displays a source/file: pickers, file panels, downloads.
class HarborTextBadgeStrip extends StatelessWidget {
  const HarborTextBadgeStrip({this.text, this.size = 'sm', this.take = 8});

  final String? text;
  final String size;
  final int take;

  @override
  Widget build(BuildContext context) {
    final badges = text == null ? const <String>[] : harborTextBadges(text!);
    if (badges.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (final badge in badges.take(take))
          HarborFormatBadge(badge, size: size),
      ],
    );
  }
}

class HarborAddonLogo extends StatelessWidget {
  const HarborAddonLogo({
    required this.addonId,
    required this.addonName,
    this.size = 36,
    super.key,
  });

  final String addonId;
  final String addonName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = harborAddonLogoAsset(addonId, addonName);
    final radius = BorderRadius.circular((size * .22).clamp(4, 22));
    if (asset != null) {
      return ClipRRect(
        borderRadius: radius,
        child: HarborLogo(asset, folder: 'addon-logos', size: size),
      );
    }
    // Harbor's fallback: a flat palette gradient, the add-on's initial.
    final key = (addonId + addonName).toLowerCase();
    final palette =
        _harborAddonLogoPalette[key.hashCode.abs() %
            _harborAddonLogoPalette.length];
    final initial = addonName.trim().isEmpty
        ? '?'
        : addonName.trim()[0].toUpperCase();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette,
        ),
      ),
      child: Center(
        child: Text(
          initial,
          style: TextStyle(
            inherit: false,
            fontSize: size * .44,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class HarborFormatBadge extends StatelessWidget {
  const HarborFormatBadge(this.kind, {this.size = 'md'});

  static const Map<String, String> assets = {
    '8k': 'assets/badges/8k.png',
    '4k-uhd': 'assets/badges/4k_uhd.webp',
    'uhd': 'assets/badges/uhd.png',
    '2k-qhd': 'assets/badges/2k_qhd.png',
    '1080p': 'assets/badges/1080p_fhd.webp',
    '1080i': 'assets/badges/1080i.png',
    '720p': 'assets/badges/720p_hd.webp',
    '576p': 'assets/badges/576p_pal.png',
    '480p': 'assets/badges/480p.png',
    '360p': 'assets/badges/360p_240p.png',
    'hd': 'assets/badges/hd.webp',
    'sd': 'assets/badges/sd.png',
    'dvd': 'assets/badges/dvd.webp',
    '3d': 'assets/badges/3d.webp',
    'imax': 'assets/badges/imax.png',
    'bluray': 'assets/badges/bluray.png',
    'remux': 'assets/badges/remux.png',
    'webdl': 'assets/badges/webdl.png',
    'webrip': 'assets/badges/webrip.png',
    'hdtv': 'assets/badges/hdtv.png',
    'dvb': 'assets/badges/dvb.png',
    'hevc': 'assets/badges/hevc.png',
    'av1': 'assets/badges/av1.png',
    'hdr': 'assets/badges/hdr.webp',
    'hdr10': 'assets/badges/hdr10.png',
    'hdr10-plus': 'assets/badges/hdr10plus.webp',
    'dv': 'assets/badges/dv.webp',
    'hlg': 'assets/badges/hlg.png',
    'sdr': 'assets/badges/sdr.png',
    'atmos': 'assets/badges/atmos.webp',
    'atmos-912': 'assets/badges/atmos_912.png',
    'truehd': 'assets/badges/truehd.webp',
    'dts-hd': 'assets/badges/dtshd.webp',
    'dts-hd-ma': 'assets/badges/dtshd_ma.png',
    'dts-x': 'assets/badges/dtsx.webp',
    'dts': 'assets/badges/dts.png',
    'dd': 'assets/badges/dd.png',
    'ddp': 'assets/badges/ddplus.png',
    'ac3': 'assets/badges/ac3.png',
    'eac3': 'assets/badges/eac3.png',
    'aac': 'assets/badges/aac.png',
    'flac': 'assets/badges/flac.png',
    'mp3': 'assets/badges/mp3.png',
    'opus': 'assets/badges/opus.png',
    'pcm': 'assets/badges/pcm.png',
    'lpcm': 'assets/badges/lpcm.png',
    'stereo': 'assets/badges/stereo.webp',
    'mono': 'assets/badges/mono.png',
    '5.1': 'assets/badges/5_1.webp',
    '7.1': 'assets/badges/7_1.webp',
    'cam': 'assets/badges/cam.png',
    'hdcam': 'assets/badges/hdcam.png',
    'telesync': 'assets/badges/telesync.png',
    'hdts': 'assets/badges/hdts.png',
    'telecine': 'assets/badges/telecine.png',
    'scr': 'assets/badges/scr.png',
    'wp': 'assets/badges/wp.png',
    'extended': 'assets/badges/extended.png',
    'remastered': 'assets/badges/remastered.png',
    'repack': 'assets/badges/repack.png',
    'no-label': 'assets/badges/no_label.png',
    'unknown': 'assets/badges/unknown.png',
  };

  static const Map<String, (double, double)> _sizes = {
    'xs': (24, 16),
    'sm': (30, 22),
    'md': (42, 32),
    'lg': (60, 45),
  };

  final String kind;
  final String size;

  @override
  Widget build(BuildContext context) {
    final asset = assets[kind];
    final (maxWidth, maxHeight) = _sizes[size] ?? _sizes['md']!;
    if (asset == null) {
      return _harborTextChipFallback(kind, maxWidth: maxWidth);
    }
    return Tooltip(
      message: kind.replaceAll('-', ' ').toUpperCase(),
      child: Image.asset(
        asset,
        height: maxHeight * .8,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            _harborTextChipFallback(kind, maxWidth: maxWidth),
      ),
    );
  }
}

/// Settings tile: pick the source picker layout (Harbor ↔ Stremio).
/// Harbor settings/streaming-sources-panel filters-tab: the stream safety
/// filter level picker (Strict — Default / Balanced / Off), 1:1 labels.
class StreamFilterLevelSettings extends StatelessWidget {
  const StreamFilterLevelSettings();

  static const String _title = 'Stream safety filter';
  static const String _subtitle =
      'Choose which addon results appear when you pick a stream.';

  static const List<(String, String, String)> _options = [
    (
      'strict',
      'Strict',
      'Hide suspicious files, mismatched releases, likely camera recordings and trailers. Also check file sizes and season packs.',
    ),
    (
      'balanced',
      'Balanced',
      'Keep the suspicious-file and release checks, but allow more results, including larger files and season packs.',
    ),
    (
      'off',
      'Off',
      'Show all results returned by addons, including releases that do not match or may be suspicious.',
    ),
  ];

  Future<void> _set(String level) async {
    streamFilterLevelNotifier.value = level;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('stream_filter_level', level);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: streamFilterLevelNotifier,
      builder: (context, level, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          settingsGroupLabel('STREAM SAFETY FILTER'),
          const SizedBox(height: 8),
          settingsSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _subtitle,
                  style: const TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 10),
                for (final (id, label, description) in _options) ...[
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => unawaited(_set(id)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          HarborIcon(
                            level == id
                                ? HarborIcons.radio_button_checked_rounded
                                : HarborIcons.radio_button_off_rounded,
                            size: 18,
                            color: level == id ? cyanColor : Colors.white38,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  textBaseline: TextBaseline.alphabetic,
                                  children: [
                                    Text(
                                      label,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (id == 'strict') ...[
                                      const SizedBox(width: 8),
                                      Text(
                                        'Default',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: Colors.white.withValues(
                                            alpha: .45,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  description,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (id != 'off') const SizedBox(height: 2),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SourcePickerLayoutSettings extends StatelessWidget {
  const SourcePickerLayoutSettings();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: _pickerLayoutNotifier,
      builder: (context, layout, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          settingsGroupLabel('SOURCE PICKER'),
          const SizedBox(height: 8),
          settingsSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Picker layout',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 3),
                const Text(
                  'Harbor: best source, quality tiers and an "All sources" drawer. Stremio: a dropdown per add-on with filter menus and wide source rows. Nexthub: the Harbor best pick and quality tiers on top of the Stremio filterable list.',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final option in const [
                      ('harbor', 'Harbor'),
                      ('stremio', 'Stremio'),
                      ('nexthub', 'Nexthub'),
                    ])
                      ChoiceChip(
                        label: Text(option.$2),
                        selected: layout == option.$1,
                        onSelected: (_) =>
                            unawaited(setSourcePickerLayout(option.$1)),
                        selectedColor: cyanColor.withValues(alpha: .25),
                        labelStyle: TextStyle(
                          color: layout == option.$1
                              ? Colors.white
                              : Colors.white70,
                          fontWeight: layout == option.$1
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                        side: BorderSide(
                          color: layout == option.$1
                              ? cyanColor
                              : Colors.white24,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
