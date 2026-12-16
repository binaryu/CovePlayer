import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:flutter/services.dart';

import '../../core/network/cove_http_client.dart';
import '../../player/player_engine.dart';
import '../../player/platform_channel_contract.dart';
import '../../player/subtitle_playback_policy.dart';
import '../library/local_subtitle_text_cache.dart';
import '../library/media_source.dart';
import 'secondary_subtitle_content.dart';

var _secondaryContentReadSequence = 0;

Future<List<SecondaryVobSubTrack>> listSecondaryVobSubTracks(
  PlayerSubtitle subtitle,
  Map<String, String> headers, {
  required Uri mediaUri,
}) async {
  final client = CoveNetworkSecurity.createClient();
  final externalClient = CoveNetworkSecurity.createClient(allowInvalidCertificates: false);
  try {
    final indexBytes = await _readSecondarySubtitleBytes(
      client,
      externalClient,
      subtitle.url,
      headers,
      mediaUri: mediaUri,
      maximumBytes: SubtitlePlaybackPolicy.maximumSubtitleBytes,
    );
    final raw = await const MethodChannel(
      CovePlatformChannels.secondarySubtitleData,
    ).invokeListMethod<Object?>('listVobSubTracks', indexBytes);
    if (raw == null) {
      throw const FormatException('无法读取 VobSub 语言索引');
    }
    return [
      for (final entry in raw)
        if (entry is Map && entry['index'] is num && entry['label'] is String)
          SecondaryVobSubTrack(
            index: (entry['index'] as num).toInt(),
            label: entry['label'] as String,
          ),
    ];
  } finally {
    client.close();
    externalClient.close();
  }
}

Future<SecondarySubtitleContent> loadSecondarySubtitleContent(
  PlayerSubtitle subtitle,
  Map<String, String> headers, {
  required Uri mediaUri,
  double? videoFrameRate,
  int? vobSubTrackIndex,
}) async {
  if (subtitle.cues.isNotEmpty) {
    return SecondarySubtitleContent(textCues: subtitle.cues);
  }
  final declaredCodec = subtitle.codec?.trim().toLowerCase();
  final codec = declaredCodec == null || declaredCodec.isEmpty
      ? subtitle.url.pathSegments.lastOrNull?.split('.').last.toLowerCase()
      : declaredCodec;
  final isVobSub = subtitle.isVobSubSidecar || codec == 'idx';
  final isImage = const {
    'pgs',
    'sup',
    'pgssub',
    'hdmv_pgs_subtitle',
  }.contains(codec);
  if (!isVobSub &&
      !isImage &&
      !const {
        'srt',
        'subrip',
        'vtt',
        'webvtt',
        'ass',
        'ssa',
        'smi',
        'sami',
        'sub',
        'microdvd',
      }.contains(codec)) {
    throw const FormatException('副字幕格式不支持独立加载');
  }
  final client = CoveNetworkSecurity.createClient();
  final externalClient = CoveNetworkSecurity.createClient(allowInvalidCertificates: false);
  try {
    Future<Uint8List> readBytes(Uri uri) => _readSecondarySubtitleBytes(
      client,
      externalClient,
      uri,
      headers,
      mediaUri: mediaUri,
      maximumBytes: SubtitlePlaybackPolicy.maximumSubtitleBytes,
    );

    if (isVobSub) {
      if (vobSubTrackIndex == null) {
        throw const FormatException('尚未选择 VobSub 字幕语言');
      }
      final companionUri =
          subtitle.companionUrl ?? _vobSubCompanionUri(subtitle.url);
      if (companionUri == null) {
        throw const FormatException('VobSub 图像字幕需要配套 .sub 文件');
      }
      final indexBytes = await _readSecondarySubtitleBytes(
        client,
        externalClient,
        subtitle.url,
        headers,
        mediaUri: mediaUri,
        maximumBytes: SubtitlePlaybackPolicy.maximumSubtitleBytes,
      );
      final subBytes = await _readSecondarySubtitleBytes(
        client,
        externalClient,
        companionUri,
        headers,
        mediaUri: mediaUri,
        maximumBytes: SubtitlePlaybackPolicy.maximumVobSubBytes,
      );
      final raw =
          await const MethodChannel(CovePlatformChannels.secondarySubtitleData)
              .invokeListMethod<Object?>('decodeVobSub', {
                'index': indexBytes,
                'data': subBytes,
                'trackIndex': vobSubTrackIndex,
              });
      if (raw == null || raw.isEmpty) {
        throw const FormatException('没有可显示的 VobSub 图像');
      }
      return SecondarySubtitleContent(
        imageFrames: _secondarySubtitleImageFrames(raw),
      );
    }
    if (isImage) {
      final bytes = await readBytes(subtitle.url);
      final raw = await const MethodChannel(
        CovePlatformChannels.secondarySubtitleData,
      ).invokeListMethod<Object?>('decode', Uint8List.fromList(bytes));
      if (raw == null || raw.isEmpty) {
        throw const FormatException('没有可显示的 PGS 图像');
      }
      return SecondarySubtitleContent(
        imageFrames: [
          for (final entry in raw)
            if (entry is Map)
              SecondarySubtitleImageFrame(
                time: Duration(milliseconds: (entry['timeMs'] as num).toInt()),
                images: [
                  for (final image in entry['images'] as List)
                    SecondarySubtitleImage(
                      bytes: image['bytes'] as Uint8List,
                      position: (image['position'] as num).toDouble(),
                      line: (image['line'] as num).toDouble(),
                      width: (image['width'] as num).toDouble(),
                      height: (image['height'] as num).toDouble(),
                      positionAnchor: (image['positionAnchor'] as num).toInt(),
                      lineAnchor: (image['lineAnchor'] as num).toInt(),
                    ),
                ],
              ),
        ],
      );
    }
    final prepared = await LocalSubtitleTextCache().prepareForTimeline(
      MediaExternalSubtitle(
        uri: subtitle.url,
        label: subtitle.label,
        codec: switch (codec) {
          'subrip' => 'srt',
          'webvtt' => 'vtt',
          _ => codec,
        },
      ),
      bytesLoader: readBytes,
      videoFrameRate: videoFrameRate,
    );
    if (prepared.cues.isEmpty) {
      if (const {'sub', 'microdvd'}.contains(codec)) {
        throw const FormatException(
          '.sub 仅支持带有效帧率的 MicroDVD 文本；VobSub 图像字幕需要配套 .idx 文件',
        );
      }
      throw const FormatException('副字幕没有可读取的文本内容');
    }
    return SecondarySubtitleContent(textCues: prepared.cues);
  } finally {
    client.close();
    externalClient.close();
  }
}

Future<Uint8List> _readSecondarySubtitleBytes(
  http.Client client,
  http.Client externalClient,
  Uri uri,
  Map<String, String> headers, {
  required Uri mediaUri,
  required int maximumBytes,
}) async {
  if (uri.scheme == 'file') {
    final file = File.fromUri(uri);
    final stat = await file.stat();
    if (stat.type != FileSystemEntityType.file || stat.size > maximumBytes) {
      throw const FormatException('副字幕文件不可用或过大');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in file.openRead(0, maximumBytes + 1).timeout(const Duration(seconds: 30))) {
      bytes.add(chunk);
      if (bytes.length > maximumBytes) throw const FormatException('副字幕文件过大');
    }
    return bytes.takeBytes();
  }
  if (uri.scheme == 'content') {
    const channel = MethodChannel(CovePlatformChannels.secondarySubtitleData);
    final requestId = 'secondary-${DateTime.now().microsecondsSinceEpoch}-${++_secondaryContentReadSequence}';
    var completed = false;
    try {
      final bytes = await channel.invokeMethod<Uint8List>('readContent', {
        'requestId': requestId,
        'uri': uri.toString(),
        'maximumBytes': maximumBytes,
      }).timeout(const Duration(seconds: 30));
      completed = true;
      if (bytes == null) throw const FormatException('无法读取副字幕文件');
      return bytes;
    } finally {
      if (!completed) {
        unawaited(channel.invokeMethod<bool>('cancelContentRead', {
          'requestId': requestId,
        }).then<void>((_) {}, onError: (Object _) {}));
      }
    }
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw const FormatException('无法读取副字幕地址');
  }
  var current = uri;
  for (var redirect = 0; redirect < 3; redirect++) {
    final sameOrigin = current.scheme == mediaUri.scheme &&
        current.host == mediaUri.host && current.port == mediaUri.port;
    final request = http.Request('GET', current)..followRedirects = false;
    if (sameOrigin) request.headers.addAll(headers);
    final response = await (sameOrigin ? client : externalClient)
        .send(request).timeout(const Duration(seconds: 30));
    if (response.isRedirect && response.headers['location'] != null) {
      final next = current.resolve(response.headers['location']!);
      await response.stream.listen((_) {}).cancel();
      if (!{'http', 'https'}.contains(next.scheme) ||
          (current.scheme == 'https' && next.scheme != 'https')) {
        throw const FormatException('副字幕地址重定向不可用');
      }
      current = next;
      continue;
    }
    if (response.statusCode != 200) {
      await response.stream.listen((_) {}).cancel();
      throw HttpException('副字幕请求失败 (${response.statusCode})');
    }
    if (response.contentLength != null && response.contentLength! > maximumBytes) {
      await response.stream.listen((_) {}).cancel();
      throw const FormatException('副字幕文件过大');
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
      if (bytes.length + chunk.length > maximumBytes) {
        throw const FormatException('副字幕文件过大');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }
  throw const FormatException('副字幕地址重定向次数过多');
}

Uri? _vobSubCompanionUri(Uri indexUri) {
  final path = indexUri.path;
  if (!path.toLowerCase().endsWith('.idx')) return null;
  return indexUri.replace(path: '${path.substring(0, path.length - 3)}sub');
}

List<SecondarySubtitleImageFrame> _secondarySubtitleImageFrames(
  List<Object?> raw,
) => [
  for (final entry in raw)
    if (entry is Map)
      SecondarySubtitleImageFrame(
        time: Duration(milliseconds: (entry['timeMs'] as num).toInt()),
        images: [
          for (final image in entry['images'] as List)
            SecondarySubtitleImage(
              bytes: image['bytes'] as Uint8List,
              position: (image['position'] as num).toDouble(),
              line: (image['line'] as num).toDouble(),
              width: (image['width'] as num).toDouble(),
              height: (image['height'] as num).toDouble(),
              positionAnchor: (image['positionAnchor'] as num).toInt(),
              lineAnchor: (image['lineAnchor'] as num).toInt(),
            ),
        ],
      ),
];
