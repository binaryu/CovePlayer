/// An upstream work and episode identity extracted only from known URL forms.
class DanmakuWorkEpisode {
  const DanmakuWorkEpisode._({
    required this.provider,
    required this.workId,
    required this.episodeUrl,
  });

  final String provider;
  final String workId;
  final Uri episodeUrl;

  static DanmakuWorkEpisode? parse(String? value) {
    if (value == null || value.length > 512) return null;
    final uri = Uri.tryParse(value.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port != 443) {
      return null;
    }
    final parts = uri.pathSegments;
    final host = uri.host.toLowerCase();
    if (host == 'v.qq.com' &&
        parts.length == 4 &&
        parts[0] == 'x' &&
        parts[1] == 'cover' &&
        RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(parts[2]) &&
        RegExp(r'^[A-Za-z0-9_-]{1,128}\.html$').hasMatch(parts[3])) {
      return DanmakuWorkEpisode._(
        provider: 'tencent',
        workId: parts[2],
        episodeUrl: Uri.https('v.qq.com', '/x/cover/${parts[2]}/${parts[3]}'),
      );
    }
    if (host == 'www.mgtv.com' &&
        parts.length == 3 &&
        parts[0] == 'b' &&
        RegExp(r'^\d{1,20}$').hasMatch(parts[1]) &&
        RegExp(r'^\d{1,20}\.html$').hasMatch(parts[2])) {
      return DanmakuWorkEpisode._(
        provider: 'imgo',
        workId: parts[1],
        episodeUrl: Uri.https('www.mgtv.com', '/b/${parts[1]}/${parts[2]}'),
      );
    }
    return null;
  }
}
