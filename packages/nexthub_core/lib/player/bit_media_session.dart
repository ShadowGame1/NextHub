// The system media session bridge. HyperOS's island, Android's
// quick-settings media card, Samsung's media panel and every other OEM
// surface read the platform MediaSession — this mirrors the held mini
// player session into it, so the app shows up there on all devices.
//
// Swiping the island card / media notification away acts like the mini
// player's X: playback stops, progress is persisted and the mini undocks.

part of 'player.dart';

class BitMediaSession extends audio.BaseAudioHandler {
  BitHeldPlayback? _holder;
  final List<VoidCallback> _listeners = [];
  bool _endingSession = false;

  void _push() => _pushState();

  bool _lastPushedPlaying = false;
  Duration _lastPushedPosition = Duration.zero;

  // The island's dismiss button reads as an X, like the mini player's.
  static const audio.MediaControl _closeControl = audio.MediaControl(
    androidIcon: 'drawable/audio_service_close',
    label: 'Close',
    action: audio.MediaAction.stop,
  );

  /// Docks the media session onto a held playback session. Idempotent.
  void attach(BitHeldPlayback holder) {
    nexLog('MEDIA: attach ${holder.item.title}');
    if (_holder == holder) return;
    detachHolder(_holder);
    _holder = holder;
    final item = holder.item;
    final duration = holder.duration.value;
    mediaItem.add(
      audio.MediaItem(
        id: 'nexthub://${item.id}',
        title: item.title,
        artist: item.meta.isEmpty ? 'NextHub' : item.meta,
        album: 'NextHub',
        artUri: item.poster.isNotEmpty ? Uri.tryParse(item.poster) : null,
        duration: duration > Duration.zero ? duration : null,
      ),
    );
    final push = _push;
    holder.playing.addListener(push);
    holder.position.addListener(push);
    holder.duration.addListener(push);
    _listeners.add(push);
    _lastPushedPlaying = holder.playing.value;
    _lastPushedPosition = holder.position.value;
    _pushForced();
  }

  void _pushForced() {
    _lastPushedPlaying = !_lastPushedPlaying;
    _pushState();
  }

  /// Lifts the media session off a held playback session. Idempotent.
  void detachHolder(BitHeldPlayback? holder) {
    nexLog('MEDIA: detach holder=${holder != null ? holder.item.title : "null"}');
    if (_holder == null) return;
    if (holder != null && _holder != holder) return;
    final push = _listeners.removeLast();
    final last = _holder;
    last?.playing.removeListener(push);
    last?.position.removeListener(push);
    last?.duration.removeListener(push);
    _holder = null;
    playbackState.add(
      audio.PlaybackState(
        processingState: audio.AudioProcessingState.idle,
        playing: false,
        controls: const [],
        systemActions: const {},
      ),
    );
    mediaItem.add(null);
  }

  void _pushState() {
    final holder = _holder;
    if (holder == null) return;
    final playing = holder.playing.value;
    final position = holder.position.value;
    final duration = holder.duration.value;
    // The system projects the position from the last update (speed 1.0),
    // so the 25Hz position stream must NOT flood the session. Push only
    // real changes: play/pause, a seek jump, or a forced first push.
    final jumped =
        (position - _lastPushedPosition).abs() > const Duration(seconds: 5);
    if (playing == _lastPushedPlaying && !jumped) return;
    _lastPushedPlaying = playing;
    _lastPushedPosition = position;
    playbackState.add(
      audio.PlaybackState(
        processingState: audio.AudioProcessingState.ready,
        playing: playing,
        updatePosition: position,
        bufferedPosition: position,
        speed: playing ? 1.0 : 0.0,
        // The notification/island buttons: pause while playing, play
        // while paused, stop to end the session, and a seek bar.
        controls: playing
            ? const [audio.MediaControl.pause, _closeControl]
            : const [audio.MediaControl.play, _closeControl],
        androidCompactActionIndices: const [0, 1],
        systemActions: const {audio.MediaAction.seek},
      ),
    );
    final current = mediaItem.value;
    if (current != null &&
        duration > Duration.zero &&
        current.duration != duration) {
      mediaItem.add(current.copyWith(duration: duration));
    }
  }

  @override
  Future<void> play() async {
    final holder = _holder;
    if (holder != null && !holder.player.state.playing) {
      holder.togglePlay();
    }
  }

  @override
  Future<void> pause() async {
    final holder = _holder;
    if (holder != null && holder.player.state.playing) {
      holder.togglePlay();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final holder = _holder;
    if (holder != null) {
      await holder.player.seek(position);
    }
  }

  @override
  Future<void> stop() async {
    nexLog('MEDIA: system stop (card swiped away)');
    // The card was swiped away: exactly the X on the mini player.
    final holder = _holder;
    detachHolder(holder);
    if (holder != null && !_endingSession) {
      _endingSession = true;
      try {
        holder.closeSession();
      } catch (_) {}
      _endingSession = false;
    }
  }
}

final BitMediaSession bitMediaSession = BitMediaSession();
