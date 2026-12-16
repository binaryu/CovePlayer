/// Source-neutral media contracts.
///
/// A resource reference is only meaningful together with its source id. UI and
/// playback code must ask a [MediaSource] to resolve images and playback
/// instead of constructing a file or network URL from a resource id.
library;

enum MediaSourceKind { server, local, remote }

enum MediaResourceKind { folder, video, audio }

enum MediaImageKind { primary, backdrop }

enum MediaBrowseScope { children, favorites, history, continueWatching }

enum MediaPlaybackMethod { direct, directStream, transcode, offline }

class MediaSourceDescriptor {
  const MediaSourceDescriptor({
    required this.id,
    required this.name,
    required this.kind,
  });

  final String id;
  final String name;
  final MediaSourceKind kind;
}

/// Opaque identifier for a resource owned by one [MediaSource].
class MediaResourceRef {
  const MediaResourceRef({required this.sourceId, required this.resourceId});

  final String sourceId;
  final String resourceId;

  @override
  String toString() => '$sourceId:$resourceId';

  @override
  bool operator ==(Object other) =>
      other is MediaResourceRef &&
      other.sourceId == sourceId &&
      other.resourceId == resourceId;

  @override
  int get hashCode => Object.hash(sourceId, resourceId);
}

class MediaUserState {
  const MediaUserState({
    this.isFavorite = false,
    this.resumePosition = Duration.zero,
    this.lastPlayedAt,
    this.isPlayed = false,
    this.externalSubtitleLabel,
    this.externalSubtitlesDisabled = false,
  });

  final bool isFavorite;
  final Duration resumePosition;
  final DateTime? lastPlayedAt;
  final bool isPlayed;
  final String? externalSubtitleLabel;
  final bool externalSubtitlesDisabled;

  bool get hasResume => !isPlayed && resumePosition > Duration.zero;
}

/// Metadata available in browse results and detail views.
class MediaResource {
  const MediaResource({
    required this.ref,
    required this.title,
    required this.kind,
    this.parent,
    this.year,
    this.duration,
    this.overview,
    this.userState = const MediaUserState(),
  });

  final MediaResourceRef ref;
  final String title;
  final MediaResourceKind kind;
  final MediaResourceRef? parent;
  final int? year;
  final Duration? duration;
  final String? overview;
  final MediaUserState userState;

  bool get isContainer => kind == MediaResourceKind.folder;
  bool get isPlayable => !isContainer;
}

class MediaResourceDetail {
  const MediaResourceDetail({
    required this.resource,
    this.genres = const [],
    this.rating,
  });

  final MediaResource resource;
  final List<String> genres;
  final double? rating;
}

class MediaImage {
  const MediaImage({required this.uri, this.headers = const {}});

  final Uri uri;
  final Map<String, String> headers;
}

class MediaBrowseRequest {
  const MediaBrowseRequest({
    this.parent,
    this.scope = MediaBrowseScope.children,
    this.query,
    this.offset = 0,
    this.limit = 60,
    this.refresh = false,
  });

  /// The container to browse. A non-empty [query] may search its descendants.
  final MediaResourceRef? parent;
  final MediaBrowseScope scope;
  final String? query;
  final int offset;
  final int limit;
  final bool refresh;
}

class MediaBrowsePage {
  const MediaBrowsePage({required this.items, required this.total});

  final List<MediaResource> items;
  final int total;
}

class MediaQueue {
  const MediaQueue({required this.items, required this.currentIndex});

  final List<MediaResource> items;
  final int currentIndex;
}

class MediaExternalSubtitle {
  const MediaExternalSubtitle({
    required this.uri,
    required this.label,
    this.codec,
    this.companionUri,
    this.selectedByDefault = false,
    this.cues = const [],
  });

  final Uri uri;
  final String label;
  final String? codec;
  final Uri? companionUri;
  final bool selectedByDefault;
  final List<MediaSubtitleCue> cues;

  bool get isVobSubSidecar =>
      codec?.trim().toLowerCase() == 'vobsub' ||
      (uri.pathSegments.isNotEmpty &&
          uri.pathSegments.last.toLowerCase().endsWith('.idx'));
}

/// A parsed textual subtitle cue used by the in-player timeline search.
///
/// Bitmap subtitles and textual subtitles that cannot be parsed simply carry
/// an empty cue list; playback still uses their original URI.
class MediaSubtitleCue {
  const MediaSubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;

  bool get isValid =>
      start >= Duration.zero && end > start && text.trim().isNotEmpty;
}

class MediaExternalAudio {
  const MediaExternalAudio({
    required this.uri,
    required this.label,
    this.codec,
    this.language,
    this.selectedByDefault = false,
  });

  final Uri uri;
  final String label;
  final String? codec;
  final String? language;
  final bool selectedByDefault;
}

/// A discovered external audio track that could not be made playable.
///
/// The failure is kept separate from [MediaExternalAudio] so a source never
/// has to expose an unsafe or unusable URI just to report the item in a
/// player picker.
class MediaExternalAudioFailure {
  const MediaExternalAudioFailure({
    required this.label,
    required this.message,
    this.codec,
    this.language,
  });

  final String label;
  final String message;
  final String? codec;
  final String? language;
}

/// A source-owned playback result.
///
/// [sessionId] is opaque to callers. Network-backed sources can use it to
/// correlate subsequent [recordPlayback] calls without exposing credentials.
class MediaPlayback {
  const MediaPlayback({
    required this.resource,
    required this.uri,
    required this.method,
    this.headers = const {},
    this.resumePosition = Duration.zero,
    this.sessionId,
    this.externalSubtitles = const [],
    this.externalAudioTracks = const [],
    this.externalAudioFailures = const [],
    this.danmakuUri,
    this.danmakuHeaders = const {},
    this.lease,
  });

  final MediaResourceRef resource;
  final Uri uri;
  final MediaPlaybackMethod method;
  final Map<String, String> headers;
  final Duration resumePosition;
  final String? sessionId;
  final List<MediaExternalSubtitle> externalSubtitles;
  final List<MediaExternalAudio> externalAudioTracks;
  final List<MediaExternalAudioFailure> externalAudioFailures;
  final Uri? danmakuUri;
  final Map<String, String> danmakuHeaders;
  final MediaPlaybackLease? lease;

  /// Releases source-owned resources such as loopback proxy URLs.
  ///
  /// Implementations must make this operation idempotent because a playback
  /// can be abandoned by more than one lifecycle path.
  Future<void> release() => lease?.release() ?? Future<void>.value();
}

class MediaPlaybackProgress {
  const MediaPlaybackProgress({
    required this.position,
    this.duration,
    this.completed = false,
    this.updatedAt,
  });

  final Duration position;
  final Duration? duration;
  final bool completed;
  final DateTime? updatedAt;
}

/// Common boundary for server, local, and later user-authorized sources.
///
/// Implementations own authorization, indexing, and playback-session details.
/// This contract deliberately has no proxy, plugin, or third-party-content
/// capability.
abstract interface class MediaSource {
  MediaSourceDescriptor get descriptor;

  Future<MediaBrowsePage> browse(MediaBrowseRequest request);
  Future<MediaResourceDetail> detail(MediaResourceRef resource);
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  });
  Future<MediaQueue> queueFor(MediaResourceRef resource);
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource);
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  });
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  );
}

/// Optional capability for sources that can persist a manual watched state.
///
/// The state is source-owned and separate from playback history: marking an
/// item watched must not invent a playback event.
abstract interface class MediaPlayedStateSource {
  Future<void> setPlayed(MediaResourceRef resource, {required bool isPlayed});
}

/// Optional source capability for persisting a local or remote sidecar choice.
///
/// A null [label] records an explicit subtitle-off choice. Sources match the
/// normalized label instead of persisting an unstable player track index.
abstract interface class MediaSubtitlePreferenceSource {
  Future<void> rememberExternalSubtitle(
    MediaResourceRef resource, {
    required String? label,
  });
}

/// Optional lifecycle contract for sources that own clients or local proxies.
abstract interface class DisposableMediaSource {
  void dispose();
}

/// Optional lifecycle boundary for canceling in-flight source requests when a
/// browse generation is replaced or its owner is disposed.
abstract interface class CancellableMediaSource {
  void cancelPendingRequests();
}

/// Resources owned by one resolved playback plan.
abstract interface class MediaPlaybackLease {
  Future<void> release();
}

/// A resolved local-media session that can use the common player surface.
///
/// The source remains responsible for local progress and queue resolution;
/// the player must not turn this into a server playback session.
class LocalPlaybackSession {
  const LocalPlaybackSession({
    required this.source,
    required this.resource,
    required this.playback,
    required this.queue,
  });

  final MediaSource source;
  final MediaResource resource;
  final MediaPlayback playback;
  final MediaQueue queue;
}

/// Lookup boundary for callers that only retain a [MediaResourceRef].
class MediaSourceCatalog {
  MediaSourceCatalog(Iterable<MediaSource> sources) {
    for (final source in sources) {
      final previous = _sources[source.descriptor.id];
      if (previous != null) {
        throw ArgumentError.value(
          source.descriptor.id,
          'sources',
          'source ids must be unique',
        );
      }
      _sources[source.descriptor.id] = source;
    }
  }

  final Map<String, MediaSource> _sources = {};

  Iterable<MediaSource> get sources => _sources.values;

  MediaSource sourceFor(MediaResourceRef resource) {
    final source = _sources[resource.sourceId];
    if (source == null) {
      throw MediaSourceException('The requested media source is unavailable.');
    }
    return source;
  }
}

class MediaSourceException implements Exception {
  const MediaSourceException(this.message);

  final String message;

  @override
  String toString() => message;
}
