import '../core/network/cove_user_agent.dart';
import '../core/network/cove_http_client.dart';

class MpvOpenFailure {
  const MpvOpenFailure({
    required this.category,
    required this.stage,
    required this.message,
  });

  final String category;
  final String stage;
  final String message;
}

/// Shared limits and error recognition for the native MPV network path.
class MpvNetworkPolicy {
  MpvNetworkPolicy._();

  /// Keep CovePlayer's identity visible to media servers. Media-source or
  /// provider headers cannot override the native libmpv identity.
  static const defaultUserAgent = covePlayerUserAgent;
  static const tlsVerificationFailure = 'MPV 无法启用证书校验，已停止播放';
  static const tlsStopRequested = 'MPV 无法启用证书校验，已请求停止播放';
  static const tlsStopFailure = 'MPV 无法启用证书校验，请退出播放器';
  static const proxyConfigurationFailure = 'MPV 无法使用配置的视频代理';

  static String userAgentFor(Map<String, String> _) => defaultUserAgent;

  static Uri? proxyFor(Uri source) {
    final route = CoveNetworkSecurity.routeFor(CoveNetworkService.mediaServer);
    if (route.mode != CoveProxyMode.http ||
        (source.scheme != 'http' && source.scheme != 'https') ||
        const {'localhost', '127.0.0.1', '::1'}.contains(source.host) ||
        route.shouldBypass(source)) {
      return null;
    }
    return Uri(
      scheme: 'http',
      userInfo: route.username.isEmpty
          ? null
          : '${route.username}:${route.password}',
      host: route.host,
      port: route.port,
    );
  }

  static Map<String, String> requestHeadersFor(Map<String, String> headers) {
    // MPV uses byte ranges for normal playback and seeking. A compressed
    // response cannot preserve those offsets, so keep the transport identity
    // explicit even when a provider advertises another encoding.
    final result = <String, String>{
      for (final entry in headers.entries)
        if (entry.key.toLowerCase() != 'accept-encoding')
          entry.key: entry.value,
    };
    result['Accept-Encoding'] = 'identity';
    return withCovePlayerUserAgent(result);
  }

  /// MediaKit 1.1.11 initializes libmpv with a five-second timeout. That is
  /// too short for an Emby/Jellyfin server that has to open a remote file or
  /// begin a transcode, while still keeping a failed connection bounded.
  static const initialReadTimeout = Duration(seconds: 30);

  static String get initialReadTimeoutSeconds =>
      initialReadTimeout.inSeconds.toString();

  /// FFmpeg reports socket ETIMEDOUT as the signed value -110, which appears
  /// in libmpv logs as the unsigned hexadecimal value 0xffffff92.
  static bool isInitialReadTimeout(String error) {
    final normalized = error.toLowerCase();
    if (!normalized.contains('ffurl_read')) return false;
    return normalized.contains('0xffffff92') ||
        normalized.contains('-110') ||
        normalized.contains('timed out') ||
        normalized.contains('timeout');
  }

  static bool isSubtitleError(String error) {
    final normalized = error.toLowerCase();
    if (normalized.contains('subtitle') ||
        normalized.contains('sub-add') ||
        normalized.contains('libass') ||
        normalized.contains('subreader') ||
        normalized.contains('sub-ass') ||
        normalized.contains('webvtt')) {
      return true;
    }
    return RegExp(r'\.(ass|ssa|srt|vtt|sub|sup)(?:[?#\s]|$)')
        .hasMatch(normalized);
  }

  static bool isPeerTlsAlert(String error) => error.toLowerCase().contains(
    'tls: a fatal alert message was received from the peer',
  );

  static bool isTlsHandshakeError(String error) {
    final normalized = error.toLowerCase();
    return isPeerTlsAlert(normalized) ||
        normalized.contains('mbedtls_ssl_handshake') ||
        normalized.contains('-0x2700') ||
        normalized.contains('certificate verify failed') ||
        normalized.contains('x509_cert_verify_failed') ||
        (normalized.contains('tls:') && normalized.contains('handshake'));
  }

  /// Classifies libmpv opening errors without exposing the media URL.
  static MpvOpenFailure classifyOpenFailure(
    String error, {
    String? playMethod,
  }) {
    final normalized = error.toLowerCase();
    final stage = playMethod == 'Transcode'
        ? 'server-transcode'
        : 'source-open';
    if (error == tlsVerificationFailure ||
        error == tlsStopRequested ||
        error == tlsStopFailure) {
      return MpvOpenFailure(category: 'security', stage: 'tls', message: error);
    }
    if (isPeerTlsAlert(error)) {
      return const MpvOpenFailure(
        category: 'security',
        stage: 'tls-peer-alert',
        message: '服务器中止了 TLS 握手，无法建立播放连接',
      );
    }
    if (isTlsHandshakeError(error)) {
      return const MpvOpenFailure(
        category: 'security',
        stage: 'tls',
        message: 'TLS 证书校验失败，请检查服务器证书或在设置中开启「忽略无效证书」',
      );
    }
    if (error == proxyConfigurationFailure) {
      return const MpvOpenFailure(
        category: 'security',
        stage: 'proxy',
        message: proxyConfigurationFailure,
      );
    }
    if (isSubtitleError(error)) {
      return const MpvOpenFailure(
        category: 'subtitle',
        stage: 'subtitle',
        message: '字幕加载失败，请关闭当前字幕或选择其他字幕',
      );
    }
    if (normalized.contains('401') || normalized.contains('unauthorized')) {
      return const MpvOpenFailure(
        category: 'authentication',
        stage: 'source-open',
        message: '播放授权已失效，请重新登录后重试',
      );
    }
    if (normalized.contains('403') || normalized.contains('forbidden')) {
      return const MpvOpenFailure(
        category: 'forbidden',
        stage: 'source-open',
        message: '服务器拒绝播放，请检查权限或线路',
      );
    }
    if (normalized.contains('404') ||
        normalized.contains('410') ||
        normalized.contains('not found') ||
        normalized.contains('gone')) {
      return const MpvOpenFailure(
        category: 'stream_expired',
        stage: 'source-open',
        message: '播放地址不存在，请刷新媒体信息后重试',
      );
    }
    if (normalized.contains('429') ||
        normalized.contains('too many requests')) {
      return const MpvOpenFailure(
        category: 'server_busy',
        stage: 'source-open',
        message: '服务器请求过于频繁，请稍后重试',
      );
    }
    if (RegExp(r'\b5\d\d\b').hasMatch(normalized)) {
      if (playMethod == 'Transcode') {
        return const MpvOpenFailure(
          category: 'transcode',
          stage: 'server-transcode',
          message: '服务器转码失败，请调整字幕或播放质量后重试',
        );
      }
      return const MpvOpenFailure(
        category: 'server_unavailable',
        stage: 'source-open',
        message: '服务器暂时不可用，请稍后重试',
      );
    }
    if (normalized.contains('unsupported') ||
        normalized.contains('unrecognized format') ||
        normalized.contains('failed to recognize file format') ||
        normalized.contains('invalid data') ||
        normalized.contains('could not open codec') ||
        normalized.contains('decoder init failed') ||
        normalized.contains('failed to initialize a decoder')) {
      return const MpvOpenFailure(
        category: 'decoder',
        stage: 'decoder',
        message: '当前视频格式不受支持',
      );
    }
    if (isInitialReadTimeout(error) ||
        normalized.contains('timed out') ||
        normalized.contains('timeout')) {
      return MpvOpenFailure(
        category: 'network',
        stage: stage,
        message: '连接服务器超时，请检查网络后重试',
      );
    }
    if (normalized.contains('connection reset') ||
        normalized.contains('failed to connect') ||
        normalized.contains('network is unreachable') ||
        normalized.contains('no route to host') ||
        normalized.contains('could not resolve host') ||
        normalized.contains("couldn't resolve host")) {
      return MpvOpenFailure(
        category: 'network',
        stage: stage,
        message: '连接服务器失败，请检查网络后重试',
      );
    }
    return MpvOpenFailure(
      category: 'unknown',
      stage: stage,
      message: '无法打开播放地址，请刷新后重试',
    );
  }

  static String openFailureMessage(String error) =>
      classifyOpenFailure(error).message;

  static bool shouldRenegotiateBeforeReady(MpvOpenFailure failure) =>
      failure.category == 'stream_expired' ||
      failure.category == 'network' ||
      failure.category == 'server_unavailable' ||
      failure.category == 'unknown';

  /// MediaKit reports an early libmpv EOF without the original end-file
  /// reason. Treat it as an interrupted stream so the caller can renegotiate
  /// once instead of silently leaving the player paused.
  static MpvOpenFailure prematureStreamEnd({String? playMethod}) =>
      MpvOpenFailure(
        category: 'stream_ended',
        stage: playMethod == 'Transcode' ? 'server-transcode' : 'stream-read',
        message: '媒体流在播放结束前中断，请重新协商播放地址',
      );
}
