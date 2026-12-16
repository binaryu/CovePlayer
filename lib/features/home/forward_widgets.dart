import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/domain/cupertino_home_configuration.dart';
import '../library/tmdb_api.dart';

typedef WidgetJson = Map<String, dynamic>;

class ForwardWidgets extends ChangeNotifier {
  static final instance = ForwardWidgets();
  static const limit = 2 * 1024 * 1024;
  final _entries = <String, WidgetJson>{};
  final _cache = <String, (DateTime, List<TmdbDiscoveryItem>)>{};
  Iterable<WidgetJson> get entries => _entries.values;
  Future<void>? _opening;
  Future<void> get ready => _opening ??= _open();
  final failedBuiltins = <String>{};
  final _builtinEnabled = <String, bool>{};
  Future<void> retry() async {
    if (failedBuiltins.isEmpty) {
      _opening = _open();
      await ready;
    } else {
      await Future.wait(failedBuiltins.toList().map(_openBuiltin));
    }
    notifyListeners();
  }
  late File _file;
  final _queues = <String, Future<void>>{};

  Future<void> _open() async {
    final directory = await getApplicationSupportDirectory();
    _file = File('${directory.path}/forward_widgets.json');
    if (await _file.exists()) {
      final data = jsonDecode(await _file.readAsString()) as Map;
      final entries = Map<String, WidgetJson>.from(data);
      for (final pair in entries.entries) {
        if (pair.key.startsWith('cove.builtin.')) {
          _builtinEnabled[pair.key] = pair.value['enabled'] != false;
        } else {
          _entries[pair.key] = pair.value;
        }
      }
    }
    if (defaultTargetPlatform != TargetPlatform.android) return;
    await Future.wait(['tmdb', 'douban', 'bangumi'].map(_openBuiltin));
  }

  Future<void> _openBuiltin(String name) async {
    try {
      final script = await rootBundle.loadString('assets/widgets/$name.js');
      final meta = (await _run({'script': script}, null, name))['data'] as WidgetJson;
      final String id = meta['id'];
      if (id != 'cove.builtin.$name' || meta['modules'] is! List) {
        throw const FormatException('内置组件描述无效');
      }
      _entries[id] = {
        'builtin': true, 'meta': meta, 'script': script,
        'enabled': _builtinEnabled[id] ?? true, 'storage': {},
      };
      failedBuiltins.remove(name);
    } catch (_) {
      failedBuiltins.add(name);
    }
  }

  Future<T> _serial<T>(Future<T> Function() action, [String lane = 'external']) async {
    final previous = _queues[lane];
    final done = Completer<void>();
    _queues[lane] = done.future;
    try {
      await previous;
      await ready;
      return await action();
    } finally {
      done.complete();
    }
  }

  Future<void> _save(String id, WidgetJson? entry, {bool changed = true}) async {
    final next = {..._entries};
    if (entry == null) {
      next.remove(id);
    } else {
      next[id] = entry;
    }
    final temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(jsonEncode({
      for (final name in failedBuiltins) 'cove.builtin.$name': {'enabled': _builtinEnabled['cove.builtin.$name'] ?? true},
      for (final pair in next.entries) pair.key: pair.value['builtin'] == true
          ? {'enabled': pair.value['enabled']} : pair.value,
    }), flush: true);
    await temporary.rename(_file.path);
    _entries..clear()..addAll(next);
    if (changed) {
      _cache.clear();
      notifyListeners();
    }
  }

  Future<void> change(String id, {bool? enabled}) => _serial(() =>
      _save(id, enabled == null ? null : {..._entries[id]!, 'enabled': enabled}), 'writes');

  Future<WidgetJson> _request(WidgetJson options, TmdbClient? tmdb) async {
    final params = <String, String>{
      for (final pair in (options['params'] as Map? ?? {}).entries)
        if (pair.value != null) '${pair.key}': '${pair.value}',
    };
    if (options['tmdb'] is String && tmdb != null) {
      return tmdb.widgetQuery(options['tmdb'], params);
    }
    final method = '${options['method'] ?? 'GET'}'.toUpperCase();
    if (!{'GET', 'POST', 'PUT', 'DELETE'}.contains(method)) throw const FormatException('不支持的请求方式');
    var uri = Uri.parse(options['url'] as String);
    if (params.isNotEmpty) uri = uri.replace(queryParameters: {...uri.queryParameters, ...params});
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    client.connectionFactory = (target, proxy, port) async {
      final addresses = await InternetAddress.lookup(target.host, type: InternetAddressType.IPv4);
      final address = addresses.first;
      final bytes = address.rawAddress;
      if (address.isLoopback || [0, 10, 127].contains(bytes[0]) || bytes[0] >= 224 ||
          bytes[0] == 169 && bytes[1] == 254 || bytes[0] == 192 && bytes[1] == 168 ||
          bytes[0] == 172 && bytes[1] >= 16 && bytes[1] <= 31 ||
          bytes[0] == 100 && bytes[1] >= 64 && bytes[1] <= 127) {
        throw const FormatException('组件不能访问本机或内网');
      }
      return Socket.startConnect(address, target.port);
    };
    Future<WidgetJson> send() async {
      for (var redirects = 0; redirects <= 4; redirects++) {
        if (!{'https', 'http'}.contains(uri.scheme) || uri.userInfo.isNotEmpty || uri.host.isEmpty) {
          throw const FormatException('地址必须是 HTTP 或 HTTPS 链接');
        }
        final request = await client.openUrl(method, uri);
        request.followRedirects = false;
        if (redirects == 0) {
          for (final pair in (options['headers'] as Map? ?? {}).entries) {
            if (!{'host','connection','transfer-encoding','content-length','accept-encoding'}.contains('${pair.key}'.toLowerCase())) {
              request.headers.set('${pair.key}', '${pair.value}');
            }
          }
        }
        final body = options['data'] ?? options['body'];
        if (body != null && method != 'GET') {
          request.headers.contentType ??= ContentType.json;
          request.add(utf8.encode(body is String ? body : jsonEncode(body)));
        }
        final response = await request.close();
        if (response.isRedirect && method == 'GET') {
          uri = uri.resolve(response.headers.value('location')!);
          continue;
        }
        final buffer = BytesBuilder(copy: false);
        await for (final bytes in response) {
          if (buffer.length + bytes.length > limit) throw const FormatException('响应超过 2 MB');
          buffer.add(bytes);
        }
        final text = utf8.decode(buffer.takeBytes(), allowMalformed: true);
        Object? data = text;
        if (options['responseType'] != 'text') {
          try { data = jsonDecode(text); } on FormatException { data = text; }
        }
        final headers = <String, String>{};
        response.headers.forEach((name, values) => headers[name] = values.join(', '));
        return {'data': data, 'body': text, 'headers': headers, 'status': response.statusCode, 'statusCode': response.statusCode};
      }
      throw const FormatException('重定向过多');
    }
    try {
      return await send().timeout(const Duration(seconds: 18));
    } finally {
      client.close(force: true);
    }
  }

  Future<WidgetJson> _run(WidgetJson job, [TmdbClient? tmdb, String lane = 'external']) async {
    final channel = MethodChannel('cove/forward/$lane');
    channel.setMethodCallHandler((call) async {
      if (tmdb == null) throw PlatformException(code: 'import', message: '导入阶段不能请求网络');
      try {
        return jsonEncode(await _request(jsonDecode(call.arguments), tmdb));
      } catch (error) {
        throw PlatformException(code: 'request', message: error is FormatException ? error.message : '组件网络请求失败');
      }
    });
    try {
      final text = await channel.invokeMethod<String>('run', jsonEncode(job));
      final result = jsonDecode(text!) as WidgetJson;
      if (result['error'] != null) throw const FormatException('脚本执行失败，请检查脚本和模块参数');
      return result;
    } on PlatformException catch (error) {
      throw FormatException(error.message ?? '组件执行失败');
    } finally {
      channel.setMethodCallHandler(null);
    }
  }

  Future<String> download(String url) async {
    final response = await _request({'url': url, 'responseType': 'text'}, null);
    if (response['status'] != 200) throw FormatException('下载失败，HTTP ${response['status']}');
    return response['body'];
  }

  Future<String> install(String text, {String? url, String? updating}) async {
    if (utf8.encode(text).length > limit) throw const FormatException('文件超过 2 MB');
    if (text.trimLeft().startsWith('{') && updating == null) {
      final manifest = jsonDecode(text) as Map;
      final widgets = manifest['widgets'];
      if (widgets is! List || widgets.isEmpty || widgets.length > 64) throw const FormatException('清单需要包含 1 到 64 个组件');
      var count = 0;
      final failed = <String>[];
      for (final child in widgets) {
        try {
          final link = Uri.parse(url ?? '').resolve(child['url'] as String).toString();
          await _installScript(await download(link), link, url, null);
          count++;
        } catch (error) {
          failed.add(child is Map ? '${child['title'] ?? child['id'] ?? '未知组件'}' : '无效条目');
        }
      }
      if (failed.isNotEmpty) throw FormatException('已导入 $count 个，${failed.length} 个失败（${failed.take(3).join('、')}）');
      return '已导入 $count 个组件';
    }
    return _installScript(text, url, null, updating);
  }

  Future<String> _installScript(String script, String? url, String? subscription, String? updating) => _serial(() async {
    final meta = (await _run({'script': script}))['data'];
    if (meta is! WidgetJson || meta['id'] is! String || (meta['id'] as String).trim().isEmpty ||
        meta['title'] is! String || meta['modules'] is! List || (meta['modules'] as List).isEmpty ||
        (meta['modules'] as List).any((module) => module is! Map || module['functionName'] is! String)) {
      throw const FormatException('未找到可用的 WidgetMetadata 或模块');
    }
    final String id = meta['id'];
    if (id.startsWith('cove.builtin.')) throw const FormatException('不能覆盖内置组件');
    return _serial(() async {
    final old = _entries[id];
    if (updating != null && updating != id) throw const FormatException('更新文件的组件 ID 不一致');
    if (old != null && old['url'] != url) throw const FormatException('同 ID 组件已从其他来源安装');
    await _save(id, {'meta': meta, 'script': script, 'url': url, 'subscription': subscription ?? old?['subscription'],
      'enabled': old?['enabled'] ?? true, 'storage': old?['storage'] ?? {}});
    return '已${old == null ? '导入' : '更新'} ${meta['title']}';
    }, 'writes');
  });

  Future<List<WidgetJson>> categories(String id, String function, TmdbClient tmdb) => _serial(() async {
    final entry = _entries[id];
    if (entry == null || entry['enabled'] != true) throw const FormatException('组件不可用');
    final result = await _run({'script': entry['script'], 'storage': entry['storage'], 'fn': function, 'params': {}}, tmdb);
    final rows = result['data'];
    if (rows is! List) throw const FormatException('分类格式不支持');
    return rows.whereType<WidgetJson>().where((row) => row['params'] is Map).toList();
  });

  Future<List<TmdbDiscoveryItem>> load(CupertinoHomeDataSourceConfiguration source, TmdbClient tmdb, {required bool force}) async {
    await ready;
    final key = jsonEncode(source.toJson());
    final cached = _cache[key];
    if (!force && cached != null && cached.$1.isAfter(DateTime.now())) return cached.$2;
    final lane = _entries[source.widgetId]?['builtin'] == true ? source.widgetId!.split('.').last : 'external';
    return _serial(() => _load(source, tmdb, force, lane), lane);
  }

  Future<List<TmdbDiscoveryItem>> _load(CupertinoHomeDataSourceConfiguration source, TmdbClient tmdb, bool force, String lane) async {
    final entry = _entries[source.widgetId];
    if (failedBuiltins.contains(source.widgetId?.split('.').last) && entry == null) {
      throw const FormatException('内置组件初始化失败，请在组件中心重试');
    }
    if (entry == null || entry['enabled'] != true) throw const FormatException('组件已停用或尚未导入');
    final key = jsonEncode(source.toJson());
    final cached = _cache[key];
    if (!force && cached != null && cached.$1.isAfter(DateTime.now())) return cached.$2;
    final candidates = (entry['meta']['modules'] as List).where((item) => item['functionName'] == source.functionName);
    final module = candidates.firstWhere((item) => candidates.length == 1 || item['title'] == source.filterName,
        orElse: () => throw const FormatException('组件已更新，请重新选择模块'));
    final params = {...source.parameters}..remove('__covePaging');
    for (final field in module['params'] ?? []) {
      if (field['type'] == 'page') params[field['name']] = source.page;
      if (field['type'] == 'offset') params[field['name']] = (source.page - 1) * source.itemCount;
      if (field['type'] == 'count') params[field['name']] = source.itemCount;
    }
    final result = await _run({'script': entry['script'], 'storage': entry['storage'], 'fn': source.functionName, 'params': params}, tmdb, lane);
    if (_entries[source.widgetId] != entry) throw const FormatException('组件已更改，请刷新');
    final storage = result['storage'];
    if (storage is Map && jsonEncode(storage) != jsonEncode(entry['storage'])) {
      if (utf8.encode(jsonEncode(storage)).length > 262144) throw const FormatException('组件存储超过 256 KB');
      await _serial(() async {
        if (_entries[source.widgetId] != entry) throw const FormatException('组件已更改，请刷新');
        await _save(source.widgetId!, {...entry, 'storage': storage}, changed: false);
      }, 'writes');
    }
    final raw = result['data'];
    final rows = raw is Map ? raw['items'] ?? raw['results'] ?? raw['data'] : raw;
    if (rows is! List) throw const FormatException('此模块未返回影片列表');
    final items = <TmdbDiscoveryItem>[];
    for (final row in rows.whereType<Map>()) {
      final title = '${row['title'] ?? row['name'] ?? ''}'.trim();
      if (title.isEmpty) continue;
      final id = row['tmdbId'] ?? (row['type'] == 'tmdb' ? row['id'] : null);
      items.add(TmdbDiscoveryItem(id: int.tryParse('$id') ?? 0, title: title,
        widgetProviderIds: {
          if (id != null) 'tmdb': '$id',
          for (final name in ['douban', 'bangumi'])
            if (row['${name}Id'] != null || row['type'] == name && row['id'] != null)
              name: '${row['${name}Id'] ?? row['id']}',
        },
        overview: '${row['description'] ?? row['overview'] ?? ''}',
        hasKnownMediaType: {'movie', 'tv', 'series', 'show'}.contains(row['mediaType'] ?? row['media_type']),
        isMovie: !{'tv', 'series', 'show'}.contains(row['mediaType'] ?? row['media_type']),
        posterPath: row['posterUrl'] ?? row['posterPath'] ?? row['poster_path'],
        backdropPath: row['backdropUrl'] ?? row['backdropPath'] ?? row['backdrop_path'],
        date: (row['releaseDate'] ?? row['year'])?.toString(), rating: double.tryParse('${row['rating']}')));
      if (items.length >= source.itemCount) break;
    }
    if (rows.isNotEmpty && items.isEmpty) throw const FormatException('组件结果缺少影片标题');
    final ttl = int.tryParse('${module['cacheDuration']}') ?? 300;
    if (_cache.length >= 64) _cache.remove(_cache.keys.first);
    _cache[key] = (DateTime.now().add(Duration(seconds: ttl.clamp(0, 86400))), items);
    return items;
  }
}
