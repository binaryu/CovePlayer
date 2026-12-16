part of 'home_page.dart';

extension _CupertinoSettings on _SettingsTabState {
  Widget _buildCupertinoSettings(BuildContext context) {
    Widget destination(
      String title,
      IconData icon,
      Color color,
      VoidCallback onTap, {
      String? subtitle,
      bool isDirectSelection = false,
      bool showValueOnPhone = false,
      ValueChanged<BuildContext>? onDirectSelection,
    }) => _CupertinoRootSettingsRow(
      title: context.l10n.text(title),
      value: subtitle,
      showValueOnAndroid:
          isDirectSelection ||
          (showValueOnPhone &&
              CoveCupertinoLayout.usesAndroidPhoneLayout(context)),
      icon: icon,
      iconColor: CupertinoDynamicColor.resolve(color, context),
      onTap: onTap,
      onDirectSelection: onDirectSelection,
    );

    String themeSummary() => context.l10n.text(switch (preferences.themeMode) {
      ThemeMode.system => '跟随系统',
      ThemeMode.light => '浅色',
      ThemeMode.dark => '深色',
    });

    String playerEngineSummary() =>
        context.l10n.text(switch (preferences.playerEngine) {
          PlayerEnginePreference.automatic => '自动选择',
          PlayerEnginePreference.exoPlayer => 'ExoPlayer',
          PlayerEnginePreference.mpv => 'MPV',
          PlayerEnginePreference.mdk => 'MDK',
        });

    String displaySummary() => context.l10n.format('字体：{font} · 海报：{poster}', {
      'font': context.l10n.text(switch (preferences.fontScale) {
        AppFontScale.small => '小',
        AppFontScale.standard => '标准',
        AppFontScale.large => '大',
        AppFontScale.extraLarge => '特大',
      }),
      'poster': context.l10n.text(switch (preferences.posterSize) {
        PosterSize.small => '小',
        PosterSize.standard => '标准',
        PosterSize.large => '大',
      }),
    });

    Widget searchEntry() => CoveCupertinoGlassIconButton(
      label: context.l10n.text('搜索设置'),
      icon: CupertinoIcons.search,
      onPressed: () => _showSettingsSearch(context),
    );

    return CoveCupertinoPage(
      title: '设置',
      trailing: searchEntry(),
      children: [
        AppleSettingsSection(
          title: context.l10n.text('常规设置'),
          children: [
            destination(
              '主题',
              CupertinoIcons.paintbrush_fill,
              CupertinoColors.systemPurple,
              () => _openDestination(context, _SettingsDestination.appearance),
              subtitle: themeSummary(),
              showValueOnPhone: true,
            ),
            Builder(
              builder: (anchorContext) => destination(
                '语言',
                CupertinoIcons.globe,
                CupertinoColors.systemBlue,
                () => _selectCupertinoLanguage(context, anchorContext),
                subtitle: context.l10n.localeLabel(
                  preferences.appLocalePreference,
                ),
                isDirectSelection: true,
                onDirectSelection: (valueContext) =>
                    _selectCupertinoLanguage(context, valueContext),
              ),
            ),
            destination(
              '通用',
              CupertinoIcons.gear_solid,
              CupertinoColors.systemGrey,
              () => _openCupertinoGeneralSettings(context),
              subtitle: context.l10n.text(
                preferences.autoOpenLastLibraryOnStartup ? '启动：资源' : '启动：首页',
              ),
            ),
            destination(
              '展示',
              Icons.palette_outlined,
              CupertinoColors.systemTeal,
              () => _openCupertinoDisplaySettings(context),
              subtitle: displaySummary(),
            ),
            destination(
              forwardWidgetsAvailable ? '组件中心' : '页面管理',
              CupertinoIcons.square_grid_2x2_fill,
              CupertinoColors.systemIndigo,
              () => _openCupertinoComponents(context),
              subtitle: forwardWidgetsAvailable ? '内置组件、JS 与订阅' : '首页布局与导入',
            ),
          ],
        ),
        AppleSettingsSection(
          title: context.l10n.text('播放设置'),
          children: [
            destination(
              '字幕',
              CupertinoIcons.captions_bubble_fill,
              CupertinoColors.systemBlue,
              () => _openCupertinoSubtitleSettings(context),
              subtitle: context.l10n.format('默认语言：{language}', {
                'language': context.l10n.text(
                  _trackLanguageLabel(preferences.subtitleLanguage),
                ),
              }),
            ),
            destination(
              '音频',
              CupertinoIcons.speaker_2_fill,
              CupertinoColors.systemPink,
              () => _openCupertinoAudioSettings(context),
              subtitle: context.l10n.format('默认语言：{language}', {
                'language': context.l10n.text(
                  _trackLanguageLabel(preferences.audioLanguage),
                ),
              }),
            ),
            destination(
              '弹幕',
              CupertinoIcons.text_bubble_fill,
              CupertinoColors.systemTeal,
              () => _openDestination(context, _SettingsDestination.danmaku),
              subtitle: context.l10n.text(
                preferences.danmakuEnabled ? '已启用' : '已关闭',
              ),
            ),
            destination(
              '播放',
              CupertinoIcons.play_circle_fill,
              CupertinoColors.systemGreen,
              () => _openCupertinoPlaybackSettings(context),
              subtitle: playerEngineSummary(),
              showValueOnPhone: true,
            ),
          ],
        ),
        AppleSettingsSection(
          title: context.l10n.text('数据'),
          children: [
            destination(
              '缓存',
              CupertinoIcons.archivebox,
              CupertinoColors.systemGrey,
              () => _openCupertinoCacheSettings(context),
            ),
            destination(
              '下载',
              CupertinoIcons.arrow_down_circle,
              CupertinoColors.systemBlue,
              () => _openCupertinoDownloadSettings(context),
            ),
            destination(
              '备份与恢复',
              CupertinoIcons.cloud_upload,
              CupertinoColors.systemTeal,
              () => _openDestination(context, _SettingsDestination.backup),
            ),
          ],
        ),
        AppleSettingsSection(
          title: context.l10n.text('第三方服务'),
          children: [
            destination(
              'Trakt',
              CupertinoIcons.arrow_2_circlepath,
              CupertinoColors.systemRed,
              () => Navigator.of(context).pushNamed(AppRoutes.traktAccount),
              showValueOnPhone: true,
              subtitle: context.l10n.text(
                _traktStatus,
              ),
            ),
            destination(
              'TMDB',
              CupertinoIcons.film,
              CupertinoColors.systemBlue,
              () => _openTmdbSettings(context),
              showValueOnPhone: true,
              subtitle: context.l10n.text(
                preferences.tmdbReadAccessToken.trim().isEmpty ? '未配置' : '已配置',
              ),
            ),
            destination(
              'AI 字幕',
              CupertinoIcons.text_bubble,
              CupertinoColors.systemTeal,
              () => _openAiSubtitleSettings(context),
              subtitle: context.l10n.text(
                preferences.hasAiSubtitleApiKey ? '服务已配置' : '尚未配置',
              ),
            ),
            destination(
              'Simkl',
              CupertinoIcons.arrow_2_circlepath,
              CupertinoColors.systemBlue,
              () => Navigator.of(context).pushNamed(AppRoutes.simklAccount),
              subtitle: _simklStatus,
              showValueOnPhone: true,
            ),
            destination(
              '弹弹Play',
              CupertinoIcons.text_bubble_fill,
              CupertinoColors.systemTeal,
              () => _openDanmuServices(context),
              subtitle: _dandanStatus,
              showValueOnPhone: true,
            ),
            destination(
              '追剧日历',
              CupertinoIcons.calendar,
              CupertinoColors.systemBlue,
              () => _openCupertinoSettingsPage(
                context,
                title: '追剧日历',
                sections: (pageContext) => [
                  CoveSettingsSection(children: _calendarTiles(pageContext)),
                ],
              ),
            ),
          ],
        ),
        AppleSettingsSection(
          title: context.l10n.text('其他'),
          children: [
            destination(
              '诊断中心',
              CupertinoIcons.waveform_path_ecg,
              CupertinoColors.systemOrange,
              () => _openDestination(context, _SettingsDestination.diagnostics),
            ),
            destination(
              '关于',
              CupertinoIcons.info,
              CupertinoColors.systemGrey,
              () => _openDestination(context, _SettingsDestination.about),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _selectCupertinoLanguage(
    BuildContext context,
    BuildContext anchorContext,
  ) async {
    final selected = await showCoveCupertinoPicker<AppLocalePreference>(
      context,
      title: '语言',
      options: {
        for (final value in AppLocalePreference.values)
          value: context.l10n.localeLabel(value),
      },
      selected: preferences.appLocalePreference,
      anchorContext: anchorContext,
    );
    if (selected != null) await preferences.setAppLocalePreference(selected);
  }

  void _openCupertinoSettingsPage(
    BuildContext context, {
    required String title,
    required List<Widget> Function(BuildContext) sections,
  }) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (pageContext) => AnimatedBuilder(
          animation: preferences,
          builder: (_, _) => CoveSettingsPage(
            title: title,
            children: sections(pageContext)
                .map(cupertinoSettingsSectionDensity)
                .toList(),
          ),
        ),
      ),
    );
  }

  void _openCupertinoGeneralSettings(BuildContext context) {
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (_) => CupertinoGeneralSettingsPage(
          preferences: preferences,
          additionalSections: (pageContext) => [
            CoveSettingsSection(
              title: pageContext.l10n.text('网络与代理'),
              children: _cupertinoTrailingValues(
                pageContext,
                _networkTiles(pageContext),
                {
                  'Wi-Fi 最大码率',
                  '移动网络最大码率',
                  for (final service in CoveNetworkService.values)
                    _proxyServiceLabel(service),
                },
              ),
            ),
            CoveSettingsSection(
              title: pageContext.l10n.text('局域网'),
              children: [
                CoveSettingsTile(
                  icon: Icons.phonelink_ring_outlined,
                  title: pageContext.l10n.text('局域网遥控'),
                  onTap: () => _openDestination(
                    pageContext,
                    _SettingsDestination.lanRemote,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String? _cupertinoSettingTitle(Widget row) {
    if (row is CoveSettingsTile) return row.title;
    if (row is CoveSettingsChoiceTile) return row.title;
    if (row is CoveSettingsSwitchTile) return row.title;
    if (row is CoveSettingsSliderTile) return row.title;
    return null;
  }

  bool _cupertinoSettingIs(
    BuildContext context,
    Widget row,
    Set<String> titles,
  ) {
    final title = _cupertinoSettingTitle(row);
    return titles.any((candidate) => context.l10n.text(candidate) == title);
  }

  // Some shared rows use a subtitle for a current value. Keep their original
  // action and state while placing that value on the trailing edge on Cupertino.
  List<Widget> _cupertinoTrailingValues(
    BuildContext context,
    List<Widget> rows,
    Set<String> titles,
  ) => [
    for (final row in rows)
      if (row is CoveSettingsTile &&
          row.subtitle != null &&
          row.value == null &&
          row.trailing == null &&
          _cupertinoSettingIs(context, row, titles))
        CoveSettingsTile(
          key: row.key,
          icon: row.icon,
          title: row.title,
          description: row.description,
          value: row.subtitle,
          badge: row.badge,
          onTap: row.onTap,
          enabled: row.enabled,
          requiresRestart: row.requiresRestart,
          autofocus: row.autofocus,
        )
      else
        row,
  ];

  void _openCupertinoDisplaySettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '展示',
      sections: (pageContext) {
        final l10n = pageContext.l10n;
        return [
          CoveSettingsSection(
            title: l10n.text('显示'),
            children: [
              CoveSettingsChoiceTile<AppFontScale>(
                icon: Icons.format_size_outlined,
                title: l10n.text('字体大小'),
                value: preferences.fontScale,
                choices: [
                  for (final value in AppFontScale.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        AppFontScale.small => '小',
                        AppFontScale.standard => '标准',
                        AppFontScale.large => '大',
                        AppFontScale.extraLarge => '特大',
                      }),
                    ),
                ],
                onSelected: preferences.setFontScale,
              ),
              CoveSettingsChoiceTile<PosterSize>(
                icon: Icons.photo_size_select_large_outlined,
                title: l10n.text('海报大小'),
                value: preferences.posterSize,
                choices: [
                  for (final value in PosterSize.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        PosterSize.small => '小',
                        PosterSize.standard => '标准',
                        PosterSize.large => '大',
                      }),
                    ),
                ],
                onSelected: preferences.setPosterSize,
              ),
              CoveSettingsChoiceTile<ListDensity>(
                icon: Icons.density_medium_outlined,
                title: l10n.text('列表密度'),
                value: preferences.listDensity,
                choices: [
                  for (final value in ListDensity.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        ListDensity.compact => '紧凑',
                        ListDensity.standard => '标准',
                        ListDensity.comfortable => '宽松',
                      }),
                    ),
                ],
                onSelected: preferences.setListDensity,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('封面显示'),
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.star_outline_rounded,
                title: l10n.text('显示评分角标'),
                value: preferences.showPosterRatings,
                onChanged: preferences.setShowPosterRatings,
              ),
              CoveSettingsSwitchTile(
                icon: Icons.live_tv_outlined,
                title: l10n.text('显示未观看集数角标'),
                value: preferences.showSeriesEpisodeCounts,
                onChanged: preferences.setShowSeriesEpisodeCounts,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('首页'),
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.view_carousel_outlined,
                title: l10n.text('首页轮播图'),
                value: preferences.showFeaturedCarousel,
                onChanged: preferences.setShowFeaturedCarousel,
              ),
              for (final row in _libraryDisplayTiles(pageContext))
                if (_cupertinoSettingIs(pageContext, row, {
                  '轮播排除类型与分级',
                  '聚合页最大行数',
                }))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('搜索'),
            children: [
              for (final row in _libraryDisplayTiles(pageContext))
                if (_cupertinoSettingIs(pageContext, row, {
                  '保存搜索历史',
                  '搜索结果显示媒体技术标签',
                })) row,
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('详情页'),
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.photo_library_outlined,
                title: l10n.text('在服务器详情页显示艺术图'),
                value: preferences.showDetailArtwork,
                onChanged: preferences.setShowDetailArtwork,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('图片显示'),
            children: [
              ..._imageDisplayTiles(pageContext),
              CoveSettingsChoiceTile<CupertinoBackgroundStyle>(
                icon: Icons.wallpaper_outlined,
                title: l10n.text('页面背景'),
                description: l10n.text('控制页面背景，不改变详情页主图来源'),
                value: preferences.cupertinoBackgroundStyle,
                choices: [
                  CoveSettingsChoice(
                    value: CupertinoBackgroundStyle.defaultColor,
                    label: l10n.text('默认颜色'),
                  ),
                  CoveSettingsChoice(
                    value: CupertinoBackgroundStyle.artwork,
                    label: l10n.text('背景图'),
                  ),
                  CoveSettingsChoice(
                    value: CupertinoBackgroundStyle.dynamicColor,
                    label: l10n.text('动态颜色'),
                  ),
                ],
                onSelected: preferences.setCupertinoBackgroundStyle,
              ),
            ],
          ),
          CoveSettingsSection(
            title: l10n.text('动效'),
            children: [
              CoveSettingsTile(
                icon: Icons.auto_awesome_motion_outlined,
                title: l10n.text('页面切换'),
                value: pageTransitionLabel(l10n, preferences.pageTransition),
                onTap: () => showPageTransitionPicker(pageContext, preferences),
              ),
              CoveSettingsChoiceTile<AppMotionPreference>(
                icon: Icons.animation_outlined,
                title: l10n.text('动效强度'),
                value: preferences.motionPreference,
                choices: [
                  for (final value in AppMotionPreference.values)
                    CoveSettingsChoice(
                      value: value,
                      label: l10n.text(switch (value) {
                        AppMotionPreference.system => '跟随系统',
                        AppMotionPreference.standard => '标准',
                        AppMotionPreference.reduced => '减弱',
                      }),
                    ),
                ],
                onSelected: preferences.setMotionPreference,
              ),
            ],
          ),
        ];
      },
    );
  }

  void _openCupertinoComponents(BuildContext context) {
    if (!forwardWidgetsAvailable) {
      _manageCupertinoPages(context);
      return;
    }
    Navigator.of(context).push(CupertinoPageRoute<void>(
      builder: (_) => ForwardWidgetCenter(preferences: preferences),
    ));
  }

  Future<void> _manageCupertinoPages(BuildContext context) async {
    final data = CupertinoLibraryController(sessionController);
    try {
      await coordinateCupertinoHomePages(
        context,
        preferences: preferences,
        session: sessionController,
        data: data,
      );
    } finally {
      data.dispose();
    }
  }

  void _openCupertinoSubtitleSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '字幕',
      sections: (pageContext) {
        const selectionTitles = {
          '记住字幕', '默认字幕语言', '默认次字幕语言', '自动字幕简繁转换',
        };
        final rows = _cupertinoTrailingValues(
          pageContext,
          _subtitleTiles(pageContext),
          {'默认字幕语言'},
        );
        return [
          CoveSettingsSection(
            title: pageContext.l10n.text('字幕选择'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, selectionTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('字幕样式'),
            children: [
              for (final row in rows)
                if (!_cupertinoSettingIs(pageContext, row, selectionTitles))
                  row,
            ],
          ),
        ];
      },
    );
  }

  void _openCupertinoAudioSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '音频',
      sections: (pageContext) {
        const trackTitles = {'记住音轨', '默认音频语言', '音频输出'};
        const musicTitles = {'边听边存', '音乐音效', '音乐 ReplayGain'};
        final rows = _cupertinoTrailingValues(
          pageContext,
          _audioTiles(pageContext),
          {'默认音频语言'},
        );
        return [
          CoveSettingsSection(
            title: pageContext.l10n.text('音轨'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, trackTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('视频音效'),
            children: [
              for (final row in rows)
                if (!_cupertinoSettingIs(pageContext, row, trackTitles) &&
                    !_cupertinoSettingIs(pageContext, row, musicTitles))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('音乐'),
            children: [
              for (final row in rows)
                if (_cupertinoSettingIs(pageContext, row, musicTitles)) row,
            ],
          ),
        ];
      },
    );
  }

  void _openMpvPicture(BuildContext context) {
    final original = preferences.mpvCustomConfiguration;
    const controls = MpvCustomConfiguration.pictureControls;
    final values = {for (final name in controls.keys) name: 0};
    for (final option in MpvCustomConfiguration.parse(original).options) {
      if (controls.containsKey(option.name)) values[option.name] = int.parse(option.value);
    }
    _openCupertinoSettingsPage(context, title: 'MPV 画面调整', sections: (page) => [
      StatefulBuilder(builder: (context, update) => CoveSettingsSection(
        description: '保存到 mpv.conf，下次使用 MPV 播放时生效。',
        children: [
          for (final entry in controls.entries)
            CoveSettingsSliderTile(
              icon: CupertinoIcons.slider_horizontal_3,
              title: entry.value, min: -100, max: 100, divisions: 200,
              value: values[entry.key]!.toDouble(), valueLabel: '${values[entry.key]}',
              onChanged: (value) => update(() => values[entry.key] = value.round()),
            ),
          CoveSettingsTile(icon: CupertinoIcons.arrow_counterclockwise, title: '全部归零',
            onTap: () => update(() => values.updateAll((_, _) => 0))),
          CoveSettingsTile(icon: CupertinoIcons.check_mark, title: '保存画面参数', onTap: () async {
            final lines = preferences.mpvCustomConfiguration.split('\n').where((line) {
              final key = line.split('=').first.trim().replaceFirst(RegExp(r'^--'), '');
              return !controls.containsKey(key);
            }).toList();
            for (final entry in values.entries) {
              if (entry.value != 0) lines.add('${entry.key}=${entry.value}');
            }
            try {
              await preferences.setMpvCustomConfiguration(lines.join('\n'));
              if (page.mounted) Navigator.pop(page);
            } on Object {
              if (page.mounted) showCoveFeedback(page, '保存失败，请检查 mpv.conf', severity: CoveFeedbackSeverity.error);
            }
          }),
        ],
      )),
    ]);
  }

  void _openConnectionDiagnostics(BuildContext context) {
    final results = <String, String>{};
    final running = <String>{};
    _openCupertinoSettingsPage(context, title: '连接诊断', sections: (_) => [
      StatefulBuilder(builder: (page, update) => CoveSettingsSection(
        title: '媒体库访问', description: sessionController.servers.isEmpty ? '请先添加服务器' : '点按服务器，用当前账号读取媒体库列表。耗时包含线路重试，不代表播放速度。',
        children: [
          for (final server in sessionController.servers) CoveSettingsTile(
            icon: CupertinoIcons.antenna_radiowaves_left_right, title: server.displayName,
            subtitle: running.contains(server.id) ? '正在读取…' : results[server.id] ?? '点按检测',
            enabled: !running.contains(server.id),
            onTap: () async {
              if (!running.add(server.id)) return;
              update(() {});
              final repository = MediaServerRepository();
              final watch = Stopwatch()..start();
              try {
                final items = await repository.libraries(server);
                results[server.id] = '${items.length} 个媒体库 · ${watch.elapsedMilliseconds} ms';
              } on MediaServerException catch (error) {
                final code = error.statusCode;
                final hint = switch (code) {
                  401 => '请重新登录', 403 => '请检查访问权限',
                  404 || 405 => '请检查服务器地址及代理路径',
                  429 => '请求过于频繁，请稍后再试',
                  522 || 524 => '上游连接超时', 525 || 526 => '上游证书异常',
                  int status when status >= 500 => '服务器或网关异常', _ => '请检查网络、证书和线路',
                };
                results[server.id] = '${code == null ? '连接失败' : 'HTTP $code'} · $hint';
              } on Object {
                results[server.id] = '媒体库读取失败，请查看诊断日志';
              } finally {
                repository.dispose();
                running.remove(server.id);
                if (page.mounted) update(() {});
              }
            },
          ),
        ],
      )),
    ]);
  }

  void _openCupertinoPlaybackSettings(BuildContext context, [String? group]) {
    _openCupertinoSettingsPage(
      context,
      title: group ?? '播放',
      sections: (pageContext) {
        final engineTiles = switch (preferences.playerEngine) {
          PlayerEnginePreference.automatic =>
            !kIsWeb && defaultTargetPlatform == TargetPlatform.android
                ? _exoPlayerTiles(pageContext)
                : const <Widget>[],
          PlayerEnginePreference.mpv => _mpvTiles(pageContext),
          PlayerEnginePreference.mdk => const <Widget>[],
          PlayerEnginePreference.exoPlayer => _exoPlayerTiles(pageContext),
        };
        const backgroundTitles = {'离开应用时自动进入画中画', '返回桌面时'};
        const gestureTitles = {
          '中心双击播放/暂停',
          '两侧双击定位',
          '横向进度手势',
          '亮度手势',
          '音量手势',
          '双击快进/快退',
          '拖动定位',
          '长按临时倍速',
          '长按倍速',
          '左侧长按慢放',
          '左侧长按倍率',
          '长按滑动调整倍速',
        };
        final interactionRows = _interactionTiles(pageContext);
        final segmentedEngine = CoveCupertinoLayout.usesAndroidStyle(pageContext) &&
            MediaQuery.sizeOf(pageContext).width >= 360 &&
            MediaQuery.textScalerOf(pageContext).scale(15) <= 17;
        final ui = preferences.playerUiPreferences;
        Widget toggle(String label, bool value, PlayerUiPreferences Function(bool) change) =>
            CoveSettingsSwitchTile(icon: CupertinoIcons.slider_horizontal_3, title: label, value: value,
              onChanged: (enabled) => preferences.setPlayerUiPreferences(change(enabled)));
        void open(Widget child) => Navigator.of(pageContext).push(CoveRoute<void>(
          preference: preferences.motionPreference, pageTransition: preferences.pageTransition,
          builder: (_) => child,
        ));
        final sections = <CoveSettingsSection>[
          CoveSettingsSection(
            title: pageContext.l10n.text('播放引擎'),
            description: segmentedEngine && preferences.playerEngine == PlayerEnginePreference.automatic
                ? pageContext.l10n.text('Android 默认使用 ExoPlayer；遇到解码错误时可改用 MPV 重试')
                : null,
            children: [
              if (segmentedEngine)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: CoveSegmentedControl<PlayerEnginePreference>(
                    expanded: true,
                    value: preferences.playerEngine,
                    items: [
                      CoveSegmentedItem(value: PlayerEnginePreference.automatic, label: pageContext.l10n.text('自动')),
                      const CoveSegmentedItem(value: PlayerEnginePreference.mpv, label: 'MPV'),
                      const CoveSegmentedItem(value: PlayerEnginePreference.exoPlayer, label: 'ExoPlayer'),
                      const CoveSegmentedItem(value: PlayerEnginePreference.mdk, label: 'MDK'),
                    ],
                    onChanged: preferences.setPlayerEngine,
                  ),
                )
              else CoveSettingsChoiceTile<PlayerEnginePreference>(
                icon: Icons.play_circle_outline,
                title: pageContext.l10n.text('播放引擎'),
                description:
                    preferences.playerEngine == PlayerEnginePreference.automatic
                    ? pageContext.l10n.text(
                        'Android 默认使用 ExoPlayer；遇到解码错误时可改用 MPV 重试',
                      )
                    : null,
                value: preferences.playerEngine,
                choices: [
                  CoveSettingsChoice(
                    value: PlayerEnginePreference.automatic,
                    label: pageContext.l10n.text('自动选择'),
                  ),
                  const CoveSettingsChoice(
                    value: PlayerEnginePreference.mpv,
                    label: 'MPV',
                  ),
                  if (!isWindowsDesktop)
                    const CoveSettingsChoice(
                      value: PlayerEnginePreference.exoPlayer,
                      label: 'ExoPlayer',
                    ),
                  if (!kIsWeb)
                    const CoveSettingsChoice(
                      value: PlayerEnginePreference.mdk,
                      label: 'MDK',
                    ),
                ],
                onSelected: preferences.setPlayerEngine,
              ),
              if (!segmentedEngine) ...engineTiles,
            ],
          ),
          if (segmentedEngine && engineTiles.isNotEmpty)
            CoveSettingsSection(title: '内核参数', children: engineTiles),
          CoveSettingsSection(title: '自动恢复', description: '仅在启动失败时尝试备用线路或其他版本，手动选定的版本保持锁定。', children: [
            toggle('ExoPlayer 失败时切换 MPV', ui.autoEngine, (value) => ui.copyWith(autoEngine: value)),
            toggle('尝试备用线路', ui.autoRoute, (value) => ui.copyWith(autoRoute: value)),
            toggle('尝试其他媒体版本', ui.autoVersion, (value) => ui.copyWith(autoVersion: value)),
          ]),
          CoveSettingsSection(
            title: pageContext.l10n.text('播放行为'),
            children: [
              toggle('预取下一集章节与预览信息', ui.prefetchEpisode, (value) => ui.copyWith(prefetchEpisode: value)),
              ..._playbackBehaviorTiles(pageContext),
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('画面与方向'),
            children: _cupertinoTrailingValues(
              pageContext,
              _pictureTiles(pageContext),
              {'默认方向'},
            ),
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('后台播放'),
            children: [
              for (final row in interactionRows)
                if (_cupertinoSettingIs(pageContext, row, backgroundTitles))
                  row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('手势与长按'),
            children: [
              toggle('屏幕中间上下滑动换集', ui.swipeEpisodes, (value) => ui.copyWith(swipeEpisodes: value)),
              for (final row in interactionRows)
                if (_cupertinoSettingIs(pageContext, row, gestureTitles)) row,
            ],
          ),
          CoveSettingsSection(
            title: pageContext.l10n.text('控制栏'),
            children: [
              toggle('播放技术摘要', ui.playerBadges, (value) => ui.copyWith(playerBadges: value)),
              toggle('资源规格徽章', ui.resourceBadges, (value) => ui.copyWith(resourceBadges: value)),
              for (final row in interactionRows)
                if (!_cupertinoSettingIs(pageContext, row, backgroundTitles) &&
                    !_cupertinoSettingIs(pageContext, row, gestureTitles))
                  row,
            ],
          ),
        ];
        if (group != null) return sections.where((section) => section.title == group).toList();
        return [
          sections.first,
          CoveSettingsSection(title: '播放与交互', children: [
            if (defaultTargetPlatform == TargetPlatform.android)
              CoveSettingsTile(icon: CupertinoIcons.rectangle_grid_1x2, title: '横屏播放器布局',
                onTap: () => open(PlayerToolbarEditor(preferences: preferences))),
            for (final section in sections.skip(1))
              CoveSettingsTile(icon: CupertinoIcons.slider_horizontal_3, title: section.title!,
                onTap: () => _openCupertinoPlaybackSettings(pageContext, section.title)),
            if (!kIsWeb) CoveSettingsTile(icon: CupertinoIcons.sun_max, title: 'MPV 画面调整',
              onTap: () => _openMpvPicture(pageContext)),
          ]),
          CoveSettingsSection(title: '诊断', children: [
            CoveSettingsTile(icon: CupertinoIcons.wifi, title: '连接诊断', onTap: () => _openConnectionDiagnostics(pageContext)),
            CoveSettingsTile(icon: CupertinoIcons.doc_text, title: '运行日志', onTap: () => open(const RuntimeDiagnosticsPage())),
          ]),
        ];
      },
    );
  }

  void _openCupertinoCacheSettings(BuildContext context) {
    var cacheRevision = 0;
    Navigator.of(context).push(
      CoveRoute<void>(
        preference: preferences.motionPreference,
        pageTransition: preferences.pageTransition,
        builder: (pageContext) => StatefulBuilder(
          builder: (pageContext, setCacheState) => AnimatedBuilder(
            animation: preferences,
            builder: (_, _) => CoveSettingsPage(
              title: '缓存',
              children: [
                CoveSettingsSection(
                  key: ValueKey('image-cache-$cacheRevision'),
                  title: pageContext.l10n.text('图片缓存'),
                  children: _imageCacheTiles(pageContext),
                ),
                CoveSettingsSection(
                  key: ValueKey('data-cache-$cacheRevision'),
                  title: pageContext.l10n.text('媒体数据缓存'),
                  children: _mediaDataCacheTiles(pageContext),
                ),
                _CupertinoCacheSummarySection(
                  key: ValueKey('summary-cache-$cacheRevision'),
                  onCleared: () => setCacheState(() => cacheRevision++),
                ),
              ].map(cupertinoSettingsSectionDensity).toList(),
            ),
          ),
        ),
      ),
    );
  }

  void _openCupertinoDownloadSettings(BuildContext context) {
    _openCupertinoSettingsPage(
      context,
      title: '下载',
      sections: (pageContext) => [
        CoveSettingsSection(children: _dataTiles(pageContext)),
      ],
    );
  }
}

/// Keeps overview rows compact without discarding their full status or semantics.
class _CupertinoRootSettingsRow extends StatelessWidget {
  const _CupertinoRootSettingsRow({
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.onTap,
    this.value,
    this.showValueOnAndroid = false,
    this.onDirectSelection,
  });

  final String title;
  final IconData icon;
  final Color iconColor;
  final VoidCallback onTap;
  final String? value;
  final bool showValueOnAndroid;
  final ValueChanged<BuildContext>? onDirectSelection;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final useAndroidStyle = CoveCupertinoLayout.usesAndroidStyle(context);
    final detail = value?.trim();
    final hasDetail = detail != null && detail.isNotEmpty;
    final showDetail = hasDetail && (!useAndroidStyle || showValueOnAndroid);
    BuildContext? valueAnchor;
    void activate() {
      final anchor = valueAnchor;
      final select = onDirectSelection;
      if (useAndroidStyle && select != null && anchor != null) {
        select(anchor);
      } else {
        onTap();
      }
    }
    final titleStyle = useAndroidStyle
        ? CoveCupertinoTypography.settingsTitle(context)
        : Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontSize: 15,
            height: 20 / 15,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          );
    final valueStyle = useAndroidStyle
        ? CoveCupertinoTypography.settingsValue(context)
        : Theme.of(context).textTheme.labelMedium!.copyWith(
            fontSize: 13,
            height: 18 / 13,
            fontWeight: FontWeight.w400,
            color: scheme.onSurfaceVariant,
          );

    return Semantics(
      button: true,
      label: hasDetail ? '$title，$detail' : title,
      onTap: activate,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: activate,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 50),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    MediaQuery.textScalerOf(context).scale(titleStyle.fontSize!) >
                        20 ||
                    constraints.maxWidth < 280;
                Widget detailText() => Tooltip(
                  message: detail!,
                  excludeFromSemantics: true,
                  child: Text(
                    detail,
                    textAlign: stacked ? TextAlign.start : TextAlign.end,
                    maxLines: stacked ? null : 1,
                    overflow: stacked ? null : TextOverflow.ellipsis,
                    style: valueStyle,
                  ),
                );
                Widget selectionValue() {
                  if (!useAndroidStyle || onDirectSelection == null) {
                    return detailText();
                  }
                  return CoveCupertinoMenuAnchor(
                    onPointerOpen: onDirectSelection,
                    builder: (anchorContext) {
                      valueAnchor = anchorContext;
                      return detailText();
                    },
                  );
                }

                return Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: useAndroidStyle ? 6 : 8,
                  ),
                  child: Row(
                    children: [
                      if (useAndroidStyle)
                        CoveCupertinoSettingsIcon(icon: icon, color: iconColor)
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: iconColor,
                            shape: BoxShape.circle,
                          ),
                          child: SizedBox.square(
                            dimension: 28,
                            child: Icon(icon, color: Colors.white, size: 17),
                          ),
                        ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: stacked
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(title, style: titleStyle),
                                  if (showDetail) ...[
                                    const SizedBox(height: 2),
                                    selectionValue(),
                                  ],
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: Text(title, style: titleStyle),
                                  ),
                                  if (showDetail) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Align(
                                        alignment: AlignmentDirectional.centerEnd,
                                        child: selectionValue(),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        CupertinoIcons.chevron_forward,
                        size: 14,
                        color: scheme.onSurfaceVariant.withValues(alpha: .8),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
