part of 'addons.dart';

class TraktSyncSection extends StatefulWidget {
  const TraktSyncSection();

  @override
  State<TraktSyncSection> createState() => _TraktSyncSectionState();
}

class _TraktSyncSectionState extends State<TraktSyncSection> {
  @override
  void initState() {
    super.initState();
    unawaited(TraktService.instance.load());
  }

  Future<void> _connect() async {
    await showDialog<void>(
      context: context,
      barrierColor: Colors.black54,
      builder: (_) => const _TraktDeviceLinkDialog(),
    );
    if (mounted) setState(() {});
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: surfaceColor,
        title: const Text('Disconnect Trakt'),
        content: const Text(
          'Sign out of Trakt? Watch history on trakt.tv is kept, and this '
          'device stops syncing progress.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await TraktService.instance.signOut();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TraktSession?>(
      valueListenable: TraktService.instance.session,
      builder: (context, session, _) {
        final connected = session != null;
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .045),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: .08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    height: 44,
                    width: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFED1C24).withValues(alpha: .15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    padding: const EdgeInsets.all(9),
                    child: const HarborLogo(HarborServiceLogos.trakt),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Trakt',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          connected
                              ? 'Connected as @${session.username ?? 'user'}'
                              : 'Sync watch history and continue watching',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: connected
                                ? Colors.greenAccent
                                : Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  BouncyButton(
                    scaleFactor: .95,
                    onTap: connected ? _disconnect : _connect,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: connected
                            ? Colors.white.withValues(alpha: .08)
                            : const Color(0xFFED1C24),
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Text(
                        connected ? 'Disconnect' : 'Connect',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (connected) ...[
                const SizedBox(height: 14),
                ValueListenableBuilder<bool>(
                  valueListenable:
                      TraktService.instance.continueWatchingEnabled,
                  builder: (context, value, _) => _traktToggleTile(
                    'Use Trakt in Continue Watching',
                    'Unfinished titles from your Trakt playback history show '
                        'up in the home row',
                    value,
                    (next) => unawaited(
                      TraktService.instance.setContinueWatchingEnabled(next),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                ValueListenableBuilder<bool>(
                  valueListenable: TraktService.instance.scrobbleEnabled,
                  builder: (context, value, _) => _traktToggleTile(
                    'Scrobble playback',
                    'Report start, pause and watch completion to Trakt',
                    value,
                    (next) => unawaited(
                      TraktService.instance.setScrobbleEnabled(next),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _traktToggleTile(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: Colors.white54),
            ),
          ],
        ),
      ),
      Switch(value: value, activeColor: cyanColor, onChanged: onChanged),
    ],
  );
}

class _TraktDeviceLinkDialog extends StatefulWidget {
  const _TraktDeviceLinkDialog();

  @override
  State<_TraktDeviceLinkDialog> createState() =>
      _TraktDeviceLinkDialogState();
}

class _TraktDeviceLinkDialogState extends State<_TraktDeviceLinkDialog> {
  @override
  void initState() {
    super.initState();
    unawaited(_begin());
  }

  Future<void> _begin() async {
    final service = TraktService.instance;
    await service.load();
    if (service.session.value != null) return;
    await service.startDeviceLink();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TraktLinkState>(
      valueListenable: TraktService.instance.linkState,
      builder: (context, state, _) {
        final waiting = state == TraktLinkState.awaitingCode;
        final connected = state == TraktLinkState.connected;
        return AlertDialog(
          backgroundColor: surfaceColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              const HarborLogo(HarborServiceLogos.trakt, size: 26),
              const SizedBox(width: 10),
              Text(
                connected ? 'Trakt connected' : 'Connect to Trakt',
                style: const TextStyle(fontSize: 18),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (waiting) ...[
                Text.rich(
                  TextSpan(
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.white70,
                      height: 1.45,
                    ),
                    children: [
                      const TextSpan(
                        text: 'Open ',
                      ),
                      extLinkSpan(
                        'trakt.tv/activate',
                        'https://trakt.tv/activate',
                        fontSize: 13,
                        color: cyanColor,
                      ),
                      const TextSpan(
                        text: ' on any device and enter this code:',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: ValueListenableBuilder<TraktDeviceCode?>(
                    valueListenable: TraktService.instance.deviceCode,
                    builder: (context, code, _) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .07),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .15),
                        ),
                      ),
                      child: Text(
                        code?.userCode ?? '···· ····',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 3,
                          color: cyanColor,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      color: cyanColor,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              ] else if (state == TraktLinkState.connecting ||
                  state == TraktLinkState.polling) ...[
                Center(
                  child: CircularProgressIndicator(color: cyanColor),
                ),
                const SizedBox(height: 10),
                const Center(
                  child: Text(
                    'Talking to Trakt…',
                    style: TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ),
              ] else if (connected) ...[
                ValueListenableBuilder<TraktSession?>(
                  valueListenable: TraktService.instance.session,
                  builder: (context, session, _) => Center(
                    child: Text(
                      'Signed in as @${session?.username ?? 'user'}.\n'
                      'Continue watching and scrobbling are now active.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
                ),
              ] else ...[
                const Center(
                  child: Text(
                    'Could not reach Trakt.\n'
                    'Check your connection and try again.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if (connected)
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: cyanColor),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              )
            else
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
          ],
        );
      },
    );
  }
}
