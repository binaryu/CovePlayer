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
  if (serverBase == null || userId == null) {
    yield const NetworkDiagnosticResult(
      stage: NetworkDiagnosticStage.authentication,
      status: NetworkDiagnosticStatus.failed,
      message: '没有当前服务器，请先选择并登录服务器',
    );
    return;
  }
  yield const NetworkDiagnosticResult(
    stage: NetworkDiagnosticStage.resolution,
    status: NetworkDiagnosticStatus.unsupported,
    message: '浏览器环境不提供独立地址解析检查',
  );
  yield const NetworkDiagnosticResult(
    stage: NetworkDiagnosticStage.connection,
    status: NetworkDiagnosticStatus.unsupported,
    message: '浏览器将连接检查合并到认证请求',
  );
  final client = CoveNetworkSecurity.createClient();
  try {
    yield* _httpStages(client, serverBase, userId, headers, abortTrigger);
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
