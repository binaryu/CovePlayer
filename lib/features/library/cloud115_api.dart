import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import '../../core/network/cove_user_agent.dart';
import 'media_source.dart';
import 'remote_media_connection.dart';

class Cloud115Exception extends MediaSourceException {
  const Cloud115Exception(super.message, {this.code});

  final int? code;
}

class Cloud115Tokens {
  const Cloud115Tokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final int expiresAt;

  factory Cloud115Tokens.fromJson(Object? value) {
    if (value is! Map) throw const Cloud115Exception('115 授权响应不完整');
    final access = value['access_token'];
    final refresh = value['refresh_token'];
    final seconds = int.tryParse('${value['expires_in']}');
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty ||
        seconds == null ||
        seconds <= 0) {
      throw const Cloud115Exception('115 授权响应不完整，请重新授权');
    }
    return Cloud115Tokens(
      accessToken: access,
      refreshToken: refresh,
      expiresAt: DateTime.now().millisecondsSinceEpoch + seconds * 1000,
    );
  }
}

class Cloud115DeviceCode {
  const Cloud115DeviceCode({
    required this.uid,
    required this.time,
    required this.sign,
    required this.qrcode,
    required this.verifier,
  });

  final String uid;
  final String time;
  final String sign;
  final String qrcode;
  final String verifier;
}

class Cloud115AuthClient {
  final http.Client _client = http.Client();

  Future<Cloud115DeviceCode> createDeviceCode(String clientId) async {
    final random = Random.secure();
    final verifier = base64UrlEncode(
      List<int>.generate(48, (_) => random.nextInt(256)),
    ).replaceAll('=', '');
    final challenge = base64UrlEncode(
      sha256.convert(utf8.encode(verifier)).bytes,
    ).replaceAll('=', '');
    final response = await _send115(
      _client,
      http.Request(
          'POST',
          Uri.parse('https://passportapi.115.com/open/authDeviceCode'),
        )
        ..headers.addAll(withCovePlayerUserAgent())
        ..bodyFields = {
          'client_id': clientId,
          'code_challenge': challenge,
          'code_challenge_method': 'sha256',
        },
    );
    final data = response['data'];
    if (data is! Map ||
        data['uid'] is! String ||
        data['sign'] is! String ||
        data['qrcode'] is! String ||
        data['time'] == null) {
      throw const Cloud115Exception('115 二维码响应不完整');
    }
    return Cloud115DeviceCode(
      uid: data['uid'] as String,
      time: '${data['time']}',
      sign: data['sign'] as String,
      qrcode: data['qrcode'] as String,
      verifier: verifier,
    );
  }

  Future<int> poll(Cloud115DeviceCode code) async {
    final uri = Uri.https('qrcodeapi.115.com', '/get/status/', {
      'uid': code.uid,
      'time': code.time,
      'sign': code.sign,
    });
    final response = await _send115(
      _client,
      http.Request('GET', uri)..headers.addAll(withCovePlayerUserAgent()),
      timeout: const Duration(seconds: 40),
    );
    final data = response['data'];
    return data is Map ? int.tryParse('${data['status']}') ?? 0 : 0;
  }

  Future<Cloud115Tokens> exchange(Cloud115DeviceCode code) async {
    final response = await _send115(
      _client,
      http.Request(
          'POST',
          Uri.parse('https://passportapi.115.com/open/deviceCodeToToken'),
        )
        ..headers.addAll(withCovePlayerUserAgent())
        ..bodyFields = {'uid': code.uid, 'code_verifier': code.verifier},
    );
    return Cloud115Tokens.fromJson(response['data']);
  }

  Future<({String id, String name})> userInfo(String accessToken) async {
    final response = await _send115(
      _client,
      http.Request('GET', Uri.parse('https://proapi.115.com/open/user/info'))
        ..headers.addAll(
          withCovePlayerUserAgent({'Authorization': 'Bearer $accessToken'}),
        ),
    );
    final data = response['data'];
    if (data is! Map ||
        data['user_id'] == null ||
        '${data['user_id']}'.isEmpty) {
      throw const Cloud115Exception('无法确认 115 账号信息');
    }
    return (
      id: '${data['user_id']}',
      name: '${data['user_name'] ?? ''}'.trim(),
    );
  }

  void dispose() => _client.close();
}

class Cloud115Api {
  Cloud115Api({required this.connection, required this.store});

  final RemoteMediaConnection connection;
  final RemoteMediaConnectionStore store;
  final http.Client _client = http.Client();
  static final Map<String, Future<RemoteMediaConnection>> _refreshes = {};

  Future<Map<String, dynamic>> get(String path, Map<String, String> query) =>
      _authorized(
        (token) => http.Request('GET', Uri.https('proapi.115.com', path, query))
          ..headers.addAll(
            withCovePlayerUserAgent({'Authorization': 'Bearer $token'}),
          ),
      );

  Future<Map<String, dynamic>> download(String pickCode) => _authorized(
    (token) =>
        http.MultipartRequest(
            'POST',
            Uri.parse('https://proapi.115.com/open/ufile/downurl'),
          )
          ..headers.addAll(
            withCovePlayerUserAgent({'Authorization': 'Bearer $token'}),
          )
          ..fields['pick_code'] = pickCode,
  );

  Future<Map<String, dynamic>> _authorized(
    http.BaseRequest Function(String) request,
  ) async {
    var current = await _latest();
    if (current.reauthorizationRequired || current.refreshToken.isEmpty) {
      throw const Cloud115Exception('115 授权已失效，请重新授权');
    }
    if (current.accessToken.isEmpty ||
        current.tokenExpiresAt <=
            DateTime.now().millisecondsSinceEpoch + 60000) {
      current = await _refresh(current);
    }
    try {
      return await _send115(_client, request(current.accessToken));
    } on Cloud115Exception catch (error) {
      if (error.code != 40140125 && error.code != 40140126) rethrow;
      current = await _refresh(current, force: true);
      return _send115(_client, request(current.accessToken));
    }
  }

  Future<RemoteMediaConnection> _latest() async {
    for (final value in await store.read()) {
      if (value.id == connection.id) return value;
    }
    throw const Cloud115Exception('115 连接已被删除');
  }

  Future<RemoteMediaConnection> _refresh(
    RemoteMediaConnection previous, {
    bool force = false,
  }) {
    final pending = _refreshes[connection.id];
    if (pending != null) return pending;
    final future = _refreshOnce(previous, force: force);
    _refreshes[connection.id] = future;
    return future.whenComplete(() {
      if (identical(_refreshes[connection.id], future)) {
        _refreshes.remove(connection.id);
      }
    });
  }

  Future<RemoteMediaConnection> _refreshOnce(
    RemoteMediaConnection previous, {
    required bool force,
  }) async {
    final current = await _latest();
    if (current.reauthorizationRequired || current.refreshToken.isEmpty) {
      throw const Cloud115Exception('115 授权已失效，请重新授权');
    }
    if (current.refreshToken != previous.refreshToken ||
        (!force &&
            current.accessToken.isNotEmpty &&
            current.tokenExpiresAt >
                DateTime.now().millisecondsSinceEpoch + 60000)) {
      return current;
    }
    try {
      final response = await _send115(
        _client,
        http.Request(
            'POST',
            Uri.parse('https://passportapi.115.com/open/refreshToken'),
          )
          ..headers.addAll(withCovePlayerUserAgent())
          ..bodyFields = {'refresh_token': current.refreshToken},
      );
      final tokens = Cloud115Tokens.fromJson(response['data']);
      return await store.update115Tokens(
        connection: current.with115Tokens(
          accessToken: tokens.accessToken,
          refreshToken: tokens.refreshToken,
          tokenExpiresAt: tokens.expiresAt,
        ),
        expectedRefreshToken: current.refreshToken,
      );
    } on Cloud115Exception catch (error) {
      if ({40140116, 40140119, 40140120, 40140137}.contains(error.code)) {
        final updated = await store.update115Tokens(
          connection: current.with115Tokens(
            accessToken: current.accessToken,
            refreshToken: current.refreshToken,
            tokenExpiresAt: current.tokenExpiresAt,
            reauthorizationRequired: true,
          ),
          expectedRefreshToken: current.refreshToken,
        );
        if (!updated.reauthorizationRequired) return updated;
        throw const Cloud115Exception('115 授权已失效，请重新授权');
      }
      rethrow;
    }
  }

  void dispose() => _client.close();
}

Future<Map<String, dynamic>> _send115(
  http.Client client,
  http.BaseRequest request, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final response = await http.Response.fromStream(
    await client.send(request).timeout(timeout),
  ).timeout(timeout);
  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(response.bodyBytes));
  } on FormatException {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Cloud115Exception('115 服务请求失败（HTTP ${response.statusCode}）');
    }
    throw const Cloud115Exception('115 服务返回了无效数据');
  }
  if (decoded is! Map) throw const Cloud115Exception('115 服务返回了无效数据');
  final data = Map<String, dynamic>.from(decoded);
  if (data['state'] != true && data['state'] != 1) {
    final reportedCode = int.tryParse('${data['code'] ?? ''}');
    final code = reportedCode == null || reportedCode == 0
        ? int.tryParse('${data['errno'] ?? ''}')
        : reportedCode;
    throw Cloud115Exception(
      code == null || code == 0 ? '115 服务请求失败' : '115 服务请求失败（$code）',
      code: code,
    );
  }
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Cloud115Exception('115 服务请求失败（HTTP ${response.statusCode}）');
  }
  return data;
}
