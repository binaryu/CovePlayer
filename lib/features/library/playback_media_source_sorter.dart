import 'playback_media_source.dart';
import 'playback_release_identity.dart';
import '../player/player_setting_models.dart';

/// Stable ordering for versions returned by Emby/Jellyfin PlaybackInfo.
///
/// Server ordering is not deterministic across the two backends. Cove keeps
/// the source chosen by a user explicit, but every automatic/UI listing uses
/// this same comparator so a refresh cannot make the default version drift.
abstract final class PlaybackMediaSourceSorter {
  static List<PlaybackMediaSource> sort(
    Iterable<PlaybackMediaSource> values, {
    PlaybackVersionPreference preference = PlaybackVersionPreference.automatic,
  }) {
    final sorted = List<PlaybackMediaSource>.of(values);
    if (preference != PlaybackVersionPreference.serverOrder) {
      sorted.sort(
        (left, right) => compareForPreference(left, right, preference),
      );
    }
    return List<PlaybackMediaSource>.unmodifiable(sorted);
  }

  static int compare(PlaybackMediaSource left, PlaybackMediaSource right) {
    var result = _directRank(right).compareTo(_directRank(left));
    if (result != 0) return result;
    result = _positive(right.height).compareTo(_positive(left.height));
    if (result != 0) return result;
    result = _hdrRank(right).compareTo(_hdrRank(left));
    if (result != 0) return result;
    result = _positive(right.videoBitDepth)
        .compareTo(_positive(left.videoBitDepth));
    if (result != 0) return result;
    result = _positive(right.bitrate).compareTo(_positive(left.bitrate));
    if (result != 0) return result;
    result = _positiveDouble(right.videoFrameRate)
        .compareTo(_positiveDouble(left.videoFrameRate));
    if (result != 0) return result;
    return left.id.compareTo(right.id);
  }

  static int compareForPreference(
    PlaybackMediaSource left,
    PlaybackMediaSource right,
    PlaybackVersionPreference preference,
  ) {
    if (preference == PlaybackVersionPreference.directPlay) {
      final result = _directRank(right).compareTo(_directRank(left));
      return result == 0 ? left.id.compareTo(right.id) : result;
    }
    if (preference == PlaybackVersionPreference.highestQuality) {
      var result = _positive(right.height).compareTo(_positive(left.height));
      if (result != 0) return result;
      result = _hdrRank(right).compareTo(_hdrRank(left));
      if (result != 0) return result;
      result = _positive(right.videoBitDepth)
          .compareTo(_positive(left.videoBitDepth));
      if (result != 0) return result;
      result = _positive(right.bitrate).compareTo(_positive(left.bitrate));
      if (result != 0) return result;
      result = _positiveDouble(right.videoFrameRate)
          .compareTo(_positiveDouble(left.videoFrameRate));
      if (result != 0) return result;
      result = _directRank(right).compareTo(_directRank(left));
      if (result != 0) return result;
      return left.id.compareTo(right.id);
    }
    return compare(left, right);
  }

  /// Maps raw PlaybackInfo maps through the same public display model before
  /// applying its order. That keeps the protocol and detail-page defaults in
  /// lockstep while preserving the raw payload used for negotiation.
  static List<Map<String, dynamic>> sortJsonSources(
    Iterable<Map<String, dynamic>> values, {
    PlaybackVersionPreference preference = PlaybackVersionPreference.automatic,
  }) {
    if (preference == PlaybackVersionPreference.serverOrder) {
      return values.toList(growable: false);
    }
    final indexed = values
        .toList(growable: false)
        .indexed
        .map(
          (entry) => (
            raw: entry.$2,
            source: PlaybackMediaSource.fromJson(entry.$2, index: entry.$1),
          ),
        )
        .toList(growable: false);
    indexed.sort(
      (left, right) =>
          compareForPreference(left.source, right.source, preference),
    );
    return indexed.map((entry) => entry.raw).toList(growable: false);
  }

  static List<String> candidateIds(
    Iterable<PlaybackMediaSource> values, {
    required String selectedId,
    PlaybackSourceFingerprint? preferredFingerprint,
    PlaybackVersionPreference preference = PlaybackVersionPreference.automatic,
  }) {
    final sources = sort(values, preference: preference).toList();
    final selected = sources
        .where((source) => source.id == selectedId)
        .firstOrNull;
    final selectedIdentity = selected == null
        ? null
        : parsePlaybackReleaseIdentity(selected.label);
    sources.sort((left, right) {
      if (left.id == selectedId) return -1;
      if (right.id == selectedId) return 1;
      var result = 0;
      if (selectedIdentity != null) {
        result = selectedIdentity
            .matchScore(parsePlaybackReleaseIdentity(right.label))
            .compareTo(
              selectedIdentity.matchScore(
                parsePlaybackReleaseIdentity(left.label),
              ),
            );
        if (result != 0) return result;
      }
      if (preferredFingerprint != null) {
        result = preferredFingerprint
            .matchScore(right.selectionFingerprint)
            .compareTo(
              preferredFingerprint.matchScore(left.selectionFingerprint),
            );
        if (result != 0) return result;
      }
      return compareForPreference(left, right, preference);
    });
    return List.unmodifiable(sources.map((source) => source.id));
  }

  static int _directRank(PlaybackMediaSource source) =>
      source.supportsDirectPlay
      ? 2
      : source.supportsDirectStream
      ? 1
      : 0;

  static int _hdrRank(PlaybackMediaSource source) {
    final value = '${source.videoRange ?? ''} ${source.videoColorSpace ?? ''}'
        .toLowerCase();
    if (value.contains('dolby') || value.contains('dovi')) return 3;
    if (value.contains('hdr10+') || value.contains('hdr10plus')) return 2;
    if (value.contains('hdr')) return 1;
    return 0;
  }

  static int _positive(int? value) => value != null && value > 0 ? value : 0;
  static double _positiveDouble(double? value) =>
      value != null && value.isFinite && value > 0 ? value : 0;
}
