import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import '../../player/mpv_native_options.dart';
import '../../player/mpv_native_options_io.dart' show applyMpvTlsOptions;
import '../../player/mpv_network_policy.dart';
import '../../player/platform_channel_contract.dart';

class LocalSeekThumbnail {
  static const _documents = MethodChannel(CovePlatformChannels.documentTree);
  Future<Uint8List?>? _active;

  Future<Uint8List?> load(
    Uri source,
    Duration position, {
    required Map<String, String> headers,
    required bool ignoreInvalidCertificates,
    required bool Function() isCurrent,
  }) async {
    while (_active != null) {
      await _active;
      if (!isCurrent()) return null;
    }
    if (!isCurrent()) return null;
    final request = _capture(
      source,
      position,
      headers: headers,
      ignoreInvalidCertificates: ignoreInvalidCertificates,
      isCurrent: isCurrent,
    );
    _active = request;
    try {
      return await request;
    } finally {
      _active = null;
    }
  }

  Future<Uint8List?> _capture(
    Uri source,
    Duration position, {
    required Map<String, String> headers,
    required bool ignoreInvalidCertificates,
    required bool Function() isCurrent,
  }) async {
    Directory? output;
    Player? player;
    int? descriptor;
    try {
      output = await Directory.systemTemp.createTemp('cove-seek-');
      final remote = source.scheme == 'http' || source.scheme == 'https';
      var input = source.scheme == 'file' ? source.toFilePath() : source.toString();
      if (source.scheme == 'content') {
        // 单独打开文件，避免两个播放器共享同一个文件偏移。
        descriptor = await _documents.invokeMethod<int>('openPreviewFile', {
          'uri': source.toString(),
        });
        if (descriptor == null) return null;
        input = 'fd://$descriptor';
      }
      if (!isCurrent()) return null;
      MediaKit.ensureInitialized();
      player = Player(
        configuration: const PlayerConfiguration(vo: 'image', muted: true),
      );
      final native = player.platform as NativePlayer;
      final requestHeaders = remote
          ? MpvNetworkPolicy.requestHeadersFor(headers)
          : const <String, String>{};
      if (remote) {
        final tlsApplied = await applyMpvTlsOptions(
          native,
          ignoreInvalidCertificates: ignoreInvalidCertificates,
        );
        if (!tlsApplied && !ignoreInvalidCertificates) return null;
        final proxy = MpvNetworkPolicy.proxyFor(source);
        if (proxy != null) {
          await runMpvCommand(player, [
            'set',
            'http-proxy',
            proxy.toString(),
          ], throwOnError: true);
        }
        await applyMpvNetworkRequestOptions(player, headers: requestHeaders);
      }
      for (final option in {
        'vid': 'auto',
        'aid': 'no',
        'sid': 'no',
        'hwdec': 'no',
        'untimed': 'yes',
        'hr-seek': 'yes',
        'start': (position.inMilliseconds / 1000).toStringAsFixed(3),
        'frames': '1',
        'vo-image-format': 'jpg',
        'vo-image-outdir': output.path,
        'vf': 'scale=320:-2',
        if (remote) 'network-timeout': '2',
      }.entries) {
        await native.setProperty(option.key, option.value);
      }
      if (!isCurrent()) return null;
      await player.open(Media(input, httpHeaders: requestHeaders));
      final image = File('${output.path}/00000001.jpg');
      final elapsed = Stopwatch()..start();
      while (isCurrent() && elapsed.elapsed < const Duration(seconds: 2)) {
        if (await image.exists()) {
          final bytes = await image.readAsBytes();
          if (bytes.length >= 2 &&
              bytes[bytes.length - 2] == 0xff &&
              bytes.last == 0xd9) {
            return bytes;
          }
        }
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
    } on Object {
      debugPrint('无法生成进度条预览。');
    } finally {
      try {
        await player?.dispose();
      } finally {
        if (descriptor != null) {
          await _documents.invokeMethod<void>('closePreviewFile', descriptor);
        }
        if (output != null) await output.delete(recursive: true);
      }
    }
    return null;
  }
}
