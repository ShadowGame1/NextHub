part of 'player.dart';

// Full-screen player overlays: the controls overlay, settings panel,
// torrent stats capsule, stream-preparing/error overlays, skip pills
// and the Up Next card.

class _PlayerControlsOverlay extends StatelessWidget {
  const _PlayerControlsOverlay({
    required this.item,
    required this.logoUrl,
    required this.certification,
    required this.playback,
    required this.controlsVisible,
    required this.clockNow,
    required this.torrentStats,
    required this.landscape,
    required this.locked,
    required this.onPlayPause,
    required this.onSeekBackward,
    required this.onSeekForward,
    required this.onSeekTo,
    required this.onSwitchSource,
    required this.onSettings,
    required this.onOrientation,
    required this.onBack,
    required this.timeLabel,
    required this.chapterMarks,
    required this.bottomTitle,
    required this.showStats,
    required this.subSyncOpen,
    required this.subtitleDelaySec,
    required this.subtitleDelayInitialSec,
    required this.onSubtitleDelay,
    required this.onSubSyncClose,
    this.player,
  });

  final bool showStats;
  final Player? player;
  final bool subSyncOpen;
  final double subtitleDelaySec;
  final double subtitleDelayInitialSec;
  final ValueChanged<double> onSubtitleDelay;
  final VoidCallback onSubSyncClose;
  final MediaItem item;
  final String? logoUrl;
  final String? certification;
  final ValueListenable<_PlaybackUiState> playback;
  final bool controlsVisible;
  final ValueListenable<DateTime> clockNow;
  final ValueListenable<_TorrentPlaybackStats?> torrentStats;
  final bool landscape;
  final bool locked;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekBackward;
  final VoidCallback onSeekForward;
  final ValueChanged<Duration> onSeekTo;
  final VoidCallback onSwitchSource;
  final VoidCallback onSettings;
  final VoidCallback onOrientation;
  final VoidCallback onBack;
  final String Function(Duration) timeLabel;

  /// Chapter start times (seconds) for Harbor-style seek bar markers.
  final ValueListenable<List<double>> chapterMarks;

  /// Episode / title text shown above the seek bar.
  final String bottomTitle;

  Widget _playerInfoBadge(
    String label,
    Color accent, {
    bool accentOnRight = false,
    String? icon,
    bool compact = false,
  }) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: compact ? 9 : 12,
      vertical: compact ? 6 : 7,
    ),
    decoration: BoxDecoration(
      color: Colors.black45,
      borderRadius: BorderRadius.circular(8),
      border: Border(
        left: accentOnRight
            ? BorderSide.none
            : BorderSide(color: accent, width: compact ? 3 : 4),
        right: accentOnRight
            ? BorderSide(color: accent, width: compact ? 3 : 4)
            : BorderSide.none,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          HarborIcon(icon, size: compact ? 12 : 14, color: Colors.white),
          SizedBox(width: compact ? 5 : 7),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white,
              fontSize: compact ? 11.5 : 13.5,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // --- Harbor power-user tools ---
      // stats-overlay.tsx: absolute start-6 top-20, mono, max-w 320.
      if (showStats && player != null)
        _PlayerStatsOverlay(
          player: player!,
          playback: playback,
          landscape: landscape,
        ),
      // sub-sync-bar.tsx: top center, live ±0.1/±0.5 delay steps.
      if (subSyncOpen)
        _HarborSubSyncBar(
          delaySec: subtitleDelaySec,
          initialDelaySec: subtitleDelayInitialSec,
          onDelay: onSubtitleDelay,
          onClose: onSubSyncClose,
          landscape: landscape,
        ),
      // --- Top: back arrow + compact logo + ghost lock (single line) ---
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Container(
          height: landscape ? 96 : 120,
          padding: EdgeInsets.fromLTRB(
            landscape ? 20 : 16,
            landscape ? 20 : 40,
            landscape ? 8 : 8,
            0,
          ),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.black87, Colors.transparent],
            ),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: onBack,
                icon: const HarborIcon(
                  HarborIcons.arrow_back_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: logoUrl == null
                      ? Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        )
                      : Image.network(
                          logoUrl!,
                          height: landscape ? 20 : 22,
                          fit: BoxFit.contain,
                          alignment: Alignment.centerLeft,
                          // The title holds the slot until the logo's
                          // first frame is really there, then the logo
                          // fades in — the slot never empties out.
                          frameBuilder: (context, child, frame, wasSync) {
                            if (frame == null) {
                              return Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              );
                            }
                            return TweenAnimationBuilder<double>(
                              tween: Tween(
                                begin: wasSync ? 1.0 : 0.0,
                                end: 1.0,
                              ),
                              duration: const Duration(milliseconds: 200),
                              builder: (context, opacity, _) =>
                                  Opacity(opacity: opacity, child: child),
                            );
                          },
                          errorBuilder: (_, _, _) => Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                ),
              ),
              // Landscape only: pills on the logo's line, vertically centered
              // by the Row itself. Portrait uses the row below the logo.
              if (landscape)
                Flexible(
                  child: ValueListenableBuilder<_PlaybackUiState>(
                    valueListenable: playback,
                    builder: (context, state, _) {
                      final compact = !landscape;
                      final pills = <Widget>[
                        if (certification != null && certification!.isNotEmpty)
                          _playerInfoBadge(
                            'Rated $certification',
                            Colors.green,
                            compact: compact,
                          ),
                        if (state.videoBadge.isNotEmpty)
                          _playerInfoBadge(
                            state.videoBadge,
                            cyanColor,
                            accentOnRight: true,
                            compact: compact,
                          ),
                      ];
                      if (pills.isEmpty) return const SizedBox.shrink();
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final pill in pills) ...[
                            if (pill != pills.first) const SizedBox(width: 8),
                            pill,
                          ],
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      // Portrait: pills sit on their own line below the logo - rated badge
      // on the left, audio and video badges grouped on the right.
      if (!landscape)
        Positioned(
          top: 140,
          left: 22,
          right: 22,
          child: ValueListenableBuilder<_PlaybackUiState>(
            valueListenable: playback,
            builder: (context, state, _) {
              final rated = certification != null && certification!.isNotEmpty
                  ? _playerInfoBadge(
                      'Rated $certification',
                      Colors.green,
                      compact: true,
                    )
                  : null;
              final right = <Widget>[
                if (state.videoBadge.isNotEmpty)
                  _playerInfoBadge(
                    state.videoBadge,
                    cyanColor,
                    accentOnRight: true,
                    compact: true,
                  ),
              ];
              final rightRow = Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final pill in right) ...[
                    if (pill != right.first) const SizedBox(width: 8),
                    pill,
                  ],
                ],
              );
              if (rated == null && right.isEmpty) {
                return const SizedBox.shrink();
              }
              return Row(
                children: [
                  if (rated != null) rated,
                  const Spacer(),
                  if (right.isNotEmpty) rightRow,
                ],
              );
            },
          ),
        ),
      if (!locked)
        Positioned(
          top: landscape ? 138 : 196,
          left: landscape ? 32 : 22,
          child: ValueListenableBuilder<_TorrentPlaybackStats?>(
            valueListenable: torrentStats,
            builder: (context, stats, _) => stats == null
                ? const SizedBox.shrink()
                : _TorrentStatsCapsule(stats: stats),
          ),
        ),
      // --- Bottom: title + "Ends at" chip, then transport + seekbar row ---
      if (!locked)
        Positioned(
          left: 20,
          right: 20,
          bottom: landscape ? 14 : 24,
          child: Builder(
            builder: (bottomContext) {
              final narrow = !landscape;
              return _MeasureSize(
                onChange: (size) {
                  final height = size.height;
                  if ((height - bottomControlsHeightNotifier.value).abs() <=
                      0.5) {
                    return;
                  }
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    bottomControlsHeightNotifier.value = height;
                  });
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (narrow)
                      Align(
                        alignment: Alignment.centerRight,
                        child: _EndsAtChip(
                          playback: playback,
                          clockNow: clockNow,
                        ),
                      ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            bottomTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: landscape ? 20 : 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!narrow)
                          _EndsAtChip(playback: playback, clockNow: clockNow),
                        if (narrow) ...[
                          // Narrow screens: the three secondary buttons live on
                          // the episode row so the seek bar keeps its width.
                          IconButton(
                            onPressed: onSwitchSource,
                            tooltip: 'Switch source',
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            color: Colors.white,
                            icon: const HarborIcon(
                              HarborIcons.alt_route_rounded,
                            ),
                          ),
                          IconButton(
                            onPressed: onSettings,
                            tooltip: 'Player settings',
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            icon: HarborIcon(
                              HarborIcons.settings_rounded,
                              color: cyanColor,
                            ),
                          ),
                          IconButton(
                            onPressed: onOrientation,
                            tooltip: 'Orientation',
                            visualDensity: VisualDensity.compact,
                            iconSize: 20,
                            color: Colors.white,
                            icon: HarborIcon(
                              landscape
                                  ? HarborIcons.fullscreen_exit_rounded
                                  : HarborIcons.fullscreen_rounded,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        IconButton(
                          onPressed: onSeekBackward,
                          tooltip: 'Back 10s',
                          visualDensity: VisualDensity.compact,
                          iconSize: 28,
                          color: Colors.white,
                          icon: const HarborIcon(HarborIcons.replay_10_rounded),
                        ),
                        ValueListenableBuilder<_PlaybackUiState>(
                          valueListenable: playback,
                          builder: (context, state, _) => Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .14),
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              onPressed: onPlayPause,
                              tooltip: state.playing ? 'Pause' : 'Play',
                              iconSize: 24,
                              color: Colors.white,
                              padding: EdgeInsets.zero,
                              icon: HarborIcon(
                                state.playing
                                    ? HarborIcons.pause_rounded
                                    : HarborIcons.play_arrow_rounded,
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: onSeekForward,
                          tooltip: 'Forward 10s',
                          visualDensity: VisualDensity.compact,
                          iconSize: 28,
                          color: Colors.white,
                          icon: const HarborIcon(
                            HarborIcons.forward_10_rounded,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _PlayerSeekBar(
                            playback: playback,
                            animate: true,
                            clockNow: clockNow,
                            onSeekTo: onSeekTo,
                            timeLabel: timeLabel,
                            chapterMarks: chapterMarks,
                          ),
                        ),
                        if (!narrow) ...[
                          const SizedBox(width: 8),
                          // Harbor stream switcher: swap sources without leaving
                          // the playback (use-stream-switcher pickAnother).
                          IconButton(
                            onPressed: onSwitchSource,
                            tooltip: 'Switch source',
                            iconSize: 22,
                            color: Colors.white,
                            icon: const HarborIcon(
                              HarborIcons.alt_route_rounded,
                            ),
                          ),
                          // Opens the grouped player settings panel (audio,
                          // subtitles, decoder, picture, server quality, capture).
                          IconButton(
                            onPressed: onSettings,
                            tooltip: 'Player settings',
                            iconSize: 22,
                            icon: HarborIcon(
                              HarborIcons.settings_rounded,
                              color: cyanColor,
                            ),
                          ),
                          IconButton(
                            onPressed: onOrientation,
                            tooltip: 'Orientation',
                            iconSize: 22,
                            color: Colors.white,
                            icon: HarborIcon(
                              landscape
                                  ? HarborIcons.fullscreen_exit_rounded
                                  : HarborIcons.fullscreen_rounded,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
    ],
  );
}

/// "Ends at 1:34 AM" chip: wall-clock finish time computed from the current
/// position/duration and the ticking clock.
class _EndsAtChip extends StatefulWidget {
  const _EndsAtChip({required this.playback, required this.clockNow});

  final ValueListenable<_PlaybackUiState> playback;
  final ValueListenable<DateTime> clockNow;

  @override
  State<_EndsAtChip> createState() => _EndsAtChipState();
}

class _EndsAtChipState extends State<_EndsAtChip> {
  /// The finish deadline as first computed. mpv's position stutters by a
  /// fraction of a second between polls, so recomputing the deadline from
  /// "now + remaining" every 350 ms makes the displayed minute flip back and
  /// forth around minute boundaries. Keep the first computed deadline and
  /// only re-adopt it when it moved far enough to be a real change (seek,
  /// speed change, source switch) instead of playback jitter.
  static const Duration _adoptThreshold = Duration(seconds: 15);
  DateTime? _stableFinish;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<_PlaybackUiState>(
        valueListenable: widget.playback,
        builder: (context, state, _) {
          if (state.duration <= Duration.zero) {
            return const SizedBox.shrink();
          }
          final remaining = state.duration - state.position;
          return ValueListenableBuilder<DateTime>(
            valueListenable: widget.clockNow,
            builder: (context, now, _) {
              final finish = now.add(
                remaining.isNegative ? Duration.zero : remaining,
              );
              if (_stableFinish == null ||
                  (finish.difference(_stableFinish!)).abs() >=
                      _adoptThreshold) {
                _stableFinish = finish;
              }
              final stable = _stableFinish!;
              var hour = stable.hour % 12;
              if (hour == 0) hour = 12;
              final minute = stable.minute.toString().padLeft(2, '0');
              final period = stable.hour >= 12 ? 'PM' : 'AM';
              return Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HarborIcon(
                      HarborIcons.schedule_rounded,
                      size: 13,
                      color: Colors.white.withValues(alpha: .55),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Ends at $hour:$minute $period',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .75),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
}

/// Harbor-style grouped player settings panel: one launcher list for every
/// secondary control (audio, subtitles, decoder, picture, server quality,
/// screenshot). Landscape shows it as a right side panel; portrait as a
/// bottom panel.
class _PlayerSettingsPanel extends StatelessWidget {
  const _PlayerSettingsPanel({
    required this.onAudio,
    required this.onSubtitles,
    required this.onPicture,
    required this.onScreenshot,
    required this.onClose,
    this.onDecoder,
    this.onServerQuality,
    this.serverQualityLabel,
    this.onChapters,
    this.onSubSync,
    this.onStats,
    this.statsOn,
  });

  final VoidCallback onAudio;
  final VoidCallback onSubtitles;
  final VoidCallback onPicture;
  final VoidCallback onScreenshot;
  final VoidCallback onClose;
  final VoidCallback? onDecoder;
  final VoidCallback? onServerQuality;
  final String? serverQualityLabel;
  final VoidCallback? onChapters;
  final VoidCallback? onSubSync;
  final VoidCallback? onStats;
  final bool? statsOn;

  Widget _row(
    String icon,
    String label, {
    VoidCallback? onTap,
    String? trailing,
  }) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(9),
              ),
              child: HarborIcon(icon, size: 18, color: cyanColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (trailing != null && trailing.isNotEmpty) ...[
              Text(
                trailing,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .45),
                  fontSize: 11,
                ),
              ),
              const SizedBox(width: 6),
            ],
            HarborIcon(
              HarborIcons.chevron_right_rounded,
              size: 18,
              color: Colors.white.withValues(alpha: .35),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => HeldMenuSurface(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'PLAYER SETTINGS',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w800,
                    color: Colors.white54,
                  ),
                ),
              ),
              IconButton(
                onPressed: onClose,
                tooltip: 'Close',
                icon: const HarborIcon(HarborIcons.close_rounded, size: 20),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Colors.white12),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _row(
                  HarborIcons.audiotrack_rounded,
                  'Audio tracks',
                  onTap: onAudio,
                ),
                _row(
                  HarborIcons.closed_caption_rounded,
                  'Subtitles',
                  onTap: onSubtitles,
                ),
                if (onDecoder != null)
                  _row(
                    HarborIcons.memory_rounded,
                    'Video decoder',
                    onTap: onDecoder,
                  ),
                _row(
                  HarborIcons.auto_awesome_rounded,
                  'Picture',
                  onTap: onPicture,
                ),
                if (onServerQuality != null)
                  _row(
                    HarborIcons.speed_rounded,
                    'Home server quality',
                    trailing: serverQualityLabel,
                    onTap: onServerQuality,
                  ),
                _row(
                  HarborIcons.photo_camera_outlined,
                  'Take screenshot',
                  onTap: onScreenshot,
                ),
                if (onChapters != null)
                  _row(
                    HarborIcons.format_list_numbered_rounded,
                    'Chapters',
                    onTap: onChapters,
                  ),
                if (onSubSync != null)
                  _row(
                    HarborIcons.sync_alt_rounded,
                    'Subtitle sync',
                    onTap: onSubSync,
                  ),
                if (onStats != null)
                  _row(
                    HarborIcons.query_stats_rounded,
                    'Playback stats',
                    trailing: statsOn == true ? 'On' : 'Off',
                    onTap: onStats,
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _TorrentStatsCapsule extends StatelessWidget {
  const _TorrentStatsCapsule({required this.stats});

  final _TorrentPlaybackStats stats;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xD915141C),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: .2)),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: .22),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        HarborIcon(HarborIcons.hub_rounded, size: 13, color: cyanColor),
        const SizedBox(width: 5),
        Text('${stats.peers} peers'),
        const _CapsuleDivider(),
        Text(stats.speedLabel),
        if (stats.progress case final progress?) ...[
          const _CapsuleDivider(),
          Text('${(progress * 100).round()}%'),
        ],
      ],
    ),
  );
}

class _CapsuleDivider extends StatelessWidget {
  const _CapsuleDivider();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 7),
    child: Container(width: 1, height: 11, color: Colors.white30),
  );
}

class _StreamPreparingOverlay extends StatefulWidget {
  const _StreamPreparingOverlay({
    required this.item,
    required this.logoUrl,
    required this.playback,
    required this.torrentStats,
    required this.torrentMode,
    required this.onCancel,
  });

  final MediaItem item;
  final String? logoUrl;
  final ValueListenable<_PlaybackUiState> playback;
  final ValueListenable<_TorrentPlaybackStats?> torrentStats;
  final bool torrentMode;
  final VoidCallback onCancel;

  @override
  State<_StreamPreparingOverlay> createState() =>
      _StreamPreparingOverlayState();
}

/// Harbor cinematic-player-loader: the title logo pulsing slowly over black
/// (animate-loader-pulse), with a Cancel affordance while the stream opens.
class _StreamPreparingOverlayState extends State<_StreamPreparingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final logoUrl = widget.logoUrl;
    final playback = widget.playback;
    final torrentStats = widget.torrentStats;
    final torrentMode = widget.torrentMode;
    final onCancel = widget.onCancel;
    final pulse = CurvedAnimation(parent: _pulse, curve: Curves.easeInOut);
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xFA000000)),
      child: Stack(
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 390),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: ValueListenableBuilder<_PlaybackUiState>(
                  valueListenable: playback,
                  builder: (context, state, _) =>
                      ValueListenableBuilder<_TorrentPlaybackStats?>(
                        valueListenable: torrentStats,
                        builder: (context, stats, _) {
                          final buffering = state.bufferingPercentage;
                          final progress =
                              stats?.progress ??
                              (buffering > 0
                                  ? (buffering > 1
                                            ? buffering / 100
                                            : buffering)
                                        .clamp(0.0, 1.0)
                                  : null);
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (logoUrl != null)
                                AnimatedBuilder(
                                  animation: pulse,
                                  builder: (context, child) => Opacity(
                                    opacity: 0.72 + 0.28 * pulse.value,
                                    child: Transform.scale(
                                      scale: 1.0 + 0.045 * pulse.value,
                                      child: child,
                                    ),
                                  ),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 300,
                                    ),
                                    child: Image.network(
                                      logoUrl!,
                                      height: 120,
                                      fit: BoxFit.contain,
                                      errorBuilder: (_, _, _) => Text(
                                        item.title,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 34,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                AnimatedBuilder(
                                  animation: pulse,
                                  builder: (context, child) => Opacity(
                                    opacity: 0.72 + 0.28 * pulse.value,
                                    child: Transform.scale(
                                      scale: 1.0 + 0.03 * pulse.value,
                                      child: child,
                                    ),
                                  ),
                                  child: Text(
                                    item.title,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              const SizedBox(height: 28),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  minHeight: 5,
                                  value: progress,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: .18,
                                  ),
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    cyanColor,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'PREPARING STREAM',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: .82),
                                  fontSize: 11,
                                  letterSpacing: 1.4,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 10),
                              if (stats != null)
                                Text(
                                  '${stats.peers} peers  •  ${stats.speedLabel}',
                                  style: const TextStyle(
                                    color: Colors.white60,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              else if (torrentMode)
                                const SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white60,
                                  ),
                                ),
                              if (progress != null) ...[
                                const SizedBox(height: 7),
                                Text(
                                  '${(progress * 100).round()}% ready',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: .54),
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Center(
              child: TextButton.icon(
                onPressed: onCancel,
                icon: HarborIcon(HarborIcons.close_rounded, size: 15),
                label: Text('Cancel'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: .70),
                  backgroundColor: Colors.white.withValues(alpha: .11),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 10,
                  ),
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaybackErrorOverlay extends StatelessWidget {
  const _PlaybackErrorOverlay({required this.error, required this.onBack});

  final String error;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black.withValues(alpha: .88),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HarborIcon(
              HarborIcons.error_outline_rounded,
              color: Colors.white.withValues(alpha: .70),
              size: 38,
            ),
            const SizedBox(height: 16),
            Text(
              'Could not play this file. Check that it is still available and try adding it again.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .70),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              error,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              onPressed: onBack,
              icon: const HarborIcon(HarborIcons.arrow_back_rounded),
              label: const Text('Back'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SkipDisplayState {
  const _SkipDisplayState({
    required this.activeSkip,
    required this.isOutroNext,
    required this.nextEp,
    required this.leadSec,
    required this.inCountdownWindow,
    required this.displayKey,
  });

  final SkipSegment activeSkip;
  final bool isOutroNext;
  final Map<String, dynamic>? nextEp;
  final double leadSec;
  final bool inCountdownWindow;

  /// Key of the real (non-synthetic) segment being displayed, for the X
  /// dismiss button. Synthetic Up Next windows cannot be dismissed this way.
  final String? displayKey;
}

/// Harbor SkipPill + UpNextCard: keeps the last segment mounted for 240ms with
/// a fade/slide exit, swaps the pill for the Up Next card when the countdown
/// window of an outro with a next episode is reached.
class _SkipPillLayer extends StatefulWidget {
  const _SkipPillLayer({
    required this.display,
    required this.remainingSec,
    required this.controlsVisible,
    required this.onSkip,
    required this.onNextEpisode,
    required this.onCancelAutoNext,
    required this.onDismiss,
  });

  final _SkipDisplayState? display;
  final double remainingSec;
  final bool controlsVisible;
  final Future<void> Function(SkipSegment segment) onSkip;
  final VoidCallback onNextEpisode;
  final VoidCallback onCancelAutoNext;
  final ValueChanged<String>? onDismiss;

  @override
  State<_SkipPillLayer> createState() => _SkipPillLayerState();
}

class _SkipPillLayerState extends State<_SkipPillLayer> {
  _SkipDisplayState? _mounted;
  bool _show = false;
  Timer? _unmountTimer;

  @override
  void initState() {
    super.initState();
    _mounted = widget.display;
    if (_mounted != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _show = true);
      });
    }
  }

  @override
  void didUpdateWidget(_SkipPillLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.display != null) {
      _unmountTimer?.cancel();
      _unmountTimer = null;
      final wasShow = _show;
      setState(() {
        _mounted = widget.display;
        _show = true;
      });
      if (!wasShow) {
        // Fade in on the following frame, mirroring Harbor's show animation.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() {});
        });
      }
    } else if (_mounted != null) {
      setState(() => _show = false);
      _unmountTimer ??= Timer(const Duration(milliseconds: 240), () {
        if (!mounted) return;
        setState(() => _mounted = null);
      });
    }
  }

  @override
  void dispose() {
    _unmountTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final display = _mounted;
    if (display == null) return const SizedBox.shrink();
    final isOutroNext = display.isOutroNext;
    if (isOutroNext && display.inCountdownWindow && display.nextEp != null) {
      return _UpNextCard(
        ep: display.nextEp!,
        remainingSec: widget.remainingSec,
        leadSec: display.leadSec,
        onPlay: widget.onNextEpisode,
        onCancel: widget.onCancelAutoNext,
      );
    }
    final isAd = display.activeSkip.kind == SkipKind.ad;
    final label = isAd
        ? 'Skip injected ad?'
        : display.activeSkip.kind == SkipKind.intro
        ? 'Skip Intro'
        : display.activeSkip.kind == SkipKind.recap
        ? 'Skip Recap'
        : isOutroNext
        ? 'Next Episode'
        : 'Skip Credits';
    final action = isOutroNext
        ? widget.onNextEpisode
        : () => unawaited(widget.onSkip(display.activeSkip));
    final canDismiss =
        !isOutroNext && widget.onDismiss != null && display.displayKey != null;

    return AnimatedOpacity(
      opacity: _show ? 1 : 0,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      child: AnimatedSlide(
        offset: _show ? Offset.zero : const Offset(0, 0.08),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: action,
                borderRadius: BorderRadius.circular(999),
                child: Ink(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    color: const Color(0xFF080C12).withValues(alpha: .82),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: isAd
                          ? const Color(0xFFFB7185).withValues(alpha: .5)
                          : Colors.white.withValues(alpha: .08),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HarborIcon(
                        isOutroNext
                            ? HarborIcons.double_arrow_rounded
                            : HarborIcons.fast_forward_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (canDismiss)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => widget.onDismiss!(display.displayKey!),
                    customBorder: const CircleBorder(),
                    child: Ink(
                      height: 36,
                      width: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF080C12).withValues(alpha: .82),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .08),
                        ),
                      ),
                      child: const HarborIcon(
                        HarborIcons.close_rounded,
                        size: 16,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Harbor UpNextCard: 360px wide, 148px still art, countdown header, Play now.
class _UpNextCard extends StatelessWidget {
  const _UpNextCard({
    required this.ep,
    required this.remainingSec,
    required this.leadSec,
    required this.onPlay,
    required this.onCancel,
  });

  final Map<String, dynamic> ep;
  final double remainingSec;
  final double leadSec;
  final VoidCallback onPlay;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final width = math.min(360.0, MediaQuery.sizeOf(context).width - 40);
    final season = (ep['season'] as num?)?.toInt() ?? 0;
    final episode = (ep['episode'] as num?)?.toInt() ?? 0;
    final epLabel =
        'S${season.toString().padLeft(2, '0')} · '
        'E${episode.toString().padLeft(2, '0')}';
    final name = ep['name']?.toString().trim() ?? '';
    final title = name.isNotEmpty ? name : epLabel;
    final still = ep['stillUrl']?.toString() ?? '';
    final seconds = math.max(0, remainingSec.ceil());
    final progress = leadSec <= 0
        ? 1.0
        : (1.0 - remainingSec / leadSec).clamp(0.0, 1.0);

    return SizedBox(
      width: width,
      child: Material(
        color: Colors.transparent,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .8),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: .15)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .9),
                blurRadius: 60,
                offset: const Offset(0, 24),
                spreadRadius: -15,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 148,
                      height: 148 * 10 / 16,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          still.isEmpty
                              ? Container(
                                  color: Colors.white.withValues(alpha: .05),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.all(6),
                                  child: Text(
                                    epLabel,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 11,
                                      letterSpacing: 1.8,
                                      color: Colors.white.withValues(
                                        alpha: .45,
                                      ),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                )
                              : Image.network(
                                  frameBuilder: harborImageFade(),
                                  still,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    color: Colors.white.withValues(alpha: .05),
                                  ),
                                ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                stops: const [0.4, 0.75, 1],
                                colors: [
                                  Colors.transparent,
                                  Colors.transparent,
                                  Colors.black.withValues(alpha: .6),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    'UP NEXT IN ${seconds}s',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1.6,
                                      color: Colors.white.withValues(
                                        alpha: .55,
                                      ),
                                    ),
                                  ),
                                ),
                                InkWell(
                                  onTap: onCancel,
                                  customBorder: const CircleBorder(),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: HarborIcon(
                                      HarborIcons.close_rounded,
                                      size: 13,
                                      color: Colors.white.withValues(alpha: .6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                            if (title != epLabel) ...[
                              const SizedBox(height: 2),
                              Text(
                                epLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Colors.white.withValues(alpha: .55),
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Material(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                                child: InkWell(
                                  onTap: onPlay,
                                  borderRadius: BorderRadius.circular(999),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const HarborIcon(
                                          HarborIcons.play_arrow_rounded,
                                          size: 14,
                                          color: Colors.black,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          'Play now',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(
                  height: 3.5,
                  child: Stack(
                    children: [
                      Container(color: Colors.white.withValues(alpha: .2)),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: progress,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.white.withValues(alpha: .95),
                                blurRadius: 10,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports the laid-out size of its child without rebuilding the tree: used to
/// anchor the skip pill just above the real controls block height.
class _MeasureSize extends SingleChildRenderObjectWidget {
  const _MeasureSize({required this.onChange, required super.child});

  final ValueChanged<Size> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _MeasureSizeRenderObject(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _MeasureSizeRenderObject renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _MeasureSizeRenderObject extends RenderProxyBox {
  _MeasureSizeRenderObject(this.onChange);

  ValueChanged<Size> onChange;
  Size? _lastReported;

  @override
  void performLayout() {
    super.performLayout();
    final size = this.size;
    if (_lastReported != size) {
      _lastReported = size;
      onChange(size);
    }
  }
}

/// Active playback source for the player. Seeded from the widget fields and
