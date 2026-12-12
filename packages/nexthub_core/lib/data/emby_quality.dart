part of 'data.dart';

// ---------------------------------------------------------------------------
// Harbor media-server quality presets, ported from lib/media-server/quality.ts
// (MEDIA_SERVER_QUALITIES / qualityPreset / versionFitsQuality /
// connectionQuality) and jellyfin-emby.ts playback():
// - per-server preferred quality; "original" direct-plays
// - a preset below the version's height/bitrate makes Emby transcode
//   (PlaybackInfo MaxStreamingBitrate + TranscodingUrl)
// - the player exposes Harbor's home-server quality control for emby sources
// ---------------------------------------------------------------------------

class EmbyQualityPreset {
  const EmbyQualityPreset(this.id, this.label, {this.maxWidth, this.maxHeight, this.maxBitrateKbps});

  final String id;
  final String label;
  final int? maxWidth;
  final int? maxHeight;
  final int? maxBitrateKbps;
}

/// Harbor MEDIA_SERVER_QUALITIES, in order.
const List<EmbyQualityPreset> embyQualityPresets = [
  EmbyQualityPreset('original', 'Original'),
  EmbyQualityPreset('4k-40', '4K · 40 Mbps', maxWidth: 3840, maxHeight: 2160, maxBitrateKbps: 40000),
  EmbyQualityPreset(
    '1080p-20',
    '1080p · 20 Mbps',
    maxWidth: 1920,
    maxHeight: 1080,
    maxBitrateKbps: 20000,
  ),
  EmbyQualityPreset(
    '1080p-12',
    '1080p · 12 Mbps',
    maxWidth: 1920,
    maxHeight: 1080,
    maxBitrateKbps: 12000,
  ),
  EmbyQualityPreset('720p-4', '720p · 4 Mbps', maxWidth: 1280, maxHeight: 720, maxBitrateKbps: 4000),
  EmbyQualityPreset('480p-2', '480p · 2 Mbps', maxWidth: 854, maxHeight: 480, maxBitrateKbps: 2000),
  EmbyQualityPreset(
    '360p-0.7',
    '360p · 0.7 Mbps',
    maxWidth: 640,
    maxHeight: 360,
    maxBitrateKbps: 700,
  ),
];

/// Harbor qualityPreset.
EmbyQualityPreset embyQualityPreset(String quality) =>
    embyQualityPresets.firstWhere(
      (entry) => entry.id == quality,
      orElse: () => embyQualityPresets.first,
    );

/// Harbor versionFitsQuality over an Emby MediaSource map.
bool embyVersionFitsQuality(Map<String, dynamic> mediaSource, String quality) {
  if (quality == 'original') return true;
  final preset = embyQualityPreset(quality);
  int? height;
  int? bitrate;
  final streams = mediaSource['MediaStreams'];
  if (streams is List) {
    for (final stream in streams) {
      if (stream is! Map) continue;
      if (stream['Type']?.toString().toLowerCase() != 'video') continue;
      final value = stream['Height'];
      if (value is num) height = value.toInt();
      final rate = stream['BitRate'];
      if (rate is num) bitrate = rate.toInt();
      break;
    }
  }
  if (height == null) {
    final value = mediaSource['Height'];
    if (value is num) height = value.toInt();
  }
  if (bitrate == null) {
    final value = mediaSource['Bitrate'];
    if (value is num) bitrate = value.toInt();
  }
  final fitsHeight = height == null || height <= (preset.maxHeight ?? 1 << 30);
  final fitsBitrate = bitrate == null || bitrate <= (preset.maxBitrateKbps ?? 1 << 30) * 1000;
  return fitsHeight && fitsBitrate;
}

/// Harbor connectionQuality: the server's preferred quality.
String embyConnectionQuality(EmbyServerConfig server) =>
    server.preferredQuality.isEmpty || server.preferredQuality == 'original'
        ? 'original'
        : server.preferredQuality;
