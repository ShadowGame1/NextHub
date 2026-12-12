// Fresh-install setup sheet — Harbor's onboarding step flow and pierr's
// "one login brings everything" Stremio offer, combined into one bottom
// sheet styled like the source-picker sheet. Shown once, on fresh
// installs only (upgrades keep their existing preferences).

import 'dart:ui' hide Image;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../addons/addons.dart';
import '../player/player.dart';
import 'settings.dart';
import '../theme/app_palette.dart';
import '../theme/harbor_icons.dart';
import '../theme/held_menu_visuals.dart';
import '../theme/theme.dart';
import '../widgets/bit_floating_nav.dart';
import '../widgets/held_context_menu.dart';

const _onboardingCompleteKey = 'onboarding_complete_v1';

/// Opens the setup sheet when this install has never finished it.
/// Presents on the nested app navigator so the floating nav stays visible,
/// exactly like the source-picker sheet.
Future<void> maybeShowOnboardingSheet(BuildContext context) async {
  final preferences = await SharedPreferences.getInstance();
  if (preferences.getBool(_onboardingCompleteKey) ?? false) return;
  await showModalBottomSheet<void>(
    context: nestedAppNavKey.currentContext ?? context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const OnboardingSheet(),
  );
}

Future<void> markOnboardingComplete() async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool(_onboardingCompleteKey, true);
}

class _OnboardingStep {
  const _OnboardingStep(this.id, this.title);
  final String id;
  final String title;
}

const _steps = <_OnboardingStep>[
  _OnboardingStep('welcome', 'Welcome'),
  _OnboardingStep('account', 'Your Stremio account'),
  _OnboardingStep('sources', 'Sources & library'),
  _OnboardingStep('subtitles', 'Subtitles'),
  _OnboardingStep('playback', 'Playback & metadata'),
  _OnboardingStep('done', "You're set."),
];

class OnboardingSheet extends StatefulWidget {
  const OnboardingSheet({super.key});

  @override
  State<OnboardingSheet> createState() => _OnboardingSheetState();
}

class _OnboardingSheetState extends State<OnboardingSheet> {
  int _stepIndex = 0;

  bool get _onAccountStep => _steps[_stepIndex].id == 'account';
  void _next() {
    if (_stepIndex >= _steps.length - 1) return;
    setState(() => _stepIndex = _stepIndex + 1);
  }

  void _back() {
    if (_stepIndex == 0) return;
    setState(() => _stepIndex = _stepIndex - 1);
  }

  Future<void> _finish() async {
    await markOnboardingComplete();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = appPaletteNotifier.value;
    final step = _steps[_stepIndex];
    final isLast = _stepIndex == _steps.length - 1;
    final bottomClearance = isTvLayoutActive(context)
        ? MediaQuery.paddingOf(context).bottom
        : harborBottomInset(context);
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 48,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: AdaptiveBackdropFilter(
          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
          child: Container(
            width: double.infinity,
            constraints: BoxConstraints(
              maxHeight: MediaQuery.heightOf(context) * .88,
            ),
            // The app's floating navigation is painted above the nested navigator.
            // Keep the fixed setup actions above that overlay instead of letting
            // the bar cover the last row of the sheet.
            padding: EdgeInsets.only(bottom: bottomClearance + 8),
            decoration: BoxDecoration(
              color: heldMenuFill.withValues(alpha: .60),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              border: Border.all(color: heldMenuRim, width: .5),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _stepIndex == 0 ? 'Welcome to Nexthub' : step.title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: _finish,
                        icon: HarborIcon(
                          HarborIcons.close_rounded,
                          color: Colors.white.withValues(alpha: .55),
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 150),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: KeyedSubtree(
                        key: ValueKey('onboarding-step-${step.id}'),
                        child: _buildStep(context),
                      ),
                    ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(color: heldMenuSeparator, width: .5),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            for (var i = 0; i < _steps.length; i++)
                              GestureDetector(
                                onTap: i <= _stepIndex
                                    ? () => setState(() => _stepIndex = i)
                                    : null,
                                child: Container(
                                  width: i == _stepIndex ? 18 : 6,
                                  height: 6,
                                  margin: const EdgeInsets.only(right: 5),
                                  decoration: BoxDecoration(
                                    color: i == _stepIndex
                                        ? palette.accent
                                        : Colors.white.withValues(alpha: .18),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_stepIndex > 1)
                        TextButton(
                          onPressed: _back,
                          child: const Text(
                            'Back',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      const SizedBox(width: 6),
                      _OnboardingPrimaryButton(
                        label: isLast
                            ? 'Enter Nexthub'
                            : (_stepIndex == 0 ? 'Get started' : 'Continue'),
                        onPressed: _next,
                        icon: HarborIcons.arrow_forward_rounded,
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

  Widget _buildStep(BuildContext context) {
    final step = _steps[_stepIndex];
    switch (step.id) {
      case 'welcome':
        return const _WelcomeStep();
      case 'account':
        return const _AccountStep();
      case 'sources':
        return _SourcesStep(
          onOpenSources: () => _openSettingsSection('streaming'),
          onOpenAddons: () => _openSettingsSection('plugins'),
        );
      case 'subtitles':
        return _SubtitlesStep(
          onOpenSubtitles: () => _openSettingsSection('subtitles'),
        );
      case 'playback':
        return _PlaybackStep(
          onOpenPlayer: () => _openSettingsSection('player'),
        );
      default:
        return _DoneStep(onFinish: _finish);
    }
  }

  void _openSettingsSection(String sectionId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HarborSettingsPage(initialSection: sectionId),
      ),
    );
  }
}

class _OnboardingPrimaryButton extends StatelessWidget {
  const _OnboardingPrimaryButton({
    required this.label,
    required this.onPressed,
    required this.icon,
  });

  final String label;
  final VoidCallback onPressed;
  final String icon;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(22),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(width: 7),
            HarborIcon(icon, color: Colors.black, size: 15),
          ],
        ),
      ),
    ),
  );
}

class _OnboardingBullet extends StatelessWidget {
  const _OnboardingBullet({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 6,
          height: 6,
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            color: appPaletteNotifier.value.accent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .60),
                  fontSize: 12,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// pierr's home_connect copy: one login brings everything.
class _WelcomeStep extends StatelessWidget {
  const _WelcomeStep();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: const [
      _OnboardingBullet(
        title: 'Current',
        body: "Trending, in theaters, and what's on your home servers.",
      ),
      _OnboardingBullet(
        title: 'Yours',
        body: 'Your Stremio library, add-ons and watch state sync in.',
      ),
      _OnboardingBullet(
        title: 'Quiet',
        body: 'No telemetry, no bundled keys. Your sources, your library.',
      ),
      SizedBox(height: 6),
      Text(
        'Setup takes about a minute — you can skip any step and finish it later from Settings.',
        style: TextStyle(color: Colors.white38, fontSize: 11, height: 1.45),
      ),
    ],
  );
}

class _AccountStep extends StatelessWidget {
  const _AccountStep();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Sign in to your Stremio account',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      SizedBox(height: 4),
      Text(
        'One login brings everything: your library, watch state and add-ons sync in untouched.',
        style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.45),
      ),
      SizedBox(height: 14),
      StremioAccountSection(),
    ],
  );
}

class _SourcesStep extends StatelessWidget {
  const _SourcesStep({required this.onOpenSources, required this.onOpenAddons});

  final VoidCallback onOpenSources;
  final VoidCallback onOpenAddons;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Connect what you actually use',
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        'Streams come from your own add-ons and home servers. Toggle them on as you go — or skip and add them later.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .60),
          fontSize: 12,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 14),
      _OnboardingActionRow(
        icon: HarborIcons.extension_rounded,
        title: 'Stremio add-ons',
        sub: 'Paste an add-on URL to install it.',
        trailing: HarborIcons.chevron_right_rounded,
        onTap: onOpenAddons,
        done: false,
      ),
      const SizedBox(height: 8),
      _OnboardingActionRow(
        icon: HarborIcons.hub_rounded,
        title: 'Emby / Jellyfin servers',
        sub: 'Your home server library and progress.',
        trailing: HarborIcons.chevron_right_rounded,
        onTap: onOpenSources,
        done: false,
      ),
      const SizedBox(height: 8),
      _OnboardingActionRow(
        icon: HarborIcons.folder_special_rounded,
        title: 'Local videos',
        sub: 'Found automatically on this device — nothing to set up.',
        trailing: null,
        onTap: null,
        done: true,
      ),
    ],
  );
}

class _SubtitlesStep extends StatelessWidget {
  const _SubtitlesStep({required this.onOpenSubtitles});
  final VoidCallback onOpenSubtitles;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Pick your subtitle languages',
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        'When playback starts, subtitles load in one of these languages automatically. The first available match wins — put your main language first.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .60),
          fontSize: 12,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 12),
      const SubtitleLanguageSettings(),
      TextButton(
        onPressed: onOpenSubtitles,
        child: const Text(
          'More subtitle options',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
      ),
    ],
  );
}

class _PlaybackStep extends StatelessWidget {
  const _PlaybackStep({required this.onOpenPlayer});

  final VoidCallback onOpenPlayer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text(
        'More setup options',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
      const SizedBox(height: 4),
      Text(
        'For the best experience, add your TMDB API key (plus the other metadata keys) — these can be changed later under Settings.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .60),
          fontSize: 12,
          height: 1.45,
        ),
      ),
      const SizedBox(height: 14),
      _OnboardingActionRow(
        icon: HarborIcons.skip_next_rounded,
        title: 'Skip intro & Up Next',
        sub: 'Auto-skips intros and shows the next-episode card while you watch.',
        trailing: HarborIcons.chevron_right_rounded,
        onTap: onOpenPlayer,
        done: false,
      ),
      const SizedBox(height: 8),
      const ProviderKeysSettings(),
    ],
  );
}

class _DoneStep extends StatelessWidget {
  const _DoneStep({required this.onFinish});
  final VoidCallback onFinish;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        "You're set.",
        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
      ),
      const SizedBox(height: 8),
      Text(
        'Everything can be changed later under Settings. Open any title and press play — Nexthub finds a stream from your sources.',
        style: TextStyle(
          color: Colors.white.withValues(alpha: .60),
          fontSize: 12.5,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 16),
      _OnboardingPrimaryButton(
        label: 'Enter Nexthub',
        onPressed: onFinish,
        icon: HarborIcons.arrow_forward_rounded,
      ),
    ],
  );
}

class _OnboardingActionRow extends StatelessWidget {
  const _OnboardingActionRow({
    required this.icon,
    required this.title,
    required this.sub,
    required this.trailing,
    required this.onTap,
    required this.done,
  });

  final String icon;
  final String title;
  final String sub;
  final String? trailing;
  final VoidCallback? onTap;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final palette = appPaletteNotifier.value;
    return Material(
      color: Colors.white.withValues(alpha: .05),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              HarborIcon(
                icon,
                color: done ? palette.accent : Colors.white70,
                size: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sub,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .55),
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              if (trailing != null)
                HarborIcon(
                  trailing!,
                  color: done ? palette.accent : Colors.white38,
                  size: 16,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
