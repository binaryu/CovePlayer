part of 'home_page.dart';

extension _SettingsTabChoices on _SettingsTabState {
  List<CoveSettingsChoice<SegmentSkipPolicy>> _segmentSkipPolicyChoices(
    BuildContext context,
  ) => [
    CoveSettingsChoice(
      value: SegmentSkipPolicy.off,
      label: context.l10n.text('关闭'),
    ),
    CoveSettingsChoice(
      value: SegmentSkipPolicy.showButton,
      label: context.l10n.text('显示跳过按钮'),
    ),
    CoveSettingsChoice(
      value: SegmentSkipPolicy.automatic,
      label: context.l10n.text('自动跳过'),
    ),
  ];

  List<CoveSettingsChoice<double>> _speedChoices() => const [
    CoveSettingsChoice(value: .5, label: '0.5x'),
    CoveSettingsChoice(value: .75, label: '0.75x'),
    CoveSettingsChoice(value: 1, label: '1x'),
    CoveSettingsChoice(value: 1.25, label: '1.25x'),
    CoveSettingsChoice(value: 1.5, label: '1.5x'),
    CoveSettingsChoice(value: 2, label: '2x'),
  ];

  List<CoveSettingsChoice<double>> _longPressSpeedChoices() => const [
    CoveSettingsChoice(value: 1.5, label: '1.5x'),
    CoveSettingsChoice(value: 2, label: '2x'),
    CoveSettingsChoice(value: 3, label: '3x'),
    CoveSettingsChoice(value: 4, label: '4x'),
    CoveSettingsChoice(value: 6, label: '6x'),
    CoveSettingsChoice(value: 8, label: '8x'),
  ];

  List<CoveSettingsChoice<int>> _controlOverlayDurationChoices(
    BuildContext context,
  ) => [
    CoveSettingsChoice(value: 3, label: context.l10n.text('3 秒')),
    CoveSettingsChoice(value: 4, label: context.l10n.text('4 秒（默认）')),
    CoveSettingsChoice(value: 5, label: context.l10n.text('5 秒')),
    CoveSettingsChoice(value: 8, label: context.l10n.text('8 秒')),
  ];

  List<CoveSettingsChoice<String>> _resizeModeChoices(BuildContext context) => [
    CoveSettingsChoice(value: 'fit', label: context.l10n.text('适应屏幕')),
    CoveSettingsChoice(value: 'fill', label: context.l10n.text('填充屏幕')),
    CoveSettingsChoice(value: 'zoom', label: context.l10n.text('放大裁切')),
  ];

  List<CoveSettingsChoice<SeekMode>> _seekModeChoices(BuildContext context) => [
    CoveSettingsChoice(
      value: SeekMode.precise,
      label: context.l10n.text('精确（默认）'),
    ),
    CoveSettingsChoice(
      value: SeekMode.fast,
      label: context.l10n.text('快速（关键帧）'),
    ),
  ];

  List<CoveSettingsChoice<BufferPreset>> _bufferPresetChoices(
    BuildContext context,
  ) => [
    CoveSettingsChoice(
      value: BufferPreset.dataSaver,
      label: context.l10n.text('节省流量'),
    ),
    CoveSettingsChoice(
      value: BufferPreset.balanced,
      label: context.l10n.text('平衡（默认）'),
    ),
    CoveSettingsChoice(
      value: BufferPreset.lessStalls,
      label: context.l10n.text('更少卡顿'),
    ),
  ];

  List<CoveSettingsChoice<Anime4kMode>> _anime4kChoices(BuildContext context) =>
      [
        CoveSettingsChoice(
          value: Anime4kMode.off,
          label: context.l10n.text('关闭（推荐）'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.adaptiveSharpen,
          label: context.l10n.text('自适应锐化'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.fast,
          label: context.l10n.text('快速（高光钳制）'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.balanced,
          label: context.l10n.text('平衡'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.highQuality,
          label: context.l10n.text('高质量'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.modeA,
          label: context.l10n.text('Anime4K 模式 A（标准）'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.modeAHq,
          label: context.l10n.text('Anime4K 模式 A+A（高画质）'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.modeB,
          label: context.l10n.text('Anime4K 模式 B（柔化）'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.modeBHq,
          label: context.l10n.text('Anime4K 模式 B+B（高画质柔化）'),
        ),
        CoveSettingsChoice(
          value: Anime4kMode.modeCHq,
          label: context.l10n.text('Anime4K 模式 C+A（原盘超分）'),
        ),
      ];

  Future<void> _showMaxBitratePicker(
    BuildContext context,
    AppPreferences preferences, {
    required bool wifi,
  }) async {
    final l10n = context.l10n;
    final value = await showCoveChoiceSheet<int>(
      context,
      title: l10n.text(wifi ? 'Wi-Fi 最大码率' : '移动网络最大码率'),
      value: wifi
          ? preferences.wifiMaxBitrateMbps
          : preferences.mobileMaxBitrateMbps,
      choices: {
        2: '2 Mbps',
        5: '5 Mbps',
        8: '8 Mbps',
        12: '12 Mbps',
        20: '20 Mbps',
        40: '40 Mbps',
        80: '80 Mbps',
        120: '120 Mbps',
      },
    );
    if (value == null) return;
    if (wifi) {
      await preferences.setWifiMaxBitrateMbps(value);
    } else {
      await preferences.setMobileMaxBitrateMbps(value);
    }
  }

  Future<void> _showDefaultOrientationPicker(
    BuildContext context,
    AppPreferences preferences,
  ) async {
    final value = await showCoveChoiceSheet<PlayerDefaultOrientation>(
      context,
      title: context.l10n.text('默认方向'),
      value: preferences.defaultOrientation,
      choices: {
        PlayerDefaultOrientation.landscape: context.l10n.text('固定横屏'),
        PlayerDefaultOrientation.sensorLandscape: context.l10n.text('传感器横屏'),
        PlayerDefaultOrientation.portrait: context.l10n.text('固定竖屏'),
        PlayerDefaultOrientation.sensorPortrait: context.l10n.text('传感器竖屏'),
        PlayerDefaultOrientation.sensor: context.l10n.text('传感器方向'),
        PlayerDefaultOrientation.video: context.l10n.text('跟随视频方向'),
      },
    );
    if (value != null) await preferences.setDefaultOrientation(value);
  }

  Future<void> _showTrackLanguagePicker(
    BuildContext context,
    AppPreferences preferences, {
    required bool audio,
  }) async {
    final l10n = context.l10n;
    final value = await showCoveChoiceDialog<TrackLanguagePreference>(
      context,
      title: l10n.text(audio ? '默认音频语言' : '默认字幕语言'),
      subtitle: l10n.text('播放时优先匹配此语言；没有匹配项时会安全回退'),
      value: audio ? preferences.audioLanguage : preferences.subtitleLanguage,
      choices: [
        CoveChoiceOption(
          value: TrackLanguagePreference.system,
          label: l10n.text('跟随媒体/系统默认'),
          description: l10n.text('不指定语言偏好'),
          icon: Icons.auto_awesome_outlined,
        ),
        CoveChoiceOption(
          value: TrackLanguagePreference.chinese,
          label: l10n.text('中文'),
          description: l10n.text('简体中文 / 繁體中文'),
        ),
        CoveChoiceOption(
          value: TrackLanguagePreference.english,
          label: 'English',
          description: l10n.text('英语'),
        ),
        CoveChoiceOption(
          value: TrackLanguagePreference.japanese,
          label: l10n.text('日本語'),
          description: l10n.text('日语'),
        ),
        CoveChoiceOption(
          value: TrackLanguagePreference.korean,
          label: l10n.text('한국어'),
          description: l10n.text('韩语'),
        ),
      ],
    );
    if (value == null) return;
    if (audio) {
      await preferences.setAudioLanguage(value);
    } else {
      await preferences.setSubtitleLanguage(value);
    }
  }

  Future<void> _showSubtitleColorPicker(
    BuildContext context,
    AppPreferences preferences,
  ) async {
    final l10n = context.l10n;
    final value = await showCoveChoiceDialog<int>(
      context,
      title: l10n.text('字幕颜色'),
      subtitle: l10n.text('播放中的字幕会立即使用此颜色。'),
      value: preferences.subtitleColor,
      presentation: CoveChoicePresentation.adaptiveSheet,
      choices: [
        CoveChoiceOption(
          value: 0xFFFFFFFF,
          label: l10n.text('白色'),
          swatch: const Color(0xFFFFFFFF),
        ),
        CoveChoiceOption(
          value: 0xFFFFFF00,
          label: l10n.text('黄色'),
          swatch: const Color(0xFFFFFF00),
        ),
        CoveChoiceOption(
          value: 0xFF00FFFF,
          label: l10n.text('青色'),
          swatch: const Color(0xFF00FFFF),
        ),
        CoveChoiceOption(
          value: 0xFF00FF00,
          label: l10n.text('绿色'),
          swatch: const Color(0xFF00FF00),
        ),
        CoveChoiceOption(
          value: 0xFFFF80AB,
          label: l10n.text('粉色'),
          swatch: const Color(0xFFFF80AB),
        ),
      ],
    );
    if (value != null) await preferences.setSubtitleColor(value);
  }

  Future<void> _showSubtitleBackgroundColorPicker(
    BuildContext context,
    AppPreferences preferences,
  ) async {
    final value = await showCoveChoiceDialog<int>(
      context,
      title: context.l10n.text('字幕背景颜色'),
      value: preferences.subtitleBackgroundColor,
      presentation: CoveChoicePresentation.adaptiveSheet,
      choices: const [
        CoveChoiceOption(
          value: 0xFF000000,
          label: '黑色',
          swatch: Color(0xFF000000),
        ),
        CoveChoiceOption(
          value: 0xFF303030,
          label: '深灰',
          swatch: Color(0xFF303030),
        ),
        CoveChoiceOption(
          value: 0xFFFFFFFF,
          label: '白色',
          swatch: Color(0xFFFFFFFF),
        ),
      ],
    );
    if (value != null) await preferences.setSubtitleBackgroundColor(value);
  }
}
