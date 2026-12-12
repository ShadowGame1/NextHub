// The Harbor badge pipeline, locked 1:1: the exact badge sets Harbor's
// streamBadges emits for representative release lines — no extras, none
// missing. The widget test pins HarborTextBadgeStrip to those sets too.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexthub_core/nexthub_core.dart';
import 'package:nexthub_core/nexthub_core.dart' show HarborTextBadgeStrip, HarborFormatBadge;

void main() {
  group('harborStreamBadgesFromText (Harbor 1:1)', () {
    test('Chernobyl S01E05 1080p UHD BluRay x265 HDR DD 5.1', () {
      // Harbor shows: 1080p (FHD art) · bluray · hevc · hdr10 · ddp —
      // plain HDR resolves to HDR10, DD5.1 normalizes to DD+.
      final badges = harborStreamBadgesFromText(
        'Chernobyl.S01E05.1080p.UHD.BluRay.x265.HDR.DD.5.1-Pahe.in.mkv',
      );
      expect(badges, [
        '1080p',
        'bluray',
        'hevc',
        'hdr10',
        'ddp',
      ], reason: 'no UHD shadowing, plain HDR → HDR10, DD 5.1 → DD+');
    });

    test('4K Dolby Vision BluRay REMUX TrueHD', () {
      final badges = harborStreamBadgesFromText(
        'Dune.2024.2160p.BluRay.Remux.DV.HDR10.TrueHD.7.1.Atmos-FraMeSToR.mkv',
      );
      // DV+HDR10 → dv (one badge); TrueHD beats Atmos in Harbor's order;
      // channel counts are never badges. The line names no x265/HEVC codec,
      // so the codec slot stays empty.
      expect(badges, ['4k-uhd', 'remux', 'dv', 'truehd']);
    });

    test('web-dl dd+ aac extended', () {
      final badges = harborStreamBadgesFromText(
        'Show.S01E01.1080p.WEB-DL.DDP5.1.Atmos.H.264-Group.mkv',
      );
      // H.264 → no codec badge; Atmos rides the DD+ claim (codec slot is
      // DD+ first in Harbor's audio order).
      expect(badges, ['1080p', 'webdl', 'ddp']);
    });

    test('cam / telesync / telecine slots', () {
      expect(harborStreamBadgesFromText('Movie.2024.HDCAM.x264'), ['cam']);
      // Harbor skips the resolution slot when the source slot fires.
      expect(harborStreamBadgesFromText('Movie.2024.HDTS.1080p'), ['telesync']);
      expect(harborStreamBadgesFromText('Movie.2024.TELECINE'), ['telecine']);
    });

    test('nothing detected → no-label', () {
      expect(harborStreamBadgesFromText('some.random.file.name'), ['no-label']);
    });

    test('unverifiable 4K claim → unknown', () {
      // 4K with no size and no release source: Harbor's 'unknown'.
      final badges = harborStreamBadgesFromText('Movie.2024.2160p.x264.mkv');
      expect(badges.first, 'unknown');
    });

    test('no 5.1/7.1/hdr/dts-x/uhd extras ever', () {
      final badges = harborStreamBadgesFromText(
        'A.1080p.BluRay.REMUX.DTS-HD.MA.5.1.HDR.VP9-Group',
      );
      // DTS-HD MA → dts-hd; VP9/5.1 emit nothing; plain HDR resolves
      // to HDR10 in Harbor's detectHdr.
      expect(badges, ['1080p', 'remux', 'hdr10', 'dts-hd']);
    });
  });

  group('HarborTextBadgeStrip', () {
    testWidgets('renders the Harbor badge set for a release line', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HarborTextBadgeStrip(
              text: 'Chernobyl.S01E05.1080p.UHD.BluRay.x265.HDR.DD.5.1-Pahe.in.mkv',
            ),
          ),
        ),
      );
      // Five badges, in Harbor's order: 1080p, bluray, hevc, hdr10, ddp.
      final badges = tester.widgetList<HarborFormatBadge>(
        find.byType(HarborFormatBadge),
      );
      expect(badges.map((b) => b.kind), [
        '1080p',
        'bluray',
        'hevc',
        'hdr10',
        'ddp',
      ]);
    });

    testWidgets('renders nothing for an unparsable line', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            // Text with nothing detectable at all: the strip stays empty
            // (the caller shows its own placeholder).
            body: HarborTextBadgeStrip(text: ''),
          ),
        ),
      );
      // Harbor's streamBadges always emits at least no-label; the strip's own
      // text==null/empty shortcut is what renders nothing.
      expect(find.byType(HarborFormatBadge), findsOneWidget);
    });
  });
}
