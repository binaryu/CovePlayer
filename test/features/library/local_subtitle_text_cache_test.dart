import 'dart:convert';
import 'dart:io';

import 'package:charset/charset.dart';
import 'package:cove_player/features/library/local_subtitle_text_cache.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory cacheRoot;
  late LocalSubtitleTextCache cache;

  setUp(() async {
    cacheRoot = await Directory.systemTemp.createTemp('cove-subtitle-cache-');
    cache = LocalSubtitleTextCache(cacheDirectory: () async => cacheRoot);
  });

  tearDown(() async {
    if (await cacheRoot.exists()) await cacheRoot.delete(recursive: true);
  });

  test('converts a GBK subtitle into an app-owned UTF-8 cache file', () async {
    final source = Uri.parse('content://local/Movie.zh-CN.srt');
    final result = await cache.normalize(
      [
        MediaExternalSubtitle(
          uri: source,
          label: 'zh-CN',
          codec: 'srt',
          selectedByDefault: true,
        ),
      ],
      bytesLoader: (_) async => gbk.encode(
        '1\r\n00:00:01,000 --> 00:00:03,000\r\n你好，CovePlayer。\r\n',
      ),
    );

    expect(result.single.uri.scheme, 'file');
    expect(result.single.selectedByDefault, isTrue);
    expect(
      utf8.decode(await File.fromUri(result.single.uri).readAsBytes()),
      '1\n00:00:01,000 --> 00:00:03,000\n你好，CovePlayer。\n',
    );
  });

  test('decodes UTF-16 BOM and keeps the original subtitle label', () async {
    const text = '[Script Info]\r\nTitle: 测试字幕\r\n';
    final result = await cache.normalize([
      MediaExternalSubtitle(
        uri: Uri.parse('content://local/Movie.ass'),
        label: '简体中文',
        codec: 'ass',
      ),
    ], bytesLoader: (_) async => utf16.encode(text));

    expect(result.single.label, '简体中文');
    expect(
      utf8.decode(await File.fromUri(result.single.uri).readAsBytes()),
      '[Script Info]\nTitle: 测试字幕\n',
    );
  });

  test('checks the full UTF-32 BOM before the UTF-16 prefix', () async {
    const text = '1\n00:00:01,000 --> 00:00:02,000\nUTF-32 字幕\n';
    final result = await cache.normalize([
      MediaExternalSubtitle(
        uri: Uri.parse('content://local/Movie.srt'),
        label: 'UTF-32',
        codec: 'srt',
      ),
    ], bytesLoader: (_) async => utf32.encode(text));

    expect(
      utf8.decode(await File.fromUri(result.single.uri).readAsBytes()),
      text,
    );
  });

  test('does not read or rewrite bitmap subtitles', () async {
    final source = Uri.parse('content://local/Movie.sup');
    var reads = 0;
    final result = await cache.normalize(
      [MediaExternalSubtitle(uri: source, label: 'PGS', codec: 'sup')],
      bytesLoader: (_) async {
        reads++;
        return [1, 2, 3];
      },
    );

    expect(result.single.uri, source);
    expect(reads, 0);
  });

  test('falls back to the source URI when conversion is unavailable', () async {
    final source = Uri.parse('content://local/Movie.srt');
    final result = await cache.normalize([
      MediaExternalSubtitle(uri: source, label: 'Subtitle', codec: 'srt'),
    ], bytesLoader: (_) async => const []);

    expect(result.single.uri, source);
  });
}
