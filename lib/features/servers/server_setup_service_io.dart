import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'batch_server_import.dart';
import 'server.dart';
import 'server_discovery.dart';
import 'server_setup_models.dart';

typedef ServerSetupImporter = Future<List<BatchServerImportResult>> Function(
  List<BatchServerDraft> drafts,
);
typedef ServerSessionSetupImporter = Future<List<ServerSetupResult>> Function(
  List<Server> servers,
);

class ServerSetupService extends ChangeNotifier {
  ServerSetupService._();

  static final shared = ServerSetupService._();
  static const sessionLifetime = Duration(minutes: 5);
  static const _maximumRequestBytes = 64 * 1024;
  static const _maximumServers = 20;
  static const protocolVersion = 1;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  Timer? _expiryTimer;
  Uri? _pairingUri;
  DateTime? _expiresAt;
  String? _token;
  ServerSetupImporter? _importer;
  ServerSessionSetupImporter? _sessionImporter;
  ServerSetupStatus _status = ServerSetupStatus.idle;
  String? _lastError;
  List<ServerSetupResult> _results = const [];
  List<DiscoveredMediaServer> _discoveredServers = const [];
  bool _submissionUsed = false;

  bool get isSupported => true;
  Uri? get pairingUri => _pairingUri;
  DateTime? get expiresAt => _expiresAt;
  ServerSetupStatus get status => _status;
  String? get lastError => _lastError;
  List<ServerSetupResult> get results => _results;
  List<DiscoveredMediaServer> get discoveredServers => _discoveredServers;

  Future<void> start(
    ServerSetupImporter importer,
    ServerSessionSetupImporter sessionImporter,
  ) async {
    await stop();
    _status = ServerSetupStatus.waiting;
    _lastError = null;
    _results = const [];
    _discoveredServers = const [];
    _submissionUsed = false;
    _importer = importer;
    _sessionImporter = sessionImporter;
    try {
      final address = await _preferredAddress();
      final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      final token = _newToken();
      final expiresAt = DateTime.now().add(sessionLifetime);
      _server = server;
      _token = token;
      _expiresAt = expiresAt;
      _pairingUri = Uri(
        scheme: 'http',
        host: address.address,
        port: server.port,
        path: '/setup',
        queryParameters: {'token': token},
      );
      _subscription = server.listen(
        (request) => unawaited(_handle(request)),
        onError: (Object _) {
          _status = ServerSetupStatus.failed;
          _lastError = '手机配置服务已中断';
          notifyListeners();
        },
        cancelOnError: false,
      );
      _expiryTimer = Timer(sessionLifetime, _expire);
      notifyListeners();
      unawaited(_discover());
    } on Object {
      _status = ServerSetupStatus.failed;
      _lastError = '无法启动手机配置，请检查网络与防火墙设置';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> stop() async {
    final server = _server;
    final subscription = _subscription;
    _expiryTimer?.cancel();
    _expiryTimer = null;
    _server = null;
    _subscription = null;
    _pairingUri = null;
    _expiresAt = null;
    _token = null;
    _importer = null;
    _sessionImporter = null;
    _submissionUsed = false;
    _status = ServerSetupStatus.idle;
    _lastError = null;
    _results = const [];
    _discoveredServers = const [];
    notifyListeners();
    await subscription?.cancel();
    await server?.close(force: true);
  }

  Future<void> _discover() async {
    final servers = await discoverMediaServers();
    if (_status != ServerSetupStatus.waiting) return;
    _discoveredServers = servers;
    notifyListeners();
  }

  void _expire() {
    if (_status != ServerSetupStatus.waiting) return;
    _token = null;
    _pairingUri = null;
    _expiresAt = null;
    _importer = null;
    _sessionImporter = null;
    _status = ServerSetupStatus.expired;
    notifyListeners();
    unawaited(_closeServer());
  }

  Future<void> _closeServer() async {
    final server = _server;
    final subscription = _subscription;
    _server = null;
    _subscription = null;
    await subscription?.cancel();
    await server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    var closeAfterResponse = false;
    _applySecurityHeaders(response);
    try {
      if (request.method == 'GET' && request.uri.path == '/setup') {
        response.headers.contentType = ContentType.html;
        response.write(_setupPage);
        return;
      }
      if (!_isAuthorized(request)) {
        await _writeJson(response, HttpStatus.unauthorized, {
          'error': '配置已失效，请在电视上重新生成二维码',
        });
        return;
      }
      if (request.method == 'GET' &&
          request.uri.path == '/api/setup/discovery') {
        await _writeJson(response, HttpStatus.ok, {
          'servers': _discoveredServers
              .map((server) => server.toJson())
              .toList(),
        });
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/api/setup/import') {
        if (_submissionUsed || _status != ServerSetupStatus.waiting) {
          await _writeJson(response, HttpStatus.conflict, {
            'error': '本次配置已经提交，请在电视上查看结果',
          });
          return;
        }
        final importer = _importer;
        if (importer == null) throw StateError('配置会话已失效');
        final drafts = _parseDrafts(await _readJson(request));
        _submissionUsed = true;
        _token = null;
        _pairingUri = null;
        _expiresAt = null;
        _expiryTimer?.cancel();
        _status = ServerSetupStatus.importing;
        notifyListeners();
        try {
          final imported = await importer(drafts);
          _results = [
            for (final result in imported)
              ServerSetupResult(
                line: result.draft.line,
                url: result.draft.url,
                username: result.draft.username,
                kind: result.draft.kind,
                error: result.error,
              ),
          ];
          _status = ServerSetupStatus.completed;
          _importer = null;
          _sessionImporter = null;
          notifyListeners();
          closeAfterResponse = true;
          await _writeJson(response, HttpStatus.ok, {
            'results': _results.map((result) => result.toJson()).toList(),
          });
        } on Object {
          _status = ServerSetupStatus.failed;
          _lastError = '服务器导入未能完成';
          _importer = null;
          _sessionImporter = null;
          notifyListeners();
          closeAfterResponse = true;
          await _writeJson(response, HttpStatus.internalServerError, {
            'error': _lastError,
          });
        }
        return;
      }
      if (request.method == 'POST' &&
          request.uri.path == '/api/setup/sessions') {
        if (_submissionUsed || _status != ServerSetupStatus.waiting) {
          await _writeJson(response, HttpStatus.conflict, {
            'error': '本次配置已经提交，请在电视上查看结果',
          });
          return;
        }
        final importer = _sessionImporter;
        if (importer == null) throw StateError('配置会话已失效');
        final servers = _parseServers(await _readJson(request));
        _submissionUsed = true;
        _token = null;
        _pairingUri = null;
        _expiresAt = null;
        _expiryTimer?.cancel();
        _status = ServerSetupStatus.importing;
        notifyListeners();
        try {
          _results = await importer(servers);
          _status = ServerSetupStatus.completed;
          _importer = null;
          _sessionImporter = null;
          notifyListeners();
          closeAfterResponse = true;
          await _writeJson(response, HttpStatus.ok, {
            'results': _results.map((result) => result.toJson()).toList(),
          });
        } on Object {
          _status = ServerSetupStatus.failed;
          _lastError = '服务器会话转移未能完成';
          _importer = null;
          _sessionImporter = null;
          notifyListeners();
          closeAfterResponse = true;
          await _writeJson(response, HttpStatus.internalServerError, {
            'error': _lastError,
          });
        }
        return;
      }
      await _writeJson(response, HttpStatus.notFound, {'error': '请求地址不存在'});
    } on FormatException catch (error) {
      await _writeJson(response, HttpStatus.badRequest, {
        'error': error.message,
      });
    } on StateError catch (error) {
      await _writeJson(response, HttpStatus.conflict, {'error': error.message});
    } on Object {
      await _writeJson(response, HttpStatus.internalServerError, {
        'error': '手机配置请求失败',
      });
    } finally {
      await response.close();
      if (closeAfterResponse) await _closeServer();
    }
  }

  bool _isAuthorized(HttpRequest request) {
    final token = _token;
    return token != null &&
        request.headers.value(HttpHeaders.authorizationHeader) ==
            'Bearer $token';
  }

  Future<Map<String, Object?>> _readJson(HttpRequest request) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in request) {
      bytes.add(chunk);
      if (bytes.length > _maximumRequestBytes) {
        throw const FormatException('配置内容过大');
      }
    }
    final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('配置格式错误');
    }
    return decoded.cast<String, Object?>();
  }

  List<BatchServerDraft> _parseDrafts(Map<String, Object?> payload) {
    if (payload['protocolVersion'] != protocolVersion) {
      throw const FormatException('手机配置协议版本不受支持，请更新 CovePlayer');
    }
    final rawServers = payload['servers'];
    if (rawServers is! List || rawServers.isEmpty) {
      throw const FormatException('请至少添加一个服务器');
    }
    if (rawServers.length > _maximumServers) {
      throw const FormatException('一次最多添加 20 个服务器');
    }
    final drafts = <BatchServerDraft>[];
    for (var index = 0; index < rawServers.length; index++) {
      final raw = rawServers[index];
      if (raw is! Map) throw FormatException('第 ${index + 1} 个服务器格式错误');
      final url = raw['url'];
      final username = raw['username'];
      final password = raw['password'];
      final kindName = raw['kind'];
      if (url is! String ||
          username is! String ||
          password is! String ||
          kindName is! String) {
        throw FormatException('第 ${index + 1} 个服务器字段不完整');
      }
      final uri = Uri.tryParse(url.trim());
      if (uri == null ||
          uri.host.isEmpty ||
          (uri.scheme != 'http' && uri.scheme != 'https')) {
        throw FormatException('第 ${index + 1} 个服务器地址无效');
      }
      if (username.trim().isEmpty) {
        throw FormatException('第 ${index + 1} 个服务器缺少用户名');
      }
      final kind = switch (kindName) {
        'emby' => ServerKind.emby,
        'jellyfin' => ServerKind.jellyfin,
        _ => throw FormatException('第 ${index + 1} 个服务器类型无效'),
      };
      drafts.add(
        BatchServerDraft(
          line: index + 1,
          url: uri.toString().replaceFirst(RegExp(r'/$'), ''),
          username: username.trim(),
          password: password,
          kind: kind,
        ),
      );
    }
    return drafts;
  }

  List<Server> _parseServers(Map<String, Object?> payload) {
    if (payload['protocolVersion'] != protocolVersion) {
      throw const FormatException('手机配置协议版本不受支持，请更新 CovePlayer');
    }
    final rawServers = payload['servers'];
    if (rawServers is! List || rawServers.isEmpty) {
      throw const FormatException('请至少选择一个服务器');
    }
    if (rawServers.length > _maximumServers) {
      throw const FormatException('一次最多转移 20 个服务器');
    }
    try {
      return Server.decodeBackupList(rawServers);
    } on FormatException {
      rethrow;
    } on Object {
      throw const FormatException('服务器会话格式错误');
    }
  }

  void _applySecurityHeaders(HttpResponse response) {
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set('Referrer-Policy', 'no-referrer');
    response.headers.set(
      'Content-Security-Policy',
      "default-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'none'; frame-ancestors 'none'; form-action 'self'",
    );
  }

  Future<void> _writeJson(
    HttpResponse response,
    int status,
    Map<String, Object?> value,
  ) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(value));
  }

  Future<InternetAddress> _preferredAddress() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
      includeLinkLocal: false,
    );
    final addresses = [for (final item in interfaces) ...item.addresses];
    if (addresses.isEmpty) {
      throw const SocketException('No local IPv4 address is available.');
    }
    return addresses.firstWhere(_isPrivateIpv4, orElse: () => addresses.first);
  }

  bool _isPrivateIpv4(InternetAddress address) {
    final parts = address.address.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((part) => part == null)) return false;
    return parts[0] == 10 ||
        (parts[0] == 172 && parts[1]! >= 16 && parts[1]! <= 31) ||
        (parts[0] == 192 && parts[1] == 168);
  }

  String _newToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}

const _setupPage = r'''<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
  <meta name="color-scheme" content="light dark">
  <title>CovePlayer 添加服务器</title>
  <style>
    :root { font-family: system-ui, "Microsoft YaHei", sans-serif; color-scheme: light dark; }
    * { box-sizing: border-box; }
    body { margin: 0; min-height: 100vh; background: #f3f4f5; color: #161719; padding: 24px 14px 48px; }
    main { width: min(100%, 680px); margin: 0 auto; }
    h1 { margin: 0; font-size: 28px; }
    .lead { margin: 8px 0 22px; color: #62666b; line-height: 1.5; }
    .notice { margin-bottom: 16px; padding: 12px 14px; border-radius: 8px; background: #fff3cd; color: #5f4800; font-size: 14px; }
    #rows { display: grid; gap: 12px; }
    .row { padding: 16px; border: 1px solid #d6d9dc; border-radius: 8px; background: #fff; }
    .rowHead { display: flex; align-items: center; justify-content: space-between; margin-bottom: 12px; }
    .rowTitle { font-weight: 700; }
    .remove { border: 0; background: transparent; color: #b42318; padding: 8px; }
    .fields { display: grid; grid-template-columns: 150px 1fr; gap: 12px; }
    label { display: grid; gap: 6px; color: #555b61; font-size: 13px; }
    label.wide { grid-column: 1 / -1; }
    input, select, button { min-height: 46px; border-radius: 6px; font: inherit; }
    input, select { width: 100%; border: 1px solid #bcc2c7; background: #fff; color: #161719; padding: 10px 12px; }
    .actions { display: flex; gap: 10px; margin-top: 16px; }
    button { border: 1px solid #aeb5ba; background: #fff; color: #161719; padding: 0 16px; font-weight: 650; }
    #submit { margin-left: auto; border-color: #087f6d; background: #087f6d; color: #fff; }
    #transfer { width: 100%; border-color: #087f6d; background: #087f6d; color: #fff; }
    .divider { display: flex; align-items: center; gap: 12px; margin: 20px 0; color: #74797d; font-size: 13px; }
    .divider::before, .divider::after { content: ""; height: 1px; flex: 1; background: #d6d9dc; }
    button:disabled { opacity: .5; }
    #status { min-height: 22px; margin: 16px 2px 0; color: #62666b; }
    #status.error { color: #b42318; }
    .result { margin-top: 8px; padding: 10px 12px; border-radius: 6px; background: #e9f8f4; }
    .result.error { background: #fdecea; color: #8f1d14; }
    @media (max-width: 520px) { .fields { grid-template-columns: 1fr; } label.wide { grid-column: auto; } .actions { flex-wrap: wrap; } #submit { width: 100%; order: -1; margin-left: 0; } }
    @media (prefers-color-scheme: dark) {
      body { background: #111416; color: #f4f5f6; }
      .lead { color: #aeb4b8; } .notice { background: #3a3113; color: #ffe59a; }
      .row { background: #1b2023; border-color: #394146; }
      label, #status { color: #b9c0c4; }
      input, select, button { background: #242b2f; color: #f4f5f6; border-color: #4b555b; }
      #submit, #transfer { background: #37bda6; color: #071f1b; border-color: #37bda6; }
      .divider::before, .divider::after { background: #394146; }
      .result { background: #153a33; } .result.error { background: #421d1a; color: #ffb4ac; }
    }
  </style>
</head>
<body>
<main>
  <h1>添加服务器</h1>
  <p class="lead">可以直接转移手机 CovePlayer 中已登录的服务器，也可以在网页中手动填写。</p>
  <div class="notice">仅在可信的家庭局域网中使用。配置会话将在 5 分钟后失效。</div>
  <button id="transfer" type="button">从 CovePlayer 转移已有服务器</button>
  <div class="divider">或手动填写</div>
  <datalist id="discovered"></datalist>
  <form id="form">
    <div id="rows"></div>
    <div class="actions">
      <button id="add" type="button">添加一台</button>
      <button id="submit" type="submit">发送到电视</button>
    </div>
  </form>
  <div id="status"></div>
</main>
<script>
  const query = new URLSearchParams(location.search);
  const scannedToken = query.get('token');
  if (scannedToken) sessionStorage.setItem('coveSetupToken', scannedToken);
  const token = scannedToken || sessionStorage.getItem('coveSetupToken') || '';
  history.replaceState(null, '', '/setup');
  const rows = document.getElementById('rows');
  const status = document.getElementById('status');
  const submit = document.getElementById('submit');
  const add = document.getElementById('add');
  const transfer = document.getElementById('transfer');
  let nextId = 1;
  const setStatus = (message, error = false) => { status.textContent = message; status.className = error ? 'error' : ''; };
  const renumber = () => [...rows.children].forEach((row, index) => row.querySelector('.rowTitle').textContent = '服务器 ' + (index + 1));
  const addRow = (address = '') => {
    if (rows.children.length >= 20) return;
    const id = nextId++;
    const row = document.createElement('section');
    row.className = 'row';
    row.innerHTML = '<div class="rowHead"><span class="rowTitle"></span><button class="remove" type="button" aria-label="移除">移除</button></div>' +
      '<div class="fields"><label>类型<select name="kind"><option value="emby">Emby</option><option value="jellyfin">Jellyfin</option></select></label>' +
      '<label class="wide">服务器地址<input name="url" type="url" list="discovered" required placeholder="https://emby.example.com"></label>' +
      '<label>用户名<input name="username" required autocomplete="username"></label>' +
      '<label>密码<input name="password" type="password" autocomplete="current-password"></label></div>';
    row.dataset.id = String(id);
    row.querySelector('[name=url]').value = address;
    row.querySelector('.remove').onclick = () => { if (rows.children.length > 1) { row.remove(); renumber(); } };
    rows.appendChild(row);
    renumber();
  };
  const api = async (path, options = {}) => {
    const response = await fetch(path, { ...options, headers: { 'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json' } });
    const body = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(body.error || '请求失败');
    return body;
  };
  const loadDiscovery = async () => {
    try {
      const body = await api('/api/setup/discovery');
      const list = document.getElementById('discovered');
      list.replaceChildren(...body.servers.map(server => {
        const option = document.createElement('option'); option.value = server.address; option.label = server.name; return option;
      }));
    } catch (_) {}
  };
  transfer.onclick = () => {
    if (!token) { setStatus('配置已失效，请在电视上重新生成二维码', true); return; }
    const target = new URL('/setup', location.origin);
    target.searchParams.set('token', token);
    const link = new URL('coveplayer-transfer://send');
    link.searchParams.set('target', target.toString());
    location.href = link.toString();
  };
  add.onclick = () => addRow();
  document.getElementById('form').onsubmit = async event => {
    event.preventDefault();
    if (!token) { setStatus('配置已失效，请在电视上重新生成二维码', true); return; }
    const servers = [...rows.children].map(row => ({
      kind: row.querySelector('[name=kind]').value,
      url: row.querySelector('[name=url]').value.trim(),
      username: row.querySelector('[name=username]').value.trim(),
      password: row.querySelector('[name=password]').value
    }));
    const preview = servers.map(server => {
      let host = server.url;
      try { host = new URL(server.url).host; } catch (_) {}
      return (server.kind === 'emby' ? 'Emby' : 'Jellyfin') + ' · ' + host + ' · ' + server.username;
    }).join('\n');
    if (!window.confirm('确认发送以下 ' + servers.length + ' 台服务器到电视？\n\n' + preview)) return;
    submit.disabled = true; add.disabled = true; setStatus('电视正在验证服务器，请稍候...');
    try {
      const body = await api('/api/setup/import', { method: 'POST', body: JSON.stringify({ protocolVersion: 1, servers }) });
      sessionStorage.removeItem('coveSetupToken');
      const success = body.results.filter(item => item.ok).length;
      setStatus('完成：成功 ' + success + ' 台，失败 ' + (body.results.length - success) + ' 台');
      for (const item of body.results) {
        const result = document.createElement('div'); result.className = 'result' + (item.ok ? '' : ' error');
        result.textContent = item.url + '：' + (item.ok ? '已添加' : item.error); status.appendChild(result);
      }
    } catch (error) { setStatus(error.message, true); submit.disabled = false; add.disabled = false; }
  };
  addRow(); loadDiscovery(); setTimeout(loadDiscovery, 1800);
</script>
</body>
</html>''';
