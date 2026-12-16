import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'lan_remote_bridge.dart';
import 'lan_remote_models.dart';

class LanRemoteService extends ChangeNotifier {
  LanRemoteService._();

  static final shared = LanRemoteService._();

  static const _clientLifetime = Duration(seconds: 8);
  static const _maximumRequestBytes = 8 * 1024;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  Timer? _clientCleanupTimer;
  Uri? _pairingUri;
  String? _token;
  String? _lastError;
  final Map<String, DateTime> _clients = {};

  bool get isSupported => true;
  bool get isRunning => _server != null;
  Uri? get pairingUri => _pairingUri;
  String? get lastError => _lastError;

  int get connectedClients {
    _removeExpiredClients();
    return _clients.length;
  }

  Future<void> start() async {
    if (_server != null) return;
    _lastError = null;
    try {
      final address = await _preferredAddress();
      final server = await HttpServer.bind(
        InternetAddress.anyIPv4,
        0,
        shared: false,
      );
      final token = _newToken();
      _server = server;
      _token = token;
      _pairingUri = Uri(
        scheme: 'http',
        host: address.address,
        port: server.port,
        queryParameters: {'token': token},
      );
      _subscription = server.listen(
        (request) => unawaited(_handle(request)),
        onError: (Object error, StackTrace stack) {
          _lastError = '局域网遥控服务已中断';
          notifyListeners();
        },
        onDone: () {
          if (_server == server) {
            _server = null;
            _subscription = null;
            _pairingUri = null;
            _token = null;
            _clients.clear();
            _clientCleanupTimer?.cancel();
            _clientCleanupTimer = null;
            notifyListeners();
          }
        },
        cancelOnError: false,
      );
      _clientCleanupTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        final previousCount = _clients.length;
        _removeExpiredClients();
        if (_clients.length != previousCount) notifyListeners();
      });
      notifyListeners();
    } on Object {
      _lastError = '无法启动局域网遥控，请检查网络与防火墙设置';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> stop() async {
    final server = _server;
    final subscription = _subscription;
    _clientCleanupTimer?.cancel();
    _clientCleanupTimer = null;
    _server = null;
    _subscription = null;
    _pairingUri = null;
    _token = null;
    _clients.clear();
    _lastError = null;
    notifyListeners();
    await subscription?.cancel();
    await server?.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final response = request.response;
    _applySecurityHeaders(response);
    try {
      if (request.method == 'GET' && request.uri.path == '/') {
        response.headers.contentType = ContentType.html;
        response.write(_remotePage);
        return;
      }
      if (!_isAuthorized(request)) {
        await _writeJson(response, HttpStatus.unauthorized, {
          'error': '配对已失效，请重新扫描二维码',
        });
        return;
      }
      _recordClient(request);
      if (request.method == 'GET' && request.uri.path == '/api/state') {
        await _writeJson(
          response,
          HttpStatus.ok,
          LanRemoteBridge.shared.snapshot(),
        );
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/api/input') {
        final payload = await _readJson(request);
        final text = payload['text'];
        final sessionId = payload['sessionId'];
        final revision = payload['revision'];
        if (text is! String) throw const FormatException('输入内容格式错误');
        if (sessionId is! String || revision is! int || revision < 0) {
          throw const FormatException('文字输入会话格式错误');
        }
        await LanRemoteBridge.shared.submitText(
          text,
          sessionId: sessionId,
          revision: revision,
          replace: payload['replace'] != false,
        );
        await _writeJson(response, HttpStatus.ok, {'ok': true});
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/api/settings') {
        final payload = await _readJson(request);
        final key = payload['key'];
        if (key is! String) throw const FormatException('设置项格式错误');
        await LanRemoteBridge.shared.updateSetting(key, payload['value']);
        await _writeJson(response, HttpStatus.ok, {
          'ok': true,
          'state': LanRemoteBridge.shared.snapshot(),
        });
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/api/command') {
        final payload = await _readJson(request);
        final command = _parseCommand(payload);
        await LanRemoteBridge.shared.execute(command);
        await _writeJson(response, HttpStatus.ok, {
          'ok': true,
          'state': LanRemoteBridge.shared.state.toJson(),
        });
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
        'error': '遥控命令执行失败',
      });
    } finally {
      await response.close();
    }
  }

  bool _isAuthorized(HttpRequest request) {
    final token = _token;
    if (token == null) return false;
    return request.headers.value(HttpHeaders.authorizationHeader) ==
        'Bearer $token';
  }

  Future<Map<String, Object?>> _readJson(HttpRequest request) async {
    final builder = BytesBuilder(copy: false);
    await for (final chunk in request) {
      builder.add(chunk);
      if (builder.length > _maximumRequestBytes) {
        throw const FormatException('遥控请求过大');
      }
    }
    final decoded = jsonDecode(utf8.decode(builder.takeBytes()));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('遥控请求格式错误');
    }
    return decoded.cast<String, Object?>();
  }

  LanRemoteCommand _parseCommand(Map<String, Object?> payload) {
    final action = payload['action'];
    final value = payload['value'];
    final number = value is num ? value.toDouble() : null;
    return switch (action) {
      'toggle' => const LanRemoteCommand(LanRemoteCommandType.togglePlayback),
      'play' => const LanRemoteCommand(LanRemoteCommandType.play),
      'pause' => const LanRemoteCommand(LanRemoteCommandType.pause),
      'seekBy' when number != null && number.abs() <= 600000 =>
        LanRemoteCommand(LanRemoteCommandType.seekBy, value: number),
      'seekTo' when number != null && number >= 0 => LanRemoteCommand(
        LanRemoteCommandType.seekTo,
        value: number,
      ),
      'setVolume' when number != null && number >= 0 && number <= 100 =>
        LanRemoteCommand(LanRemoteCommandType.setVolume, value: number),
      'previous' => const LanRemoteCommand(LanRemoteCommandType.previous),
      'next' => const LanRemoteCommand(LanRemoteCommandType.next),
      'up' => const LanRemoteCommand(LanRemoteCommandType.navigateUp),
      'down' => const LanRemoteCommand(LanRemoteCommandType.navigateDown),
      'left' => const LanRemoteCommand(LanRemoteCommandType.navigateLeft),
      'right' => const LanRemoteCommand(LanRemoteCommandType.navigateRight),
      'activate' => const LanRemoteCommand(LanRemoteCommandType.activate),
      'back' => const LanRemoteCommand(LanRemoteCommandType.back),
      _ => throw const FormatException('不支持的遥控命令'),
    };
  }

  void _recordClient(HttpRequest request) {
    _removeExpiredClients();
    final key = request.connectionInfo?.remoteAddress.address ?? 'unknown';
    final previousCount = _clients.length;
    _clients[key] = DateTime.now();
    if (_clients.length != previousCount) notifyListeners();
  }

  void _removeExpiredClients() {
    final cutoff = DateTime.now().subtract(_clientLifetime);
    _clients.removeWhere((_, seenAt) => seenAt.isBefore(cutoff));
  }

  void _applySecurityHeaders(HttpResponse response) {
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    response.headers.set('X-Content-Type-Options', 'nosniff');
    response.headers.set('Referrer-Policy', 'no-referrer');
    response.headers.set(
      'Content-Security-Policy',
      "default-src 'self'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; img-src 'none'; frame-ancestors 'none'",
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
    final first = parts[0]!;
    final second = parts[1]!;
    return first == 10 ||
        (first == 172 && second >= 16 && second <= 31) ||
        (first == 192 && second == 168);
  }

  String _newToken() {
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}

const _remotePage = r'''<!doctype html>
<html lang="zh-CN">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
  <meta name="color-scheme" content="dark">
  <title>CovePlayer 遥控器</title>
  <style>
    :root { color-scheme: dark; font-family: system-ui, "Microsoft YaHei", sans-serif; }
    * { box-sizing: border-box; }
    body { margin: 0; min-height: 100vh; background: #101417; color: #f4f7f8; display: grid; place-items: center; padding: 24px 16px; }
    main { width: min(100%, 520px); }
    header { margin-bottom: 24px; }
    .brand { color: #69d3c0; font-size: 13px; font-weight: 700; }
    h1 { margin: 6px 0 0; font-size: 26px; letter-spacing: 0; }
    .surface { border: 1px solid #334047; border-radius: 8px; background: #182025; padding: 20px; }
    #title { margin: 0; font-size: 20px; overflow-wrap: anywhere; }
    #subtitle { min-height: 20px; margin: 6px 0 22px; color: #aebbc1; }
    .timeline { display: grid; grid-template-columns: 48px 1fr 48px; gap: 10px; align-items: center; }
    .time { color: #aebbc1; font-size: 12px; font-variant-numeric: tabular-nums; }
    input[type="range"] { width: 100%; accent-color: #38bfa8; }
    .transport { display: grid; grid-template-columns: repeat(5, 1fr); gap: 8px; margin-top: 20px; }
    button { min-width: 0; min-height: 48px; border: 1px solid #3b4950; border-radius: 6px; background: #222c31; color: #f4f7f8; font: inherit; cursor: pointer; }
    button:hover { background: #2c393f; }
    button:active { background: #35454c; transform: translateY(1px); }
    button:disabled { opacity: .36; cursor: default; transform: none; }
    #toggle { background: #d8fff7; color: #0c2823; border-color: transparent; font-size: 20px; }
    #toggle:hover { background: #bdf4e9; }
    .volume { display: grid; grid-template-columns: 72px 1fr 44px; gap: 10px; align-items: center; margin-top: 22px; }
    .volume output { text-align: right; font-variant-numeric: tabular-nums; }
    .section-title { margin: 22px 0 10px; color: #aebbc1; font-size: 13px; font-weight: 700; }
    .dpad { width: 210px; margin: 0 auto; display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; }
    .dpad button { font-size: 20px; }
    .dpad .up { grid-column: 2; }
    .dpad .left { grid-column: 1; grid-row: 2; }
    .dpad .ok { grid-column: 2; grid-row: 2; background: #d8fff7; color: #0c2823; }
    .dpad .right { grid-column: 3; grid-row: 2; }
    .dpad .down { grid-column: 2; grid-row: 3; }
    .dpad .back { grid-column: 1 / 4; grid-row: 4; }
    .text-console { display: grid; grid-template-columns: 1fr auto; gap: 8px; }
    input[type="text"], select { width: 100%; min-height: 44px; border: 1px solid #3b4950; border-radius: 6px; background: #10171b; color: #f4f7f8; padding: 0 12px; font: inherit; }
    .settings { display: grid; gap: 10px; }
    .setting { display: grid; grid-template-columns: 1fr minmax(130px, 180px); gap: 12px; align-items: center; }
    #status { min-height: 20px; margin: 14px 2px 0; color: #aebbc1; font-size: 13px; }
    #status.error { color: #ff9d9d; }
    @media (max-width: 390px) {
      body { padding-inline: 12px; }
      .surface { padding: 16px 12px; }
      .transport { gap: 5px; }
      button { font-size: 13px; }
    }
  </style>
</head>
<body>
  <main>
    <header><div class="brand">COVEPLAYER</div><h1>局域网遥控器</h1></header>
    <section class="surface">
      <h2 id="title">正在连接播放器</h2>
      <p id="subtitle"></p>
      <div class="timeline">
        <span id="position" class="time">0:00</span>
        <input id="seek" type="range" min="0" max="1" value="0" aria-label="播放进度">
        <span id="duration" class="time">0:00</span>
      </div>
      <div class="transport">
        <button id="previous" title="上一集" aria-label="上一集">&#9198;</button>
        <button id="back" title="后退 10 秒" aria-label="后退 10 秒">-10s</button>
        <button id="toggle" title="播放或暂停" aria-label="播放或暂停">&#9654;</button>
        <button id="forward" title="前进 10 秒" aria-label="前进 10 秒">+10s</button>
        <button id="next" title="下一集" aria-label="下一集">&#9197;</button>
      </div>
      <div id="volumeRow" class="volume">
        <label for="volume">音量</label>
        <input id="volume" type="range" min="0" max="100" value="100">
        <output id="volumeValue">100%</output>
      </div>
      <div class="section-title">界面导航</div>
      <div class="dpad">
        <button class="up" data-nav="up" aria-label="向上">&#9650;</button>
        <button class="left" data-nav="left" aria-label="向左">&#9664;</button>
        <button class="ok" data-nav="activate">确认</button>
        <button class="right" data-nav="right" aria-label="向右">&#9654;</button>
        <button class="down" data-nav="down" aria-label="向下">&#9660;</button>
        <button class="back" data-nav="back">返回</button>
      </div>
      <div class="section-title">电视端文字输入</div>
      <div class="text-console">
        <input id="remoteText" type="text" maxlength="4096" placeholder="先在电视端聚焦输入框">
        <button id="sendText">发送</button>
      </div>
      <div class="section-title">常用设置</div>
      <div class="settings">
        <label class="setting">主题<select id="themeMode"><option value="system">跟随系统</option><option value="light">浅色</option><option value="dark">深色</option></select></label>
        <label class="setting">界面语言<select id="appLocale"><option value="system">跟随系统</option><option value="chinese">中文</option><option value="english">English</option></select></label>
        <label class="setting">自动连播<select id="autoPlayNext"><option value="true">开启</option><option value="false">关闭</option></select></label>
        <label class="setting">默认弹幕<select id="danmakuEnabled"><option value="true">开启</option><option value="false">关闭</option></select></label>
        <label class="setting">系统媒体控制<select id="mediaSessionEnabled"><option value="true">开启</option><option value="false">关闭</option></select></label>
      </div>
      <p id="status">仅可在当前局域网内使用</p>
    </section>
  </main>
  <script>
    const query = new URLSearchParams(location.search);
    const scannedToken = query.get('token');
    if (scannedToken) sessionStorage.setItem('coveRemoteToken', scannedToken);
    const token = scannedToken || sessionStorage.getItem('coveRemoteToken') || '';
    history.replaceState(null, '', '/');
    const byId = id => document.getElementById(id);
    const controls = ['previous', 'back', 'toggle', 'forward', 'next', 'seek', 'volume'];
    let state = null;
    let seeking = false;
    let textInputSessionId = null;
    let textInputRevision = -1;
    const formatTime = ms => {
      const total = Math.max(0, Math.floor(ms / 1000));
      const hours = Math.floor(total / 3600);
      const minutes = Math.floor((total % 3600) / 60);
      const seconds = total % 60;
      return (hours ? hours + ':' + String(minutes).padStart(2, '0') : minutes) + ':' + String(seconds).padStart(2, '0');
    };
    const setStatus = (message, error = false) => {
      byId('status').textContent = message;
      byId('status').className = error ? 'error' : '';
    };
    const render = value => {
      state = value;
      byId('title').textContent = value.available ? (value.title || '正在播放') : '当前没有播放内容';
      byId('subtitle').textContent = value.available ? (value.subtitle || '') : '在 CovePlayer 中开始播放后即可控制';
      byId('position').textContent = formatTime(value.positionMs || 0);
      byId('duration').textContent = formatTime(value.durationMs || 0);
      if (!seeking) {
        byId('seek').max = Math.max(1, value.durationMs || 1);
        byId('seek').value = Math.min(value.positionMs || 0, value.durationMs || 0);
      }
      byId('toggle').innerHTML = value.playing ? '&#10074;&#10074;' : '&#9654;';
      byId('previous').disabled = !value.available || !value.canGoPrevious;
      byId('next').disabled = !value.available || !value.canGoNext;
      byId('back').disabled = !value.available || !value.canSeek;
      byId('forward').disabled = !value.available || !value.canSeek;
      byId('toggle').disabled = !value.available;
      byId('seek').disabled = !value.available || !value.canSeek;
      byId('volumeRow').hidden = !value.canSetVolume;
      byId('volume').value = value.volume ?? 100;
      byId('volumeValue').value = Math.round(value.volume ?? 100) + '%';
      for (const [key, settingValue] of Object.entries(value.settings || {})) {
        const control = byId(key);
        if (control) control.value = String(settingValue);
      }
      byId('remoteText').disabled = !value.textInputAvailable;
      byId('sendText').disabled = !value.textInputAvailable;
      if (value.textInputSessionId !== textInputSessionId) {
        textInputSessionId = value.textInputSessionId || null;
        textInputRevision = Number(value.textInputRevision ?? -1);
        byId('remoteText').value = '';
      }
      for (const button of document.querySelectorAll('[data-nav]')) button.disabled = !value.navigationAvailable;
      setStatus(value.available ? '已连接到 CovePlayer' : '等待播放器');
    };
    const api = async (path, options = {}) => {
      const response = await fetch(path, {
        ...options,
        headers: { 'Authorization': 'Bearer ' + token, 'Content-Type': 'application/json' }
      });
      const body = await response.json().catch(() => ({}));
      if (!response.ok) throw new Error(body.error || '连接失败');
      return body;
    };
    const command = async (action, value) => {
      try {
        await api('/api/command', { method: 'POST', body: JSON.stringify({ action, value }) });
        await refresh();
      } catch (error) { setStatus(error.message, true); }
    };
    const refresh = async () => {
      if (!token) { setStatus('配对已失效，请重新扫描二维码', true); return; }
      try { render(await api('/api/state')); }
      catch (error) { setStatus(error.message, true); }
    };
    byId('toggle').onclick = () => command('toggle');
    byId('previous').onclick = () => command('previous');
    byId('next').onclick = () => command('next');
    byId('back').onclick = () => command('seekBy', -10000);
    byId('forward').onclick = () => command('seekBy', 10000);
    byId('seek').oninput = event => { seeking = true; byId('position').textContent = formatTime(Number(event.target.value)); };
    byId('seek').onchange = event => { seeking = false; command('seekTo', Number(event.target.value)); };
    byId('volume').oninput = event => { byId('volumeValue').value = Math.round(event.target.value) + '%'; };
    byId('volume').onchange = event => command('setVolume', Number(event.target.value));
    for (const button of document.querySelectorAll('[data-nav]')) {
      button.onclick = () => command(button.dataset.nav);
    }
    byId('sendText').onclick = async () => {
      try {
        if (!textInputSessionId) throw new Error('电视端当前没有可输入的文本框');
        textInputRevision += 1;
        await api('/api/input', { method: 'POST', body: JSON.stringify({ text: byId('remoteText').value, replace: true, sessionId: textInputSessionId, revision: textInputRevision }) });
        setStatus('文字已发送');
      } catch (error) { setStatus(error.message, true); }
    };
    for (const key of ['themeMode', 'appLocale', 'autoPlayNext', 'danmakuEnabled', 'mediaSessionEnabled']) {
      byId(key).onchange = async event => {
        const raw = event.target.value;
        const value = raw === 'true' ? true : raw === 'false' ? false : raw;
        try {
          await api('/api/settings', { method: 'POST', body: JSON.stringify({ key, value }) });
          setStatus('设置已更新');
        } catch (error) { setStatus(error.message, true); }
      };
    }
    for (const id of controls) byId(id).disabled = true;
    refresh();
    setInterval(refresh, 1000);
  </script>
</body>
</html>''';
