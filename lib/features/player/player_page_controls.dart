part of 'player_page.dart';

class _PlayerControlLayer extends StatelessWidget {
  const _PlayerControlLayer({
    required this.visible,
    required this.title,
    required this.server,
    required this.currentItem,
    required this.currentProgramItem,
    required this.programDetailArtwork,
    required this.deviceStatus,
    required this.inspectorSnapshot,
    this.currentInspectorSnapshot,
    required this.playing,
    required this.position,
    required this.seeking,
    required this.maximum,
    required this.bufferedPosition,
    required this.danmakuHeatmap,
    required this.canSeek,
    required this.clock,
    required this.seekThumbnail,
    required this.seekThumbnailPositionMs,
    required this.onBack,
    required this.onShowQueue,
    required this.supportsFrameExport,
    required this.onExportFrame,
    required this.supportsFrameStep,
    required this.supportsVolume,
    required this.volume,
    required this.onSetVolume,
    required this.onToggleMute,
    required this.onFrameStepBackward,
    required this.onFrameStepForward,
    required this.playbackStatisticsVisible,
    required this.onTogglePlaybackStatistics,
    required this.onShowPlaybackInformation,
    required this.supportsEngineSwitch,
    this.engineLabel = '',
    required this.onTogglePlaybackEngine,
    this.supportsAnime4k = false,
    this.anime4kPlan,
    this.onApplyAnime4kPlan,
    this.onRuntimeAnime4kFailure,
    this.supportsDynamicBlackBarCrop = false,
    this.dynamicBlackBarCropEnabled = false,
    this.onToggleDynamicBlackBarCrop,
    this.dimSecondaryDisplays = false,
    this.onToggleDimSecondaryDisplays,
    required this.mediaSources,
    required this.selectedMediaSourceId,
    required this.currentMediaSources,
    required this.currentSelectedMediaSourceId,
    required this.onSelectMediaSource,
    required this.supportsOtherSources,
    required this.onShowOtherSources,
    this.onShowPlaybackRoutes,
    required this.supportsCast,
    required this.onCast,
    required this.sessionMaxStreamingBitrateMbps,
    required this.onSelectBitrate,
    required this.subtitleMode,
    required this.supportsSubtitleBurn,
    required this.onSelectSubtitleMode,
    required this.supportsExternalMpv,
    required this.onContinueInExternalMpv,
    required this.isLocalPlayback,
    required this.subtitleOperationInProgress,
    required this.aiTranslationActive,
    required this.onAddExternalSubtitle,
    required this.onSearchRemoteSubtitles,
    required this.onSearchSubtitleDialogue,
    required this.onRescanExternalSubtitles,
    required this.onTranslateSubtitle,
    required this.onTranslateWholeSubtitle,
    required this.onConvertChineseSubtitle,
    required this.onShowSavedTranslatedSubtitles,
    required this.onRecognizeSpeech,
    required this.onImportDanmaku,
    required this.onLoadDanmakuFromApi,
    required this.onManualSearchDanmaku,
    required this.onOpenDanmakuApiSettings,
    required this.onLoadEmbyDanmaku,
    required this.canLoadEmbyDanmaku,
    required this.loadingEmbyDanmaku,
    required this.onRematchDanmaku,
    required this.onClearDanmakuSeasonOffset,
    required this.hasDanmuApiEndpoints,
    required this.canRematchDanmaku,
    required this.preferences,
    required this.mediaDisplayPreference,
    required this.onSetPrimarySubtitleInheritance,
    required this.onSetSecondarySubtitleInheritance,
    required this.onSetSubtitleScale,
    required this.onSetSecondarySubtitleScale,
    required this.onSetSecondarySubtitlePosition,
    required this.onSetSecondarySubtitleBold,
    required this.onSetSecondarySubtitleColor,
    required this.onSetSubtitleBottomPadding,
    required this.onSetSubtitleBold,
    required this.onResetSubtitleStyle,
    required this.supportsSubtitleDelay,
    required this.supportsSecondarySubtitleDelay,
    required this.supportsAudioDelay,
    required this.audioDelayMilliseconds,
    required this.subtitleDelayMilliseconds,
    required this.secondarySubtitleDelayMilliseconds,
    required this.onSetAudioDelay,
    required this.onSetSubtitleDelay,
    required this.onSetSecondarySubtitleDelay,
    required this.hasDanmaku,
    required this.danmakuTracks,
    required this.danmakuVisible,
    required this.currentDanmakuTracks,
    required this.currentDanmakuVisible,
    required this.currentDanmakuStatus,
    required this.danmakuStatus,
    required this.onToggleDanmaku,
    required this.onToggleDanmakuTrack,
    required this.onSetDanmakuTrackOffset,
    required this.onRemoveDanmakuTrack,
    required this.onShowShortcuts,
    required this.onShowSleepTimer,
    required this.hasQueue,
    required this.onPlayPause,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onRewind,
    required this.onForward,
    required this.hasPrevious,
    required this.hasNext,
    required this.onPrevious,
    required this.onNext,
    required this.onPip,
    required this.supportsPip,
    required this.supportsDetachedWindow,
    required this.detachedWindow,
    required this.desktopPictureInPicture,
    required this.playerWindowAlwaysOnTop,
    required this.onToggleDetachedWindow,
    required this.onTogglePlayerWindowAlwaysOnTop,
    required this.supportsWindowFullscreen,
    required this.windowFullscreen,
    required this.windowedChrome,
    required this.speed,
    required this.resizeMode,
    required this.videoZoom,
    required this.orientationLocked,
    required this.supportsOrientationLock,
    required this.onOrientationAction,
    required this.controlsLocked,
    required this.audioTracks,
    required this.subtitleTracks,
    required this.trackRevision,
    required this.currentAudioTracks,
    required this.currentSubtitleTracks,
    required this.supportsSecondarySubtitle,
    required this.supportsSecondarySubtitleScale,
    required this.chapters,
    required this.timelineChapters,
    required this.hasTimeline,
    required this.onShowTimeline,
    required this.onSelectTimelinePosition,
    this.onLoadHoverThumbnail,
    required this.onShowChapters,
    required this.onMarkIntroStart,
    required this.onMarkIntro,
    required this.onCancelIntroDraft,
    required this.onMarkOutro,
    required this.manualIntroStart,
    required this.manualIntroEnd,
    required this.manualIntroDraftStart,
    required this.manualOutroStart,
    required this.onClearIntro,
    required this.onClearOutro,
    required this.onSetSpeed,
    required this.onSetResizeMode,
    required this.onPreviewVideoZoom,
    required this.onSetVideoZoom,
    required this.onToggleWindowFullscreen,
    required this.onToggleControlsLock,
    required this.completionBehavior,
    required this.onSetCompletionBehavior,
    required this.onSelectAudio,
    required this.onSelectSubtitle,
    required this.onSelectSecondarySubtitle,
    required this.onFocusChange,
    required this.onPanelVisibilityChanged,
    required this.isTv,
    required this.onTvTimelineKey,
    required this.onTvTimelineFocusChange,
    this.windowsSideDrawerOpen = false,
    this.onToggleWindowsSideDrawer,
    this.onOpenWindowsQueueDrawer,
  });

  final bool visible;
  final String title;
  final Server server;
  final MediaItem? currentItem;
  final MediaItem? Function() currentProgramItem;
  final _ProgramDetailArtwork? programDetailArtwork;
  final PlayerDeviceStatus deviceStatus;
  final PlaybackInspectorSnapshot inspectorSnapshot;
  final PlaybackInspectorSnapshot Function()? currentInspectorSnapshot;
  final bool playing;
  final double position;
  final bool seeking;
  final double maximum;
  final double bufferedPosition;
  final List<double> danmakuHeatmap;
  final bool canSeek;
  final String Function(Duration) clock;
  final Uint8List? seekThumbnail;
  final int? seekThumbnailPositionMs;
  final VoidCallback onBack;
  final Future<void> Function() onShowQueue;
  final bool supportsFrameExport;
  final Future<void> Function() onExportFrame;
  final bool supportsFrameStep;
  final bool supportsVolume;
  final double volume;
  final ValueChanged<double> onSetVolume;
  final VoidCallback onToggleMute;
  final Future<void> Function() onFrameStepBackward;
  final Future<void> Function() onFrameStepForward;
  final bool playbackStatisticsVisible;
  final VoidCallback onTogglePlaybackStatistics;
  final Future<void> Function(BuildContext) onShowPlaybackInformation;
  final bool supportsEngineSwitch;
  final String engineLabel;
  final Future<void> Function([BuildContext?]) onTogglePlaybackEngine;
  final bool supportsAnime4k;
  final Anime4kPlan? anime4kPlan;
  final Future<void> Function(Anime4kPlan)? onApplyAnime4kPlan;
  final VoidCallback? onRuntimeAnime4kFailure;
  final bool supportsDynamicBlackBarCrop;
  final bool dynamicBlackBarCropEnabled;
  final Future<void> Function()? onToggleDynamicBlackBarCrop;
  final bool dimSecondaryDisplays;
  final Future<void> Function()? onToggleDimSecondaryDisplays;
  final List<PlaybackMediaSource> mediaSources;
  final String selectedMediaSourceId;
  final List<PlaybackMediaSource> Function() currentMediaSources;
  final String Function() currentSelectedMediaSourceId;
  final ValueChanged<PlaybackMediaSource> onSelectMediaSource;
  final bool supportsOtherSources;
  final VoidCallback onShowOtherSources;
  final bool supportsCast;
  final Future<void> Function() onCast;
  final int? sessionMaxStreamingBitrateMbps;
  final ValueChanged<int?> onSelectBitrate;
  final VoidCallback? onShowPlaybackRoutes;
  final PlaybackSubtitleMode subtitleMode;
  final bool supportsSubtitleBurn;
  final ValueChanged<PlaybackSubtitleMode> onSelectSubtitleMode;
  final bool supportsExternalMpv;
  final Future<void> Function() onContinueInExternalMpv;
  final bool isLocalPlayback;
  final bool Function() subtitleOperationInProgress;
  final bool Function() aiTranslationActive;
  final Future<void> Function() onAddExternalSubtitle;
  final Future<void> Function() onSearchRemoteSubtitles;
  final Future<void> Function() onSearchSubtitleDialogue;
  final Future<void> Function() onRescanExternalSubtitles;
  final Future<void> Function() onTranslateSubtitle;
  final Future<void> Function() onTranslateWholeSubtitle;
  final Future<void> Function() onConvertChineseSubtitle;
  final Future<void> Function() onShowSavedTranslatedSubtitles;
  final Future<void> Function() onRecognizeSpeech;
  final Future<void> Function() onImportDanmaku;
  final Future<void> Function() onLoadDanmakuFromApi;
  final Future<void> Function() onManualSearchDanmaku;
  final Future<void> Function() onOpenDanmakuApiSettings;
  final Future<void> Function() onLoadEmbyDanmaku;
  final bool canLoadEmbyDanmaku;
  final bool Function() loadingEmbyDanmaku;
  final Future<void> Function() onRematchDanmaku;
  final Future<void> Function() onClearDanmakuSeasonOffset;
  final bool hasDanmuApiEndpoints;
  final bool canRematchDanmaku;
  final AppPreferences preferences;
  final MediaDisplayPreference Function() mediaDisplayPreference;
  final ValueChanged<bool> onSetPrimarySubtitleInheritance;
  final ValueChanged<bool> onSetSecondarySubtitleInheritance;
  final ValueChanged<double> onSetSubtitleScale;
  final ValueChanged<double> onSetSecondarySubtitleScale;
  final ValueChanged<int> onSetSecondarySubtitlePosition;
  final ValueChanged<bool> onSetSecondarySubtitleBold;
  final ValueChanged<int> onSetSecondarySubtitleColor;
  final ValueChanged<double> onSetSubtitleBottomPadding;
  final ValueChanged<bool> onSetSubtitleBold;
  final Future<void> Function() onResetSubtitleStyle;
  final bool supportsSubtitleDelay;
  final bool supportsSecondarySubtitleDelay;
  final bool supportsAudioDelay;
  final int Function() audioDelayMilliseconds;
  final int Function() subtitleDelayMilliseconds;
  final int Function() secondarySubtitleDelayMilliseconds;
  final ValueChanged<int> onSetAudioDelay;
  final ValueChanged<int> onSetSubtitleDelay;
  final ValueChanged<int> onSetSecondarySubtitleDelay;
  final bool hasDanmaku;
  final List<DanmakuTrack> danmakuTracks;
  final bool danmakuVisible;
  final List<DanmakuTrack> Function() currentDanmakuTracks;
  final bool Function() currentDanmakuVisible;
  final String? Function(BuildContext) currentDanmakuStatus;
  final String? danmakuStatus;
  final VoidCallback onToggleDanmaku;
  final ValueChanged<String> onToggleDanmakuTrack;
  final Future<void> Function(DanmakuTrack) onSetDanmakuTrackOffset;
  final Future<void> Function(String) onRemoveDanmakuTrack;
  final Future<void> Function() onShowShortcuts;
  final Future<void> Function() onShowSleepTimer;
  final bool hasQueue;
  final VoidCallback onPlayPause;
  final VoidCallback onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final VoidCallback onRewind;
  final VoidCallback onForward;
  final bool hasPrevious;
  final bool hasNext;
  final Future<void> Function() onPrevious;
  final Future<void> Function() onNext;
  final VoidCallback onPip;
  final bool supportsPip;
  final bool supportsDetachedWindow;
  final bool detachedWindow;
  final bool desktopPictureInPicture;
  final bool playerWindowAlwaysOnTop;
  final VoidCallback onToggleDetachedWindow;
  final VoidCallback onTogglePlayerWindowAlwaysOnTop;
  final bool supportsWindowFullscreen;
  final bool windowFullscreen;
  final bool windowedChrome;
  final double speed;
  final String resizeMode;
  final double videoZoom;
  final bool orientationLocked;
  final bool supportsOrientationLock;
  final ValueChanged<PlayerScreenOrientation?> onOrientationAction;
  final bool controlsLocked;
  final List<_Track> audioTracks;
  final List<_Track> subtitleTracks;
  final ValueListenable<int> trackRevision;
  final List<_Track> Function() currentAudioTracks;
  final List<_Track> Function() currentSubtitleTracks;
  final bool supportsSecondarySubtitle;
  final bool supportsSecondarySubtitleScale;
  final List<MediaChapter> chapters;
  final List<PlayerTimelineChapter> timelineChapters;
  final bool hasTimeline;
  final Future<void> Function() onShowTimeline;
  final ValueChanged<Duration> onSelectTimelinePosition;
  final Future<Uint8List?> Function(Duration, bool Function())?
      onLoadHoverThumbnail;
  final Future<void> Function() onShowChapters;
  final Future<void> Function() onMarkIntroStart;
  final Future<void> Function() onMarkIntro;
  final Future<void> Function() onCancelIntroDraft;
  final Future<void> Function() onMarkOutro;
  final Duration? manualIntroStart;
  final Duration? manualIntroEnd;
  final Duration? manualIntroDraftStart;
  final Duration? manualOutroStart;
  final Future<void> Function() onClearIntro;
  final Future<void> Function() onClearOutro;
  final ValueChanged<double> onSetSpeed;
  final Future<bool> Function(String) onSetResizeMode;
  final ValueChanged<double> onPreviewVideoZoom;
  final ValueChanged<double> onSetVideoZoom;
  final VoidCallback onToggleWindowFullscreen;
  final VoidCallback onToggleControlsLock;
  final _CompletionBehavior completionBehavior;
  final ValueChanged<_CompletionBehavior> onSetCompletionBehavior;
  final ValueChanged<_Track?> onSelectAudio;
  final ValueChanged<_Track?> onSelectSubtitle;
  final ValueChanged<_Track?> onSelectSecondarySubtitle;
  final ValueChanged<bool> onFocusChange;
  final ValueChanged<bool> onPanelVisibilityChanged;
  final bool isTv;
  final KeyEventResult Function(FocusNode, KeyEvent) onTvTimelineKey;
  final ValueChanged<bool> onTvTimelineFocusChange;
  final bool windowsSideDrawerOpen;
  final VoidCallback? onToggleWindowsSideDrawer;
  final VoidCallback? onOpenWindowsQueueDrawer;

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final playerUi = preferences.playerUiPreferences;
    final systemPadding = MediaQuery.paddingOf(context);
    final topInset = playerUi.ignoreSafeArea ? 0.0 : systemPadding.top;
    final bottomInset = playerUi.ignoreSafeArea
        ? 12.0
        : systemPadding.bottom > 4
        ? systemPadding.bottom + 8
        : 12.0;
    return ExcludeFocus(
      excluding: !visible,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          // Keep Tab traversal inside visible player actions in a stable order;
          // hidden controls are already excluded by the outer Focus boundary.
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: onFocusChange,
            child: FocusTraversalGroup(
              policy: WidgetOrderTraversalPolicy(),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final touchLayout =
                      defaultTargetPlatform == TargetPlatform.android &&
                      !DeviceLayout.isTv(context);
                  final wide = !touchLayout && constraints.maxWidth >= 1120;
                  final compact = touchLayout || constraints.maxWidth < 720;
                  final showTouchSideRails =
                      touchLayout && constraints.maxWidth >= 640;
                  final referenceTouch =
                      touchLayout &&
                      constraints.maxWidth >= 520 &&
                      constraints.maxWidth > constraints.maxHeight;
                  final cupertinoTouch = _isCupertinoAndroidPlayer(context);
                  final cupertinoReferenceTouch =
                      referenceTouch && cupertinoTouch;
                  final item = currentItem;
                  final technicalSummary = _technicalSummaryText();
                  final roomy = constraints.maxWidth >= 1240;
                  final stacked = constraints.maxWidth < 760;
                  // PP1:非触控布局的状态徽章分档——中宽度(≥720 且非 wide)
                  // 放左下主控行空位(对齐 Capy 左下信息栏);更窄放不下、
                  // 更宽被详情卡占用,都挂顶部标题旁。每档只显示一处。
                  final showBottomTechnical =
                      !touchLayout &&
                      !wide &&
                      constraints.maxWidth >= 720 &&
                      technicalSummary.isNotEmpty;
                  // PP5:标题槽位复用——有节目条目时优先片头 Logo 图。
                  final Widget programIdentity = item != null
                      ? _PlayerTouchProgramIdentity(
                          item: item,
                          artwork: programDetailArtwork,
                          fallbackTitle: title,
                          onPressed: () => _showCurrentItem(context),
                        )
                      : _PlayerTitleLabel(title: title);
                  final horizontalInset = cupertinoReferenceTouch
                      ? 16.0
                      : referenceTouch
                      ? (constraints.maxWidth * .07).clamp(24.0, 48.0)
                      : 16.0;
                  final leftInset = cupertinoTouch && !playerUi.ignoreSafeArea
                      ? math.max(horizontalInset, systemPadding.left + 8)
                      : horizontalInset;
                  final rightInset = cupertinoTouch && !playerUi.ignoreSafeArea
                      ? math.max(horizontalInset, systemPadding.right + 8)
                      : horizontalInset;
                  final leftChromeInset = cupertinoReferenceTouch
                      ? math.max(
                          leftInset - 4,
                          playerUi.ignoreSafeArea ? 0.0 : systemPadding.left,
                        )
                      : horizontalInset - 12;
                  final rightChromeInset = cupertinoReferenceTouch
                      ? math.max(
                          rightInset - 4,
                          playerUi.ignoreSafeArea ? 0.0 : systemPadding.right,
                        )
                      : horizontalInset - 12;
                  return Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: referenceTouch
                            ? constraints.maxHeight *
                                  (cupertinoReferenceTouch ? .28 : .19)
                            : 112,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  cupertinoReferenceTouch
                                      ? const Color(0x99000000)
                                      : referenceTouch
                                      ? const Color(0x80000000)
                                      : const Color(0xB3000000),
                                  Colors.transparent,
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: referenceTouch
                            ? constraints.maxHeight *
                                  (cupertinoReferenceTouch ? .43 : .31)
                            : 224,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Colors.transparent,
                                  cupertinoReferenceTouch
                                      ? const Color(0xC2000000)
                                      : referenceTouch
                                      ? const Color(0xB3000000)
                                      : const Color(0xE6000000),
                                ],
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: topInset,
                        left: windowedChrome
                            ? 0
                            : referenceTouch
                            ? leftChromeInset
                            : cupertinoTouch && !playerUi.ignoreSafeArea
                            ? math.max(8.0, systemPadding.left)
                            : 8,
                        right: windowedChrome
                            ? 0
                            : referenceTouch
                            ? rightChromeInset
                            : cupertinoTouch && !playerUi.ignoreSafeArea
                            ? math.max(8.0, systemPadding.right)
                            : 8,
                        child: windowedChrome
                            ? WindowsPlayerChrome(
                                title: title,
                                leading: Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: _PlayerOverlayIconButton(
                                    tooltip: text.text('后台播放'),
                                    icon: Icons.arrow_back_rounded,
                                    size: 40,
                                    surface: false,
                                    onPressed: onBack,
                                  ),
                                ),
                                trailing: [
                                  if (!isLocalPlayback)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: _PlayerSourceBadge(server: server),
                                    ),
                                  if (wide)
                                    _PlayerDeviceStatusStrip(
                                      status: deviceStatus,
                                      showNetworkSpeed:
                                          playerUi.showNetworkSpeed,
                                      showBattery: playerUi.showBattery,
                                    ),
                                  if (supportsEngineSwitch)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: _WindowsPlayerEngineBadgeButton(
                                        engineLabel: engineLabel.isEmpty
                                            ? 'MPV'
                                            : engineLabel,
                                        onPressed: () => unawaited(
                                          onTogglePlaybackEngine(context),
                                        ),
                                      ),
                                    ),
                                  _PlayerOverlayIconButton(
                                    key: const ValueKey(
                                      'windows-player-pin-button',
                                    ),
                                    tooltip: text.text(
                                      playerWindowAlwaysOnTop
                                          ? '取消置顶'
                                          : '窗口置顶',
                                    ),
                                    icon: playerWindowAlwaysOnTop
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    selected: playerWindowAlwaysOnTop,
                                    size: 38,
                                    surface: false,
                                    onPressed: onTogglePlayerWindowAlwaysOnTop,
                                  ),
                                ],
                              )
                            : touchLayout
                            ? _buildTouchTopBar(
                                context,
                                item: item,
                                referenceTouch: referenceTouch,
                                cupertinoReferenceTouch:
                                    cupertinoReferenceTouch,
                                showSystemStatus:
                                    playerUi.showClock ||
                                    playerUi.showNetworkSpeed ||
                                    playerUi.showBattery,
                              )
                            : SizedBox(
                                height: 44,
                                child: Row(
                                  children: [
                                    _PlayerOverlayIconButton(
                                      tooltip: text.text('后台播放'),
                                      icon: Icons.arrow_back_rounded,
                                      size: 40,
                                      surface: false,
                                      onPressed: onBack,
                                    ),
                                    const SizedBox(width: 4),
                                    // PP1:非触控布局没有左下信息栏,状态徽章挂在
                                    // 顶部标题旁,仍是控制层内的一行实时摘要。
                                    if (technicalSummary.isNotEmpty &&
                                        (isWindowsDesktop ? !roomy : !showBottomTechnical))
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: math.min(
                                            300.0,
                                            constraints.maxWidth * .4,
                                          ),
                                        ),
                                        child: _technicalSummaryLabel(
                                          technicalSummary,
                                        ),
                                      ),
                                    if (technicalSummary.isNotEmpty &&
                                        (isWindowsDesktop ? !roomy : !showBottomTechnical))
                                      const SizedBox(width: 10),
                                    Expanded(
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          // PP5:非触控布局同样用片头 Logo 替代
                                          // 文字标题(失败回退),徽章挂标题旁。
                                          Flexible(
                                            child: isWindowsDesktop
                                                ? fluent.Tooltip(
                                                    message: title,
                                                    child: programIdentity,
                                                  )
                                                : Tooltip(
                                                    message: title,
                                                    child: programIdentity,
                                                  ),
                                          ),
                                          if (!isLocalPlayback) ...[
                                            const SizedBox(width: 10),
                                            _PlayerSourceBadge(server: server),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (wide)
                                      _PlayerDeviceStatusStrip(
                                        status: deviceStatus,
                                        showNetworkSpeed:
                                            playerUi.showNetworkSpeed,
                                        showBattery: playerUi.showBattery,
                                      ),
                                    if (isWindowsDesktop && supportsEngineSwitch)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 8),
                                        child: _WindowsPlayerEngineBadgeButton(
                                          engineLabel: engineLabel.isEmpty
                                              ? 'MPV'
                                              : engineLabel,
                                          onPressed: () => unawaited(
                                            onTogglePlaybackEngine(context),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                      ),
                      // 服务器来源只在顶部标题区域展示一次。
                      if (cupertinoReferenceTouch)
                        Positioned(
                          left: leftChromeInset,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PlayerOverlayIconButton(
                              tooltip: text.text('锁定触控'),
                              icon: Icons.lock_open_rounded,
                              onPressed: onToggleControlsLock,
                            ),
                          ),
                        ),
                      if ((showTouchSideRails || referenceTouch) &&
                          !cupertinoReferenceTouch)
                        Positioned(
                          left: referenceTouch ? leftChromeInset : 8,
                          top: referenceTouch ? 0 : 72,
                          bottom: referenceTouch ? 0 : 112,
                          child: Align(
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _PlayerOverlayIconButton(
                                  tooltip: text.text('锁定触控'),
                                  icon: Icons.lock_open_rounded,
                                  onPressed: onToggleControlsLock,
                                ),
                                if (!referenceTouch && supportsFrameExport)
                                  _PlayerOverlayIconButton(
                                    tooltip: text.text('导出当前帧'),
                                    icon: Icons.photo_camera_outlined,
                                    onPressed: () => unawaited(onExportFrame()),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (cupertinoReferenceTouch)
                        Positioned(
                          right: rightChromeInset,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PlayerOverlayIconButton(
                              tooltip: text.text('画面比例'),
                              icon: Icons.aspect_ratio_outlined,
                              surface: true,
                              onPressed: () => _showTouchAspectOverlay(context),
                            ),
                          ),
                        )
                      else if (referenceTouch)
                        Positioned(
                          right: rightChromeInset,
                          top: 0,
                          bottom: 0,
                          child: Center(
                            child: _PlayerOverlayIconButton(
                              tooltip: text.text('画面比例'),
                              icon: Icons.aspect_ratio_outlined,
                              surface: true,
                              onPressed: () => _showTouchAspectOverlay(context),
                            ),
                          ),
                        )
                      else if (showTouchSideRails && !referenceTouch)
                        Positioned(
                          right: 8,
                          top: 72,
                          bottom: 112,
                          child: Align(
                            alignment: Alignment.center,
                            child: _buildTouchSpeedRail(context),
                          ),
                        ),
                      if (playerUi.showSeekThumbnail && seekThumbnail != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: bottomInset + (compact ? 154 : 128),
                          child: Center(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x99000000),
                                    blurRadius: 20,
                                    offset: Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Stack(
                                  alignment: Alignment.bottomCenter,
                                  children: [
                                    Image.memory(
                                      seekThumbnail!,
                                      width: isWindowsDesktop ? 192 : 160,
                                      height: isWindowsDesktop ? 108 : 90,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      semanticLabel:
                                          seekThumbnailPositionMs == null
                                          ? null
                                          : clock(
                                              Duration(
                                                milliseconds:
                                                    seekThumbnailPositionMs!,
                                              ),
                                            ),
                                    ),
                                    if ((isWindowsDesktop || isLocalPlayback) &&
                                        seekThumbnailPositionMs != null)
                                      Container(
                                        margin: const EdgeInsets.only(bottom: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(
                                            alpha: 0.72,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                        ),
                                        child: Text(
                                          clock(
                                            Duration(
                                              milliseconds:
                                                  seekThumbnailPositionMs!,
                                            ),
                                          ),
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        left: leftInset,
                        right: rightInset,
                        bottom: bottomInset,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (touchLayout) ...[
                              if (cupertinoReferenceTouch)
                                _buildCupertinoTouchBottomBar(
                                  context,
                                  item: item,
                                  technicalSummary: technicalSummary,
                                )
                              else ...[
                                if (referenceTouch &&
                                    item?.seriesName?.trim().isNotEmpty == true)
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      item!.seriesName!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _touchMediaTitle(item),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        const TextStyle(
                                          color: Colors.white,
                                          fontSize: 18,
                                          fontWeight: FontWeight.w600,
                                        ).copyWith(
                                          fontSize: referenceTouch ? 11 : 18,
                                        ),
                                  ),
                                ),
                                if (technicalSummary.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Align(
                                    alignment: Alignment.centerLeft,
                                    child: GestureDetector(
                                      onTap:
                                          referenceTouch &&
                                              mediaSources.length > 1
                                          ? () =>
                                                _showTouchMediaSources(context)
                                          : null,
                                      child: Text(
                                        technicalSummary,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style:
                                            const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ).copyWith(
                                              fontSize: referenceTouch ? 9 : 12,
                                            ),
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 4),
                                _buildTimeline(
                                  context,
                                  referenceTouch: referenceTouch,
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    _buildTransportControls(
                                      context,
                                      includeEpisodeNavigation:
                                          showTouchSideRails || referenceTouch,
                                      referenceTouch: referenceTouch,
                                      cupertinoReferenceTouch:
                                          cupertinoReferenceTouch,
                                    ),
                                    if (!cupertinoTouch) const Spacer(),
                                    if (cupertinoTouch)
                                      Expanded(
                                        child: Align(
                                          alignment: Alignment.centerRight,
                                          child: SingleChildScrollView(
                                            scrollDirection: Axis.horizontal,
                                            child: _buildUtilityControls(
                                              context,
                                              wide: false,
                                              touchLayout: true,
                                              touchSideRails:
                                                  showTouchSideRails,
                                              referenceTouch: referenceTouch,
                                            ),
                                          ),
                                        ),
                                      )
                                    else
                                      _buildUtilityControls(
                                        context,
                                        wide: false,
                                        touchLayout: true,
                                        touchSideRails: showTouchSideRails,
                                        referenceTouch: referenceTouch,
                                      ),
                                  ],
                                ),
                              ],
                            ] else if (isWindowsDesktop)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: SizedBox(
                                  height: stacked ? 104 : 72,
                                  child: Flex(
                                    direction: stacked ? Axis.vertical : Axis.horizontal,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (roomy)
                                        Expanded(child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: ConstrainedBox(
                                            constraints: BoxConstraints(
                                              maxWidth: (constraints.maxWidth *
                                                      0.30)
                                                  .clamp(210.0, 324.0),
                                            ),
                                            child:
                                                _WindowsPlayerBottomInfoCard(
                                                  title: item?.title ?? title,
                                                  subtitle:
                                                      technicalSummary.isNotEmpty
                                                      ? technicalSummary
                                                      : (item?.overview
                                                                    ?.trim()
                                                                    .isNotEmpty ==
                                                                true
                                                            ? item!.overview!
                                                                  .trim()
                                                            : (engineLabel
                                                                      .isEmpty
                                                                  ? ''
                                                                  : '${text.text('播放内核')}: $engineLabel')),
                                                  currentSnapshot:
                                                      currentInspectorSnapshot ??
                                                      () => inspectorSnapshot,
                                                  currentSpeed: () => speed,
                                                  clock: clock,
                                                  statisticsVisible: () =>
                                                      playbackStatisticsVisible,
                                                  onToggleStatisticsOverlay:
                                                      onTogglePlaybackStatistics,
                                                  onOpenChanged:
                                                      onPanelVisibilityChanged,
                                                ),
                                          ),
                                        )),
                                      _buildTransportControls(context),
                                      Expanded(child: Align(
                                        alignment: stacked ? Alignment.center : Alignment.centerRight,
                                        child: SingleChildScrollView(
                                          scrollDirection: Axis.horizontal,
                                          reverse: true,
                                          child: _buildUtilityControls(
                                            context,
                                            wide: wide,
                                            touchLayout: false,
                                            touchSideRails: false,
                                            includeMediaInfoIcon: !roomy,
                                            inlineVolume: constraints.maxWidth >= 880,
                                          ),
                                        ),
                                      )),
                                    ],
                                  ),
                                ),
                              )
                            else
                              SizedBox(
                                height: 64,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    if (wide && item != null)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: SizedBox(
                                          width: 320,
                                          child: _PlayerProgramDetailsButton(
                                            item: item,
                                            artwork: programDetailArtwork,
                                            onPressed: () =>
                                                _showCurrentItem(context),
                                          ),
                                        ),
                                      ),
                                    // PP1:中宽度非触控布局,状态徽章占左下空位,
                                    // 限宽避免碰到居中的主控按钮。
                                    if (showBottomTechnical)
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            maxWidth:
                                                (constraints.maxWidth - 32) *
                                                .28,
                                          ),
                                          child: _technicalSummaryLabel(
                                            technicalSummary,
                                          ),
                                        ),
                                      ),
                                    _buildTransportControls(context),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: _buildUtilityControls(
                                        context,
                                        wide: wide,
                                        touchLayout: false,
                                        touchSideRails: false,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (!touchLayout) ...[
                              const SizedBox(height: 2),
                              _buildTimeline(context),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCupertinoTouchBottomBar(
    BuildContext context, {
    required MediaItem? item,
    required String technicalSummary,
  }) {
    final seriesName = item?.seriesName?.trim();
    const shadow = [Shadow(color: Colors.black87, blurRadius: 6)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (seriesName != null && seriesName.isNotEmpty) ...[
          Text(
            seriesName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: CoveTextStyle.caption1.of(context).copyWith(
              color: Colors.white70,
              shadows: shadow,
            ),
          ),
          const SizedBox(height: 2),
        ],
        Text(
          _touchMediaTitle(item),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: CoveTextStyle.callout.of(context, emphasized: true).copyWith(
            color: Colors.white,
            shadows: shadow,
          ),
        ),
        if (technicalSummary.isNotEmpty) ...[
          const SizedBox(height: 4),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: mediaSources.length > 1
                ? () => _showTouchMediaSources(context)
                : null,
            child: Semantics(
              button: mediaSources.length > 1,
              child: Text(
                technicalSummary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.caption1.of(context).copyWith(
                  color: Colors.white70,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  shadows: shadow,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        _buildTimeline(context, referenceTouch: true),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasPrevious)
                      _PlayerOverlayIconButton(
                        tooltip: context.l10n.text('上一集'),
                        icon: Icons.skip_previous_rounded,
                        onPressed: () => unawaited(onPrevious()),
                      ),
                    _buildTransportControls(
                      context,
                      includeEpisodeNavigation: false,
                      referenceTouch: true,
                      cupertinoReferenceTouch: true,
                    ),
                  ],
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: _cupertinoTools(preferences.playerUiPreferences.bottomTools)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<Widget> _cupertinoTools(List<PlayerTool> tools) {
    final labels = preferences.playerUiPreferences.toolLabels;
    return [
      for (final tool in tools)
        if (switch (tool) {
          PlayerTool.pip => supportsPip,
          PlayerTool.rotate => supportsOrientationLock,
          PlayerTool.next => hasNext,
          PlayerTool.queue => hasQueue,
          PlayerTool.engine => supportsEngineSwitch,
          PlayerTool.sources => mediaSources.length > 1,
          _ => true,
        }) Builder(builder: (anchor) {
          final label = anchor.l10n.text(tool.label);
          final VoidCallback action = switch (tool) {
            PlayerTool.pip => onPip,
            PlayerTool.rotate => () => onOrientationAction(PlayerScreenOrientation.portrait),
            PlayerTool.next => onNext,
            PlayerTool.queue => onShowQueue,
            PlayerTool.speed => () => _showTouchSpeedMenu(anchor),
            PlayerTool.danmaku => () => _showTouchDanmakuMenu(anchor),
            PlayerTool.engine => () => onTogglePlaybackEngine(anchor),
            PlayerTool.sources => () => _showTouchMediaSources(anchor),
            PlayerTool.info => () => onShowPlaybackInformation(anchor),
            PlayerTool.timer => onShowSleepTimer,
            PlayerTool.skip => () => _showTouchSkipMenu(anchor),
            PlayerTool.tracks => () => _showTrackPicker(
              anchor,
              icon: CupertinoIcons.captions_bubble,
              title: label,
              currentTracks: currentSubtitleTracks,
              allowNone: true,
              onSelect: onSelectSubtitle,
              includeSubtitleActions: true,
              includeAudio: true,
            ),
          };
          final speedTool = tool == PlayerTool.speed;
          return _PlayerOverlayIconButton(
            tooltip: label,
            icon: labels || speedTool ? null : playerToolIcon(tool),
            label: speedTool ? _speedLabel(speed) : null,
            glyph: labels && !speedTool ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
            ) : null,
            selected: tool == PlayerTool.danmaku && danmakuVisible ||
                tool == PlayerTool.tracks && subtitleTracks.any((track) => track.selected),
            onPressed: action,
          );
        }),
    ];
  }

  Widget _buildTouchTopBar(
    BuildContext context, {
    required MediaItem? item,
    required bool showSystemStatus,
    required bool referenceTouch,
    required bool cupertinoReferenceTouch,
  }) {
    if (cupertinoReferenceTouch) {
      return _buildCupertinoTouchTopBar(
        context,
        item: item,
        showSystemStatus: showSystemStatus,
      );
    }
    final text = context.l10n;
    final now = DateTime.now();
    final timeLabel =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final cupertinoTouch = _isCupertinoAndroidPlayer(context);
    final showSourceBelowTitle =
        cupertinoTouch &&
        !isLocalPlayback &&
        server.displayName.trim().isNotEmpty;
    final statusHeight = cupertinoReferenceTouch
        ? math.max(14.0, MediaQuery.textScalerOf(context).scale(11) * 1.25)
        : referenceTouch
        ? 12.0
        : 24.0;
    final actionHeight = cupertinoReferenceTouch
        ? 44.0
        : referenceTouch
        ? 40.0
        : 44.0;
    return SizedBox(
      height: showSourceBelowTitle
          ? null
          : showSystemStatus
          ? statusHeight + actionHeight
          : cupertinoReferenceTouch
          ? actionHeight
          : 44.0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSystemStatus)
            SizedBox(
              height: statusHeight,
              child: Row(
                children: [
                  if (preferences.playerUiPreferences.showClock)
                    Text(
                      timeLabel,
                      style: _PlayerStatusTextStyle(
                        fontSize: cupertinoReferenceTouch
                            ? 11
                            : referenceTouch
                            ? 10
                            : 12,
                      ),
                    ),
                  const Spacer(),
                  _PlayerDeviceStatusStrip(
                    status: deviceStatus,
                    compact: true,
                    showNetworkSpeed:
                        preferences.playerUiPreferences.showNetworkSpeed,
                    showBattery: preferences.playerUiPreferences.showBattery,
                  ),
                ],
              ),
            ),
          SizedBox(
            height: actionHeight,
            child: Row(
              children: [
                _PlayerOverlayIconButton(
                  tooltip: text.text('后台播放'),
                  icon: referenceTouch
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded,
                  size: 40,
                  surface: false,
                  onPressed: onBack,
                ),
                if (cupertinoReferenceTouch)
                  _PlayerOverlayIconButton(
                    tooltip: text.text('画面比例'),
                    icon: Icons.aspect_ratio_outlined,
                    onPressed: () => _showTouchAspectOverlay(context),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 片头 Logo 加载失败时回退文字;来源保留真实服务器名。
                        Flexible(
                          child: item != null
                              ? _PlayerTouchProgramIdentity(
                                  item: item,
                                  artwork: programDetailArtwork,
                                  fallbackTitle:
                                      cupertinoTouch &&
                                          item.seriesName?.trim().isNotEmpty ==
                                              true
                                      ? item.seriesName!.trim()
                                      : title,
                                  onPressed: () => _showCurrentItem(context),
                                )
                              : _PlayerTitleLabel(title: title),
                        ),
                        if (!isLocalPlayback && !cupertinoTouch) ...[
                          const SizedBox(width: 8),
                          _PlayerSourceBadge(
                            server: server,
                            compact: referenceTouch,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (referenceTouch) ...[
                  if (supportsPip)
                    _PlayerOverlayIconButton(
                      tooltip: text.text('画中画'),
                      icon: Icons.picture_in_picture_alt_outlined,
                      onPressed: onPip,
                    ),
                  Builder(
                    builder: (anchorContext) => _PlayerOverlayIconButton(
                      tooltip: text.text('跳过片头/片尾'),
                      icon: Icons.bolt_outlined,
                      onPressed: () =>
                          unawaited(_showTouchSkipMenu(anchorContext)),
                    ),
                  ),
                  Builder(
                    builder: (anchorContext) => _PlayerOverlayIconButton(
                      tooltip: text.text('弹幕'),
                      glyph: _PlayerDanmakuGlyph(enabled: danmakuVisible),
                      selected: danmakuVisible,
                      onPressed: () =>
                          unawaited(_showTouchDanmakuMenu(anchorContext)),
                    ),
                  ),
                ],
                if (supportsOrientationLock)
                  _PlayerOverlayIconButton(
                    tooltip: text.text(referenceTouch ? '切换竖屏' : '锁定横屏'),
                    icon: referenceTouch
                        ? Icons.open_in_full_rounded
                        : orientationLocked
                        ? Icons.screen_lock_rotation
                        : Icons.screen_rotation_outlined,
                    selected: !referenceTouch && orientationLocked,
                    size: 40,
                    surface: false,
                    onPressed: () => onOrientationAction(
                      referenceTouch ? PlayerScreenOrientation.portrait : null,
                    ),
                  ),
                if (referenceTouch)
                  Builder(
                    builder: (anchorContext) => _PlayerOverlayIconButton(
                      tooltip: text.text('播放设置'),
                      icon: Icons.settings_outlined,
                      onPressed: () =>
                          unawaited(_showTouchPlaybackMenu(anchorContext)),
                      onLongPress: () => unawaited(
                        _withControlPanel(
                          () => _showTouchAdvancedMenu(anchorContext),
                        ),
                      ),
                    ),
                  )
                else
                  _buildMoreMenuButton(
                    context,
                    wide: false,
                    touchLayout: true,
                    touchSideRails: showSystemStatus,
                    icon: Icons.more_vert_rounded,
                  ),
              ],
            ),
          ),
          if (showSourceBelowTitle)
            Padding(
              padding: const EdgeInsets.only(left: 48, top: 3),
              child: Align(
                alignment: Alignment.centerLeft,
                child: _PlayerSourceBadge(server: server, compact: true),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCupertinoTouchTopBar(
    BuildContext context, {
    required MediaItem? item,
    required bool showSystemStatus,
  }) {
    final text = context.l10n;
    final playerUi = preferences.playerUiPreferences;
    final now = DateTime.now();
    final tools = _cupertinoTools(playerUi.topTools);
    final toolsWidth = (tools.length * 40.0).clamp(0.0, MediaQuery.sizeOf(context).width * .42).toDouble();
    final actions = <Widget>[
      SizedBox(width: toolsWidth, child: SingleChildScrollView(
        scrollDirection: Axis.horizontal, child: Row(children: tools),
      )),
      Builder(
        builder: (anchorContext) => _PlayerOverlayIconButton(
          tooltip: text.text('播放设置'),
          icon: CupertinoIcons.ellipsis,
          onPressed: () => unawaited(
            _showTouchPlaybackMenu(anchorContext, includeMediaActions: true),
          ),
          onLongPress: () => unawaited(
            _withControlPanel(() => _showTouchAdvancedMenu(anchorContext)),
          ),
        ),
      ),
    ];
    return SizedBox(
      height: 76,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: toolsWidth + 44,
            top: 6,
            child: Row(
              children: [
                _PlayerOverlayIconButton(
                  tooltip: text.text('后台播放'),
                  icon: CupertinoIcons.chevron_down,
                  onPressed: onBack,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: item != null
                        ? _PlayerTouchProgramIdentity(
                            item: item,
                            artwork: programDetailArtwork,
                            fallbackTitle:
                                item.seriesName?.trim().isNotEmpty == true
                                ? item.seriesName!.trim()
                                : title,
                            onPressed: () => _showCurrentItem(context),
                          )
                        : _PlayerTitleLabel(
                            title: title,
                            compact: true,
                            appleLandscape: true,
                          ),
                  ),
                ),
              ],
            ),
          ),
          if (showSystemStatus)
            Positioned(
              top: 0,
              right: 0,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (playerUi.showClock)
                    Text(
                      '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
                      style: const _PlayerStatusTextStyle(fontSize: 11),
                    ),
                  _PlayerDeviceStatusStrip(
                    status: deviceStatus,
                    compact: true,
                    textOnly: true,
                    showNetworkSpeed: playerUi.showNetworkSpeed,
                    showBattery: playerUi.showBattery,
                  ),
                ],
              ),
            ),
          Positioned(
            top: 24,
            right: 0,
            child: Row(mainAxisSize: MainAxisSize.min, children: actions),
          ),
          if (!isLocalPlayback && server.displayName.trim().isNotEmpty)
            Positioned(
              left: 48,
              right: toolsWidth + 44,
              top: 52,
              child: Text(
                server.displayName.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveTextStyle.caption1.of(context).copyWith(
                  color: Colors.white70,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTouchSpeedRail(BuildContext context) {
    final text = context.l10n;
    final increaseSpeed = speed >= _referenceSpeedPresets.last
        ? null
        : _referenceSpeedPresets.firstWhere((value) => value > speed);
    final decreaseSpeed = speed <= _referenceSpeedPresets.first
        ? null
        : _referenceSpeedPresets.lastWhere((value) => value < speed);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PlayerOverlayIconButton(
            tooltip: text.text('提高速度'),
            icon: Icons.add_rounded,
            surface: false,
            onPressed: increaseSpeed == null
                ? null
                : () => onSetSpeed(increaseSpeed),
          ),
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('倍速'),
              label: _speedLabel(speed),
              surface: false,
              onPressed: () => _showTouchSpeedMenu(anchorContext),
            ),
          ),
          _PlayerOverlayIconButton(
            tooltip: text.text('降低速度'),
            icon: Icons.remove_rounded,
            surface: false,
            onPressed: decreaseSpeed == null
                ? null
                : () => onSetSpeed(decreaseSpeed),
          ),
        ],
      ),
    );
  }

  String _touchMediaTitle(MediaItem? item) {
    if (item == null) return title;
    final season = item.parentIndexNumber;
    final episode = item.indexNumber;
    final prefix = [
      if (season != null) 'S$season',
      if (episode != null) 'E$episode',
    ].join();
    return prefix.isEmpty ? item.name : '$prefix ${item.name}';
  }

  /// PP1 常驻状态徽章:引擎 + 容器 + 码率 + 帧率。
  /// 只拼接有真实数据源的项(快照/媒体源缺哪项就少哪项),绝不编造。
  String _technicalSummaryText() {
    if (!preferences.playerUiPreferences.playerBadges) return '';
    final source = mediaSources
        .where((entry) => entry.id == selectedMediaSourceId)
        .firstOrNull;
    final frameRate = inspectorSnapshot.videoFrameRate;
    final bitrate = source?.bitrate ?? inspectorSnapshot.videoBitrate;
    return [
      inspectorSnapshot.engine,
      ...?source?.specificationLabels,
      switch (source?.container?.trim().toLowerCase()) {
        'mkv' || 'matroska' => 'MKV',
        'mp4' || 'm4v' => 'MP4',
        'webm' => 'WEBM',
        'ts' || 'mpegts' => 'TS',
        _ => null,
      },
      if (bitrate != null && bitrate > 0)
        '${(bitrate / 1000000).toStringAsFixed(1)} Mbps',
      if (frameRate != null && frameRate > 0)
        '${frameRate.toStringAsFixed(2)} fps',
    ].whereType<String>().where((value) => value.isNotEmpty).join('  ');
  }

  /// 状态徽章的统一渲染:小字号半透明白单行,随控制层快照刷新。
  Widget _technicalSummaryLabel(
    String summary, {
    double fontSize = 11,
    Color color = Colors.white70,
  }) => Text(
    summary,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: color,
      fontSize: fontSize,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );

  Widget _buildTransportControls(
    BuildContext context, {
    bool includeEpisodeNavigation = true,
    bool referenceTouch = false,
    bool cupertinoReferenceTouch = false,
  }) {
    final text = context.l10n;
    final playerUi = preferences.playerUiPreferences;
    final playFirst = referenceTouch && !cupertinoReferenceTouch;
    final showPlay = isWindowsDesktop || playerUi.showCenterPlayButton;
    final playPause = _PlayerOverlayIconButton(
      tooltip: playing ? text.text('暂停') : text.text('播放'),
      icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
      prominent: true,
      onPressed: onPlayPause,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isWindowsDesktop && includeEpisodeNavigation && !hasPrevious && hasNext)
          const SizedBox(width: 40),
        if (includeEpisodeNavigation && hasPrevious)
          _PlayerOverlayIconButton(
            tooltip: text.text('上一集'),
            icon: Icons.skip_previous_rounded,
            onPressed: () => unawaited(onPrevious()),
          ),
        if (playFirst && playerUi.showCenterPlayButton) playPause,
        if (playFirst &&
            playerUi.showSeekButtons &&
            playerUi.showCenterPlayButton)
          const SizedBox(width: 4),
        if (playerUi.showSeekButtons)
          _PlayerOverlayIconButton(
            tooltip: text.format('快退 {seconds} 秒', {
              'seconds': playerUi.rewindSeconds,
            }),
            icon: cupertinoReferenceTouch ? null : isWindowsDesktop ? Icons.fast_rewind_rounded : Icons.replay_rounded,
            glyph: cupertinoReferenceTouch
                ? const _PlayerSeekGlyph(backward: true)
                : null,
            onPressed: onRewind,
          ),
        if (!playFirst &&
            !cupertinoReferenceTouch &&
            playerUi.showSeekButtons &&
            showPlay)
          SizedBox(width: isWindowsDesktop ? 10 : 4),
        if (!playFirst && showPlay) playPause,
        if (!playFirst &&
            !cupertinoReferenceTouch &&
            playerUi.showSeekButtons &&
            showPlay)
          SizedBox(width: isWindowsDesktop ? 10 : 4),
        if (playerUi.showSeekButtons)
          _PlayerOverlayIconButton(
            tooltip: text.format('快进 {seconds} 秒', {
              'seconds': playerUi.forwardSeconds,
            }),
            icon: cupertinoReferenceTouch ? null : isWindowsDesktop ? Icons.fast_forward_rounded : Icons.forward_rounded,
            glyph: cupertinoReferenceTouch
                ? const _PlayerSeekGlyph(backward: false)
                : null,
            onPressed: onForward,
          ),
        if (includeEpisodeNavigation && hasNext)
          _PlayerOverlayIconButton(
            tooltip: text.text('下一集'),
            icon: Icons.skip_next_rounded,
            onPressed: () => unawaited(onNext()),
          ),
        if (isWindowsDesktop && includeEpisodeNavigation && hasPrevious && !hasNext)
          const SizedBox(width: 40),
      ],
    );
  }

  Widget _buildUtilityControls(
    BuildContext context, {
    required bool wide,
    required bool touchLayout,
    required bool touchSideRails,
    bool referenceTouch = false,
    bool includeQueue = true,
    bool includeMediaInfoIcon = true,
    bool inlineVolume = false,
  }) {
    final text = context.l10n;
    final windows = isWindowsDesktop;
    if (referenceTouch) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isLocalPlayback &&
              (supportsOtherSources || mediaSources.length > 1))
            _PlayerOverlayIconButton(
              tooltip: text.text('版本与其他服务器资源'),
              icon: Icons.arrow_circle_right_outlined,
              onPressed: onShowOtherSources,
            ),
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('倍速'),
              icon: Icons.timer_outlined,
              onPressed: () => _showTouchSpeedMenu(anchorContext),
            ),
          ),
          if (hasQueue && includeQueue)
            _PlayerOverlayIconButton(
              tooltip: text.text('选集'),
              icon: Icons.format_list_bulleted_rounded,
              onPressed: () => unawaited(onShowQueue()),
            ),
          if (audioTracks.isNotEmpty)
            _PlayerOverlayIconButton(
              tooltip: text.text('音轨'),
              icon: Icons.graphic_eq_rounded,
              onPressed: () => _showTrackPicker(
                context,
                icon: Icons.graphic_eq_rounded,
                title: text.text('音轨'),
                currentTracks: currentAudioTracks,
                allowNone: false,
                onSelect: onSelectAudio,
              ),
            ),
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('音轨与字幕'),
              icon: subtitleTracks.any((track) => track.selected)
                  ? Icons.closed_caption_rounded
                  : Icons.closed_caption_outlined,
              onPressed: () => _showTouchSubtitleMenu(anchorContext),
            ),
          ),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (supportsVolume && inlineVolume) ...[
          _PlayerOverlayIconButton(
            tooltip: text.text(volume <= 0 ? '取消静音' : '静音'),
            icon: volume <= 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            onPressed: onToggleMute,
          ),
          SizedBox(
            width: 104,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: volume.clamp(0.0, 100.0),
                max: 100,
                activeColor: Colors.white,
                inactiveColor: Colors.white38,
                onChanged: onSetVolume,
              ),
            ),
          ),
        ] else if (supportsVolume)
          _WindowsPlayerVolumeButton(
            volume: volume,
            onChanged: onSetVolume,
            onToggleMute: onToggleMute,
            onOpenChanged: onPanelVisibilityChanged,
          ),
        if (windows)
          _WindowsPlayerSpeedButton(
            speed: speed,
            onChanged: onSetSpeed,
            onOpenChanged: onPanelVisibilityChanged,
          ),
        if (touchLayout || hasDanmaku || hasDanmuApiEndpoints || canLoadEmbyDanmaku)
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: text.text('弹幕'),
              glyph: _PlayerDanmakuGlyph(enabled: danmakuVisible),
              selected: danmakuVisible,
              onPressed: () => unawaited(
                touchLayout
                    ? _showTouchDanmakuMenu(anchorContext)
                    : _showDanmakuPanel(context),
              ),
            ),
          ),
        if (hasTimeline)
          _PlayerOverlayIconButton(
            tooltip: text.text('搜索字幕和弹幕'),
            icon: Icons.manage_search_outlined,
            onPressed: () => unawaited(onShowTimeline()),
          ),
        if (!windows && !touchLayout)
          _PlayerOverlayIconButton(
            tooltip: text.text('音轨'),
            icon: Icons.audiotrack_rounded,
            muted: audioTracks.isEmpty,
            onPressed: audioTracks.isEmpty
                ? null
                : () => _showTrackPicker(
                    context,
                    icon: Icons.audiotrack_rounded,
                    title: text.text('音轨'),
                    currentTracks: currentAudioTracks,
                    allowNone: false,
                    onSelect: onSelectAudio,
                  ),
          ),
        if (windows)
          _WindowsPlayerTracksButton(
            trackRevision: trackRevision,
            currentAudioTracks: currentAudioTracks,
            currentSubtitleTracks: currentSubtitleTracks,
            onSelectAudio: onSelectAudio,
            onSelectSubtitle: onSelectSubtitle,
            onOpenFullSubtitleSettings: () =>
                unawaited(_showSubtitlePanel(context)),
            onOpenChanged: onPanelVisibilityChanged,
          )
        else
          Builder(
            builder: (anchorContext) => _PlayerOverlayIconButton(
              tooltip: touchLayout ? text.text('音轨与字幕') : text.text('字幕'),
              icon: subtitleTracks.any((track) => track.selected)
                  ? Icons.closed_caption_rounded
                  : Icons.closed_caption_outlined,
              selected: subtitleTracks.any((track) => track.selected),
              onPressed: () => touchLayout && !isTv
                  ? _showTouchSubtitleMenu(anchorContext)
                  : _showSubtitlePanel(context),
            ),
          ),
        if (hasQueue)
          _PlayerOverlayIconButton(
            tooltip: text.text('选集'),
            icon: Icons.playlist_play_rounded,
            onPressed: windows && onOpenWindowsQueueDrawer != null
                ? onOpenWindowsQueueDrawer
                : () => unawaited(onShowQueue()),
          ),
        if (windows && includeMediaInfoIcon)
          _WindowsPlayerMediaInfoButton(
            currentSnapshot:
                currentInspectorSnapshot ?? () => inspectorSnapshot,
            currentSpeed: () => speed,
            clock: clock,
            statisticsVisible: () => playbackStatisticsVisible,
            onToggleStatisticsOverlay: onTogglePlaybackStatistics,
            onOpenChanged: onPanelVisibilityChanged,
          ),
        if (windows && supportsPip)
          _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-pip-button'),
            tooltip: text.text(desktopPictureInPicture ? '退出画中画' : '小窗播放'),
            icon: Icons.picture_in_picture_alt_outlined,
            selected: desktopPictureInPicture,
            onPressed: onPip,
          ),
        if (wide && !windows)
          _PlayerOverlayIconButton(
            tooltip: text.text('画面比例'),
            icon: Icons.aspect_ratio_rounded,
            onPressed: () => touchLayout
                ? _showTouchAspectOverlay(context)
                : _showResizeModePicker(context),
          ),
        if (supportsWindowFullscreen && !windows)
          _PlayerOverlayIconButton(
            tooltip: text.text(windowFullscreen ? '退出全屏' : '全屏'),
            icon: windowFullscreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            onPressed: onToggleWindowFullscreen,
          ),
        if (windows && onToggleWindowsSideDrawer != null)
          _PlayerOverlayIconButton(
            key: const ValueKey('windows-player-side-drawer-button'),
            tooltip: text.text('实时调节面板'),
            icon: Icons.tune_rounded,
            selected: windowsSideDrawerOpen,
            onPressed: onToggleWindowsSideDrawer,
          ),
        if (!touchLayout)
          _buildMoreMenuButton(
            context,
            wide: wide,
            touchLayout: false,
            touchSideRails: false,
            icon: Icons.more_vert_rounded,
          ),
        if (windows && supportsWindowFullscreen)
          _PlayerOverlayIconButton(
            tooltip: text.text(windowFullscreen ? '退出全屏' : '全屏'),
            icon: windowFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
            onPressed: onToggleWindowFullscreen,
          ),
      ],
    );
  }

  Widget _buildMoreMenuButton(
    BuildContext context, {
    required bool wide,
    required bool touchLayout,
    required bool touchSideRails,
    required IconData icon,
  }) {
    final text = context.l10n;
    final windows = isWindowsDesktop;
    return Builder(
      builder: (anchorContext) {
        final menu = CoveMenuButton(
          actions: _moreActions(
            anchorContext,
            supportsAnime4k: supportsAnime4k,
            anime4kPlan: anime4kPlan,
            onApplyAnime4kPlan: onApplyAnime4kPlan,
            onRuntimeAnime4kFailure: onRuntimeAnime4kFailure,
            includeEpisodeNavigation:
                touchLayout &&
                (!touchSideRails ||
                    CoveDesignSystemScope.of(context) ==
                        CoveInterfaceStyle.cupertino),
            includeAudio: windows,
            includeSpeed:
                windows ||
                (touchLayout && !touchSideRails) ||
                (!touchLayout && !wide),
            includeResizeMode: windows || (!touchLayout && !wide),
            includeControlsLock: !touchSideRails,
            includeFrameExport: !touchSideRails,
            includeOrientationLock: !touchLayout,
            supportsCast: supportsCast,
            onCast: onCast,
          ),
          builder: (context, open, isOpen) => _PlayerOverlayIconButton(
            tooltip: text.text('更多'),
            icon: icon,
            selected: isOpen,
            size: touchLayout ? 40 : (windows ? 40 : 44),
            surface: !touchLayout && !windows,
            onPressed: open,
          ),
          onOpenChanged: onPanelVisibilityChanged,
        );
        if (!touchLayout || defaultTargetPlatform != TargetPlatform.android) {
          return menu;
        }
        return CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: Theme(
            data: Theme.of(context).copyWith(
              colorScheme: Theme.of(context).colorScheme.copyWith(
                surfaceContainerHigh: const Color(0xFF1D1D20),
                onSurface: Colors.white,
                onSurfaceVariant: Colors.white70,
              ),
            ),
            child: menu,
          ),
        );
      },
    );
  }

  Widget _buildTimeline(BuildContext context, {bool referenceTouch = false}) {
    if (defaultTargetPlatform == TargetPlatform.android && !isTv) {
      return _buildTouchTimeline(context);
    }
    const trackHeight = 3.5;
    final windows = isWindowsDesktop;
    final text = context.l10n;
    final currentLabel = clock(Duration(milliseconds: position.round()));
    final totalLabel = maximum > 0
        ? clock(Duration(milliseconds: maximum.round()))
        : text.text('总时长未知');
    final timeStyle = TextStyle(
      color: windows ? Colors.white.withValues(alpha: 0.90) : Colors.white,
      fontSize: referenceTouch ? 10 : 12,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Row(
      children: [
        SizedBox(
          width: referenceTouch ? 32 : 50,
          child: Text(currentLabel, style: timeStyle),
        ),
        Expanded(
          child: maximum > 0
              ? Semantics(
                  label: text.text('播放进度'),
                  value: '$currentLabel / $totalLabel',
                  child: windows
                      ? _WindowsPlayerInteractiveTimeline(
                          position: position,
                          maximum: maximum,
                          bufferedPosition: bufferedPosition,
                          canSeek: canSeek,
                          clock: clock,
                          danmakuHeatmap: danmakuHeatmap,
                          danmakuHeatmapStyle: preferences
                              .playerUiPreferences
                              .danmakuHeatmapStyle,
                          timelineChapters: timelineChapters,
                          onSeekStart: onSeekStart,
                          onSeekChanged: onSeekChanged,
                          onSeekEnd: onSeekEnd,
                          onSelectTimelinePosition: onSelectTimelinePosition,
                          onLoadHoverThumbnail: onLoadHoverThumbnail,
                        )
                      : SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: trackHeight,
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white.withValues(alpha: 0.22),
                      secondaryActiveTrackColor:
                          Colors.white.withValues(alpha: 0.36),
                      thumbColor: Colors.white,
                      thumbShape: RoundSliderThumbShape(
                        enabledThumbRadius: referenceTouch ? 2 : 6,
                      ),
                      overlayColor: Colors.white24,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 16,
                      ),
                    ),
                    child: SizedBox(
                      height: referenceTouch ? 28 : null,
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          if (danmakuHeatmap.isNotEmpty)
                            Positioned.fill(
                              left: 12,
                              right: 12,
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _DanmakuHeatmapPainter(
                                    values: danmakuHeatmap,
                                    trackHeight: trackHeight,
                                    style: preferences
                                        .playerUiPreferences
                                        .danmakuHeatmapStyle,
                                  ),
                                ),
                              ),
                            ),
                          Focus(
                            onKeyEvent: isTv ? onTvTimelineKey : null,
                            onFocusChange: isTv
                                ? onTvTimelineFocusChange
                                : null,
                            child: Slider(
                              value: position,
                              max: maximum,
                              secondaryTrackValue: bufferedPosition,
                              onChangeStart: canSeek && !isTv
                                  ? (_) => onSeekStart()
                                  : null,
                              onChanged: canSeek && !isTv
                                  ? onSeekChanged
                                  : null,
                              onChangeEnd: canSeek && !isTv ? onSeekEnd : null,
                            ),
                          ),
                          if (timelineChapters.isNotEmpty)
                            Positioned.fill(
                              child: _TimelineChapterMarkers(
                                chapters: timelineChapters,
                                position: position,
                                maximum: maximum,
                                onSelect: onSelectTimelinePosition,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              : Semantics(
                  label: text.text('播放进度'),
                  value: text.text('总时长未知，正在加载'),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: LinearProgressIndicator(
                      color: Colors.white70,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
        ),
        SizedBox(
          width: referenceTouch ? 32 : 50,
          child: Text(
            totalLabel,
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: timeStyle,
          ),
        ),
      ],
    );
  }

  Widget _buildTouchTimeline(BuildContext context) {
    const trackHeight = 4.0;
    final text = context.l10n;
    final currentLabel = clock(Duration(milliseconds: position.round()));
    final totalLabel = maximum > 0
        ? clock(Duration(milliseconds: maximum.round()))
        : text.text('总时长未知');
    final timeStyle = CoveTextStyle.footnote.of(context).copyWith(
      color: Colors.white,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final motionDuration = CoveMotion.duration(
      context,
      standard: const Duration(milliseconds: 600),
      reduced: Duration.zero,
    );
    final animate =
        motionDuration != Duration.zero && visible && playing && !seeking;
    return Row(
      children: [
        _PlayerTouchTimeLabel(
          label: currentLabel,
          style: timeStyle,
          animate: animate,
        ),
        const SizedBox(width: 4),
        Expanded(
          child: maximum > 0
              ? Semantics(
                  label: text.text('播放进度'),
                  value: '$currentLabel / $totalLabel',
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: trackHeight,
                      trackShape: const _PlayerTouchTimelineTrackShape(),
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white24,
                      secondaryActiveTrackColor: Colors.white38,
                      disabledActiveTrackColor: Colors.white70,
                      disabledInactiveTrackColor: Colors.white24,
                      disabledSecondaryActiveTrackColor: Colors.white38,
                      thumbShape: SliderComponentShape.noThumb,
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 16,
                      ),
                      overlayColor: Colors.white24,
                    ),
                    child: SizedBox(
                      height: 44,
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          if (danmakuHeatmap.isNotEmpty)
                            Positioned.fill(
                              left: 4,
                              right: 4,
                              child: IgnorePointer(
                                child: CustomPaint(
                                  painter: _DanmakuHeatmapPainter(
                                    values: danmakuHeatmap,
                                    trackHeight: trackHeight,
                                    style: preferences
                                        .playerUiPreferences
                                        .danmakuHeatmapStyle,
                                  ),
                                ),
                              ),
                            ),
                          _PlayerTouchSlider(
                            position: position,
                            maximum: maximum,
                            bufferedPosition: bufferedPosition,
                            speed: speed,
                            animate: animate,
                            duration: motionDuration,
                            onSeekStart: canSeek ? onSeekStart : null,
                            onSeekChanged: canSeek ? onSeekChanged : null,
                            onSeekEnd: canSeek ? onSeekEnd : null,
                          ),
                          if (timelineChapters.isNotEmpty)
                            Positioned.fill(
                              left: 4,
                              right: 4,
                              child: _TimelineChapterMarkers(
                                chapters: timelineChapters,
                                position: position,
                                maximum: maximum,
                                onSelect: onSelectTimelinePosition,
                                neutral: true,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                )
              : Semantics(
                  label: text.text('播放进度'),
                  value: text.text('总时长未知，正在加载'),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: LinearProgressIndicator(
                      color: Colors.white70,
                      backgroundColor: Colors.white24,
                    ),
                  ),
                ),
        ),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: (MediaQuery.sizeOf(context).width * .22).clamp(
              56.0,
              120.0,
            ),
          ),
          child: Text(
            totalLabel,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            textAlign: TextAlign.end,
            style: timeStyle,
          ),
        ),
      ],
    );
  }

  String _speedLabel(double value) =>
      '${value == value.roundToDouble() ? value.toStringAsFixed(0) : value}x';

  Future<T> _withControlPanel<T>(Future<T> Function() showPanel) async {
    onPanelVisibilityChanged(true);
    try {
      return await showPanel();
    } finally {
      onPanelVisibilityChanged(false);
    }
  }
}

class _PlayerTouchTimeLabel extends StatelessWidget {
  const _PlayerTouchTimeLabel({
    required this.label,
    required this.style,
    required this.animate,
  });

  final String label;
  final TextStyle style;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < label.length; index++)
              if (!animate || label[index] == ':')
                Text(label[index], style: style)
              else
                ClipRect(
                  key: ValueKey(index - label.length),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOutCubic,
                    transitionBuilder: (child, animation) {
                      final incoming = child.key == ValueKey(label[index]);
                      return FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: Offset(0, incoming ? .55 : -.55),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      );
                    },
                    child: Text(
                      label[index],
                      key: ValueKey(label[index]),
                      style: style,
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _PlayerTouchSlider extends StatefulWidget {
  const _PlayerTouchSlider({
    required this.position,
    required this.maximum,
    required this.bufferedPosition,
    required this.speed,
    required this.animate,
    required this.duration,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
  });

  final double position;
  final double maximum;
  final double bufferedPosition;
  final double speed;
  final bool animate;
  final Duration duration;
  final VoidCallback? onSeekStart;
  final ValueChanged<double>? onSeekChanged;
  final ValueChanged<double>? onSeekEnd;

  @override
  State<_PlayerTouchSlider> createState() => _PlayerTouchSliderState();
}

class _PlayerTouchSliderState extends State<_PlayerTouchSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Tween<double> _positionTween;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _positionTween = Tween(begin: widget.position, end: widget.position);
  }

  @override
  void didUpdateWidget(covariant _PlayerTouchSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    final delta = widget.position - oldWidget.position;
    final smooth =
        widget.animate &&
        oldWidget.animate &&
        widget.maximum == oldWidget.maximum &&
        widget.speed > 0 &&
        delta > 0 &&
        delta <= 1500 * math.max(1, widget.speed);
    if (delta == 0 && widget.animate && widget.maximum == oldWidget.maximum) {
      return;
    }
    final current = _positionTween.evaluate(_controller);
    _controller.stop();
    _positionTween = Tween(
      begin: smooth ? current : widget.position,
      end: widget.position,
    );
    if (smooth) {
      // 播放器上报频率不同，按位置变化和倍速估算此次推进的时间。
      _controller.duration = Duration(
        milliseconds: (delta / widget.speed).round().clamp(
          16,
          widget.duration.inMilliseconds,
        ),
      );
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Slider(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        value: _positionTween
            .evaluate(_controller)
            .clamp(0.0, widget.maximum)
            .toDouble(),
        max: widget.maximum,
        secondaryTrackValue: widget.bufferedPosition,
        onChangeStart: widget.onSeekStart == null
            ? null
            : (_) => widget.onSeekStart!(),
        onChanged: widget.onSeekChanged,
        onChangeEnd: widget.onSeekEnd,
      ),
    );
  }
}

class _PlayerTouchTimelineTrackShape extends SliderTrackShape
    with BaseSliderTrackShape {
  const _PlayerTouchTimelineTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    if (track.isEmpty) return;

    final canvas = context.canvas;
    final isLtr = textDirection == TextDirection.ltr;
    final paint = Paint();
    void drawTrack(Rect rect, Color color) {
      if (rect.isEmpty) return;
      canvas.drawRSuperellipse(
        CoveRadius.full.toRSuperellipse(rect),
        paint..color = color,
      );
    }

    Rect progressRect(double end) => Rect.fromLTRB(
      isLtr ? track.left : end,
      track.top,
      isLtr ? end : track.right,
      track.bottom,
    );

    drawTrack(
      track,
      Color.lerp(
        sliderTheme.disabledInactiveTrackColor,
        sliderTheme.inactiveTrackColor,
        enableAnimation.value,
      )!,
    );
    if (secondaryOffset != null &&
        (isLtr
            ? secondaryOffset.dx > thumbCenter.dx
            : secondaryOffset.dx < thumbCenter.dx)) {
      drawTrack(
        progressRect(secondaryOffset.dx),
        Color.lerp(
          sliderTheme.disabledSecondaryActiveTrackColor,
          sliderTheme.secondaryActiveTrackColor,
          enableAnimation.value,
        )!,
      );
    }
    drawTrack(
      progressRect(thumbCenter.dx),
      Color.lerp(
        sliderTheme.disabledActiveTrackColor,
        sliderTheme.activeTrackColor,
        enableAnimation.value,
      )!,
    );
  }
}

class _DanmakuHeatmapPainter extends CustomPainter {
  const _DanmakuHeatmapPainter({
    required this.values,
    required this.style,
    required this.trackHeight,
  });

  final List<double> values;
  final DanmakuHeatmapStyle style;
  final double trackHeight;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    final baseline = (size.height - trackHeight) / 2;
    final chartHeight = math.min(12.0, baseline);
    if (style == DanmakuHeatmapStyle.bars) {
      final width = size.width / values.length;
      final paint = Paint()..color = Colors.white.withValues(alpha: .22);
      for (var index = 0; index < values.length; index++) {
        final height = values[index].clamp(0, 1) * chartHeight;
        canvas.drawRect(
          Rect.fromLTWH(
            index * width,
            baseline - height,
            width * .85,
            height,
          ),
          paint,
        );
      }
      return;
    }
    final firstY = baseline - values.first.clamp(0, 1) * chartHeight;
    final path = Path()
      ..moveTo(0, style == DanmakuHeatmapStyle.area ? baseline : firstY);
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final y = baseline - values[index].clamp(0, 1) * chartHeight;
      if (style == DanmakuHeatmapStyle.line && index > 0) {
        final previousX = size.width * (index - 1) / (values.length - 1);
        final previousY =
            baseline - values[index - 1].clamp(0, 1) * chartHeight;
        final controlOffset = (x - previousX) / 3;
        path.cubicTo(
          previousX + controlOffset,
          previousY,
          x - controlOffset,
          y,
          x,
          y,
        );
      } else {
        path.lineTo(x, y);
      }
    }
    if (style == DanmakuHeatmapStyle.area) {
      path
        ..lineTo(size.width, baseline)
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white.withValues(
          alpha: style == DanmakuHeatmapStyle.area ? .16 : .5,
        )
        ..style = style == DanmakuHeatmapStyle.area
            ? PaintingStyle.fill
            : PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _DanmakuHeatmapPainter oldDelegate) =>
      !identical(values, oldDelegate.values) ||
      style != oldDelegate.style ||
      trackHeight != oldDelegate.trackHeight;
}
