part of 'player.dart';

enum SeekBarStyle { flat, glass, pinstripe, rainbow }
enum SeekDotShape { circle, square, hidden }
enum SeekTimeFormat { startEnd, remaining }

class SeekBarPrefs {
  const SeekBarPrefs({
    this.height = 6,
    this.color = '',
    this.style = SeekBarStyle.flat,
    this.fillEnabled = true,
    this.fillOpacity = 0.35,
    this.dotShape = SeekDotShape.circle,
    this.dotHoverOnly = false,
    this.dotSize = 16,
    this.chapters = true,
    this.timeFormat = SeekTimeFormat.startEnd,
  });

  final double height;
  final String color;
  final SeekBarStyle style;
  final bool fillEnabled;
  final double fillOpacity;
  final SeekDotShape dotShape;
  final bool dotHoverOnly;
  final double dotSize;
  final bool chapters;
  final SeekTimeFormat timeFormat;

  Color resolveAccent() {
    final c = color.trim();
    if (c.isEmpty) return violetColor;
    final hex = c.startsWith('#') ? c.substring(1) : c;
    if (hex.length == 6) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) return Color(0xFF000000 | v);
    }
    if (hex.length == 8) {
      final v = int.tryParse(hex, radix: 16);
      if (v != null) return Color(v);
    }
    return violetColor;
  }

  SeekBarPrefs copyWith({
    double? height,
    String? color,
    SeekBarStyle? style,
    bool? fillEnabled,
    double? fillOpacity,
    SeekDotShape? dotShape,
    bool? dotHoverOnly,
    double? dotSize,
    bool? chapters,
    SeekTimeFormat? timeFormat,
  }) =>
      SeekBarPrefs(
        height: height ?? this.height,
        color: color ?? this.color,
        style: style ?? this.style,
        fillEnabled: fillEnabled ?? this.fillEnabled,
        fillOpacity: fillOpacity ?? this.fillOpacity,
        dotShape: dotShape ?? this.dotShape,
        dotHoverOnly: dotHoverOnly ?? this.dotHoverOnly,
        dotSize: dotSize ?? this.dotSize,
        chapters: chapters ?? this.chapters,
        timeFormat: timeFormat ?? this.timeFormat,
      );

  static Future<SeekBarPrefs> load() async {
    final p = await SharedPreferences.getInstance();
    return SeekBarPrefs(
      height: (p.getDouble('seek_bar_height') ?? 6).clamp(3, 14),
      color: p.getString('seek_bar_color') ?? '',
      style: SeekBarStyle.values.firstWhere(
        (e) => e.name == p.getString('seek_bar_style'),
        orElse: () => SeekBarStyle.flat,
      ),
      fillEnabled: p.getBool('seek_bar_fill') ?? true,
      fillOpacity: (p.getDouble('seek_bar_fill_opacity') ?? 0.35).clamp(0.05, 1),
      dotShape: SeekDotShape.values.firstWhere(
        (e) => e.name == p.getString('seek_dot_shape'),
        orElse: () => SeekDotShape.circle,
      ),
      dotHoverOnly: p.getBool('seek_dot_hover_only') ?? false,
      dotSize: (p.getDouble('seek_dot_size') ?? 16).clamp(8, 64),
      chapters: p.getBool('seek_bar_chapters') ?? true,
      timeFormat: SeekTimeFormat.values.firstWhere(
        (e) => e.name == p.getString('seek_bar_time_format'),
        orElse: () => SeekTimeFormat.startEnd,
      ),
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setDouble('seek_bar_height', height);
    await p.setString('seek_bar_color', color);
    await p.setString('seek_bar_style', style.name);
    await p.setBool('seek_bar_fill', fillEnabled);
    await p.setDouble('seek_bar_fill_opacity', fillOpacity);
    await p.setString('seek_dot_shape', dotShape.name);
    await p.setBool('seek_dot_hover_only', dotHoverOnly);
    await p.setDouble('seek_dot_size', dotSize);
    await p.setBool('seek_bar_chapters', chapters);
    await p.setString('seek_bar_time_format', timeFormat.name);
  }
}

final ValueNotifier<SeekBarPrefs> seekBarPrefsNotifier =
    ValueNotifier(const SeekBarPrefs());

Future<void> loadSeekBarPrefs() async {
  seekBarPrefsNotifier.value = await SeekBarPrefs.load();
}

Future<void> updateSeekBarPrefs(SeekBarPrefs prefs) async {
  seekBarPrefsNotifier.value = prefs;
  await prefs.save();
}

class _PlayerSeekBar extends StatefulWidget {
  const _PlayerSeekBar({
    required this.playback,
    required this.animate,
    required this.clockNow,
    required this.onSeekTo,
    required this.timeLabel,
    this.chapterMarks,
  });

  final ValueListenable<_PlaybackUiState> playback;
  final bool animate;
  final ValueListenable<DateTime> clockNow;
  final ValueChanged<Duration> onSeekTo;
  final String Function(Duration) timeLabel;

  /// Chapter start times in seconds, painted as small marks on the track when
  /// the "Chapter markers" preference is on (Harbor-style seek bar).
  final ValueListenable<List<double>>? chapterMarks;

  @override
  State<_PlayerSeekBar> createState() => _PlayerSeekBarState();
}

class _PlayerSeekBarState extends State<_PlayerSeekBar> {
  Duration? _previewPosition;
  Duration? _pendingSeek;
  DateTime? _pendingSeekAt;
  bool _dragging = false;
  bool _hovering = false;
  double? _hoverX;
  Timer? _pendingTimer;

  static const _pendingMaxMs = 2500;

  void _handlePlaybackChange() {
    final state = widget.playback.value;
    final pending = _pendingSeek;
    final pendingAt = _pendingSeekAt;
    if (pending != null && pendingAt != null && !_dragging) {
      final caughtUp =
          (state.position - pending).inMilliseconds.abs() < 750;
      final timedOut = DateTime.now().difference(pendingAt).inMilliseconds >=
          _pendingMaxMs;
      if (caughtUp || timedOut) {
        _pendingSeek = null;
        _pendingSeekAt = null;
      }
    }
    final preview = _previewPosition;
    if (!_dragging && preview != null && _pendingSeek == null) {
      final diff = (state.position - preview).inMilliseconds.abs();
      if (diff <= 1500) {
        _previewPosition = null;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    widget.playback.addListener(_handlePlaybackChange);
  }

  @override
  void didUpdateWidget(covariant _PlayerSeekBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playback != widget.playback) {
      oldWidget.playback.removeListener(_handlePlaybackChange);
      widget.playback.addListener(_handlePlaybackChange);
    }
  }

  Duration _pos(double ms, Duration duration) => Duration(
        milliseconds: ms.round().clamp(0, duration.inMilliseconds).toInt(),
      );

  void _startScrub(double ms, Duration duration) {
    _pendingTimer?.cancel();
    setState(() {
      _dragging = true;
      _previewPosition = _pos(ms, duration);
    });
  }

  void _updatePreview(double ms, Duration duration) {
    setState(() {
      _previewPosition = _pos(ms, duration);
    });
  }

  void _finishScrub(double ms, Duration duration) {
    final target = _pos(ms, duration);
    setState(() {
      _dragging = false;
      _previewPosition = target;
      _pendingSeek = target;
      _pendingSeekAt = DateTime.now();
    });
    widget.onSeekTo(target);
    _pendingTimer?.cancel();
    _pendingTimer = Timer(
      const Duration(milliseconds: _pendingMaxMs),
      () {
        if (!mounted) return;
        setState(() {
          _pendingSeek = null;
          _pendingSeekAt = null;
        });
      },
    );
  }

  String _fmt(Duration d) => widget.timeLabel(d);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SeekBarPrefs>(
      valueListenable: seekBarPrefsNotifier,
      builder: (context, prefs, _) {
        return ValueListenableBuilder<_PlaybackUiState>(
          valueListenable: widget.playback,
          builder: (context, state, _) {
            final duration = state.duration;
            final durationMs = duration.inMilliseconds;
            final displayPos = _previewPosition ?? _pendingSeek ?? state.position;
            final position = durationMs <= 0
                ? Duration.zero
                : _pos(displayPos.inMilliseconds.toDouble(), duration);
            final canSeek = durationMs > 0;
            final pct = durationMs <= 0
                ? 0.0
                : (position.inMilliseconds / durationMs).clamp(0.0, 1.0);

            // The buffered fill follows the demuxer cache edge
            // (bufferedFraction, from mpv demuxer-cache-time). The stall
            // metric (bufferingPercentage) only reports while starved.
            // It can also briefly lag the playhead — never draw it behind
            // the position dot.
            final bufferedPct = prefs.fillEnabled
                ? math.max(state.bufferedFraction, pct)
                : 0.0;

            final accent = prefs.resolveAccent();
            final baseH = prefs.height.clamp(3, 14).toDouble();
            final trackH =
                _dragging ? baseH + 4 : (_hovering ? baseH + 2 : baseH);
            final baseDot = prefs.dotSize.clamp(8, 64).toDouble();
            final dotSize =
                _dragging ? baseDot + 6 : (_hovering ? baseDot + 3 : baseDot);
            final dotRevealed = prefs.dotShape != SeekDotShape.hidden &&
                (!prefs.dotHoverOnly || _hovering || _dragging);

            final posText = _fmt(position);
            final remaining = duration - position;
            final safeRemaining =
                remaining.isNegative ? Duration.zero : remaining;
            final remText = '-${_fmt(safeRemaining)}';
            final durText = durationMs > 0 ? _fmt(duration) : '--:--';
            final baseRightText = prefs.timeFormat == SeekTimeFormat.remaining
                ? remText
                : durText;

            const timeStyle = TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
              height: 1.0,
              fontFeatures: [FontFeature.tabularFigures()],
            );

            void cycleTimeFormat() {
              unawaited(updateSeekBarPrefs(
                prefs.copyWith(
                  timeFormat: prefs.timeFormat == SeekTimeFormat.startEnd
                      ? SeekTimeFormat.remaining
                      : SeekTimeFormat.startEnd,
                ),
              ));
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: cycleTimeFormat,
                      child: SizedBox(
                        width: 56,
                        child: Text(
                          posText,
                          style: timeStyle,
                          textAlign: TextAlign.left,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 34,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            double msFromDx(double dx) {
                              if (durationMs <= 0 || width <= 0) return 0;
                              return (dx.clamp(0.0, width) / width) * durationMs;
                            }

                            return MouseRegion(
                              onEnter: (_) => setState(() => _hovering = true),
                              onExit: (_) {
                                if (!_dragging) {
                                  setState(() => _hovering = false);
                                }
                              },
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onHorizontalDragStart: canSeek
                                    ? (d) => _startScrub(
                                          msFromDx(d.localPosition.dx),
                                          duration,
                                        )
                                    : null,
                                onHorizontalDragUpdate: canSeek
                                    ? (d) => _updatePreview(
                                          msFromDx(d.localPosition.dx),
                                          duration,
                                        )
                                    : null,
                                onHorizontalDragEnd: canSeek
                                    ? (d) => _finishScrub(
                                          msFromDx(d.localPosition.dx),
                                          duration,
                                        )
                                    : null,
                                onTapDown: canSeek
                                    ? (d) {
                                        final ms =
                                            msFromDx(d.localPosition.dx);
                                        _startScrub(ms, duration);
                                        _finishScrub(ms, duration);
                                      }
                                    : null,
                                child: Center(
                                  child: AnimatedContainer(
                                    duration:
                                        const Duration(milliseconds: 150),
                                    curve: Curves.easeOut,
                                    height: trackH,
                                    // Full width is REQUIRED here: the track
                                    // and chapter layers are Positioned.fill
                                    // inside the Stack, so the Stack must be
                                    // stretched to the full bar width no
                                    // matter how short the played fill is.
                                    width: double.infinity,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      alignment: Alignment.centerLeft,
                                      children: [
                                        Positioned.fill(
                                          child: DecoratedBox(
                                            decoration: BoxDecoration(
                                              color: Colors.white
                                                  .withValues(alpha: .15),
                                              borderRadius:
                                                  BorderRadius.circular(
                                                trackH,
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (bufferedPct > 0)
                                          FractionallySizedBox(
                                            alignment: Alignment.centerLeft,
                                            widthFactor:
                                                bufferedPct.clamp(0.0, 1.0),
                                            child: DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: Colors.white.withValues(
                                                  alpha:
                                                      prefs.fillOpacity,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  trackH,
                                                ),
                                              ),
                                            ),
                                          ),
                                        FractionallySizedBox(
                                          alignment: Alignment.centerLeft,
                                          widthFactor: pct,
                                          child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(trackH),
                                            child: Stack(
                                              children: [
                                                Positioned.fill(
                                                  child: DecoratedBox(
                                                    decoration: BoxDecoration(
                                                      color: prefs.style ==
                                                              SeekBarStyle.rainbow
                                                          ? null
                                                          : accent,
                                                      gradient: prefs.style ==
                                                              SeekBarStyle.rainbow
                                                          ? const LinearGradient(
                                                              begin: Alignment.topCenter,
                                                              end: Alignment.bottomCenter,
                                                              colors: [
                                                                Color(0xFFFF595E),
                                                                Color(0xFFFF924C),
                                                                Color(0xFFFFCA3A),
                                                                Color(0xFF8AC926),
                                                                Color(0xFF1982C4),
                                                                Color(0xFF6A4C93),
                                                              ],
                                                              stops: [0, 1 / 6, 2 / 6, 3 / 6, 4 / 6, 5 / 6],
                                                            )
                                                          : null,
                                                    ),
                                                  ),
                                                ),
                                                if (prefs.style == SeekBarStyle.pinstripe)
                                                  Positioned.fill(
                                                    child: CustomPaint(
                                                      painter: _PinstripeTrackPainter(),
                                                    ),
                                                  ),
                                                if (prefs.style == SeekBarStyle.glass)
                                                  Positioned.fill(
                                                    child: DecoratedBox(
                                                      decoration: BoxDecoration(
                                                        gradient: LinearGradient(
                                                          begin: Alignment.topCenter,
                                                          end: Alignment.bottomCenter,
                                                          colors: [
                                                            Colors.white.withValues(alpha: .28),
                                                            Colors.white.withValues(alpha: .04),
                                                            Colors.black.withValues(alpha: .18),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (prefs.chapters &&
                                            durationMs > 0 &&
                                            widget.chapterMarks != null)
                                          Positioned.fill(
                                            child: ValueListenableBuilder<
                                              List<double>
                                            >(
                                              valueListenable:
                                                  widget.chapterMarks!,
                                              builder: (context, marks, _) {
                                                if (marks.isEmpty) {
                                                  return const SizedBox.shrink();
                                                }
                                                return CustomPaint(
                                                  painter:
                                                      _SkipChapterMarksPainter(
                                                    marks: marks,
                                                    durationMs: durationMs,
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        if (dotRevealed)
                                          Positioned(
                                            left: (pct * width) - (dotSize / 2),
                                            top: (trackH - dotSize) / 2,
                                            child: AnimatedContainer(
                                              duration: const Duration(
                                                  milliseconds: 150),
                                              curve: Curves.easeOut,
                                              width: dotSize,
                                              height: dotSize,
                                              decoration: BoxDecoration(
                                                color: accent,
                                                borderRadius: prefs.dotShape ==
                                                        SeekDotShape.square
                                                    ? BorderRadius.circular(
                                                        dotSize * .2)
                                                    : BorderRadius.circular(
                                                        dotSize),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(
                                                            alpha: .50),
                                                    blurRadius: 6,
                                                    offset: const Offset(
                                                        0, 2),
                                                  ),
                                                  BoxShadow(
                                                    color: Colors.white
                                                        .withValues(
                                                            alpha: .35),
                                                    blurRadius: 1,
                                                    spreadRadius: 1,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: cycleTimeFormat,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 56),
                        child: Text(
                          baseRightText,
                          style: timeStyle.copyWith(
                            color: Colors.white.withValues(alpha: .55),
                          ),
                          textAlign: TextAlign.right,
                          softWrap: false,
                          overflow: TextOverflow.fade,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _pendingTimer?.cancel();
    widget.playback.removeListener(_handlePlaybackChange);
    super.dispose();
  }
}

class _PinstripeTrackPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .18)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (double x = -size.height; x < size.width + size.height; x += 6) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _SkipChapterMarksPainter extends CustomPainter {
  const _SkipChapterMarksPainter({
    required this.marks,
    required this.durationMs,
  });

  final List<double> marks;
  final int durationMs;

  @override
  void paint(Canvas canvas, Size size) {
    if (durationMs <= 0 || size.width <= 0) return;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .6)
      ..style = PaintingStyle.fill;
    for (final mark in marks) {
      final ms = mark * 1000;
      if (ms <= 0 || ms >= durationMs) continue;
      final x = (ms / durationMs) * size.width;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - 1.25, 0, 2.5, size.height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SkipChapterMarksPainter oldDelegate) =>
      oldDelegate.durationMs != durationMs ||
      oldDelegate.marks.length != marks.length ||
      oldDelegate.marks.indexed.any(
        (entry) => entry.$2 != marks[entry.$1],
      );
}
