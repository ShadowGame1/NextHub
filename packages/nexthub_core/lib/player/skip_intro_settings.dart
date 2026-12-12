part of 'player.dart';

// ---------------------------------------------------------------------------
// Skip intro / recap / credits & Up Next settings — ported from Harbor's
// quality-panel intros-tab.tsx + up-next-tab.tsx.
// ---------------------------------------------------------------------------

class SkipIntroSettings extends StatelessWidget {
  const SkipIntroSettings();

  static const List<({String value, String label, int sec})> _nextEpLeads = [
    (value: 'auto', label: 'Auto', sec: -1),
    (value: 'off', label: 'Off', sec: 0),
    (value: '30', label: '30s', sec: 30),
    (value: '45', label: '45s', sec: 45),
    (value: '60', label: '1 min', sec: 60),
    (value: '90', label: '1.5 min', sec: 90),
    (value: '120', label: '2 min', sec: 120),
  ];

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SkipIntroPreferences>(
      valueListenable: skipIntroPreferencesNotifier,
      builder: (context, prefs, _) {
        final leadKey = _nextEpLeads
                .where((option) => option.sec == prefs.nextEpisodeLeadSec)
                .map((option) => option.value)
                .firstOrNull ??
            'auto';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            settingsGroupLabel('SKIP INTROS & CREDITS'),
            const SizedBox(height: 8),
            settingsSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Skip intros & credits',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Finds intro and credits timing from AniSkip, SkipDB, TheIntroDB and the file\'s own chapters, then shows a Skip button at the right moment.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 12),
                  _skipToggleRow(
                    label: 'Show the Skip button',
                    sub:
                        'Show a Skip Intro / Skip Credits button when one is detected. You can also tap the X on the button to dismiss a wrong one for the rest of the episode.',
                    value: prefs.showSkipButton,
                    onChanged: (value) => unawaited(
                      updateSkipIntroPreferences(
                        prefs.copyWith(showSkipButton: value),
                      ),
                    ),
                  ),
                  _skipToggleRow(
                    label: 'Auto-skip intros',
                    sub:
                        'Jump past openings automatically the moment one starts. Seeking back into an intro replays it without skipping again.',
                    value: prefs.autoSkipIntro,
                    onChanged: (value) => unawaited(
                      updateSkipIntroPreferences(
                        prefs.copyWith(autoSkipIntro: value),
                      ),
                    ),
                  ),
                  _skipToggleRow(
                    label: 'Auto-skip recaps',
                    sub: 'Automatically jump past recap segments.',
                    value: prefs.autoSkipRecap,
                    onChanged: (value) => unawaited(
                      updateSkipIntroPreferences(
                        prefs.copyWith(autoSkipRecap: value),
                      ),
                    ),
                  ),
                  _skipToggleRow(
                    label: 'Auto-skip credit outros',
                    sub:
                        'Automatically skip ending credits and trigger the next episode countdown immediately.',
                    value: prefs.autoSkipOutro,
                    onChanged: (value) => unawaited(
                      updateSkipIntroPreferences(
                        prefs.copyWith(autoSkipOutro: value),
                      ),
                    ),
                  ),
                  _skipToggleRow(
                    label: 'Auto-skip injected ads',
                    sub:
                        'Automatically jump past known injected-ad ranges from the Harbor community database.',
                    value: prefs.autoSkipAd,
                    onChanged: (value) => unawaited(
                      updateSkipIntroPreferences(
                        prefs.copyWith(autoSkipAd: value),
                      ),
                    ),
                  ),
                  if (prefs.showSkipButton) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Auto-hide the Skip button after',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Hides the button on its own after a few seconds so a wrong one doesn\'t sit there the whole episode.',
                      style: TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final seconds in const [0, 5, 10, 15, 30])
                          ChoiceChip(
                            label: Text(
                              seconds == 0 ? 'Off' : '${seconds}s',
                            ),
                            selected: prefs.skipButtonHideSec == seconds,
                            onSelected: (_) => unawaited(
                              updateSkipIntroPreferences(
                                prefs.copyWith(skipButtonHideSec: seconds),
                              ),
                            ),
                            selectedColor: cyanColor.withValues(alpha: .25),
                            labelStyle: TextStyle(
                              color: prefs.skipButtonHideSec == seconds
                                  ? Colors.white
                                  : Colors.white70,
                              fontWeight:
                                  prefs.skipButtonHideSec == seconds
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            side: BorderSide(
                              color: prefs.skipButtonHideSec == seconds
                                  ? cyanColor
                                  : Colors.white24,
                            ),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    'TheIntroDB · intro and credits timing',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Optional. TheIntroDB answers without a key, but a key raises your rate limit so timing keeps arriving when you binge.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  _SkipIntroDbKeyField(initialValue: prefs.theIntroDbKey),
                ],
              ),
            ),
            const SizedBox(height: 18),
            settingsGroupLabel('NEXT EPISODE'),
            const SizedBox(height: 8),
            settingsSurface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Next episode prompt',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'When the Up Next card appears before an episode ends. Auto scales to the episode length, so short episodes stop prompting so early. Off hides it.',
                    style: TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in _nextEpLeads)
                        ChoiceChip(
                          label: Text(option.label),
                          selected: leadKey == option.value,
                          onSelected: (_) => unawaited(
                            updateSkipIntroPreferences(
                              prefs.copyWith(
                                nextEpisodeLeadSec: option.sec,
                              ),
                            ),
                          ),
                          selectedColor: cyanColor.withValues(alpha: .25),
                          labelStyle: TextStyle(
                            color: leadKey == option.value
                                ? Colors.white
                                : Colors.white70,
                            fontWeight: leadKey == option.value
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                          side: BorderSide(
                            color: leadKey == option.value
                                ? cyanColor
                                : Colors.white24,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _skipToggleRow(
                    label: 'Auto-play next episode',
                    sub:
                        'When an episode ends, automatically start the next one. Off lets the episode finish and stop.',
                    value: prefs.autoPlayNextEpisode,
                    onChanged: (value) => unawaited(
                      updateSkipIntroPreferences(
                        prefs.copyWith(autoPlayNextEpisode: value),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _skipToggleRow({
    required String label,
    required String sub,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                sub,
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          height: 32,
          child: Switch.adaptive(
            value: value,
            activeTrackColor: cyanColor,
            onChanged: onChanged,
          ),
        ),
      ],
    ),
  );
}

class _SkipIntroDbKeyField extends StatefulWidget {
  const _SkipIntroDbKeyField({required this.initialValue});

  final String initialValue;

  @override
  State<_SkipIntroDbKeyField> createState() => SkipIntroDbKeyFieldState();
}

class SkipIntroDbKeyFieldState extends State<_SkipIntroDbKeyField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );
  bool _saved = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final next = _controller.text.trim();
    setSkipTheIntroDbApiKey(next);
    final prefs = skipIntroPreferencesNotifier.value;
    await updateSkipIntroPreferences(prefs.copyWith(theIntroDbKey: next));
    if (!mounted) return;
    setState(() => _saved = true);
    Future<void>.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _saved = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: sourceField(
            _controller,
            'Paste your TheIntroDB API key',
            HarborIcons.key_rounded,
          ),
        ),
        const SizedBox(width: 8),
        TextButton(
          onPressed: _save,
          child: Text(
            _saved ? 'Saved ✓' : 'Save',
            style: TextStyle(
              color: _saved ? Colors.greenAccent : cyanColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}
