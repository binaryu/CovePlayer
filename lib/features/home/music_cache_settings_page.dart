import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../player/offline_download.dart';

class MusicCacheSettingsPage extends StatefulWidget {
  const MusicCacheSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  State<MusicCacheSettingsPage> createState() => _MusicCacheSettingsPageState();
}

class _MusicCacheSettingsPageState extends State<MusicCacheSettingsPage> {
  late Future<List<OfflineDownload>> _downloads = _load();
  StreamSubscription<OfflineDownload>? _subscription;
  var _busy = false;

  Future<List<OfflineDownload>> _load() async => (await OfflineDownloads.list())
      .where((item) => OfflineDownloads.isMusicCacheId(item.id))
      .toList();

  @override
  void initState() {
    super.initState();
    _subscription = OfflineDownloads.changes.listen((download) {
      if (OfflineDownloads.isMusicCacheId(download.id) && mounted) {
        setState(() => _downloads = _load());
      }
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _configure({bool? enabled, MusicCacheSize? size}) async {
    if (_busy) return;
    final previousEnabled = widget.preferences.musicCacheEnabled;
    final previousSize = widget.preferences.musicCacheSize;
    setState(() => _busy = true);
    try {
      await OfflineDownloads.configureMusicCache(
        enabled: enabled ?? previousEnabled,
        size: size ?? previousSize,
      );
      if (enabled != null) {
        await widget.preferences.setMusicCacheEnabled(enabled);
      }
      if (size != null) {
        await widget.preferences.setMusicCacheSize(size);
      }
      if (mounted) setState(() => _downloads = _load());
    } on Object {
      try {
        await OfflineDownloads.configureMusicCache(
          enabled: previousEnabled,
          size: previousSize,
        );
      } on Object {
        if (mounted) {
          showCoveFeedback(
            context,
            context.l10n.text('无法恢复音乐缓存设置'),
            severity: CoveFeedbackSeverity.error,
          );
        }
        return;
      }
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('无法更新音乐缓存设置'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clear() async {
    if (_busy) return;
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('清空已存歌曲'),
      message: context.l10n.text('将删除边听边存的歌曲，不影响手动离线下载。'),
      confirmLabel: context.l10n.text('清空'),
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      for (final download in await _load()) {
        await OfflineDownloads.remove(download.id);
      }
      if (mounted) {
        setState(() => _downloads = _load());
        showCoveFeedback(
          context,
          context.l10n.text('已清空歌曲缓存'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        showCoveFeedback(
          context,
          context.l10n.text('清空歌曲缓存失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.preferences,
    builder: (context, _) => CoveSettingsPage(
      title: context.l10n.text('边听边存'),
      children: [
        CoveSettingsSection(
          children: [
            CoveSettingsSwitchTile(
              icon: Icons.music_note_outlined,
              title: context.l10n.text('边听边存'),
              value: widget.preferences.musicCacheEnabled,
              enabled: !_busy,
              onChanged: (enabled) => _configure(enabled: enabled),
            ),
            CoveSettingsChoiceTile<MusicCacheSize>(
              icon: Icons.sd_storage_outlined,
              title: context.l10n.text('歌曲缓存容量上限'),
              description: context.l10n.text('超过上限时删除最早保存的完整歌曲'),
              value: widget.preferences.musicCacheSize,
              choices: const [
                CoveSettingsChoice(value: MusicCacheSize.mb256, label: '256 MB'),
                CoveSettingsChoice(value: MusicCacheSize.mb512, label: '512 MB'),
                CoveSettingsChoice(value: MusicCacheSize.gb1, label: '1 GB'),
                CoveSettingsChoice(value: MusicCacheSize.gb2, label: '2 GB'),
              ],
              onSelected: (size) => _configure(size: size),
            ),
            FutureBuilder<List<OfflineDownload>>(
              future: _downloads,
              builder: (context, snapshot) {
                final downloads = snapshot.data;
                final used = downloads?.fold<int>(
                  0,
                  (total, item) => total + item.bytesDownloaded,
                );
                final completed = downloads
                    ?.where((item) => item.isDownloaded)
                    .length;
                return CoveSettingsTile(
                  icon: Icons.library_music_outlined,
                  title: context.l10n.text('已存歌曲'),
                  description: snapshot.hasError
                      ? context.l10n.text('无法读取歌曲缓存')
                      : downloads == null
                      ? context.l10n.text('正在统计…')
                      : '${completed ?? 0} 首 · ${((used ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB',
                );
              },
            ),
            CoveSettingsTile(
              icon: Icons.delete_sweep_outlined,
              title: context.l10n.text('清空已存歌曲'),
              enabled: !_busy,
              onTap: _clear,
            ),
          ],
        ),
      ],
    ),
  );
}
