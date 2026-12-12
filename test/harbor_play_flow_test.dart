// Picker-side hardening tests: the Harbor badge widget the picker rows and
// hero rows render, and the Harbor play-flow settings store behind the
// smart-play picker.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:nexthub_core/nexthub_core.dart';
import 'package:nexthub_core/nexthub_core.dart' show HarborFormatBadge;

void main() {
  group('HarborFormatBadge', () {
    testWidgets('known kind renders the bundled badge asset', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: HarborFormatBadge('1080p'))),
        ),
      );
      await tester.pump();
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is AssetImage),
        findsOneWidget,
        reason: '1080p must use Harbor’s bundled FHD badge image',
      );
    });

    testWidgets('unknown kind renders a text chip instead', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: HarborFormatBadge('mystery'))),
        ),
      );
      await tester.pump();
      expect(find.text('MYSTERY'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });

  group('HarborPlayFlowSettings', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('Harbor defaults', () async {
      final s = HarborPlayFlowSettings.instance;
      await s.ensureLoaded();
      expect(s.wherePlayLooksFirst.value, 'ask_every_time');
      // Nexthub default: playback never starts without choosing a source.
      expect(s.pressPlay.value, 'pick_a_source');
      expect(s.resumeWhereLeftOff.value, isTrue);
      expect(s.askResumeStartOver.value, isTrue);
    });

    test('setters persist a round trip', () async {
      final s = HarborPlayFlowSettings.instance;
      await s.ensureLoaded();
      await s.setPressPlay('pick_a_source');
      await s.setWherePlayLooksFirst('prefer_device');
      await s.setResumeWhereLeftOff(false);
      await s.setAskResumeStartOver(false);

      // The singleton is private-constructed; verify the store directly.
      final preferences = await SharedPreferences.getInstance();
      expect(preferences.getString('harbor_press_play'), 'pick_a_source');
      expect(
        preferences.getString('harbor_where_play_looks_first'),
        'prefer_device',
      );
      expect(preferences.getBool('harbor_resume_left_off'), isFalse);
      expect(preferences.getBool('harbor_ask_resume'), isFalse);
    });
  });
}
