import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/cupertino.dart' as cupertino;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_modal.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';
import '../../core/storage/webdav_auto_sync_coordinator.dart';
import '../../core/storage/webdav_backup_service.dart';
import '../../core/storage/webdav_sync_service.dart';
import '../library/local_media_state_store.dart';
import '../servers/server.dart';
import '../servers/session_controller.dart';
import '../../player/platform_channel_contract.dart';

enum _BackupMode { local, webDav }

const _localConfigurationTypeGroup = XTypeGroup(
  label: 'CovePlayer preferences',
  extensions: ['json'],
  mimeTypes: ['application/json'],
  webWildCards: ['.json', 'application/json'],
);

class WebDavBackupPage extends StatefulWidget {
  const WebDavBackupPage({
    super.key,
    required this.preferences,
    required this.sessionController,
  });

  final AppPreferences preferences;
  final SessionController sessionController;

  @override
  State<WebDavBackupPage> createState() => _WebDavBackupPageState();
}

class _WebDavBackupPageState extends State<WebDavBackupPage> {
  final _service = WebDavBackupService();
  final _formKey = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _userName = TextEditingController();
  final _password = TextEditingController();
  final _remotePath = TextEditingController(
    text: WebDavConfiguration.defaultRemoteDirectoryName,
  );
  var _mode = _BackupMode.local;
  var _busy = false;
  var _testingConnection = false;
  var _latestOnly = false;
  Set<WebDavBackupSection> _sections = {
    WebDavBackupSection.appPreferences,
    WebDavBackupSection.danmaku,
    WebDavBackupSection.serverSessions,
    WebDavBackupSection.playbackHistory,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final configuration = await _service.readConfiguration();
      final latestOnly = await _service.readLatestOnly();
      final sections = await _service.readBackupSections();
      if (!mounted) return;
      setState(() {
        _url.text = configuration.url;
        _userName.text = configuration.userName;
        _password.text = configuration.password;
        _remotePath.text = configuration.remotePath;
        _latestOnly = latestOnly;
        _sections = sections;
      });
    } on Object {
      if (mounted) {
        _showMessage(
          context.l10n.text('无法读取 WebDAV 配置'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    }
  }

  WebDavConfiguration _configuration() => WebDavConfiguration(
    url: _url.text,
    userName: _userName.text,
    password: _password.text,
    remotePath: _remotePath.text,
  );

  Future<T?> _run<T>(
    Future<T> Function(WebDavConfiguration configuration) action,
  ) async {
    if (!_formKey.currentState!.validate()) {
      _showMessage(
        context.l10n.text('请检查 WebDAV 配置'),
        severity: CoveFeedbackSeverity.error,
      );
      return null;
    }
    final l10n = context.l10n;
    final configuration = _configuration();
    setState(() => _busy = true);
    try {
      await _service.saveConfiguration(configuration);
      return await action(configuration);
    } on WebDavBackupException catch (error) {
      _showMessage(
        _localizedBackupError(l10n, error.message),
        severity: CoveFeedbackSeverity.error,
      );
      return null;
    } catch (error) {
      _showMessage(
        l10n.text('WebDAV 操作失败，请稍后重试'),
        severity: CoveFeedbackSeverity.error,
      );
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _testConnection() async {
    final l10n = context.l10n;
    setState(() => _testingConnection = true);
    final connected = await _run((configuration) async {
      await _service.testConnection(configuration);
      return true;
    });
    if (!mounted) return;
    setState(() => _testingConnection = false);
    if (connected == true) {
      _showMessage(l10n.text('连接成功'), severity: CoveFeedbackSeverity.success);
    }
  }

  Future<void> _backup() async {
    final sections = Set<WebDavBackupSection>.of(_sections);
    final includeSessions = sections.contains(
      WebDavBackupSection.serverSessions,
    );
    final l10n = context.l10n;
    final uploaded = await _run((configuration) async {
      final backup = await _service.encryptBackup(
        _service.buildBackup(
          preferences: widget.preferences,
          servers: widget.sessionController.servers,
          includeLoginSessions: includeSessions,
          sections: sections,
          serverPlaybackHistory:
              sections.contains(WebDavBackupSection.playbackHistory)
              ? await LocalMediaStateStore.shared.exportServerPlaybackHistory()
              : null,
          traktAccount: sections.contains(WebDavBackupSection.traktAccount)
              ? await widget.preferences.trakt.exportBackupJson()
              : null,
        ),
        configuration.password,
      );
      if (_latestOnly) {
        await _service.uploadLatestOnly(configuration, backup);
      } else {
        await _service.uploadWithHistory(configuration, backup);
      }
      return true;
    });
    if (!mounted) return;
    if (uploaded == true) {
      _showMessage(l10n.text('备份已上传'), severity: CoveFeedbackSeverity.success);
    }
  }

  Future<void> _selectBackupSections() async {
    final selected = Set<WebDavBackupSection>.of(_sections);
    final result = await showCoveDialog<Set<WebDavBackupSection>>(
      context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => CoveDialog(
          title: const Text('备份内容'),
          content: SizedBox(
            width: 480,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 370),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (section, label, description) in const [
                    (WebDavBackupSection.appPreferences, '应用偏好', '界面、播放、字幕等设置；字体文件和应用图标需在目标设备重新设置'),
                    (WebDavBackupSection.danmaku, '弹幕设置', '弹幕源、过滤与匹配记忆'),
                    (WebDavBackupSection.serverSessions, '服务器会话', '服务器地址与登录授权'),
                    (
                      WebDavBackupSection.playbackHistory,
                      '服务器观看记录',
                      '本机保存的服务器播放历史',
                    ),
                    (
                      WebDavBackupSection.networkProxy,
                      '网络代理',
                      '代理路由和认证凭据；仅写入加密的 WebDAV 备份',
                    ),
                    (
                      WebDavBackupSection.aiSubtitleService,
                      'AI 字幕服务',
                      '翻译、语音识别设置和 API 密钥；仅写入加密备份',
                    ),
                    (
                      WebDavBackupSection.traktAccount,
                      'Trakt 账号与关注',
                      'OAuth 授权、关注与待同步记录；旧令牌可能需要重新登录',
                    ),
                  ])
                    CoveSettingsSwitchTile(
                      icon: switch (section) {
                        WebDavBackupSection.appPreferences =>
                          Icons.tune_outlined,
                        WebDavBackupSection.danmaku => Icons.subtitles_outlined,
                        WebDavBackupSection.serverSessions =>
                          Icons.dns_outlined,
                        WebDavBackupSection.playbackHistory =>
                          Icons.history_outlined,
                        WebDavBackupSection.networkProxy => Icons.lan_outlined,
                        WebDavBackupSection.aiSubtitleService =>
                          Icons.auto_awesome_outlined,
                        WebDavBackupSection.traktAccount =>
                          Icons.account_circle_outlined,
                      },
                      title: label,
                      subtitle: description,
                      value: selected.contains(section),
                      onChanged: (value) => update(() {
                        if (value) {
                          selected.add(section);
                        } else {
                          selected.remove(section);
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: '保存',
              tone: CoveButtonTone.filled,
              onPressed: () {
                if (selected.isEmpty) {
                  showCoveFeedback(dialogContext, '至少选择一项备份内容');
                  return;
                }
                Navigator.pop(dialogContext, selected);
              },
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    try {
      await _service.setBackupSections(result);
      if (mounted) setState(() => _sections = result);
    } on Object {
      if (mounted) {
        _showMessage('无法保存备份内容范围', severity: CoveFeedbackSeverity.error);
      }
    }
  }

  Future<String?> _requestPreviousBackupPassword() async {
    final password = TextEditingController();
    try {
      return await showCoveDialog<String>(
        context,
        builder: (dialogContext) => CoveDialog(
          title: const Text('输入原备份密码'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('当前 WebDAV 密码无法解锁此备份。请输入备份时的 WebDAV 密码。'),
              const SizedBox(height: 12),
              CoveTextField(
                controller: password,
                obscureText: true,
                label: '原密码或旧备份口令',
              ),
            ],
          ),
          actions: [
            CoveDialogAction(
              label: '取消',
              onPressed: () => Navigator.pop(dialogContext),
            ),
            CoveDialogAction(
              label: '解锁备份',
              tone: CoveButtonTone.filled,
              onPressed: () {
                final value = password.text;
                if (value.isEmpty) {
                  showCoveFeedback(
                    dialogContext,
                    '请输入原密码或旧备份口令',
                    severity: CoveFeedbackSeverity.warning,
                  );
                  return;
                }
                Navigator.pop(dialogContext, value);
              },
            ),
          ],
        ),
      );
    } finally {
      password.dispose();
    }
  }

  Future<Map<String, dynamic>?> _decodeRemoteBackup(
    Map<String, dynamic> backup,
    WebDavConfiguration configuration,
  ) async {
    if (!_service.isEncryptedBackup(backup)) {
      throw const WebDavBackupException('仅支持加密的 WebDAV 备份');
    }
    if (configuration.password.isNotEmpty) {
      try {
        return await _service.decodeBackup(
          backup,
          passphrase: configuration.password,
        );
      } on WebDavBackupAuthenticationException {
        if (!mounted) return null;
      }
    }
    final previousPassword = await _requestPreviousBackupPassword();
    if (previousPassword == null || !mounted) return null;
    return _service.decodeBackup(backup, passphrase: previousPassword);
  }

  Future<void> _sync() async {
    final l10n = context.l10n;
    final result = await _run<WebDavSyncResult?>(_performInteractiveSync);
    if (result == null || !mounted) return;
    switch (result.status) {
      case WebDavSyncStatus.synchronized:
        _showMessage(
          l10n.text('偏好已同步'),
          severity: CoveFeedbackSeverity.success,
        );
      case WebDavSyncStatus.unchanged:
        _showMessage(
          l10n.text('云端与本机偏好已一致'),
          severity: CoveFeedbackSeverity.success,
        );
      case WebDavSyncStatus.localChangesPreserved:
        _showMessage(
          l10n.text('同步期间偏好发生变化，已保留本机修改，请再次同步'),
          severity: CoveFeedbackSeverity.info,
        );
      case WebDavSyncStatus.requiresInitialChoice:
      case WebDavSyncStatus.conflicts:
        break;
    }
  }

  Future<WebDavSyncResult?> _performInteractiveSync(
    WebDavConfiguration configuration,
  ) async {
    final l10n = context.l10n;
    final autoSync = WebDavAutoSyncScope.of(context);
    WebDavSyncInitialChoice? initialChoice;
    Map<String, WebDavSyncConflictChoice>? conflictChoices;
    while (mounted) {
      final preview = await autoSync.synchronize(
        configuration,
        initialChoice: initialChoice,
        conflictChoices: conflictChoices,
      );
      if (!mounted) return null;
      initialChoice = null;
      conflictChoices = null;
      if (preview.status == WebDavSyncStatus.requiresInitialChoice) {
        final choice = await showCoveChoiceDialog<WebDavSyncInitialChoice>(
          context,
          title: l10n.text('首次同步'),
          subtitle: l10n.text('云端已有偏好，请选择本设备的初始状态。'),
          value: WebDavSyncInitialChoice.cloud,
          presentation: CoveChoicePresentation.adaptiveSheet,
          choices: [
            CoveChoiceOption(
              value: WebDavSyncInitialChoice.cloud,
              label: l10n.text('使用云端偏好'),
              description: l10n.text('将已同步的云端偏好应用到本设备'),
              icon: Icons.cloud_download_outlined,
            ),
            CoveChoiceOption(
              value: WebDavSyncInitialChoice.local,
              label: l10n.text('使用本机偏好'),
              description: l10n.text('以本设备当前偏好建立新的云端基线'),
              icon: Icons.cloud_upload_outlined,
            ),
          ],
        );
        if (choice == null || !mounted) return null;
        initialChoice = choice;
        continue;
      }
      if (preview.status == WebDavSyncStatus.conflicts) {
        final choice = await showCoveChoiceDialog<WebDavSyncConflictChoice>(
          context,
          title: l10n.text('同步冲突'),
          subtitle: l10n.format('本机与云端有 {count} 项偏好冲突。', {
            'count': preview.conflictingKeys.length,
          }),
          value: WebDavSyncConflictChoice.local,
          presentation: CoveChoicePresentation.adaptiveSheet,
          choices: [
            CoveChoiceOption(
              value: WebDavSyncConflictChoice.local,
              label: l10n.text('保留本机偏好'),
              description: l10n.text('冲突项使用本设备当前值'),
              icon: Icons.computer_outlined,
            ),
            CoveChoiceOption(
              value: WebDavSyncConflictChoice.cloud,
              label: l10n.text('使用云端偏好'),
              description: l10n.text('冲突项使用云端当前值'),
              icon: Icons.cloud_outlined,
            ),
          ],
        );
        if (choice == null || !mounted) return null;
        conflictChoices = <String, WebDavSyncConflictChoice>{
          for (final key in preview.conflictingKeys) key: choice,
        };
        continue;
      }
      return preview;
    }
    return null;
  }

  Future<void> _setAutoSync(bool enabled) async {
    final autoSync = WebDavAutoSyncScope.of(context);
    if (!enabled) {
      setState(() => _busy = true);
      try {
        await autoSync.setEnabled(false);
        if (mounted) {
          _showMessage(
            context.l10n.text('自动同步已关闭'),
            severity: CoveFeedbackSeverity.success,
          );
        }
      } on Object {
        if (mounted) {
          _showMessage(
            context.l10n.text('无法保存自动同步设置'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      } finally {
        if (mounted) setState(() => _busy = false);
      }
      return;
    }
    final result = await _run<WebDavSyncResult?>(_performInteractiveSync);
    if (result == null || !mounted) return;
    if (result.status == WebDavSyncStatus.synchronized ||
        result.status == WebDavSyncStatus.unchanged) {
      try {
        await autoSync.setEnabled(true);
        if (mounted) {
          _showMessage(
            context.l10n.text('自动同步已开启'),
            severity: CoveFeedbackSeverity.success,
          );
        }
      } on Object {
        if (mounted) {
          _showMessage(
            context.l10n.text('无法保存自动同步设置'),
            severity: CoveFeedbackSeverity.error,
          );
        }
      }
      return;
    }
    if (result.status == WebDavSyncStatus.localChangesPreserved && mounted) {
      _showMessage(
        context.l10n.text('偏好发生变化，请再次开启自动同步'),
        severity: CoveFeedbackSeverity.info,
      );
    }
  }

  Future<void> _restore() async {
    final l10n = context.l10n;
    final preflight = await _run((configuration) async {
      final backup = await _service.download(configuration);
      if (!mounted) return null;
      final encrypted = _service.isEncryptedBackup(backup);
      final decoded = await _decodeRemoteBackup(backup, configuration);
      if (decoded == null) return null;
      return _service.preflightRestore(
        decoded,
        preferences: widget.preferences,
        wasEncrypted: encrypted,
        validateServerPlaybackHistory:
            ServerPlaybackHistoryStore.validateServerPlaybackHistoryBackup,
      );
    });
    if (preflight == null || !mounted) return;

    await _applyRestorePreflight(preflight, l10n);
  }

  Future<void> _restoreHistory() async {
    final l10n = context.l10n;
    final versions = await _run(
      (configuration) => _service.listBackupVersions(configuration),
    );
    if (versions == null || !mounted) return;
    if (versions.isEmpty) {
      _showMessage(l10n.text('没有可用历史备份'));
      return;
    }
    final selected = await showCoveChoiceDialog<WebDavBackupVersion>(
      context,
      title: l10n.text('选择历史备份'),
      subtitle: l10n.text('选择后将校验备份内容。'),
      value: versions.first,
      presentation: CoveChoicePresentation.adaptiveSheet,
      choices: [
        for (final version in versions)
          CoveChoiceOption(
            value: version,
            label: version.isLatest
                ? l10n.text('最新备份')
                : _backupCreatedAtLabel(version.createdAt!),
            description: version.fileName,
            icon: version.isLatest
                ? Icons.cloud_done_outlined
                : Icons.history_rounded,
          ),
      ],
    );
    if (selected == null || !mounted) return;
    final preflight = await _run((configuration) async {
      final backup = await _service.downloadVersion(configuration, selected);
      if (!mounted) return null;
      final encrypted = _service.isEncryptedBackup(backup);
      final decoded = await _decodeRemoteBackup(backup, configuration);
      if (decoded == null) return null;
      return _service.preflightRestore(
        decoded,
        preferences: widget.preferences,
        wasEncrypted: encrypted,
        validateServerPlaybackHistory:
            ServerPlaybackHistoryStore.validateServerPlaybackHistoryBackup,
      );
    });
    if (preflight == null || !mounted) return;
    await _applyRestorePreflight(preflight, l10n);
  }

  Future<void> _applyRestorePreflight(
    WebDavRestorePreflight preflight,
    CoveLocalizations l10n,
  ) async {
    final hasSessions = preflight.includesLoginSessions;
    final restored = [
      if (preflight.hasPreferences) '应用偏好',
      if (hasSessions) '服务器会话',
      if (preflight.serverPlaybackHistory != null) '服务器观看记录',
      if (preflight.proxyRoutes != null) '网络代理（含认证凭据）',
      if (preflight.aiSubtitleService != null) 'AI 字幕服务（含 API 密钥）',
      if (preflight.traktAccount != null) 'Trakt 授权与关注（旧令牌可能失效）',
    ].join('、');
    final confirmed = await showCoveConfirmationDialog(
      context,
      title: l10n.text('确认恢复'),
      message:
          '将恢复：$restored。未包含的内容保持不变；字体文件和应用图标需在目标设备重新设置。该操作完成后无法从应用内撤销。',
      confirmLabel: l10n.text('恢复'),
      icon: Icons.restore_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    final previousPreferences = widget.preferences.toBackupJson();
    final previousProxyRoutes = widget.preferences
        .exportProxyRoutesBackupJson();
    final previousAiSubtitle = widget.preferences.exportAiSubtitleBackupJson();
    final previousServers = List<Server>.of(widget.sessionController.servers);
    final previousActiveServerId = widget.sessionController.activeServer?.id;
    Map<String, Object?>? previousHistory;
    Map<String, Object?>? previousTrakt;
    var preferencesChanged = false;
    var sessionsChanged = false;
    var historyChanged = false;
    var proxyChanged = false;
    var aiSubtitleChanged = false;
    var traktChanged = false;
    try {
      if (preflight.traktAccount != null) {
        previousTrakt = await widget.preferences.trakt.exportBackupJson();
      }
      if (preflight.serverPlaybackHistory != null) {
        previousHistory = await LocalMediaStateStore.shared
            .exportServerPlaybackHistory();
      }
      if (preflight.hasPreferences) {
        preferencesChanged = true;
        await widget.preferences.restoreSelectedBackupJson(
          preflight.preferences,
        );
      }
      if (preflight.proxyRoutes != null) {
        proxyChanged = true;
        await widget.preferences.restoreProxyRoutesBackupJson(
          preflight.proxyRoutes!,
        );
      }
      if (preflight.aiSubtitleService != null) {
        aiSubtitleChanged = true;
        await widget.preferences.restoreAiSubtitleBackupJson(
          preflight.aiSubtitleService!,
        );
      }
      if (hasSessions) {
        sessionsChanged = true;
        await widget.sessionController.restoreServers(
          preflight.servers,
          activeServerId: previousActiveServerId,
        );
      }
      if (preflight.traktAccount != null) {
        traktChanged = true;
        await widget.preferences.trakt.restoreBackupJson(
          preflight.traktAccount!,
        );
      }
      if (preflight.serverPlaybackHistory != null) {
        historyChanged = true;
        await LocalMediaStateStore.shared.restoreServerPlaybackHistory(
          preflight.serverPlaybackHistory,
        );
      }
      if (!mounted) return;
      _showMessage(l10n.text('备份已恢复'), severity: CoveFeedbackSeverity.success);
    } catch (_) {
      var rollbackSucceeded = true;
      if (historyChanged && previousHistory != null) {
        try {
          await LocalMediaStateStore.shared.restoreServerPlaybackHistory(
            previousHistory,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (traktChanged && previousTrakt != null) {
        try {
          await widget.preferences.trakt.restoreBackupJson(previousTrakt);
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (sessionsChanged) {
        try {
          await widget.sessionController.restoreServers(
            previousServers,
            activeServerId: previousActiveServerId,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (aiSubtitleChanged) {
        try {
          await widget.preferences.restoreAiSubtitleBackupJson(
            previousAiSubtitle,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (proxyChanged) {
        try {
          await widget.preferences.restoreProxyRoutesBackupJson(
            previousProxyRoutes,
          );
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (preferencesChanged) {
        try {
          await widget.preferences.restoreBackupJson(previousPreferences);
        } on Object {
          rollbackSucceeded = false;
        }
      }
      if (mounted) {
        _showMessage(
          l10n.text(
            rollbackSucceeded ? '恢复失败，原数据已保留' : '恢复失败，部分原数据未能回滚，请检查当前配置',
          ),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copyLocalPreferences() async {
    setState(() => _busy = true);
    try {
      await Clipboard.setData(
        ClipboardData(
          text: _service.buildLocalConfigurationExport(
            preferences: widget.preferences,
          ),
        ),
      );
      if (mounted) {
        _showMessage(
          context.l10n.text('本地偏好已复制'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        _showMessage(
          context.l10n.text('无法访问剪贴板'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportLocalPreferences() async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    try {
      final fileName =
          'CovePlayer-preferences-${DateTime.now().millisecondsSinceEpoch}.json';
      final payload = _service.buildLocalConfigurationExport(
        preferences: widget.preferences,
      );
      if (defaultTargetPlatform == TargetPlatform.android) {
        final status =
            await const MethodChannel(CovePlatformChannels.documentExport)
                .invokeMethod<String>('exportJson', {
                  'fileName': fileName,
                  'content': payload,
                });
        if (status == 'cancelled') {
          if (mounted) _showMessage(l10n.text('已取消导出本地偏好'));
          return;
        }
        if (status != 'saved') throw StateError('Local backup export failed.');
      } else {
        final location = await getSaveLocation(
          suggestedName: fileName,
          acceptedTypeGroups: const [_localConfigurationTypeGroup],
        );
        if (location == null) {
          if (mounted) _showMessage(l10n.text('已取消导出本地偏好'));
          return;
        }
        await XFile.fromData(
          utf8.encode(payload),
          mimeType: 'application/json',
          name: fileName,
        ).saveTo(location.path);
      }
      if (mounted) {
        _showMessage(
          l10n.text('本地偏好已导出'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } on Object {
      if (mounted) {
        _showMessage(
          l10n.text('导出本地偏好失败'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreLocalPreferences() async {
    await _restoreLocalPreferencesPayload(() async {
      final payload = await Clipboard.getData(Clipboard.kTextPlain);
      final value = payload?.text;
      if (value == null || value.trim().isEmpty) {
        throw const WebDavBackupException('剪贴板中没有可导入的本地偏好');
      }
      return value;
    });
  }

  Future<void> _restoreLocalPreferencesFromFile() async {
    await _restoreLocalPreferencesPayload(() async {
      final file = await openFile(
        acceptedTypeGroups: const [_localConfigurationTypeGroup],
      );
      if (file == null) return null;
      if (await file.length() >
          WebDavBackupService.localConfigurationMaxBytes) {
        throw const WebDavBackupException('本地配置文件过大');
      }
      return file.readAsString();
    });
  }

  Future<void> _restoreLocalPreferencesPayload(
    Future<String?> Function() readPayload,
  ) async {
    setState(() => _busy = true);
    late final WebDavRestorePreflight preflight;
    try {
      final value = await readPayload();
      if (value == null) return;
      preflight = _service.preflightLocalConfigurationImport(
        value,
        preferences: widget.preferences,
      );
    } on WebDavBackupException catch (error) {
      if (mounted) {
        _showMessage(
          _localizedBackupError(context.l10n, error.message),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    } on Object {
      if (mounted) {
        _showMessage(
          context.l10n.text('无法读取本地备份'),
          severity: CoveFeedbackSeverity.error,
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;

    final confirmed = await showCoveConfirmationDialog(
      context,
      title: context.l10n.text('确认导入偏好'),
      message: context.l10n.format('将恢复创建于 {date} 的外观、显示和播放偏好。登录会话不会导入；字体文件和应用图标需在目标设备重新设置。', {
        'date': _backupCreatedAtLabel(preflight.createdAt),
      }),
      confirmLabel: context.l10n.text('导入偏好'),
      icon: Icons.content_paste_rounded,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      await widget.preferences.restoreBackupJson({
        ...preflight.preferences,
        'danmakuSeasonOffsets': widget.preferences.toBackupJson()['danmakuSeasonOffsets'],
      });
      if (mounted) {
        _showMessage(
          context.l10n.text('本地偏好已导入'),
          severity: CoveFeedbackSeverity.success,
        );
      }
    } catch (_) {
      if (mounted) {
        _showMessage(
          context.l10n.text('导入偏好失败，请重试'),
          severity: CoveFeedbackSeverity.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(
    String message, {
    CoveFeedbackSeverity severity = CoveFeedbackSeverity.info,
  }) {
    if (!mounted) return;
    showCoveFeedback(context, message, severity: severity);
  }

  @override
  void dispose() {
    _service.dispose();
    _url.dispose();
    _userName.dispose();
    _password.dispose();
    _remotePath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: CoveDesign.space16),
        child: CoveSegmentedControl<_BackupMode>(
          value: _mode,
          expanded: true,
          items: [
            CoveSegmentedItem(
              value: _BackupMode.local,
              label: context.l10n.text('本地备份'),
            ),
            const CoveSegmentedItem(value: _BackupMode.webDav, label: 'WebDAV'),
          ],
          onChanged: _busy ? null : (value) => setState(() => _mode = value),
        ),
      ),
      const SizedBox(height: CoveDesign.sectionGap),
      if (_mode == _BackupMode.local)
        ..._localBackupSections(context)
      else
        ..._webDavBackupSections(context),
    ];
    final body = Scrollbar(
      child: ListView(
        padding: CoveDesign.pagePadding.copyWith(bottom: CoveDesign.space32),
        children: children,
      ),
    );
    final title = context.l10n.text('备份与恢复');
    final style = CoveDesignSystemScope.of(context);
    if (style == CoveInterfaceStyle.cupertino) {
      return Form(
        key: _formKey,
        child: CoveSettingsPage(title: title, children: children),
      );
    }
    if (style == CoveInterfaceStyle.fluent) {
      return Form(
        key: _formKey,
        child: CovePageScaffold(title: title, body: body),
      );
    }
    return Form(
      key: _formKey,
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: body,
      ),
    );
  }

  List<Widget> _localBackupSections(BuildContext context) => [
    CoveSettingsSection(
      title: context.l10n.text('本地备份'),
      children: [
        CoveSettingsTile(
          icon: Icons.save_alt_outlined,
          title: context.l10n.text('创建本地备份'),
          description: context.l10n.text('将外观、显示和播放偏好保存到文件'),
          enabled: !_busy,
          onTap: _busy ? null : _exportLocalPreferences,
        ),
        CoveSettingsTile(
          icon: Icons.folder_open_outlined,
          title: context.l10n.text('从本地备份恢复'),
          description: context.l10n.text('选择备份文件并恢复偏好'),
          enabled: !_busy,
          onTap: _busy ? null : _restoreLocalPreferencesFromFile,
        ),
      ],
    ),
    CoveSettingsSection(
      title: context.l10n.text('剪贴板'),
      children: [
        CoveSettingsTile(
          icon: Icons.copy_outlined,
          title: context.l10n.text('复制本地偏好'),
          description: context.l10n.text('将偏好复制到剪贴板'),
          enabled: !_busy,
          onTap: _busy ? null : _copyLocalPreferences,
        ),
        CoveSettingsTile(
          icon: Icons.content_paste_outlined,
          title: context.l10n.text('从剪贴板导入'),
          description: context.l10n.text('从剪贴板恢复偏好'),
          enabled: !_busy,
          onTap: _busy ? null : _restoreLocalPreferences,
        ),
      ],
    ),
  ];

  List<Widget> _webDavBackupSections(BuildContext context) => [
    CoveSettingsSection(
      title: context.l10n.text('WebDAV 配置'),
      children: [
        Padding(
          padding: const EdgeInsets.all(CoveDesign.space16),
          child: Column(
            children: [
              CoveTextFormField(
                controller: _url,
                label: context.l10n.text('服务器地址'),
                placeholder: 'https://dav.example.com/files',
                keyboardType: TextInputType.url,
                validator: (value) =>
                    WebDavConfiguration.isSecureUrl(value ?? '')
                    ? null
                    : context.l10n.text('请输入有效的 HTTPS 地址'),
              ),
              const SizedBox(height: CoveDesign.space12),
              CoveTextFormField(
                controller: _userName,
                label: context.l10n.text('用户名'),
                validator: _required,
              ),
              const SizedBox(height: CoveDesign.space12),
              CoveTextFormField(
                controller: _password,
                obscureText: true,
                label: context.l10n.text('密码（可选）'),
              ),
              const SizedBox(height: CoveDesign.space12),
              CoveTextFormField(
                controller: _remotePath,
                label: context.l10n.text('远端目录'),
                validator: _required,
              ),
              const SizedBox(height: CoveDesign.space16),
              SizedBox(
                width: double.infinity,
                child: CoveButton(
                  tone: CoveButtonTone.outlined,
                  onPressed: _busy ? null : _testConnection,
                  icon: _testingConnection
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child:
                              CoveDesignSystemScope.of(context) ==
                                  CoveInterfaceStyle.cupertino
                              ? const cupertino.CupertinoActivityIndicator(
                                  radius: 9,
                                )
                              : const CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.link_outlined),
                  child: Text(context.l10n.text('测试连接')),
                ),
              ),
            ],
          ),
        ),
        CoveSettingsSwitchTile(
          icon: Icons.sync_rounded,
          title: context.l10n.text('自动同步'),
          description: context.l10n.text('在设备间同步外观、播放和界面偏好'),
          value: WebDavAutoSyncScope.of(context).enabled,
          enabled: !_busy && !WebDavAutoSyncScope.of(context).isSyncing,
          onChanged: _setAutoSync,
        ),
        if (WebDavAutoSyncScope.of(context).enabled)
          CoveSettingsTile(
            icon: _autoSyncStatusIcon(WebDavAutoSyncScope.of(context).status),
            title: context.l10n.text('同步状态'),
            description: _autoSyncStatusDescription(
              context,
              WebDavAutoSyncScope.of(context),
            ),
            value: _autoSyncStatusLabel(
              context,
              WebDavAutoSyncScope.of(context).status,
            ),
          ),
        CoveSettingsTile(
          icon: Icons.sync_rounded,
          title: context.l10n.text('立即同步'),
          description: context.l10n.text('同步多设备间的应用偏好'),
          enabled: !_busy && !WebDavAutoSyncScope.of(context).isSyncing,
          onTap: _busy || WebDavAutoSyncScope.of(context).isSyncing
              ? null
              : _sync,
        ),
      ],
    ),
    CoveSettingsSection(
      title: 'WebDAV',
      children: [
        CoveSettingsTile(
          icon: Icons.inventory_2_outlined,
          title: context.l10n.text('备份内容'),
          description: context.l10n.text('逐项选择偏好、弹幕、服务器会话和观看记录'),
          value: '${_sections.length} 项',
          enabled: !_busy,
          onTap: _busy ? null : _selectBackupSections,
        ),
        CoveSettingsSwitchTile(
          icon: Icons.history_toggle_off_outlined,
          title: context.l10n.text('仅保留最新一份'),
          description: context.l10n.text('下次备份成功后删除此目录内的历史备份'),
          value: _latestOnly,
          enabled: !_busy,
          onChanged: (value) async {
            if (value) {
              final confirmed = await showCoveConfirmationDialog(
                context,
                title: context.l10n.text('仅保留最新一份'),
                message: context.l10n.text(
                  '开启后，下次备份成功将删除 WebDAV 目录内 CovePlayer 的历史备份。',
                ),
                confirmLabel: context.l10n.text('开启'),
                icon: Icons.history_toggle_off_outlined,
              );
              if (!confirmed || !context.mounted) return;
            }
            try {
              await _service.setLatestOnly(value);
              if (context.mounted) setState(() => _latestOnly = value);
            } on Object {
              if (context.mounted) {
                _showMessage(
                  context.l10n.text('无法保存备份保留策略'),
                  severity: CoveFeedbackSeverity.error,
                );
              }
            }
          },
        ),
        CoveSettingsTile(
          icon: Icons.cloud_upload_outlined,
          title: context.l10n.text('备份到 WebDAV'),
          description: context.l10n.text('使用 WebDAV 密码加密所选内容'),
          enabled: !_busy,
          onTap: _busy ? null : _backup,
        ),
        CoveSettingsTile(
          icon: Icons.cloud_download_outlined,
          title: context.l10n.text('从 WebDAV 恢复'),
          description: context.l10n.text('恢复备份中的全部数据'),
          enabled: !_busy,
          onTap: _busy ? null : _restore,
        ),
        CoveSettingsTile(
          icon: Icons.history_rounded,
          title: context.l10n.text('历史备份'),
          description: _latestOnly
              ? context.l10n.text('查看最新备份')
              : context.l10n.format('查看并恢复最近 {count} 份历史备份', {
                  'count': WebDavBackupService.maxHistoryBackups,
                }),
          enabled: !_busy,
          onTap: _busy ? null : _restoreHistory,
        ),
      ],
    ),
  ];

  String? _required(String? value) =>
      value?.trim().isNotEmpty == true ? null : context.l10n.text('此项不能为空');

  IconData _autoSyncStatusIcon(WebDavAutoSyncStatus status) => switch (status) {
    WebDavAutoSyncStatus.disabled => Icons.sync_disabled_rounded,
    WebDavAutoSyncStatus.ready => Icons.cloud_done_outlined,
    WebDavAutoSyncStatus.pending => Icons.schedule_rounded,
    WebDavAutoSyncStatus.syncing => Icons.sync_rounded,
    WebDavAutoSyncStatus.requiresInitialChoice ||
    WebDavAutoSyncStatus.conflicts => Icons.warning_amber_rounded,
    WebDavAutoSyncStatus.configurationRequired => Icons.settings_outlined,
    WebDavAutoSyncStatus.failed => Icons.cloud_off_outlined,
  };

  String _autoSyncStatusLabel(
    BuildContext context,
    WebDavAutoSyncStatus status,
  ) => switch (status) {
    WebDavAutoSyncStatus.disabled => context.l10n.text('已关闭'),
    WebDavAutoSyncStatus.ready => context.l10n.text('已同步'),
    WebDavAutoSyncStatus.pending => context.l10n.text('等待同步'),
    WebDavAutoSyncStatus.syncing => context.l10n.text('正在同步'),
    WebDavAutoSyncStatus.requiresInitialChoice => context.l10n.text('需要首次选择'),
    WebDavAutoSyncStatus.conflicts => context.l10n.text('存在同步冲突'),
    WebDavAutoSyncStatus.configurationRequired => context.l10n.text('需要检查配置'),
    WebDavAutoSyncStatus.failed => context.l10n.text('同步失败'),
  };

  String _autoSyncStatusDescription(
    BuildContext context,
    WebDavAutoSyncCoordinator coordinator,
  ) {
    if (coordinator.status == WebDavAutoSyncStatus.requiresInitialChoice ||
        coordinator.status == WebDavAutoSyncStatus.conflicts) {
      return context.l10n.text('点击“立即同步”完成处理');
    }
    if (coordinator.status == WebDavAutoSyncStatus.configurationRequired) {
      return context.l10n.text('请检查连接信息后重新开启');
    }
    if (coordinator.status == WebDavAutoSyncStatus.failed) {
      return context.l10n.text('将在稍后自动重试，也可立即同步');
    }
    final lastSuccess = coordinator.lastSuccessAt;
    if (lastSuccess == null) {
      return context.l10n.text('尚未完成同步');
    }
    return context.l10n.format('上次同步：{date}', {
      'date': _backupCreatedAtLabel(lastSuccess),
    });
  }

  String _backupCreatedAtLabel(DateTime createdAt) {
    final local = createdAt.toLocal();
    String padded(int value) => value.toString().padLeft(2, '0');
    return '${local.year}-${padded(local.month)}-${padded(local.day)} '
        '${padded(local.hour)}:${padded(local.minute)}';
  }

  String _localizedBackupError(CoveLocalizations l10n, String source) {
    const responsePrefix = '服务器返回 HTTP ';
    const uploadPrefix = '上传失败，HTTP ';
    const downloadPrefix = '下载失败，HTTP ';
    const createDirectoryPrefix = '创建目录失败，HTTP ';
    if (source.startsWith(responsePrefix)) {
      return l10n.format('服务器返回 HTTP {status}', {
        'status': source.substring(responsePrefix.length),
      });
    }
    if (source.startsWith(uploadPrefix)) {
      return l10n.format('上传失败，HTTP {status}', {
        'status': source.substring(uploadPrefix.length),
      });
    }
    if (source.startsWith(downloadPrefix)) {
      return l10n.format('下载失败，HTTP {status}', {
        'status': source.substring(downloadPrefix.length),
      });
    }
    if (source.startsWith(createDirectoryPrefix)) {
      return l10n.format('创建目录失败，HTTP {status}', {
        'status': source.substring(createDirectoryPrefix.length),
      });
    }
    return l10n.text(source);
  }
}
