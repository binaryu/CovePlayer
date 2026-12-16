class MpvCustomOption {
  const MpvCustomOption(this.name, this.value);

  final String name;
  final String value;
}

class MpvCustomConfiguration {
  const MpvCustomConfiguration({
    required this.options,
    required this.rejectedLines,
  });

  final List<MpvCustomOption> options;
  final List<String> rejectedLines;

  static const _ownedByPlayer = <String>{
    'vo',
    'gpu-api',
    'gpu-context',
    'opengl-es',
    'wid',
    'force-window',
    'android-surface-size',
    'start',
    'pause',
    'speed',
    'volume',
    'af',
    'vf',
    'audio-spdif',
    'aid',
    'sid',
    'secondary-sid',
    'user-agent',
    'referrer',
    'http-header-fields',
    'http-proxy',
    'tls-verify',
    'tls-ca-file',
    'config',
    'config-dir',
    'load-config',
    'load-config-file',
    'include',
    'input-conf',
    'script',
    'scripts',
    'glsl-shader',
    'glsl-shaders',
    'keep-open',
    'idle',
    'sub-border-style',
    'sub-line-spacing',
    'sub-hdr-peak',
    'embeddedfonts',
    'vd-lavc-fast',
    'vd-lavc-skiploopfilter',
    'stretch-image-subs-to-screen',
    'audio-pitch-correction',
    'replaygain',
    'network-timeout',
    'hwdec',
    'audio-channels',
    'sub-scale',
    'sub-delay',
    'sub-pos',
    'sub-color',
    'sub-border-size',
    'sub-shadow-color',
    'sub-back-color',
    'sub-font',
    'sub-font-size',
    'sub-bold',
    'sub-ass-override',
    'tone-mapping',
    'hdr-compute-peak',
    'target-peak',
    'target-prim',
    'target-trc',
    'target-colorspace-hint',
    'audio-delay',
    'cache-on-disk',
    'demuxer-max-bytes',
    'demuxer-max-back-bytes',
    'cache-secs',
  };

  static const pictureControls = {
    'brightness': '亮度', 'contrast': '对比度', 'saturation': '饱和度',
    'gamma': '伽马', 'hue': '色相',
  };

  static const _allowed = <String>{
    'deband',
    'deband-iterations',
    'deband-threshold',
    'deband-range',
    'deband-grain',
    'scale',
    'cscale',
    'dscale',
    'sigmoid-upscaling',
    'correct-downscaling',
    'linear-downscaling',
    'video-sync',
    'framedrop',
  };

  static MpvCustomConfiguration parse(String source) {
    final options = <String, String>{};
    final rejectedLines = <String>[];
    for (final entry in source.split('\n').indexed) {
      final lineNumber = entry.$1 + 1;
      final trimmed = entry.$2.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final separator = trimmed.indexOf('=');
      if (separator <= 0) {
        rejectedLines.add('第 $lineNumber 行需要 name=value，已跳过');
        continue;
      }
      final rawName = trimmed.substring(0, separator).trim();
      final name = rawName.startsWith('--')
          ? rawName.substring(2)
          : rawName;
      final value = trimmed.substring(separator + 1).trim();
      if (_ownedByPlayer.contains(name)) {
        rejectedLines.add('第 $lineNumber 行的 $name 由播放器管理，已跳过');
        continue;
      }
      if (pictureControls.containsKey(name)) {
        final number = int.tryParse(value, radix: 10);
        if (number == null || number.abs() > 100) {
          rejectedLines.add('第 $lineNumber 行的 $name 需要 -100 到 100 的整数，已跳过');
          continue;
        }
      } else if (!_allowed.contains(name)) {
        rejectedLines.add('第 $lineNumber 行的 $name 不受支持，已跳过');
        continue;
      }
      if (value.isNotEmpty &&
          (value.length > 1024 ||
              value.contains('\x00') ||
              value.contains('\r') ||
              value.contains('\n'))) {
        rejectedLines.add('第 $lineNumber 行的参数值无效，已跳过');
        continue;
      }
      options[name] = value;
    }
    return MpvCustomConfiguration(
      options: [
        for (final entry in options.entries)
          MpvCustomOption(entry.key, entry.value),
      ],
      rejectedLines: rejectedLines,
    );
  }
}
