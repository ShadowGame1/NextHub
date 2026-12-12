part of 'player.dart';

// Decoder selection: hardware/software modes, HDR-to-SDR tone mapping
// and the decoder info sheet.
extension PlayerStateDecoder on PlayerPageState {
  Future<void> _refreshActiveDecoder() async {
    if (!Platform.isAndroid) return;
    try {
      final active = await _nativePlayer.getProperty('hwdec-current');
      if (!mounted || active.isEmpty) return;
      setState(() => _activeDecoder = active);
    } catch (_) {}
  }

  Future<void> _applyDecoderMode(
    _DecoderMode mode,
    StateSetter setDialogState,
    BuildContext dialogContext,
  ) async {
    setState(() => _decoderMode = mode);
    setDialogState(() {});
    try {
      await _nativePlayer.setProperty('hwdec', mode.value);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final active = await _nativePlayer.getProperty('hwdec-current');
      if (mounted && active.isNotEmpty) {
        setState(() => _activeDecoder = active);
      }
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not change decoder: $error', error: true);
      }
    }
    if (dialogContext.mounted) setDialogState(() {});
  }

  Future<void> _showDecoderOptions() async {
    if (!Platform.isAndroid) return;
    await _refreshActiveDecoder();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => subtitlePopupSurface(
          context,
          heightFactor: .54,
          maxHeight: 430,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    HarborIcon(HarborIcons.memory_rounded, color: cyanColor),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Video decoder',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      icon: const HarborIcon(HarborIcons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Colors.white12),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Active: ${_decoderLabel(_activeDecoder)}',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .70),
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  children: [
                    for (final mode in _DecoderMode.values)
                      ListTile(
                        dense: true,
                        leading: HarborIcon(
                          mode == _DecoderMode.software
                              ? HarborIcons.memory_outlined
                              : HarborIcons.speed_rounded,
                          color: cyanColor,
                        ),
                        title: Text(mode.label),
                        subtitle: Text(
                          mode.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: _decoderMode == mode
                            ? HarborIcon(
                                HarborIcons.check_rounded,
                                color: cyanColor,
                              )
                            : null,
                        onTap: () => _applyDecoderMode(
                          mode,
                          setDialogState,
                          dialogContext,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _decoderLabel(String value) => switch (value) {
    'mediacodec' => 'Hardware+ (MediaCodec)',
    'mediacodec-copy' => 'Hardware copy (MediaCodec)',
    'no' => 'Software (CPU)',
    '' => 'Not started',
    _ => value,
  };

  Future<void> _setEnhancedHdrToSdr(bool enabled) async {
    if (enabled && isPocoDeviceNotifier.value) {
      if (mounted) {
        showAppToast(
          context,
          'Native HDR playback is kept on this device. BT.2446a is only for HDR-to-SDR conversion.',
        );
      }
      return;
    }
    final previous = enhancedHdrToSdrNotifier.value;
    enhancedHdrToSdrNotifier.value = enabled;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool('enhanced_hdr_to_sdr', enabled);

    if (!Platform.isAndroid || widget.mediaUrl?.isNotEmpty != true) return;

    final wasPlaying = _player.state.playing;
    final currentPosition = _playback.value.position;
    try {
      final switchingFromPocoSurface =
          enabled && isPocoDeviceNotifier.value && !_useAndroidTextureFallback;
      if (switchingFromPocoSurface) {
        await _nativePlayer.setProperty('vo', 'null');
        await _nativePlayer.setProperty('wid', '0');
        if (mounted) {
          setState(() {
            _useAndroidTextureFallback = true;
            _useNativeAndroidSurface = false;
          });
        }
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(const Duration(milliseconds: 180));
      }

      await _nativePlayer.setProperty('vo', 'null');
      await _nativePlayer.setProperty(
        'hwdec',
        enabled ? 'mediacodec-copy,no' : 'mediacodec-copy,no',
      );
      await _nativePlayer.setProperty(
        'tone-mapping',
        enabled ? 'bt.2446a' : 'auto',
      );
      await _nativePlayer.setProperty('vo', enabled ? 'gpu-next' : 'gpu');
      await _nativePlayer.setProperty('hwdec-codecs', 'all');
      await _player.seek(currentPosition);
      if (!wasPlaying) await _player.pause();
      if (mounted) _scheduleHide();
    } catch (error) {
      enhancedHdrToSdrNotifier.value = previous;
      await preferences.setBool('enhanced_hdr_to_sdr', previous);
      if (mounted) {
        showAppToast(
          context,
          'Could not change picture processing: $error',
          error: true,
        );
      }
    }
  }
}
