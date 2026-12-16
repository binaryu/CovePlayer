import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../../core/storage/cove_secure_storage.dart';
import '../../player/subtitle_playback_policy.dart';

class AssrtSubtitleException implements Exception {
  const AssrtSubtitleException(this.message);

  final String message;
}

class AssrtSubtitleResult {
  const AssrtSubtitleResult({
    required this.id,
    required this.name,
    required this.detail,
  });

  final int id;
  final String name;
  final String detail;
}

class AssrtSubtitleFile {
  const AssrtSubtitleFile({
    required this.name,
    required this.codec,
    required this.url,
  });

  final String name;
  final String codec;
  final Uri url;
}

class AssrtSubtitleService {
  AssrtSubtitleService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  static const _tokenKey = 'assrt_subtitle_token';
  static const _timeout = Duration(seconds: 20);
  static const _maximumResponseBytes = 1024 * 1024;
  static const _supportedCodecs = {'srt', 'vtt', 'ass', 'ssa'};

  final http.Client _client;
  final bool _ownsClient;

  static Future<String> readToken() async =>
      (await coveSecureStorage.read(key: _tokenKey))?.trim() ?? '';

  static Future<void> setToken(String token) async {
    final value = token.trim();
    if (value.isEmpty) {
      await coveSecureStorage.delete(key: _tokenKey);
      return;
    }
    if (!RegExp(r'^[a-zA-Z0-9]{32}$').hasMatch(value)) {
      throw const AssrtSubtitleException('射手网 Token 应为 32 位字母和数字');
    }
    await coveSecureStorage.write(key: _tokenKey, value: value);
  }

  Future<List<AssrtSubtitleResult>> search(String token, String query) async {
    final keyword = query.trim();
    if (keyword.runes.length < 3) {
      throw const AssrtSubtitleException('搜索内容至少需要 3 个字符');
    }
    final subs = await _getSubs(token, 'search', {'q': keyword});
    return subs
        .map((item) {
          final id = item['id'];
          final nativeName = _text(item['native_name']);
          final videoName = _text(item['videoname']);
          final lang = item['lang'];
          return AssrtSubtitleResult(
            id: id is num ? id.toInt() : int.tryParse('$id') ?? 0,
            name: nativeName.isNotEmpty ? nativeName : videoName,
            detail: [
              if (videoName.isNotEmpty && videoName != nativeName) videoName,
              _text(item['subtype']),
              if (lang is Map) _text(lang['desc']),
              _text(item['release_site']),
            ].where((value) => value.isNotEmpty).join(' · '),
          );
        })
        .where((item) => item.id > 0 && item.name.isNotEmpty)
        .toList();
  }

  Future<List<AssrtSubtitleFile>> files(String token, int id) async {
    final subs = await _getSubs(token, 'detail', {'id': '$id'});
    if (subs.isEmpty) throw const AssrtSubtitleException('字幕已失效，请重新搜索');
    final item = subs.first;
    final result = <AssrtSubtitleFile>[];
    void add(Object? nameValue, Object? urlValue) {
      final name = _text(nameValue);
      final dot = name.lastIndexOf('.');
      final codec = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
      final url = Uri.tryParse(_text(urlValue));
      if (!_supportedCodecs.contains(codec) ||
          url == null ||
          !const {'http', 'https'}.contains(url.scheme) ||
          url.host.isEmpty) {
        return;
      }
      result.add(AssrtSubtitleFile(name: name, codec: codec, url: url));
    }

    final fileList = item['filelist'];
    if (fileList is List) {
      for (final entry in fileList.whereType<Map>()) {
        add(entry['f'], entry['url']);
      }
    }
    if (result.isEmpty) add(item['filename'], item['url']);
    if (result.isEmpty) {
      throw const AssrtSubtitleException('该结果没有可直接下载的 SRT、ASS、SSA 或 VTT 字幕');
    }
    return result;
  }

  Future<List<int>> download(AssrtSubtitleFile file) async {
    try {
      final response = await _client
          .send(http.Request('GET', file.url))
          .timeout(_timeout);
      if (response.statusCode != 200) {
        throw AssrtSubtitleException('字幕下载失败（HTTP ${response.statusCode}）');
      }
      final bytes = await _readBytes(
        response,
        SubtitlePlaybackPolicy.maximumSubtitleBytes,
      );
      if (bytes.isEmpty) throw const AssrtSubtitleException('字幕文件为空');
      return bytes;
    } on AssrtSubtitleException {
      rethrow;
    } on Object {
      throw const AssrtSubtitleException('无法下载字幕，请检查网络后重试');
    }
  }

  Future<List<Map>> _getSubs(
    String token,
    String action,
    Map<String, String> query,
  ) async {
    if (token.isEmpty) {
      throw const AssrtSubtitleException('请先在字幕设置中配置射手网 Token');
    }
    try {
      final request =
          http.Request(
              'GET',
              Uri.https('api.assrt.net', '/v1/sub/$action', query),
            )
            ..headers['Authorization'] = 'Bearer $token'
            ..followRedirects = false;
      final response = await _client.send(request).timeout(_timeout);
      if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AssrtSubtitleException('射手网认证失败，请检查 Token');
      }
      if (response.statusCode == 429) {
        throw const AssrtSubtitleException('射手网请求次数已达上限，请稍后重试');
      }
      final body = await _readBytes(response, _maximumResponseBytes);
      final Object? json;
      try {
        json = jsonDecode(utf8.decode(body));
      } on FormatException {
        if (response.statusCode != 200) {
          throw AssrtSubtitleException('射手网请求失败（HTTP ${response.statusCode}）');
        }
        throw const AssrtSubtitleException('射手网返回的数据无效');
      }
      if (json is! Map) {
        if (response.statusCode != 200) {
          throw AssrtSubtitleException('射手网请求失败（HTTP ${response.statusCode}）');
        }
        throw const AssrtSubtitleException('射手网返回的数据无效');
      }
      final status = json['status'];
      if (status != 0) {
        final message = switch (status) {
          101 => '搜索内容太短，请输入更完整的名称',
          1 || 20001 => '射手网 Token 无效，请检查字幕设置',
          20900 => '字幕已失效，请重新搜索',
          30900 => '射手网请求次数已达上限，请稍后重试',
          _ => '射手网请求失败，请稍后重试',
        };
        throw AssrtSubtitleException(message);
      }
      if (response.statusCode != 200) {
        throw AssrtSubtitleException('射手网请求失败（HTTP ${response.statusCode}）');
      }
      final sub = json['sub'];
      final subs = sub is Map ? sub['subs'] : null;
      if (subs is! List) throw const AssrtSubtitleException('射手网返回的数据无效');
      return subs.whereType<Map>().toList();
    } on AssrtSubtitleException {
      rethrow;
    } on Object {
      throw const AssrtSubtitleException('无法连接射手网，请检查网络后重试');
    }
  }

  Future<Uint8List> _readBytes(
    http.StreamedResponse response,
    int maximum,
  ) async {
    if (response.contentLength != null && response.contentLength! > maximum) {
      throw const AssrtSubtitleException('下载内容超过大小限制');
    }
    final body = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(_timeout)) {
      if (body.length + chunk.length > maximum) {
        throw const AssrtSubtitleException('下载内容超过大小限制');
      }
      body.add(chunk);
    }
    return body.takeBytes();
  }

  static String _text(Object? value) => value is String ? value.trim() : '';

  void dispose() {
    if (_ownsClient) _client.close();
  }
}
