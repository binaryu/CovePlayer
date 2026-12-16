import 'media_source.dart';
import 'local_media_state_store.dart';
import 'local_subtitle_text_cache.dart';
import 'remote_media_connection.dart';

/// SMB requires a socket transport and loopback Range proxy, neither of which
/// is available to browser builds.
class SmbEntry {
  const SmbEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.size,
  });

  final String path;
  final String name;
  final bool isDirectory;
  final int size;
}

abstract interface class SmbBackend {
  Future<List<SmbEntry>> list(String path);
  Future<SmbEntry> stat(String path);
  Future<Stream<List<int>>> openRead(
    String path, {
    int? start,
    int? endExclusive,
  });
  Future<List<int>> readBytes(String path, {required int maximumBytes});
}

class SmbConnectBackend implements SmbBackend {
  SmbConnectBackend(this.connection);

  final RemoteMediaConnection connection;

  Future<T> _unsupported<T>() => Future<T>.error(
    const MediaSourceException(
      'SMB media sources are unavailable in browsers.',
    ),
  );

  @override
  Future<List<SmbEntry>> list(String path) => _unsupported();

  @override
  Future<SmbEntry> stat(String path) => _unsupported();

  @override
  Future<Stream<List<int>>> openRead(
    String path, {
    int? start,
    int? endExclusive,
  }) => _unsupported();

  @override
  Future<List<int>> readBytes(String path, {required int maximumBytes}) =>
      _unsupported();
}

class SmbRangeProxy {
  Never _unsupported() =>
      throw UnsupportedError('SMB media sources are unavailable in browsers.');

  String register(SmbBackend backend) => _unsupported();

  void unregister(String token) {}

  Future<Uri> urlFor(String token, String path) => _unsupported();

  void release(Uri proxyUrl) {}

  Future<void> dispose() async {}
}

class SmbMediaSource
    implements
        MediaSource,
        MediaPlayedStateSource,
        MediaSubtitlePreferenceSource,
        DisposableMediaSource {
  SmbMediaSource({
    required this.connection,
    SmbBackend? backend,
    SmbRangeProxy? proxy,
    LocalMediaStateStore? stateStore,
    LocalSubtitleTextCache? subtitleTextCache,
  }) : descriptor = MediaSourceDescriptor(
         id: 'smb-${connection.id}',
         name: connection.name,
         kind: MediaSourceKind.remote,
       );

  final RemoteMediaConnection connection;

  @override
  final MediaSourceDescriptor descriptor;

  Future<T> _unsupported<T>() => Future<T>.error(
    const MediaSourceException(
      'SMB media sources are unavailable in browsers.',
    ),
  );

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) => _unsupported();

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef resource) =>
      _unsupported();

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  }) => _unsupported();

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) => _unsupported();

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) =>
      _unsupported();

  @override
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  }) => _unsupported();

  @override
  Future<void> setPlayed(MediaResourceRef resource, {required bool isPlayed}) =>
      _unsupported();

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) => _unsupported();

  @override
  Future<void> rememberExternalSubtitle(
    MediaResourceRef resource, {
    required String? label,
  }) => _unsupported();

  @override
  void dispose() {}
}
