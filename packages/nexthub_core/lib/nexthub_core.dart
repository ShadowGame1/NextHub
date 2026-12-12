/// Nexthub shared core - the single import for both apps.
///
/// Feature libraries live in their own folders; this barrel re-exports
/// every public symbol so app code never imports internals.

export 'addons/addons.dart';
export 'data/data.dart';
export 'focus/bp_keyboard_sheet.dart';
export 'focus/remote_action_focus.dart';
export 'focus/tv_focus_engine.dart';
export 'library/library.dart';
export 'models/torrent_release_facts.dart';
export 'models/torrent_title_parser.dart';
export 'player/player.dart';
export 'screens/screens.dart';
export 'services/dbg_log.dart';
export 'services/direct_sources.dart';
export 'services/play_flow_settings.dart';
export 'services/stream_trust.dart';
export 'services/stremio_account.dart';
export 'services/trakt_resolve.dart';
export 'settings/settings.dart';
export 'settings/onboarding_sheet.dart';
export 'theme/app_palette.dart';
export 'theme/harbor_icons.dart';
export 'theme/held_menu_visuals.dart';
export 'theme/theme.dart';
export 'widgets/bit_floating_nav.dart';
export 'widgets/bitchord_bottom_nav.dart';
export 'widgets/ext_link.dart';
export 'widgets/harbor_badges.dart';
export 'widgets/held_context_menu.dart';
export 'widgets/media_context_menu.dart';
export 'widgets/press_physics.dart';
export 'widgets/series_availability_dialog.dart';
