part of 'smb_media_source_io.dart';

class _SmbPlaybackLease implements MediaPlaybackLease {
  _SmbPlaybackLease(this.proxy, this.uris);

  final SmbRangeProxy proxy;
  final List<Uri> uris;
  var _released = false;

  @override
  Future<void> release() async {
    if (_released) return;
    _released = true;
    for (final uri in List<Uri>.of(uris)) {
      proxy.release(uri);
    }
    uris.clear();
  }
}
