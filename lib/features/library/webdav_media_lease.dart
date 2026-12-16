part of 'webdav_media_source.dart';

class _WebDavPlaybackLease implements MediaPlaybackLease {
  _WebDavPlaybackLease(this.proxy, this.uris);

  final WebDavRangeProxy proxy;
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
