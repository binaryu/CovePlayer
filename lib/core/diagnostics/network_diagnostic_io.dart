import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:http/http.dart' as http;

import '../network/abortable_http_request.dart';
import '../network/cove_http_client.dart';
import 'network_diagnostic_models.dart';

Stream<NetworkDiagnosticResult> runNetworkDiagnostics({
  required Uri? serverBase,
  required String? userId,
  required Map<String, String> headers,
  Future<void>? abortTrigger,
}) async* {
  yield const NetworkDiagnosticResult(
    stage: NetworkDiagnosticStage.network,
    status: NetworkDiagnosticStatus.running,
    message: '正在检查网络状态',
  );
  final connectivity = await Connectivity().checkConnectivity();
  if (connectivity.every((value) => value == ConnectivityResult.none)) {
    yield const NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.network,
      status: NetworkDiagnosticStatus.failed,
      message: '设备没有可用网络，请先连接网络',
    );
    return;
  }
  yield const NetworkDiagnosticResult(
    stage: NetworkDiagnosticStage.network,
    status: NetworkDiagnosticStatus.succeeded,
    message: '设备网络可用',
  );
  final uri = serverBase;
  if (uri == null || uri.host.isEmpty || userId == null) {
    yield const NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.resolution,
      status: NetworkDiagnosticStatus.failed,
      message: '当前服务器配置无效，请重新检查服务器设置',
    );
    return;
  }
  yield const NetworkDiagnosticResult(
    stage: NetworkDiagnosticStage.resolution,
    status: NetworkDiagnosticStatus.running,
    message: '正在解析服务器地址',
  );
  final resolveWatch = Stopwatch()..start();
  try {
    final addresses = await InternetAddress.lookup(uri.host)
        .timeout(const Duration(seconds: 6));
    if (addresses.isEmpty) throw const SocketException('No address');
    yield NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.resolution,
      status: NetworkDiagnosticStatus.succeeded,
      elapsed: resolveWatch.elapsed,
      message: '服务器地址解析成功',
    );
  } on Object {
    yield NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.resolution,
      status: NetworkDiagnosticStatus.failed,
      elapsed: resolveWatch.elapsed,
      message: '服务器地址无法解析，请检查地址或局域网 DNS',
    );
    return;
  }
  yield const NetworkDiagnosticResult(
    stage: NetworkDiagnosticStage.connection,
    status: NetworkDiagnosticStatus.running,
    message: '正在连接服务器',
  );
  final connectWatch = Stopwatch()..start();
  try {
    final socket = await Socket.connect(
      uri.host,
      uri.hasPort
          ? uri.port
          : uri.scheme == 'https'
          ? 443
          : 80,
      timeout: const Duration(seconds: 6),
    );
    socket.destroy();
    yield NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.connection,
      status: NetworkDiagnosticStatus.succeeded,
      elapsed: connectWatch.elapsed,
      message: '服务器连接成功',
    );
  } on Object {
    yield NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.connection,
      status: NetworkDiagnosticStatus.failed,
      elapsed: connectWatch.elapsed,
      message: '无法连接服务器，请检查端口、防火墙或代理',
    );
    return;
  }
  final client = CoveNetworkSecurity.createClient();
  try {
    yield* _httpStages(client, uri, userId, headers, abortTrigger);
  } finally {
    client.close();
  }
}

Stream<NetworkDiagnosticResult> _httpStages(
  http.Client client,
  Uri serverBase,
  String userId,
  Map<String, String> headers,
  Future<void>? abortTrigger,
) async* {
  for (final stage in const [
    NetworkDiagnosticStage.authentication,
    NetworkDiagnosticStage.media,
  ]) {
    yield NetworkDiagnosticResult(
      stage: stage,
      status: NetworkDiagnosticStatus.running,
      message: stage == NetworkDiagnosticStage.authentication
          ? '正在验证当前登录会话'
          : '正在检查媒体接口',
    );
    final watch = Stopwatch()..start();
    try {
      final response = await sendAbortableHttpRequest(
        client: client,
        method: 'GET',
        uri: _stageUri(serverBase, userId, stage),
        headers: headers,
        timeout: const Duration(seconds: 8),
        abortTrigger: abortTrigger,
      );
      final succeeded = response.statusCode >= 200 && response.statusCode < 300;
      yield NetworkDiagnosticResult(
        stage: stage,
        status: succeeded
            ? NetworkDiagnosticStatus.succeeded
            : NetworkDiagnosticStatus.failed,
        elapsed: watch.elapsed,
        message: succeeded
            ? stage == NetworkDiagnosticStage.authentication
                  ? '当前登录会话有效'
                  : '媒体接口可达'
            : response.statusCode == 401 || response.statusCode == 403
            ? '登录会话已失效，请重新登录'
            : '服务器返回错误，请检查服务状态',
      );
      if (!succeeded) return;
    } on Object {
      yield NetworkDiagnosticResult(
        stage: stage,
        status: NetworkDiagnosticStatus.failed,
        elapsed: watch.elapsed,
        message: '请求失败，请检查服务器状态、证书或网络策略',
      );
      return;
    }
  }
}

Uri _stageUri(Uri base, String userId, NetworkDiagnosticStage stage) {
  final rootPath = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  return stage == NetworkDiagnosticStage.authentication
      ? base.replace(path: '$rootPath/Users/$userId', query: null)
      : base.replace(
          path: '$rootPath/Items',
          queryParameters: {'UserId': userId, 'Limit': '1'},
        );
}
