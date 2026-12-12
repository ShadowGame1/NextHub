part of 'settings.dart';

// ---------------------------------------------------------------------------
// Harbor backup, ported from lib/backup.ts + views/settings/backup-row.tsx:
// - every portable SharedPreferences key is grouped into labeled sections
// - export writes a {format, version, app, exportedAt, data} JSON file into
//   the app Backups folder
// - restore validates the file, shows the sections it contains and writes the
//   keys back
// ---------------------------------------------------------------------------

const String _backupFormat = 'nexthub-backup';
const int _backupVersion = 1;

class NexthubBackupSection {
  const NexthubBackupSection(this.key, this.label, this.description, this.patterns,
      {this.warning = false});

  final String key;
  final String label;
  final String description;
  final List<String> patterns;
  final bool warning;
}

/// Harbor BACKUP_SECTIONS, adapted to nexthub's preference keys.
const List<NexthubBackupSection> nexthubBackupSections = [
  NexthubBackupSection(
    'interface',
    'Interface',
    'Glass effects, interface scale, tablet/TV layout and the source picker layout.',
    ['lightweight_ui_effects', 'interface_scale', 'tablet_tv_details_layout', 'source_picker_layout'],
  ),
  NexthubBackupSection(
    'player',
    'Player & subtitles',
    'Seek bar styling, subtitle preferences and the skip intro/credits toggles.',
    [
      'seek_bar_',
      'seek_dot_',
      'subtitle_',
      'skip_intro_',
      'enhanced_hdr_to_sdr',
    ],
  ),
  NexthubBackupSection(
    'sources',
    'Servers & add-ons',
    'Emby servers (including sign-in tokens) and Stremio add-on urls, plus API keys.',
    [
      'local_emby_servers',
      'stremio_addon_',
      'tmdb_api_key',
      'omdb_api_key',
      'mdblist_api_key',
      'tvdb_api_key',
      'fanart_api_key',
      'rpdb_api_key',
    ],
    warning: true,
  ),
  NexthubBackupSection(
    'watchlist',
    'My list & watchlist',
    'The titles you saved to My list.',
    ['my_box_items'],
  ),
  NexthubBackupSection(
    'watchProgress',
    'Watch progress & history',
    'Continue watching positions and last-played sources.',
    ['watch_progress_entries_v1'],
  ),
  NexthubBackupSection(
    'localLibrary',
    'On-device library',
    'The local video catalog and its matched metadata.',
    ['local_video_entries', 'local_video_catalog_cache'],
  ),
  NexthubBackupSection(
    'searchHistory',
    'Search history',
    'Your recent search queries.',
    ['search_history'],
  ),
  NexthubBackupSection(
    'miscState',
    'Cached state',
    'Dead-stream memory and dismissed review prompts. Recomputed as needed.',
    ['harbor.dead-streams.v1', 'local_review_dismissed_count'],
  ),
];

/// Harbor sectionOf: first matching prefix wins; nothing matches → excluded.
String? _backupSectionOf(String key) {
  for (final section in nexthubBackupSections) {
    for (final pattern in section.patterns) {
      if (key == pattern || key.startsWith(pattern)) return section.key;
    }
  }
  return null;
}

/// Harbor buildBackup: every stored preference grouped by selected sections.
Future<Map<String, String>> buildBackupData(Set<String>? selected) async {
  final prefs = await SharedPreferences.getInstance();
  final data = <String, String>{};
  for (final key in prefs.getKeys()) {
    final section = _backupSectionOf(key);
    if (section == null) continue;
    if (selected != null && selected.isNotEmpty && !selected.contains(section)) {
      continue;
    }
    final dynamic value = prefs.get(key);
    if (value != null) data[key] = json.encode(value);
  }
  return data;
}

/// Harbor downloadBackup → writes the JSON into the app Backups folder.
Future<String?> saveBackupFile(
  Map<String, String> data,
  List<String> sections,
) async {
  final channel = MethodChannel('com.example.nexthub/local_media');
  final directory = await channel.invokeMethod<String>('getAppBackupsDirectory');
  if (directory == null || directory.isEmpty) {
    throw StateError('Could not access the Backups folder.');
  }
  final stamp = DateTime.now().toIso8601String().substring(0, 10);
  final file = File('$directory${Platform.pathSeparator}nexthub-backup-$stamp.json');
  final payload = json.encode({
    'format': _backupFormat,
    'version': _backupVersion,
    'exportedAt': DateTime.now().toIso8601String(),
    'sections': sections,
    'data': data,
  });
  await file.writeAsString(payload, flush: true);
  return file.path;
}

/// Harbor parseBackup: validate format/version/data.
({String? error, Map<String, String> data, List<String> sections})?
parseBackupText(String text) {
  dynamic decoded;
  try {
    decoded = json.decode(text);
  } catch (_) {
    return null;
  }
  if (decoded is! Map || decoded['format'] != _backupFormat) {
    return null;
  }
  final raw = decoded['data'];
  if (raw is! Map || raw.isEmpty) return null;
  final data = <String, String>{};
  for (final entry in raw.entries) {
    if (entry.key is String && entry.value != null) {
      data[entry.key as String] = entry.value.toString();
    }
  }
  final sections = <String>[];
  final rawSections = decoded['sections'];
  if (rawSections is List) {
    for (final value in rawSections) {
      if (value is String) sections.add(value);
    }
  }
  return (error: null, data: data, sections: sections);
}

/// Harbor applyBackup: write the stored keys back.
Future<int> applyBackupData(Map<String, String> data) async {
  final prefs = await SharedPreferences.getInstance();
  var applied = 0;
  for (final entry in data.entries) {
    if (_backupSectionOf(entry.key) == null) continue;
    dynamic value;
    try {
      value = json.decode(entry.value);
    } catch (_) {
      value = entry.value;
    }
    if (value is List) {
      await prefs.setStringList(
        entry.key,
        value.map((item) => item.toString()).toList(),
      );
    } else if (value is bool) {
      await prefs.setBool(entry.key, value);
    } else if (value is num) {
      if (value is int) {
        await prefs.setInt(entry.key, value);
      } else {
        await prefs.setDouble(entry.key, value.toDouble());
      }
    } else {
      await prefs.setString(entry.key, value.toString());
    }
    applied++;
  }
  return applied;
}

/// Harbor BackupRow: section picker + export + restore inside Settings.
class _HarborBackupPanel extends StatefulWidget {
  const _HarborBackupPanel();

  @override
  State<_HarborBackupPanel> createState() => _HarborBackupPanelState();
}

class _HarborBackupPanelState extends State<_HarborBackupPanel> {
  final Map<String, bool> _selected = {
    for (final section in nexthubBackupSections) section.key: true,
  };
  bool _exporting = false;
  bool _restoring = false;
  List<(String path, String name, DateTime modified)> _backups = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_refreshBackups());
  }

  static MethodChannel get _storageChannel =>
      const MethodChannel('com.example.nexthub/local_media');

  Future<void> _refreshBackups() async {
    try {
      final directory = await _storageChannel.invokeMethod<String>(
        'getAppBackupsDirectory',
      );
      if (directory == null || directory.isEmpty) return;
      final dir = Directory(directory);
      if (!await dir.exists()) return;
      final files = <(String, String, DateTime)>[];
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        final stat = await entity.stat();
        files.add((
          entity.path,
          entity.path.split(Platform.pathSeparator).last,
          stat.modified,
        ));
      }
      files.sort((a, b) => b.$3.compareTo(a.$3));
      if (mounted) setState(() => _backups = files);
    } catch (_) {}
  }

  Future<void> _export() async {
    final selected = [
      for (final entry in _selected.entries)
        if (entry.value) entry.key,
    ];
    setState(() => _exporting = true);
    try {
      final data = await buildBackupData(selected.toSet());
      if (data.isEmpty) {
        if (mounted) {
          showAppToast(context, 'Nothing to back up in the selected sections.', error: true);
        }
        return;
      }
      final path = await saveBackupFile(data, selected);
      if (!mounted) return;
      showAppToast(context, 'Backup saved: ${path?.split(Platform.pathSeparator).last}');
      await _refreshBackups();
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not create the backup: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _restore(String path) async {
    setState(() => _restoring = true);
    try {
      final text = await File(path).readAsString();
      final parsed = parseBackupText(text);
      if (parsed == null) {
        if (mounted) {
          showAppToast(context, 'This is not a Nexthub backup file.', error: true);
        }
        return;
      }
      final applied = await applyBackupData(parsed.data);
      if (!mounted) return;
      showAppToast(
        context,
        'Restored $applied preferences. Restart the app to fully apply.',
      );
    } catch (error) {
      if (mounted) {
        showAppToast(context, 'Could not restore: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Section builders render inside the settings page's own ListView, so
    // this panel must not scroll itself (nested scrolling felt infinite).
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 720),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .03),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: .08)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
                Text(
                  'BACKUP & RESTORE',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .45),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose what to include in the backup file.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .55),
                    fontSize: 12.5,
                  ),
                ),
                const SizedBox(height: 14),
                ...nexthubBackupSections.map(
                  (section) => CheckboxListTile(
                    value: _selected[section.key] ?? true,
                    onChanged: (value) =>
                        setState(() => _selected[section.key] = value ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    activeColor: cyanColor,
                    title: Row(
                      children: [
                        Text(
                          section.label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (section.warning) ...[
                          const SizedBox(width: 8),
                          HarborIcon(
                            HarborIcons.warning_amber_rounded,
                            size: 14,
                            color: Colors.orangeAccent.withValues(alpha: .8),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      section.description,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: .45),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _exporting ? null : _export,
                  icon: _exporting
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : const HarborIcon(HarborIcons.download_rounded, color: Colors.black),
                  label: const Text(
                    'Create backup',
                    style: TextStyle(color: Colors.black, fontWeight: FontWeight.w800),
                  ),
                  style: FilledButton.styleFrom(backgroundColor: cyanColor),
                ),
                const SizedBox(height: 20),
                Text(
                  'RESTORE FROM FILE',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: .45),
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                  ),
                ),
                const SizedBox(height: 8),
                if (_backups.isEmpty)
                  Text(
                    'No backups found yet. Created backups are stored in the app Backups folder.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: .4),
                      fontSize: 12,
                    ),
                  )
                else
                  ..._backups.map(
                    (backup) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: _restoring ? null : () => unawaited(_restore(backup.$1)),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const HarborIcon(
                                HarborIcons.restore_rounded,
                                size: 18,
                                color: Colors.white54,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      backup.$2,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      '${backup.$3.month}/${backup.$3.day}/${backup.$3.year}'
                                      ' · ${(backup.$3.hour).toString()}:${backup.$3.minute.toString().padLeft(2, '0')}',
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: .4),
                                        fontSize: 10.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const HarborIcon(
                                HarborIcons.upload_rounded,
                                size: 16,
                                color: Colors.white38,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}
