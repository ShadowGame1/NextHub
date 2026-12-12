part of 'player.dart';

// Native Android surface pipeline: the process-wide mpv surface command
// queue, aspect-ratio updates and the mini-player session hand-off.
extension PlayerStateNativeSurface on PlayerPageState {
  /// One process-wide queue for every mpv surface command. Each page used
  /// to own its queue, so a closing page's hand-off detach (vo=null) could
  /// interleave with the next page's light attach on the same mpv core —
  /// that race deadlocked mpv's render thread and the platform main
  /// thread (ANR inside mpv_get_property_string after repeated
  /// mini↔player cycles). A hard timeout keeps a stuck command from
  /// stalling every later one.

  Future<void> _queueNativeSurfaceWork(Future<void> Function() work) {
    final pending = PlayerPageState._globalSurfaceWork.then(
      (_) => work().timeout(
        const Duration(seconds: 3),
        onTimeout: () {
          nexLog('SURFACE-WORK: timed out, skipping ahead');
        },
      ),
    );
    PlayerPageState._globalSurfaceWork = pending.catchError((_) {});
    return pending;
  }

  Future<void> _setNativeVideoAspectRatio(VideoTrack? track) async {
    if (track == null) return;
    final videoParams = _player.state.videoParams;
    var aspect = videoParams.aspect;
    if (aspect == null || !aspect.isFinite || aspect <= 0) {
      final width = track.w ?? videoParams.w;
      final height = track.h ?? videoParams.h;
      if (width == null || height == null || width <= 0 || height <= 0) {
        return;
      }
      final pixelAspect = track.par ?? videoParams.par ?? 1.0;
      aspect = width * pixelAspect / height;
    }
    final rotation = videoParams.rotate ?? track.rotate ?? 0;
    if (rotation % 180 != 0) aspect = 1 / aspect;
    if (!aspect.isFinite || aspect <= 0) return;

    _nativeVideoAspectRatio = aspect;
    try {
      await PlayerPageState._mpvSurfaceChannel.invokeMethod<void>('setVideoAspectRatio', {
        'aspectRatio': aspect,
      });
    } catch (_) {}
    if (mounted) setState(() {});
  }

  Future<void> _configureNativeAndroidSurface({
    bool initializeHardwareDecoder = false,
  }) => _queueNativeSurfaceWork(() async {
    final surfaceRef = _nativeSurfaceRef;
    if (surfaceRef == null) {
      if (initializeHardwareDecoder) {
        throw StateError('The native video surface is not available.');
      }
      return;
    }
    final width = _nativeSurfaceSize.width.round().clamp(1, 16384);
    final height = _nativeSurfaceSize.height.round().clamp(1, 16384);

    // Recreate the output after every surface-size change. mpv requires the
    // surface ID and size to be set before enabling mediacodec_embed, then the
    // video track must be selected again or it can decode audio/subtitles only.
    await _nativePlayer.setProperty('vo', 'null');
    if (initializeHardwareDecoder) {
      await _nativePlayer.setProperty('hwdec', 'mediacodec');
      await _nativePlayer.setProperty('hwdec-codecs', 'all');
    }
    await _nativePlayer.setProperty('android-surface-size', '${width}x$height');
    await _nativePlayer.setProperty('wid', surfaceRef.toString());
    await _nativePlayer.setProperty('vo', 'mediacodec_embed');
    await _nativePlayer.setProperty('vid', 'auto');
    await _player.seek(_player.state.position);
  });

  Future<void> _attachNativeAndroidSurface() =>
      _configureNativeAndroidSurface(initializeHardwareDecoder: true);

  /// Light attach for an adopted session: the hand-off only detached the
  /// output — the hardware decoder is still warm, so re-pointing the
  /// surface is all that is needed. Re-running the hwdec init and the
  /// seek here costs over a second and a visible rewind.
  Future<void> _lightAttachNativeAndroidSurface() =>
      _queueNativeSurfaceWork(() async {
        final surfaceRef = _nativeSurfaceRef;
        if (surfaceRef == null) {
          throw StateError('The native video surface is not available.');
        }
        final width = _nativeSurfaceSize.width.round().clamp(1, 16384);
        final height = _nativeSurfaceSize.height.round().clamp(1, 16384);
        await _nativePlayer.setProperty(
          'android-surface-size',
          '${width}x$height',
        );
        await _nativePlayer.setProperty('wid', surfaceRef.toString());
        await _nativePlayer.setProperty('vo', 'mediacodec_embed');
        await _nativePlayer.setProperty('vid', 'auto');
      });

  /// The adopted session's video: the surface rides in with this page's
  /// own platform view, then the exact video track from the hand-off is
  /// re-selected — a bare `vid=auto` after `vo=null` doesn't reliably
  /// re-select it.
  /// Makes sure the held session (and with it the platform media
  /// session) exists for this page's player. Runs once, at the first
  /// rendered frame — before any hand-off, so the HyperOS island and
  /// every other OEM media surface show normal playback too.
  void _ensureHeldSession() {
    final stale = bitHeldPlayback;
    if (stale != null && stale.player != _player) {
      bitMediaSession.detachHolder(stale);
      unawaited(stale.dispose());
      bitHeldPlayback = null;
    }
    if (bitHeldPlayback?.player == _player) {
      bitMediaSession.attach(bitHeldPlayback!);
      return;
    }
    final loaded =
        _player.state.duration > Duration.zero ||
        _lastObservedWatchPosition > Duration.zero;
    if (!loaded) return;
    final selected = _player.state.track.video;
    final videoTrack = selected.id == 'auto' || selected.id == 'no'
        ? _player.state.tracks.video
              .where((track) => track.id != 'auto' && track.id != 'no')
              .firstOrNull
        : selected;
    bitHeldPlayback = BitHeldPlayback(
      player: _player,
      item: widget.item,
      source: _source,
      hadNativeSurface: _useNativeAndroidSurface,
      onSessionEnd: () async {
        // The session was ended from the outside (island X / completion)
        // while this page is still open: pop without re-docking.
        _handedOffToMini = true;
        _sendTraktFinalScrobble();
        await _persistWatchProgress(
          positionOverride: _lastObservedWatchPosition,
        );
        await _reportServerProgress(paused: true);
        if (mounted && Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      },
    )..videoTrack = videoTrack;
    bitMediaSession.attach(bitHeldPlayback!);
  }

  Future<void> _reattachAdoptedVideo() async {
    if (!Platform.isAndroid) return;
    final track = bitHeldPlayback?.videoTrack;
    final hasTrack = track != null && track.id != 'no' && track.id != 'auto';
    nexLog('READOPT: native=$_useNativeAndroidSurface track=${track?.id}');
    try {
      if (_useNativeAndroidSurface) {
        await _nativeSurfaceAvailable.future.timeout(
          const Duration(seconds: 20),
        );
        nexLog('READOPT: surface ready, attaching');
        await _lightAttachNativeAndroidSurface();
        nexLog('READOPT: attach done');
        if (hasTrack) {
          await _player.setVideoTrack(track!);
          await _setNativeVideoAspectRatio(track);
          nexLog('READOPT: track reselected');
        }
        return;
      }
      // The texture path: the hand-off set vo=null (it stops the video
      // pipeline while the session is docked). Restore the texture output
      // BEFORE the track re-select — without it mpv decodes into nowhere:
      // a black screen with live audio, and the UI pops into place when
      // the letterbox finally re-measures.
      await _nativePlayer.setProperty(
        'vo',
        !isPocoDeviceNotifier.value && enhancedHdrToSdrNotifier.value
            ? 'gpu-next'
            : 'gpu',
      );
      if (hasTrack) {
        await _player.setVideoTrack(track!);
        nexLog('READOPT: texture track reselected');
      }
    } catch (error, stack) {
      nexLog('READOPT-ERROR: $error\n$stack');
    }
  }

  /// Docks the live session into the mini player: the player keeps
  /// playing, only the video surface detaches (`vo=null` — never
  /// `vid=no`, which loses the track). The page's dispose then tears
  /// down its own wiring while the session lives on in the holder.
  void _handOffToMini() {
    if (_handedOffToMini) return;
    // The mini player is disabled: skip the dock — the page's dispose then
    // takes the full-teardown path (progress saved, final reports fired,
    // player disposed), which is exactly "stop when I leave".
    if (!miniPlayerEnabledNotifier.value) return;
    final loaded =
        _player.state.duration > Duration.zero ||
        _lastObservedWatchPosition > Duration.zero;
    if (!loaded) return;
    _handedOffToMini = true;
    nexLog(
      'HANDOFF: docking ${widget.item.title}, native=$_useNativeAndroidSurface',
    );
    final existing = bitHeldPlayback;
    if (existing != null && existing.player == _player) {
      // The session was already held (created at the first frame): the
      // hand-off only docks the mini into the bar.
      bitMiniPlayerMediaNotifier.value = widget.item;
      bitMediaSession.attach(existing);
      return;
    }
    // The selected track reads 'auto'; the concrete one is what must come
    // back after vo=null — re-selecting 'auto' is a no-op.
    final selected = _player.state.track.video;
    final videoTrack = selected.id == 'auto' || selected.id == 'no'
        ? _player.state.tracks.video
              .where((track) => track.id != 'auto' && track.id != 'no')
              .firstOrNull
        : selected;
    final hadNativeSurface = _useNativeAndroidSurface;
    if (Platform.isAndroid) {
      Future<void> detach() async {
        await _nativePlayer.setProperty('vo', 'null');
        await _nativePlayer.setProperty('wid', '0');
      }

      // Both paths go through the serial surface-work queue: the texture
      // path used to detach unawaited, which raced a quick re-open's vo
      // restore (the re-adopt ran before the detach landed and lost the
      // vo again — black screen with audio).
      unawaited(_queueNativeSurfaceWork(detach));
    }
    unawaited(
      _persistWatchProgress(positionOverride: _lastObservedWatchPosition)
          .catchError((_) {}),
    );
    bitHeldPlayback = BitHeldPlayback(
      player: _player,
      item: widget.item,
      source: _source,
      hadNativeSurface: hadNativeSurface,
      onSessionEnd: () async {
        _sendTraktFinalScrobble();
        await _persistWatchProgress(
          positionOverride: _lastObservedWatchPosition,
        );
        await _reportServerProgress(paused: true);
      },
    )..videoTrack = videoTrack;
    bitMiniPlayerMediaNotifier.value = widget.item;
    // Mirror the live session into the platform media session so the
    // HyperOS island, the quick-settings media card and every other
    // OEM surface show the playback.
    bitMediaSession.attach(bitHeldPlayback!);
  }

  Future<dynamic> _handleMpvSurfaceCall(MethodCall call) async {
    final args = Map<String, dynamic>.from(call.arguments as Map);
    final surfaceRef = (args['surfaceRef'] as num?)?.toInt();
    final width = (args['width'] as num?)?.toInt() ?? 1;
    final height = (args['height'] as num?)?.toInt() ?? 1;
    switch (call.method) {
      case 'surfaceCreated':
        if (surfaceRef == null) return null;
        _nativeSurfaceRef = surfaceRef;
        _nativeSurfaceSize = Size(width.toDouble(), height.toDouble());
        if (!_nativeSurfaceAvailable.isCompleted) {
          _nativeSurfaceAvailable.complete();
        }
        if (_useNativeAndroidSurface) {
          // An adopted session's decoder is warm — the light attach is
          // enough; a fresh open still runs the full decoder init.
          final adopted = bitHeldPlayback?.player == _player;
          nexLog('SURFACE-CREATED: adopted=$adopted');
          if (adopted) {
            await _lightAttachNativeAndroidSurface();
          } else {
            await _attachNativeAndroidSurface();
          }
        }
        return null;
      case 'surfaceChanged':
        _nativeSurfaceSize = Size(width.toDouble(), height.toDouble());
        if (_useNativeAndroidSurface) {
          await _configureNativeAndroidSurface();
        }
        return null;
      case 'surfaceDestroyed':
        if (surfaceRef != null && surfaceRef == _nativeSurfaceRef) {
          _nativeSurfaceRef = null;
          if (_useNativeAndroidSurface) {
            // vo=null + wid=0 only — never vid=no here. Tearing the decoder
            // down while this surface is being destroyed deadlocks mpv's
            // core (the repeated mini↔player ANR); the hand-off keeps the
            // track selected, so nothing needs vid=no.
            await _queueNativeSurfaceWork(() async {
              await _nativePlayer.setProperty('vo', 'null');
              await _nativePlayer.setProperty('wid', '0');
            });
          }
        }
        return null;
      case 'surfaceError':
        if (!_nativeSurfaceAvailable.isCompleted) {
          _nativeSurfaceAvailable.completeError(
            StateError(
              args['message']?.toString() ??
                  'Could not create the video surface.',
            ),
          );
        }
        return null;
      default:
        throw MissingPluginException(
          'Unknown mpv surface event: ${call.method}',
        );
    }
  }

  int _pixelFormatBitDepth(String pixelFormat) {
    final value = pixelFormat.toLowerCase();
    if (value.contains('p010') || value.contains('p210')) return 10;
    final match = RegExp(r'p(10|12|16)(?:le|be)?').firstMatch(value);
    return int.tryParse(match?.group(1) ?? '') ?? 8;
  }
}
