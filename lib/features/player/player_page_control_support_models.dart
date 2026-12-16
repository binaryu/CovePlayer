part of 'player_page.dart';

class _PlaybackStatisticsOverlay extends StatelessWidget {
  const _PlaybackStatisticsOverlay({
    required this.snapshot,
    required this.clock,
    required this.deviceStatus,
    required this.playbackSpeed,
    this.asPanel = false,
  });

  final PlaybackInspectorSnapshot snapshot;
  final String Function(Duration) clock;
  final PlayerDeviceStatus deviceStatus;
  final double playbackSpeed;
  final bool asPanel;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final sections = <({String title, List<MapEntry<String, String>> fields})>[
      (
        title: text.text('运行状态'),
        fields: _fields([
          MapEntry(text.text('选择的内核'), _enginePreference(text, snapshot.requestedEngine)),
          MapEntry(text.text('当前内核'), snapshot.engine),
          MapEntry(text.text('内核状态'), _engineStage(text, snapshot.engineStage)),
          if (snapshot.engineReason != null)
            MapEntry(text.text('切换原因'), _engineReason(text, snapshot.engineReason)),
          MapEntry(text.text('播放方式'), _technical(snapshot.playMethod)),
          MapEntry(
            text.text('播放状态'),
            snapshot.isBuffering
                ? text.text('缓冲中')
                : snapshot.isPlaying
                ? text.text('播放中')
                : text.text('已暂停'),
          ),
          MapEntry(text.text('倍速'), _speed(playbackSpeed)),
          MapEntry(
            text.text('进度'),
            '${clock(snapshot.position)} / ${clock(snapshot.duration)}',
          ),
          MapEntry(
            text.text('缓冲'),
            '${clock(snapshot.bufferAhead)} · ${clock(snapshot.bufferedPosition)}',
          ),
          MapEntry(
            text.text('可跳转'),
            snapshot.canSeek ? text.text('可用') : text.text('不可用'),
          ),
        ]),
      ),
      if (snapshot.transcodingReasons.isNotEmpty)
        (
          title: text.text('转码原因'),
          fields: [
            for (final reason in snapshot.transcodingReasons)
              MapEntry(
                text.text('限制'),
                _transcodingReasonDescription(text, reason),
              ),
          ],
        ),
      if (_videoFields(text).isNotEmpty)
        (title: text.text('视频'), fields: _videoFields(text)),
      if (_decoderFields(text).isNotEmpty)
        (title: text.text('解码'), fields: _decoderFields(text)),
      if (_audioFields(text).isNotEmpty)
        (title: text.text('音频'), fields: _audioFields(text)),
      if (_networkFields(text).isNotEmpty)
        (title: text.text('网络'), fields: _networkFields(text)),
    ];
    if (asPanel) {
      return _PlayerOverlayPanel(
        title: text.text('OSD 信息'),
        children: [
          for (final section in sections)
            Container(
              margin: const EdgeInsets.fromLTRB(8, 12, 8, 0),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white24),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final field in section.fields)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 112,
                            child: Text(
                              field.key,
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              field.value,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      );
    }
    final spans = <InlineSpan>[];
    for (final section in sections) {
      spans.add(
        TextSpan(
          text: '${section.title}\n',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      );
      for (final field in section.fields) {
        spans.add(
          TextSpan(
            text: '${field.key}  ',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
        spans.add(TextSpan(text: '${field.value}\n'));
      }
    }
    final maximumWidth = MediaQuery.sizeOf(context).width * .78;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maximumWidth.clamp(0, 620)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Text.rich(
          TextSpan(children: spans),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 11,
            height: 1.3,
            fontWeight: FontWeight.w500,
            fontFeatures: [FontFeature.tabularFigures()],
            shadows: [
              Shadow(
                color: Color(0xE6000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<MapEntry<String, String>> _videoFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('视频编码'), _technical(snapshot.videoCodec)),
        MapEntry(text.text('分辨率'), _technical(snapshot.videoResolution)),
        MapEntry(text.text('帧率'), _frameRate(snapshot.videoFrameRate)),
        MapEntry(text.text('码率'), _bitrate(snapshot.videoBitrate)),
        MapEntry(text.text('片源动态范围'), _technical(snapshot.videoHdrFormat)),
        MapEntry(text.text('显示端 HDR 输出'), text.text('未知')),
        MapEntry(text.text('色彩空间'), _colorInfo),
      ]);

  List<MapEntry<String, String>> _decoderFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('解码请求'), _decoderPreference(text, snapshot.decoderRequest)),
        MapEntry(text.text('视频解码器'), _technical(snapshot.videoDecoder)),
        if (snapshot.droppedFrames != null)
          MapEntry(text.text('掉帧'), '${snapshot.droppedFrames}'),
        MapEntry(text.text('音频解码器'), _technical(snapshot.audioDecoder)),
      ]);

  List<MapEntry<String, String>> _audioFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('音频编码'), _technical(snapshot.audioCodec)),
        MapEntry(text.text('音频输出'), _technical(snapshot.audioOutput)),
        MapEntry(text.text('码率'), _bitrate(snapshot.audioBitrate)),
      ]);

  List<MapEntry<String, String>> _networkFields(CoveLocalizations text) =>
      _fields([
        MapEntry(text.text('网络路由'), _technical(snapshot.networkRoute)),
        if (snapshot.preloadStatus != null)
          MapEntry(text.text('下一集预读'), _preloadStatus(text, snapshot.preloadStatus)),
        if (snapshot.preloadReason != null)
          MapEntry(text.text('预读原因'), _technical(snapshot.preloadReason)),
        if (snapshot.preloadBytes != null)
          MapEntry(text.text('已缓存字节'), '${snapshot.preloadBytes} B'),
        if (snapshot.preloadRangeReused)
          MapEntry(text.text('当前播放读取预读范围缓存'), text.text('已观察到缓存读取'))
        else if (snapshot.preloadStatus == 'completed')
          MapEntry(text.text('切集缓存命中'), text.text('未确认')),
        MapEntry(text.text('网络'), _networkTypeLabel(deviceStatus.networkType)),
        if (deviceStatus.receiveBytesPerSecond != null)
          MapEntry(
            text.text('码率'),
            _networkSpeedLabel(deviceStatus.receiveBytesPerSecond!),
          ),
      ]);

  List<MapEntry<String, String>> _fields(
    List<MapEntry<String, String>> fields,
  ) => asPanel
      ? fields
            .map(
              (field) => MapEntry(
                field.key,
                field.value.isEmpty ? '不可用' : field.value,
              ),
            )
            .toList(growable: false)
      : fields.where((field) => field.value.isNotEmpty).toList(growable: false);

  String _technical(String? value) =>
      sanitizePlaybackTechnicalValue(value) ?? '';

  String _enginePreference(CoveLocalizations text, String? value) =>
      value == 'automatic' ? text.text('自动') : _technical(value);

  String _engineStage(CoveLocalizations text, String? value) => switch (value) {
    'preparing' => text.text('准备中'),
    'first_frame' => text.text('已收到首帧'),
    'video_size_available' => text.text('视频尺寸已就绪'),
    'failed' => text.text('失败'),
    _ => text.text('未知'),
  };

  String _engineReason(CoveLocalizations text, String? value) => switch (value) {
    'offline_playback' => text.text('离线播放'),
    'negotiation_fallback' => text.text('播放协商回退'),
    'platform_fallback' => text.text('平台不支持所选内核'),
    'manual' => text.text('手动切换'),
    'decoder' || 'decoder_error' => text.text('解码失败'),
    'first_frame_timeout' => text.text('首帧超时'),
    _ => text.text('未知'),
  };

  String _decoderPreference(CoveLocalizations text, String? value) => switch (value) {
    'automatic' => text.text('自动'),
    'preferHardware' => text.text('优先硬解'),
    'hardwareCopy' => text.text('硬解拷回'),
    'preferSoftware' || 'software (DV)' => text.text('优先软解'),
    _ => text.text('未知'),
  };

  String _preloadStatus(CoveLocalizations text, String? value) => switch (value) {
    'resolving' => text.text('正在解析'),
    'started' => text.text('已提交预读'),
    'in_progress' => text.text('正在预读'),
    'cancel_requested' => text.text('已请求取消预读'),
    'completed' => text.text('已预读，切集命中未确认'),
    'skipped' => text.text('已跳过'),
    'failed' => text.text('失败'),
    'canceled' => text.text('已取消'),
    _ => text.text('未知'),
  };

  String _frameRate(double? value) {
    if (value == null || value <= 0) return '';
    final rounded = value.roundToDouble();
    return '${value == rounded ? value.toStringAsFixed(0) : value.toStringAsFixed(2)} fps';
  }

  String _bitrate(int? value) {
    if (value == null || value <= 0) return '';
    if (value >= 1000000) {
      final megabits = value / 1000000;
      return '${megabits.toStringAsFixed(megabits == megabits.roundToDouble() ? 0 : 1)} Mbps';
    }
    return '${(value / 1000).round()} kbps';
  }

  String get _colorInfo => [
    _technical(snapshot.videoColorSpace),
    _technical(snapshot.videoColorRange),
    _technical(snapshot.videoColorTransfer),
  ].where((value) => value.isNotEmpty).join(' · ');

  String _speed(double value) {
    final rounded = value.roundToDouble();
    return '${value == rounded ? value.toStringAsFixed(0) : value.toStringAsFixed(2)}x';
  }

  String _networkTypeLabel(PlayerNetworkType value) => switch (value) {
    PlayerNetworkType.wifi => 'Wi-Fi',
    PlayerNetworkType.cellular => 'Cellular',
    PlayerNetworkType.other => 'Other',
  };

  String _networkSpeedLabel(int value) {
    if (value >= 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (value >= 1024) return '${(value / 1024).toStringAsFixed(0)} KB/s';
    return '$value B/s';
  }

  String _transcodingReasonDescription(CoveLocalizations text, String reason) {
    final normalized = reason
        .toLowerCase()
        .replaceAll('_', '')
        .replaceAll('-', '')
        .replaceAll(' ', '');
    return switch (normalized) {
      'containernotsupported' => text.text('容器格式无法直接播放。建议切换播放器内核，或允许服务器仅转换封装。'),
      'videocodecnotsupported' ||
      'videocodecprofileunsupported' ||
      'videoprofilenotsupported' => text.text(
        '视频编码或配置不受当前设备支持。建议切换内核或使用服务器转码。',
      ),
      'videolevelnotsupported' ||
      'videobitdepthnotsupported' ||
      'videoframeratenotsupported' ||
      'videorangenotsupported' ||
      'resolutionnotsupported' => text.text('视频规格超过当前设备解码能力。建议降低画质上限或切换播放器内核。'),
      'audiocodecnotsupported' || 'audioprofilenotsupported' => text.text(
        '音频编码无法直接播放。建议调整音频输出模式或由服务器转换音频。',
      ),
      'audiochannelsnotsupported' => text.text('音频声道数不受支持。建议关闭直通或由服务器转换为兼容声道。'),
      'subtitlecodecnotsupported' => text.text('字幕格式需要烧录到画面。切换到文本字幕可避免视频转码。'),
      'videobitratenotsupported' ||
      'containerbitrateexceedslimit' ||
      'videobitrateexceedslimit' ||
      'bitratelimitexceeded' ||
      'containerbitratenotsupported' ||
      'audiobitratenotsupported' => text.text(
        '媒体码率超过当前播放上限。可在播放设置中提高码率，或继续使用服务器转码。',
      ),
      _ => text.text('服务器报告其他转码原因'),
    };
  }
}

class _PlayerShortcutsSheet extends StatelessWidget {
  const _PlayerShortcutsSheet({required this.supportsFrameStep});

  final bool supportsFrameStep;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final style = CoveDesignSystemScope.of(context);
    final shortcuts = playerShortcuts
        .where(
          (shortcut) =>
              supportsFrameStep ||
              (shortcut.command != PlayerShortcutCommand.frameBackward &&
                  shortcut.command != PlayerShortcutCommand.frameForward),
        )
        .toList(growable: false);
    if (style == CoveInterfaceStyle.fluent ||
        style == CoveInterfaceStyle.cupertino) {
      return CoveModalSheetContent(
        title: text.text('快捷键'),
        content: Column(
          children: [
            for (final shortcut in shortcuts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(child: Text(text.text(shortcut.label))),
                    Text(
                      shortcut.keysLabel,
                      style: const TextStyle(
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .72,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text.text('快捷键'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: text.text('关闭'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                itemCount: shortcuts.length,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, color: Color(0x3DFFFFFF)),
                itemBuilder: (context, index) {
                  final shortcut = shortcuts[index];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      text.text(shortcut.label),
                      style: const TextStyle(color: Colors.white),
                    ),
                    trailing: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xFF34363C),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          shortcut.keysLabel,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SystemLevelIndicator extends StatelessWidget {
  const _SystemLevelIndicator({required this.gesture, required this.level});

  final _VerticalGesture gesture;
  final double level;

  @override
  Widget build(BuildContext context) {
    final isBrightness = gesture == _VerticalGesture.brightness;
    final percent = (level * 100).round();
    return Center(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xCC000000),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isBrightness
                    ? (percent < 34
                          ? Icons.brightness_low_rounded
                          : percent < 67
                          ? Icons.brightness_medium_rounded
                          : Icons.brightness_high_rounded)
                    : (percent == 0
                          ? Icons.volume_off_rounded
                          : percent < 50
                          ? Icons.volume_down_rounded
                          : Icons.volume_up_rounded),
                color: Colors.white,
              ),
              const SizedBox(width: 10),
              Text(
                '${context.l10n.text(isBrightness ? '亮度' : '音量')} $percent%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _subtitleColorLabel(int value) => switch (value) {
  0xFFFFFFFF => '白色',
  0xFFFFFF00 => '黄色',
  0xFF00FFFF => '青色',
  0xFF00FF00 => '绿色',
  0xFFFF80AB => '粉色',
  _ => '#${(value & 0x00FFFFFF).toRadixString(16).padLeft(6, '0')}',
};

class _Track {
  const _Track({
    this.groupIndex,
    this.trackIndex,
    this.id,
    this.streamIndex,
    required this.label,
    this.language,
    required this.selected,
    this.secondarySelected = false,
    this.secondaryOnly = false,
    this.selectable = true,
    this.failureMessage,
  });

  final int? groupIndex;
  final int? trackIndex;
  final String? id;
  final int? streamIndex;
  final String label;
  final String? language;
  final bool selected;
  final bool secondarySelected;
  final bool secondaryOnly;
  final bool selectable;
  final String? failureMessage;

  bool hasSameIdentity(_Track other) {
    if (streamIndex != null && other.streamIndex != null) {
      return streamIndex == other.streamIndex;
    }
    if (groupIndex != null &&
        trackIndex != null &&
        other.groupIndex != null &&
        other.trackIndex != null) {
      return groupIndex == other.groupIndex && trackIndex == other.trackIndex;
    }
    return id != null && other.id != null && id == other.id;
  }
}

enum _SubtitlePickerAction { importLocal, searchOnline }

class _TrackPickerChoice {
  const _TrackPickerChoice.track(this.track) : action = null;

  const _TrackPickerChoice.none() : track = null, action = null;

  const _TrackPickerChoice.action(this.action) : track = null;

  final _Track? track;
  final _SubtitlePickerAction? action;
}

enum _DanmakuLoadState { idle, loading, loaded, empty, failed }

class _DanmakuSelectionCanceled extends DanmuApiException {
  const _DanmakuSelectionCanceled() : super('已取消选择弹幕匹配结果');
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
