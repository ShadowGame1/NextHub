import 'dart:async';
import 'dart:io';

import 'package:nexthub_core/nexthub_core.dart';

import 'home/home.dart';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:media_kit/media_kit.dart';

import 'package:audio_service/audio_service.dart' as audio;

/// The release trail: this device never forwards stdout to logcat, so
/// diagnostics land in the app's external files dir, where adb reads them
/// after a test.
Future<void> main() async {
  // Uncaught async errors bypass FlutterError.onError in release; catch
  // them at the zone boundary so the trail keeps every throw.
  await runZonedGuarded<Future<void>>(
    () async => _runApp(),
    (error, stack) => nexLog('ZONE-ERROR: $error\n$stack'),
  );
}

Future<void> _runApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  // The system media session: HyperOS's island, the quick-settings media
  // card and every other OEM's media controls read it.
  await audio.AudioService.init(
    builder: () => bitMediaSession,
    config: const audio.AudioServiceConfig(
      androidNotificationChannelId: 'com.example.nexthub.playback',
      androidNotificationChannelName: 'NextHub playback',
      androidNotificationChannelDescription: 'Now playing controls for NextHub',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
  // Release builds summarize thrown widget errors into one terse line; print
  // the real exception and its stack so logcat keeps the details.
  FlutterError.onError = (details) {
    debugPrint('FLUTTER-ERROR: ${details.exception}');
    debugPrint('FLUTTER-STACK: ${details.stack}');
    debugPrint('FLUTTER-CTX: ${details.context}');
    nexLog(
      'FLUTTER-ERROR: ${details.exception}\n${details.stack}\n'
      '${details.context}',
    );
    FlutterError.presentError(details);
  };
  MediaKit.ensureInitialized();
  await loadAppPalette();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: false,
    ),
  );
  await MyBoxManager().load();
  await LocalLibraryManager().load();
  await MediaSourceSettings().load();
  // Harbor: media-server libraries are indexed in the background so the
  // stream picker can match titles by identity instantly.
  unawaited(ensureEmbyIndexFresh());
  unawaited(ensureDeadStreamsLoaded());
  await WatchProgressManager().load();
  await TorrentDownloadManager().load();
  // Harbor auto-scans on launch: pick up new device videos without asking,
  // so freshly downloaded/copied files appear in the library by themselves.
  if (Platform.isAndroid) {
    unawaited(
      LocalLibraryManager()
          .scanDevice()
          .then((_) async {
            // Give the network a moment to settle before the first TMDB pass
            // so early failures don't cost every title its poster.
            await Future<void>.delayed(const Duration(seconds: 5));
            await LocalLibraryManager().enrichWithCatalog();
          })
          .catchError((_) => 0),
    );
  }
  final preferences = await SharedPreferences.getInstance();
  // Check a configured public GitHub release feed without delaying startup.
  unawaited(AppUpdateService.instance.checkInBackground());
  await loadSkipIntroPreferences(preferences);
  await loadSourcePickerPreferences(preferences);
  setSkipTheIntroDbApiKey(skipIntroPreferencesNotifier.value.theIntroDbKey);
  lightweightUiEffectsNotifier.value =
      preferences.getBool('lightweight_ui_effects') ?? false;
  await loadBitNavBarMaterial();
  // Keep the same 80% accessibility-scale baseline on every form factor.
  final fallbackScale = defaultInterfaceScale();
  interfaceScaleNotifier.value =
      (preferences.getDouble('interface_scale') ?? fallbackScale)
          .clamp(.65, 1.6)
          .toDouble();
  await TraktService.instance.load();
  // Harbor's Stremio account sync: the account load, then the watch-state
  // pull (stremio-watched-pull) with the catalog's bridges injected.
  await StremioAccountService.instance.load();
  StremioAccountService.instance.seriesVideosFor = (imdbId) =>
      stremioCinemetaVideos(imdbId);
  StremioAccountService.instance.tmdbIdFor = (imdbId) =>
      StremioBridges.tmdbIdForImdb(imdbId);
  unawaited(StremioAccountService.instance.prewarmPull());
  unawaited(StremioBridges.importContinueWatching());
  unawaited(loadDirectSourcesPreference());
  // Harbor hydrates imported watch entries with their meta identity: a play
  // started from an id-less entry would scrobble nothing (Trakt) and write
  // no library item (Stremio). One startup pass repairs every id-less entry.
  unawaited(WatchProgressManager().repairMissingTmdbIds());
  unawaited(TraktService.instance.refreshPlayback());
  enhancedHdrToSdrNotifier.value =
      preferences.getBool('enhanced_hdr_to_sdr') ?? false;
  streamFilterLevelNotifier.value =
      preferences.getString('stream_filter_level') ?? 'strict';
  const tabletTvDefaultMigrationKey = 'tablet_tv_layout_default_enabled_v1';
  if (!(preferences.getBool(tabletTvDefaultMigrationKey) ?? false)) {
    // This layout was previously opt-in; enable it once for existing installs
    // while preserving the user's future on/off choice.
    await preferences.setBool('tablet_tv_details_layout', true);
    await preferences.setBool(tabletTvDefaultMigrationKey, true);
  }
  tabletTvDetailsLayoutNotifier.value =
      preferences.getBool('tablet_tv_details_layout') ?? true;
  await loadTmdbApiKeyOverride();
  await loadMediaPresentationPreferences(preferences);
  await loadMiniPlayerPreference(preferences);
  if (Platform.isAndroid) {
    final identity = await LocalLibraryManager().deviceIdentity();
    final brand = [
      identity?['brand'],
      identity?['manufacturer'],
    ].whereType<String>().join(' ').toLowerCase();
    final model = [
      identity?['model'],
      identity?['device'],
    ].whereType<String>().join(' ').toLowerCase();
    // Some POCO builds report Xiaomi as the brand/manufacturer, so include
    // the model and device identifiers when selecting the native HDR surface.
    isPocoDeviceNotifier.value =
        brand.contains('poco') ||
        model.contains('poco') ||
        model.contains('2511fpc34g');
    // POCO playback uses the native MediaCodec SurfaceView for HDR passthrough.
    // BT.2446a switches mpv to a composited GPU output, which breaks that path.
    if (isPocoDeviceNotifier.value && enhancedHdrToSdrNotifier.value) {
      enhancedHdrToSdrNotifier.value = false;
      await preferences.setBool('enhanced_hdr_to_sdr', false);
    }
  }
  runApp(const NextHubApp());
  // Harbor's server health probes: once now, then every 30 seconds.
  MediaServerHealthStore().startProbing();
}

class NextHubApp extends StatelessWidget {
  const NextHubApp({super.key});
  @override
  Widget build(BuildContext context) {
    // Harbor active-theme: the palette notifier drives a full app rebuild,
    // so switching themes re-skins every screen instantly.
    return ValueListenableBuilder<AppPalette>(
      valueListenable: appPaletteNotifier,
      builder: (context, palette, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'NextHub',
        // Android 12's stretch overscroll renders the scrollable through a
        // shader while stretching — every BackdropFilter blur pops off
        // during the stretch and snaps back after. Kill the indicator so
        // the glass stays live.
        scrollBehavior: const NoStretchScrollBehavior(),
        theme: ThemeData(
          brightness: Brightness.dark,
          fontFamily: 'ThmanyahSerifText',
          scaffoldBackgroundColor: backgroundColor,
          useMaterial3: true,
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: violetColor,
                brightness: Brightness.dark,
              ).copyWith(
                // Token-driven surface roles so every Material popup — dialogs,
                // bottom sheets, menus, pickers — follows the active palette.
                surface: surfaceColor,
                surfaceContainerLowest: backgroundColor,
                surfaceContainerLow: surfaceColor,
                surfaceContainer: surfaceColor,
                surfaceContainerHigh: elevatedColor,
                surfaceContainerHighest: raisedColor,
                primary: cyanColor,
                secondary: violetColor,
                tertiary: pinkColor,
                error: const Color(0xFFED1C24),
                onSurface: Colors.white,
                onPrimary: Colors.black,
              ),
          dialogTheme: DialogThemeData(
            backgroundColor: surfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: Colors.white.withValues(alpha: .08)),
            ),
          ),
          bottomSheetTheme: BottomSheetThemeData(
            backgroundColor: surfaceColor,
            modalBackgroundColor: surfaceColor,
          ),
          popupMenuTheme: PopupMenuThemeData(
            color: elevatedColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.white.withValues(alpha: .08)),
            ),
          ),
          dropdownMenuTheme: DropdownMenuThemeData(
            menuStyle: MenuStyle(
              backgroundColor: WidgetStatePropertyAll(elevatedColor),
            ),
          ),
          menuTheme: MenuThemeData(
            style: MenuStyle(
              backgroundColor: WidgetStatePropertyAll(elevatedColor),
            ),
          ),
          tooltipTheme: TooltipThemeData(
            decoration: BoxDecoration(
              color: raisedColor,
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          datePickerTheme: DatePickerThemeData(backgroundColor: surfaceColor),
          timePickerTheme: TimePickerThemeData(backgroundColor: surfaceColor),
          searchViewTheme: SearchViewThemeData(backgroundColor: surfaceColor),
          // App-styled floating toast: dark pill with a violet accent chip,
          // replacing the default full-width white bar everywhere.
          snackBarTheme: SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
            backgroundColor: surfaceColor,
            contentTextStyle: const TextStyle(
              fontFamily: 'ThmanyahSerifText',
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.white.withValues(alpha: .08)),
            ),
            elevation: 8,
            insetPadding: EdgeInsets.fromLTRB(16, 0, 16, 90),
          ),
        ),
        builder: (context, child) => FocusTraversalGroup(
          child: InterfaceScaleViewport(
            scale: interfaceScaleNotifier,
            child: child ?? const SizedBox.shrink(),
          ),
        ),
        home: const NextHubHome(),
      ),
    );
  }
}
