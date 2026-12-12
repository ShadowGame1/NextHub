/// Harbor play flow settings: ask-where-to-watch + the resume prompt.
/// Play's two decision lists ("Where Play looks first" and "When you
/// press Play") and the resume preferences, persisted to
/// SharedPreferences. UI-free — settings pages and the picker both
/// import it.
library;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HarborPlayFlowSettings {
  HarborPlayFlowSettings._();
  static final HarborPlayFlowSettings instance = HarborPlayFlowSettings._();
  static const _whereKey = 'harbor_where_play_looks_first';
  static const _pressKey = 'harbor_press_play';
  static const _resumeOffKey = 'harbor_resume_left_off';
  static const _askResumeKey = 'harbor_ask_resume';

  /// Where Play looks first: ask every time, prefer online streams,
  /// prefer this device, prefer a home server.
  final ValueNotifier<String> wherePlayLooksFirst = ValueNotifier(
    'ask_every_time',
  );
  static const whereOptions = [
    ('ask_every_time', 'Ask every time'),
    ('prefer_online', 'Prefer online streams'),
    ('prefer_device', 'Prefer this device'),
    ('prefer_home_server', 'Prefer a home server'),
  ];

  /// When you press Play: instant best-ranked stream, or pick a source.
  /// Default is 'pick_a_source' here — playback must never start without
  /// the user choosing a source.
  final ValueNotifier<String> pressPlay = ValueNotifier('pick_a_source');
  static const pressPlayOptions = [
    ('instant', 'Instant'),
    ('pick_a_source', 'Pick a source'),
  ];

  /// Resume where you left off (off = always start from the beginning).
  final ValueNotifier<bool> resumeWhereLeftOff = ValueNotifier(true);

  /// Ask to resume or start over (the Harbor resume card).
  final ValueNotifier<bool> askResumeStartOver = ValueNotifier(true);
  bool _loaded = false;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final preferences = await SharedPreferences.getInstance();
    wherePlayLooksFirst.value =
        preferences.getString(_whereKey) ?? 'ask_every_time';
    pressPlay.value =
        preferences.getString(_pressKey) ?? 'pick_a_source';
    resumeWhereLeftOff.value = preferences.getBool(_resumeOffKey) ?? true;
    askResumeStartOver.value = preferences.getBool(_askResumeKey) ?? true;
  }

  Future<void> setWherePlayLooksFirst(String value) async {
    wherePlayLooksFirst.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_whereKey, value);
  }

  Future<void> setPressPlay(String value) async {
    pressPlay.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_pressKey, value);
  }

  Future<void> setResumeWhereLeftOff(bool value) async {
    resumeWhereLeftOff.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_resumeOffKey, value);
  }

  Future<void> setAskResumeStartOver(bool value) async {
    askResumeStartOver.value = value;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_askResumeKey, value);
  }
}
