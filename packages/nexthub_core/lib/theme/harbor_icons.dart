// Harbor's icon set: the app's UI glyphs are Harbor's lucide icons (the same
// set Harbor renders through lucide-react), and the navigation bar carries
// Harbor's own nav glyphs (src/chrome/nav-glyph.tsx).


import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Harbor's navigation glyphs.
class HarborNavIcons {
  static const String home = 'home';
  static const String movies = 'movies';
  static const String tv = 'tv';
  static const String library = 'library';
  static const String search = 'search';
  static const String settings = 'settings';
  static const String download = 'download';

  static const Set<String> all = {
    'home', 'movies', 'tv', 'library', 'search', 'settings', 'download',
  };
}

/// Harbor's UI glyphs (lucide). Field names are the legacy Material icon
/// names, values are the bundled lucide asset names — a 1:1 semantic port.
abstract final class HarborIcons {
  static const String check_rounded = 'check';
  static const String close_rounded = 'x';
  static const String clear_rounded = 'x';
  static const String space_bar_rounded = 'rectangle-horizontal';
  static const String play_arrow_rounded = 'play';
  static const String pause_rounded = 'pause';
  static const String skip_next_rounded = 'skip-forward';
  static const String replay_10_rounded = 'rotate-ccw';
  static const String forward_10_rounded = 'rotate-cw';
  static const String fast_forward_rounded = 'fast-forward';
  static const String search_rounded = 'search';
  static const String refresh_rounded = 'refresh-cw';
  static const String restart_alt_rounded = 'rotate-ccw';
  static const String restore_rounded = 'undo-2';
  static const String sync_rounded = 'refresh-cw';
  static const String sync_alt_rounded = 'arrow-right-left';
  static const String dns_rounded = 'server';
  static const String chevron_right_rounded = 'chevron-right';
  static const String chevron_left_rounded = 'chevron-left';
  static const String expand_more_rounded = 'chevron-down';
  static const String keyboard_arrow_down_rounded = 'chevron-down';
  static const String arrow_downward_rounded = 'arrow-down';
  static const String arrow_upward_rounded = 'arrow-up';
  static const String arrow_back_rounded = 'arrow-left';
  static const String arrow_forward_rounded = 'arrow-right';
  static const String arrow_forward_ios_rounded = 'chevron-right';
  static const String star_rounded = 'star';
  static const String star_border_rounded = 'star';
  static const String add_rounded = 'plus';
  static const String remove_circle_outline_rounded = 'circle-minus';
  static const String tv_rounded = 'tv';
  static const String favorite_border_rounded = 'heart';
  static const String favorite_rounded = 'heart';
  static const String file_download_done_rounded = 'circle-check-big';
  static const String download_done_rounded = 'circle-check-big';
  static const String bookmark_rounded = 'bookmark';
  static const String bookmark_border_rounded = 'bookmark';
  static const String bookmark_added_rounded = 'bookmark-plus';
  static const String bookmark_add_outlined = 'bookmark-plus';
  static const String auto_awesome_rounded = 'sparkles';
  static const String auto_awesome_motion_rounded = 'layers';
  static const String settings_outlined = 'settings';
  static const String settings_rounded = 'settings';
  static const String person_rounded = 'circle-user-round';
  static const String person_outline_rounded = 'circle-user-round';
  static const String account_circle_outlined = 'circle-user-round';
  static const String movie_outlined = 'film';
  static const String movie_rounded = 'film';
  static const String movie_creation_outlined = 'clapperboard';
  static const String local_movies_rounded = 'clapperboard';
  static const String video_library_outlined = 'film';
  static const String video_library_rounded = 'film';
  static const String folder_open_rounded = 'folder-open';
  static const String folder_special_rounded = 'folder';
  static const String filter_list_rounded = 'list-filter';
  static const String filter_alt_outlined = 'funnel';
  static const String download_rounded = 'download';
  static const String cloud_download_outlined = 'cloud-download';
  static const String cloud_off_rounded = 'cloud-off';
  static const String backup_rounded = 'database-backup';
  static const String warning_amber_rounded = 'triangle-alert';
  static const String error_outline_rounded = 'circle-alert';
  static const String info_outline_rounded = 'info';
  static const String tune_rounded = 'sliders-horizontal';
  static const String speed_rounded = 'gauge';
  static const String layers_rounded = 'layers';
  static const String key_rounded = 'key-round';
  static const String history_rounded = 'history';
  static const String format_list_bulleted_rounded = 'list';
  static const String format_list_numbered_rounded = 'list-ordered';
  static const String emoji_events_rounded = 'trophy';
  static const String delete_outline_rounded = 'trash-2';
  static const String delete_sweep_outlined = 'trash-2';
  static const String visibility_rounded = 'eye';
  static const String visibility_off_rounded = 'eye-off';
  static const String visibility_off_outlined = 'eye-off';
  static const String subtitles_rounded = 'captions';
  static const String subtitles_off_rounded = 'captions-off';
  static const String closed_caption_rounded = 'captions';
  static const String storage_rounded = 'database';
  static const String more_horiz_rounded = 'ellipsis';
  static const String live_tv_rounded = 'monitor-play';
  static const String live_tv_outlined = 'monitor-play';
  static const String hub_rounded = 'network';
  static const String extension_rounded = 'puzzle';
  static const String extension_outlined = 'puzzle';
  static const String audiotrack_rounded = 'music';
  static const String text_fields_rounded = 'letter-text';
  static const String schedule_rounded = 'clock';
  static const String radio_button_unchecked_rounded = 'circle';
  static const String circle = 'circle';
  static const String play_circle_fill_rounded = 'circle-play';
  static const String play_circle_outline_rounded = 'circle-play';
  static const String play_circle_rounded = 'circle-play';
  static const String pause_circle_outline_rounded = 'circle-pause';
  static const String memory_rounded = 'cpu';
  static const String memory_outlined = 'cpu';
  static const String local_offer_rounded = 'tag';
  static const String label_outline_rounded = 'tag';
  static const String local_library_rounded = 'library';
  static const String local_fire_department_rounded = 'flame';
  static const String link_rounded = 'link';
  static const String language_rounded = 'languages';
  static const String high_quality_rounded = 'settings-2';
  static const String high_quality_outlined = 'settings-2';
  static const String fullscreen_rounded = 'maximize';
  static const String fullscreen_exit_rounded = 'minimize';
  static const String check_box_outlined = 'square-check-big';
  static const String check_box_rounded = 'square-check-big';
  static const String check_box_outline_blank_rounded = 'square';
  static const String calendar_month_rounded = 'calendar';
  static const String calendar_month_outlined = 'calendar';
  static const String blur_on_rounded = 'waves';
  static const String blur_linear_rounded = 'waves';
  static const String block_rounded = 'ban';
  static const String alt_route_rounded = 'route';
  static const String zoom_in_rounded = 'zoom-in';
  static const String wifi_tethering_rounded = 'radio-tower';
  static const String volume_off_rounded = 'volume-x';
  static const String view_day_rounded = 'panel-top';
  static const String vertical_align_bottom_rounded = 'arrow-down-to-line';
  static const String verified_user_rounded = 'shield-check';
  static const String upload_rounded = 'upload';
  static const String translate_rounded = 'languages';
  static const String timer_outlined = 'timer';
  static const String timeline_rounded = 'activity';
  static const String tablet_mac_rounded = 'tablet';
  static const String swap_horiz_rounded = 'arrow-left-right';
  static const String subdirectory_arrow_left_rounded = 'corner-down-left';
  static const String square_rounded = 'square';
  static const String rectangle_rounded = 'rectangle-horizontal';
  static const String sort_by_alpha_rounded = 'arrow-down-a-z';
  static const String sort_rounded = 'arrow-up-down';
  static const String share_rounded = 'share';
  static const String rocket_launch_rounded = 'rocket';
  static const String playlist_add_rounded = 'list-plus';
  static const String photo_camera_outlined = 'camera';
  static const String people_alt_rounded = 'users';
  static const String palette_rounded = 'palette';
  static const String mouse_rounded = 'mouse';
  static const String login_rounded = 'log-in';
  static const String lock_outline_rounded = 'lock';
  static const String hourglass_top_rounded = 'hourglass';
  static const String hdr_auto_rounded = 'wand-sparkles';
  static const String grid_view_rounded = 'layout-grid';
  static const String font_download_outlined = 'type';
  static const String edit_rounded = 'square-pen';
  static const String edit_outlined = 'square-pen';
  static const String drag_handle_rounded = 'grip-horizontal';
  static const String double_arrow_rounded = 'chevrons-right';
  static const String color_lens_rounded = 'paintbrush';
  static const String cleaning_services_rounded = 'eraser';
  static const String check_circle_rounded = 'circle-check-big';
  static const String home_rounded = 'house';
  static const String query_stats_rounded = 'chart-line';
  static const String copy_rounded = 'copy';
  static const String bolt_rounded = 'zap';
  static const String radio_button_checked_rounded = 'circle-dot';
  static const String radio_button_off_rounded = 'circle';
}

/// Renders a Harbor brand logo asset (service logos, addon logos, badges,
/// cast icons, ratings, ui/settings glyphs that carry brand colors) in full
/// color — exactly how Harbor draws them: never tinted, contained in the
/// given slot. SVG renders through the svg engine; PNG/WebP/JPEG through
/// Image.asset.
class HarborLogo extends StatelessWidget {
  const HarborLogo(
    this.name, {
    super.key,
    this.size = 24,
    this.folder = 'service-logos',
    this.semanticLabel,
  });

  /// Asset file name, e.g. 'trakt.svg', 'emby.png', '1080p_fhd.webp'.
  final String name;
  final double size;
  /// Harbor asset group under assets/harbor/: service-logos, ui-icons,
  /// settings-icons, addon-logos, badges, cast-icons, genre-icons,
  /// oss-logos, category, ai-logos, flags, regions, awards, support,
  /// licenses, music-icons, music-genres, app-icons, pad-glyphs.
  final String folder;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final String path = 'assets/harbor/$folder/$name';
    final Widget content;
    if (name.toLowerCase().endsWith('.svg')) {
      content = SvgPicture.asset(
        path,
        fit: BoxFit.contain,
        semanticsLabel: semanticLabel,
        placeholderBuilder: (_) => const SizedBox.expand(),
      );
    } else {
      content = Image.asset(
        path,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => HarborIcon(
          'image',
          size: size * .8,
          color: Colors.white.withValues(alpha: .4),
        ),
        semanticLabel: semanticLabel,
      );
    }
    return SizedBox(width: size, height: size, child: content);
  }
}

/// Harbor's service logos (Emby, Trakt, Plex, Jellyfin, IMDb, …).
abstract final class HarborServiceLogos {
  static const String emby = 'emby.png';
  static const String trakt = 'trakt.svg';
  static const String stremio = 'stremio.png';
  static const String plex = 'plex.png';
  static const String jellyfin = 'jellyfin.png';
  static const String imdb = 'imdb.png';
  static const String chromecast = 'chromecast.svg';
  static const String dlna = 'dlna.svg';
  static const String airplay = 'airplayvideo.svg';
  static const String discord = 'discord.png';
  static const String telegram = 'telegram.png';
  static const String rottentomatoes = 'rottentomatoes.png';
  static const String metacritic = 'metacritic.png';
  static const String espn = 'espn.png';
  static const String igdb = 'igdb.svg';
  static const String youtube = 'youtube.png';
  static const String thesportsdb = 'thesportsdb.png';
  static const String suwayomi = 'suwayomi.png';
  static const String mangayomi = 'mangayomi.png';
  static const String svp = 'svp.png';
  static const String aniskip = 'aniskip.png';
  static const String introdb = 'introdb.png';
  static const String skipdb = 'skipdb.png';
  static const String subdl = 'subdl.png';
  static const String subsource = 'subsource.png';
  static const String gestdown = 'gestdown.png';
  static const String apisports = 'apisports.png';
  static const String nyt = 'nyt.png';
  static const String polymarket = 'polymarket.svg';
  static const String aiostatus = 'aiostatus.png';
}

/// Harbor's own UI action glyphs (src/components/ui-icon.tsx). Solid white
/// 512-canvas assets that Harbor tints through currentColor — the app tints
/// them the same way, at the size given (no compensation: Harbor renders
/// them at their natural size, like the nav glyphs' slot).
abstract final class HarborUiIcons {
  static const String markWatched = 'ui:mark-watched';
  static const String markUnwatched = 'ui:mark-unwatched';
  static const String favorite = 'ui:favorite';
  static const String unfavorite = 'ui:unfavorite';
  static const String addTo = 'ui:add-to';
  static const String list = 'ui:list';
  static const String library = 'ui:library';
  static const String openCollection = 'ui:open-collection';
  static const String saveToMyCollections = 'ui:save-to-my-collections';
  static const String saveBanner = 'ui:save-banner';
  static const String continueLastWatched = 'ui:continue-last-watched';
  static const String resumePlayback = 'ui:resume-playback';
  static const String playFilled = 'ui:play-filled';
  static const String rate = 'ui:rate';
  static const String unrate = 'ui:unrate';
  static const String thumbsUp = 'ui:thumbs-up';
  static const String remindme = 'ui:remindme';
  static const String notification = 'ui:notification';
  static const String trailer = 'ui:trailer';
  static const String xray = 'ui:xray';
  static const String watchTogether = 'ui:watch-together';
  static const String skipFwd = 'ui:skip-fwd';
  static const String goTo = 'ui:go-to';
  static const String moreLikeThis = 'ui:more-like-this';
  static const String showcase = 'ui:showcase';
  static const String copyImage = 'ui:copy-image';
  static const String autoSync = 'ui:auto-sync';
  static const String allAddons = 'ui:all-addons';
  static const String help = 'ui:help';
  static const String customizeSubtitles = 'ui:customize-subtitles';
  static const String manualOffset = 'ui:manual-offset';
  static const String speedNormal = 'ui:speed-normal';
  static const String speedSlowed = 'ui:speed-slowed';
  static const String speedNightcore = 'ui:speed-nightcore';
  static const String speedDaycore = 'ui:speed-daycore';
  static const String speedReverb = 'ui:speed-reverb';
}

/// Renders a Harbor glyph. Nav glyphs are Harbor's own solid 512-canvas
/// assets; everything else is lucide, tinted through the stroke color.
class HarborIcon extends StatelessWidget {
  const HarborIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.semanticLabel,
  });

  final String name;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final bool isNav = HarborNavIcons.all.contains(name);
    final bool isUi = name.startsWith('ui:');
    final String path = isNav
        ? 'assets/harbor/nav-icons/$name.svg'
        : isUi
        ? 'assets/harbor/ui-icons/${name.substring(3)}.svg'
        : 'assets/lucide/$name.svg';
    // Optical sizing so every slot keeps the visual weight that read right:
    // lucide draws inside a 24-grid with ~2px margins, so it enlarges
    // slightly; Harbor's nav glyphs are solid full-bleed 512 canvases, so
    // they shrink. Harbor's Play wrapper scales play-filled by 0.82 in its
    // own component; the other ui glyphs draw exact. The slot stays exactly
    // `size` so layout never shifts.
    final double draw = isNav
        ? size * .72
        : isUi
        ? (name == HarborUiIcons.playFilled ? size * .82 : size)
        : size * 1.12;
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: SvgPicture.asset(
          path,
          width: draw,
          height: draw,
          fit: BoxFit.contain,
          colorFilter: ColorFilter.mode(color ?? Colors.white, BlendMode.srcIn),
          placeholderBuilder: (_) => SizedBox(width: draw, height: draw),
          semanticsLabel: semanticLabel,
        ),
      ),
    );
  }
}
