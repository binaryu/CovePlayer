class WebDavProxyFile {
  const WebDavProxyFile({
    required this.name,
    required this.size,
    this.isDirectory = false,
  });

  final String name;
  final int size;
  final bool isDirectory;
}

typedef WebDavProxyStat = Future<WebDavProxyFile> Function(Uri resource);
typedef WebDavProxyOpenRead =
    Future<Stream<List<int>>> Function(
      Uri resource, {
      int? start,
      int? endExclusive,
    });

/// Browsers cannot host the source-owned loopback Range proxy.
class WebDavRangeProxy {
  WebDavRangeProxy({
    required WebDavProxyStat stat,
    required WebDavProxyOpenRead openRead,
  });

  bool get isSupported => false;

  Future<Uri> urlFor(Uri resource) => Future<Uri>.error(
    UnsupportedError('WebDAV Range proxy is unavailable in browsers.'),
  );

  void release(Uri proxyUrl) {}

  Future<void> dispose() async {}
}
