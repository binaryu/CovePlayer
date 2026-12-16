import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/cove_cupertino_design.dart';
import '../../app/cove_feedback.dart';
import '../../app/cove_localizations.dart';
import '../../app/cove_design_system.dart';
import '../../app/cove_modal.dart';
import '../../app/device_layout.dart';
import '../../app/cove_tv_focus.dart';
import '../library/media_server_repository.dart';
import 'server.dart';
import 'server_authenticator.dart';
import 'server_routes_page.dart';
import 'session_controller.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({
    super.key,
    required this.sessionController,
    this.embedded = false,
    this.windowsDialog = false,
    this.cupertinoSheet = false,
    this.cupertinoPage = false,
    this.initialKind = ServerKind.emby,
    this.initialServer,
    this.initialSavedPassword,
    this.savedPasswordLoaded = false,
    this.reauthenticate = false,
  });

  final SessionController sessionController;
  final bool embedded;
  final bool windowsDialog;
  final bool cupertinoSheet;
  final bool cupertinoPage;
  final ServerKind initialKind;
  final Server? initialServer;
  final String? initialSavedPassword;
  final bool savedPasswordLoaded;
  final bool reauthenticate;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _hostController = TextEditingController();
  final _portController = TextEditingController();
  final _pathController = TextEditingController();
  final _displayNameController = TextEditingController();
  final _noteController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _hostFocus = FocusNode(debugLabel: 'server host');
  final _usernameFocus = FocusNode(debugLabel: 'server username');
  final _passwordFocus = FocusNode(debugLabel: 'server password');
  var _scheme = 'https';
  var _submitting = false;
  var _testingConnection = false;
  var _passwordVisible = false;
  var _normalizingHost = false;
  var _passwordEdited = false;
  var _advancedSettingsExpanded = false;
  String? _savedPassword;
  Server? _editingServer;
  var _draftManualRoutes = <ServerRoutePreference>[];
  var _draftRouteOrder = <String>[];
  var _draftVerifiedRouteUrls = <String>[];
  var _draftHiddenRouteUrls = <String>[];

  bool get _editing => widget.initialServer != null;
  bool get _busy => _submitting || _testingConnection;
  bool get _usesCupertinoPage =>
      widget.cupertinoPage ||
      (!widget.cupertinoSheet &&
          !widget.embedded &&
          !widget.windowsDialog &&
          !DeviceLayout.isTv(context) &&
          CoveDesignSystemScope.of(context) == CoveInterfaceStyle.cupertino);
  ServerKind get _kind => widget.initialServer?.kind ?? widget.initialKind;

  @override
  void initState() {
    super.initState();
    final server = widget.initialServer;
    if (server == null) {
      _portController.text = _defaultPortFor(_scheme).toString();
      return;
    }
    _editingServer = server;
    _noteController.text = server.note;
    final uri = Uri.tryParse(server.originUrl);
    if (uri == null) return;
    _scheme = uri.scheme == 'http' ? 'http' : 'https';
    _hostController.text = uri.host;
    _portController.text =
        '${uri.hasPort ? uri.port : _defaultPortFor(_scheme)}';
    _pathController.text = uri.path.replaceFirst(RegExp(r'^/+'), '');
    _displayNameController.text = server.serverName ?? '';
    _usernameController.text = server.userName;
    if (widget.savedPasswordLoaded) {
      _savedPassword = widget.initialSavedPassword;
    } else {
      _restoreSavedPassword(server);
    }
  }

  Future<void> _restoreSavedPassword(Server server) async {
    final password = await widget.sessionController.savedPassword(server);
    if (!mounted) return;
    setState(() => _savedPassword = password);
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _pathController.dispose();
    _displayNameController.dispose();
    _noteController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _hostFocus.dispose();
    _usernameFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  int _defaultPortFor(String scheme) => scheme == 'http' ? 80 : 443;

  Uri? _parseHostInput(String value) {
    final input = value.trim();
    if (input.isEmpty) return null;
    final withScheme = input.contains('://') ? input : '$_scheme://$input';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || uri.host.isEmpty) return null;
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  void _handleHostChanged(String value) {
    if (_normalizingHost) return;
    final uri = _parseHostInput(value);
    if (uri == null || !value.contains('://')) return;
    _normalizingHost = true;
    setState(() {
      _scheme = uri.scheme;
      _hostController.value = TextEditingValue(
        text: uri.host,
        selection: TextSelection.collapsed(offset: uri.host.length),
      );
      _portController.text =
          '${uri.hasPort ? uri.port : _defaultPortFor(uri.scheme)}';
      _pathController.text = uri.path.replaceFirst(RegExp(r'^/+'), '');
    });
    _normalizingHost = false;
  }

  void _setScheme(String value) {
    final oldDefault = _defaultPortFor(_scheme);
    final currentPort = _portController.text.trim();
    setState(() {
      _scheme = value;
      if (currentPort.isEmpty || currentPort == '$oldDefault') {
        _portController.text = '${_defaultPortFor(value)}';
      }
    });
  }

  String _serverUrl() {
    final endpoint = _parseHostInput(_hostController.text);
    if (endpoint == null) throw const FormatException('invalid host');
    final port = endpoint.hasPort
        ? endpoint.port
        : int.tryParse(_portController.text.trim());
    final pastedPath = endpoint.path.replaceAll(RegExp(r'^/+|/+$'), '');
    final path =
        (pastedPath.isNotEmpty ? pastedPath : _pathController.text.trim())
            .replaceAll(RegExp(r'^/+|/+$'), '');
    return Uri(
      scheme: endpoint.scheme,
      host: endpoint.host,
      port: port == null || port <= 0 ? null : port,
      path: path,
    ).toString().replaceFirst(RegExp(r'/$'), '');
  }

  bool _credentialsChanged(Server server, String serverUrl) {
    return !_sameServerUrl(serverUrl, server.originUrl) ||
        _usernameController.text.trim() != server.userName.trim() ||
        _passwordEdited;
  }

  String get _passwordForAuthentication =>
      _passwordEdited ? _passwordController.text : _savedPassword ?? '';

  String? get _savedPasswordMask {
    final password = _savedPassword;
    if (password == null || password.isEmpty || _passwordEdited) return null;
    return List<String>.filled(password.length, '•').join();
  }

  void _togglePasswordVisibility() {
    final savedPassword = _savedPassword;
    if (!_passwordVisible &&
        !_passwordEdited &&
        _passwordController.text.isEmpty &&
        savedPassword != null) {
      _passwordController.text = savedPassword;
    }
    setState(() => _passwordVisible = !_passwordVisible);
  }

  bool _sameServerUrl(String left, String right) {
    final leftUri = Uri.tryParse(left);
    final rightUri = Uri.tryParse(right);
    if (leftUri == null || rightUri == null) return left == right;
    int effectivePort(Uri uri) => uri.hasPort
        ? uri.port
        : uri.scheme.toLowerCase() == 'http'
        ? 80
        : 443;
    String normalizedPath(Uri uri) =>
        uri.path.replaceAll(RegExp(r'^/+|/+$'), '').toLowerCase();
    return leftUri.scheme.toLowerCase() == rightUri.scheme.toLowerCase() &&
        leftUri.host.toLowerCase() == rightUri.host.toLowerCase() &&
        effectivePort(leftUri) == effectivePort(rightUri) &&
        normalizedPath(leftUri) == normalizedPath(rightUri);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      if (_editing) {
        final server = _editingServer ?? widget.initialServer!;
        final serverUrl = _serverUrl();
        var updated = server;
        if (widget.reauthenticate ||
            _credentialsChanged(server, serverUrl) ||
            widget.sessionController.loginExpired(server)) {
          updated = await widget.sessionController.updateCredentials(
            server,
            kind: server.kind,
            serverUrl: serverUrl,
            username: _usernameController.text,
            password: _passwordForAuthentication,
          );
        }
        await widget.sessionController.updateMetadata(
          updated,
          note: _noteController.text,
          routeName: updated.routeName,
        );
        await widget.sessionController.updateServerName(
          updated,
          _displayNameController.text,
        );
      } else {
        final server = await widget.sessionController.login(
          kind: _kind,
          serverUrl: _serverUrl(),
          username: _usernameController.text,
          password: _passwordController.text,
        );
        if (_draftManualRoutes.isNotEmpty ||
            _draftRouteOrder.isNotEmpty ||
            _draftHiddenRouteUrls.isNotEmpty) {
          await widget.sessionController.updateRoutePreferences(
            server,
            routeOrder: _draftRouteOrder,
            manualRoutes: _draftManualRoutes,
            verifiedRouteUrls: _draftVerifiedRouteUrls,
            hiddenRouteUrls: _draftHiddenRouteUrls,
          );
        }
        if (_displayNameController.text.trim().isNotEmpty) {
          await widget.sessionController.updateServerName(
            server,
            _displayNameController.text,
          );
        }
        if (_noteController.text.trim().isNotEmpty) {
          await widget.sessionController.updateMetadata(
            server,
            note: _noteController.text,
            routeName: server.routeName,
          );
        }
      }
      if (mounted) Navigator.of(context).pop();
    } on ServerAuthenticationException catch (error) {
      if (mounted) _showError(context.l10n.text(error.message));
    } on Object {
      if (mounted) _showError(context.l10n.text('网络异常，无法连接服务器'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Server _draftServerForRoutes() {
    String url;
    try {
      url = _serverUrl();
    } on Object {
      final port = _portController.text.trim().isEmpty
          ? _defaultPortFor(_scheme)
          : _portController.text.trim();
      url = '$_scheme://:$port';
    }
    return Server(
      id: '__draft__',
      kind: _kind,
      url: url,
      token: '',
      userId: '',
      userName: _usernameController.text.trim(),
      deviceId: '',
      serverName: _displayNameController.text.trim().isEmpty
          ? null
          : _displayNameController.text.trim(),
      routeOrder: _draftRouteOrder,
      manualRoutes: _draftManualRoutes,
      verifiedRouteUrls: _draftVerifiedRouteUrls,
      hiddenRouteUrls: _draftHiddenRouteUrls,
    );
  }

  Future<void> _openRoutes() async {
    final server = _editingServer ?? widget.initialServer;
    if (server != null) {
      final updated = await showCoveAdaptiveSheet<Server>(
        context,
        builder: (_) => ServerRoutesPage(
          server: server,
          sessionController: widget.sessionController,
          sheet: true,
        ),
      );
      if (updated != null && mounted) setState(() => _editingServer = updated);
      return;
    }
    final draft = await showCoveAdaptiveSheet<Server>(
      context,
      builder: (_) => ServerRoutesPage(
        server: _draftServerForRoutes(),
        sessionController: widget.sessionController,
        sheet: true,
        draftMode: true,
      ),
    );
    if (draft != null && mounted) {
      setState(() {
        _draftManualRoutes = List.of(draft.manualRoutes);
        _draftRouteOrder = List.of(draft.routeOrder);
        _draftVerifiedRouteUrls = List.of(draft.verifiedRouteUrls);
        _draftHiddenRouteUrls = List.of(draft.hiddenRouteUrls);
      });
    }
  }

  Widget _cupertinoRouteManagement(BuildContext context) => CupertinoButton(
    padding: const EdgeInsets.symmetric(
      horizontal: CoveCupertinoTokens.groupContentInset,
      vertical: 11,
    ),
    color: CupertinoColors.secondarySystemGroupedBackground.resolveFrom(
      context,
    ),
    borderRadius: BorderRadius.circular(CoveCupertinoTokens.groupRadius),
    onPressed: _busy ? null : _openRoutes,
    child: Row(
      children: [
        const Icon(
          CupertinoIcons.arrow_2_squarepath,
          size: CoveCupertinoTokens.controlIconSize,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.text('线路管理'),
                style: CoveCupertinoTypography.body(context),
              ),
              const SizedBox(height: 2),
              Text(
                '${(_editingServer ?? widget.initialServer!).routeName} · 自动发现备用线路',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: CoveCupertinoTypography.metadata(context),
              ),
            ],
          ),
        ),
        Icon(
          CupertinoIcons.chevron_forward,
          size: 16,
          color: CupertinoColors.tertiaryLabel.resolveFrom(context),
        ),
      ],
    ),
  );

  Future<void> _testConnection() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _testingConnection = true);
    var stage = '认证';
    try {
      final existing = _editingServer ?? widget.initialServer;
      final url = _serverUrl();
      final server = await widget.sessionController.testConnection(
        existing: existing,
        kind: _kind,
        serverUrl: url,
        username: _usernameController.text,
        password: _editing
            ? _passwordForAuthentication
            : _passwordController.text,
      );
      if (!mounted) return;
      final product = server.kind == ServerKind.jellyfin ? 'Jellyfin' : 'Emby';
      final repository = MediaServerRepository();
      try {
        stage = '读取媒体库';
        final libraries = await repository.libraries(server);
        if (!mounted) return;
        if (libraries.isEmpty) {
          _showError('$product 认证成功，但没有可见的媒体库，请检查账号权限');
          return;
        }
        stage = '读取最新媒体';
        final items = await repository.latestItems(server);
        if (!mounted) return;
        if (items.isEmpty) {
          _showError('$product 媒体库可访问，但未返回最新媒体，请确认媒体库内容和权限');
          return;
        }
      } finally {
        repository.dispose();
      }
      showCoveFeedback(
        context,
        '$product 认证和浏览正常，播放需打开影片确认',
        severity: CoveFeedbackSeverity.success,
      );
    } on ServerAuthenticationException catch (error) {
      if (mounted) _showError(context.l10n.text(error.message));
    } on MediaServerException catch (error) {
      final status = error.statusCode;
      final advice = switch (status ?? 0) {
        401 => '请重新登录',
        403 => '请检查账号权限或线路限制',
        404 || 405 => '请检查服务器地址和反向代理路径',
        429 => '请求过于频繁，请稍后重试',
        >= 500 => '请稍后重试或切换线路',
        _ => error.message,
      };
      if (mounted) _showError('$stage失败${status == null ? '' : '（HTTP $status）'}，$advice');
    } on Object {
      if (mounted) _showError('$stage失败，请检查网络和服务器响应');
    } finally {
      if (mounted) setState(() => _testingConnection = false);
    }
  }

  void _showError(String message) {
    showCoveFeedback(context, message, severity: CoveFeedbackSeverity.error);
  }

  Widget _cupertinoField({
    required String label,
    required TextEditingController controller,
    String? placeholder,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enableSuggestions = true,
    bool autocorrect = true,
    int? maxLength,
    Widget? suffix,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
    String? Function(String?)? validator,
  }) => CoveCupertinoFormField(
    label: label,
    controller: controller,
    placeholder: placeholder,
    keyboardType: keyboardType,
    obscureText: obscureText,
    enableSuggestions: enableSuggestions,
    autocorrect: autocorrect,
    enabled: !_busy,
    maxLength: maxLength,
    suffix: suffix,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    validator: validator,
  );

  Widget _cupertinoEditToggle({
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) => Padding(
    padding: EdgeInsets.zero,
    child: ConstrainedBox(
      constraints: CoveCupertinoLayout.usesAndroidStyle(context)
          ? const BoxConstraints(minHeight: 48)
          : const BoxConstraints.tightFor(height: 42),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: CoveCupertinoTypography.body(context)),
          ),
          if (CoveCupertinoLayout.usesAndroidStyle(context))
            CoveSwitch(
              value: value,
              onChanged: _busy ? null : onChanged,
              label: label,
            )
          else
            CupertinoSwitch(
              value: value,
              activeTrackColor: CupertinoColors.systemGreen.resolveFrom(context),
              onChanged: _busy ? null : onChanged,
            ),
        ],
      ),
    ),
  );

  Widget _cupertinoCircleAction({
    required String label,
    required Widget child,
    required VoidCallback? onPressed,
  }) => Semantics(
    button: true,
    label: label,
    child: CupertinoButton(
      minimumSize: const Size.square(CoveCupertinoTokens.controlSize),
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: CoveCupertinoFloatingSurface(
        shape: BoxShape.circle,
        child: SizedBox.square(
          dimension: CoveCupertinoTokens.controlSize,
          child: Center(child: child),
        ),
      ),
    ),
  );

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    final raw = data?.text?.trim() ?? '';
    if (raw.isEmpty || !mounted) {
      if (mounted) {
        showCoveFeedback(context, context.l10n.text('剪贴板为空'));
      }
      return;
    }
    final normalized = raw.contains('://') ? raw : '$_scheme://$raw';
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      showCoveFeedback(
        context,
        context.l10n.text('未识别到有效的服务器地址'),
        severity: CoveFeedbackSeverity.error,
      );
      return;
    }
    setState(() {
      _scheme = uri.scheme == 'http' ? 'http' : 'https';
      _hostController.text = uri.host;
      _portController.text =
          '${uri.hasPort ? uri.port : _defaultPortFor(_scheme)}';
      _pathController.text = uri.path.replaceAll(RegExp(r'^/+|/+$'), '');
      if (uri.userInfo.isNotEmpty) {
        final parts = uri.userInfo.split(':');
        if (parts.isNotEmpty && parts.first.isNotEmpty) {
          _usernameController.text = Uri.decodeComponent(parts.first);
        }
        if (parts.length > 1) {
          _passwordController.text = Uri.decodeComponent(
            parts.sublist(1).join(':'),
          );
          _passwordEdited = true;
        }
      }
    });
    showCoveFeedback(
      context,
      context.l10n.text('已从剪贴板识别服务器信息'),
      severity: CoveFeedbackSeverity.success,
    );
  }

  Future<void> _submitCupertino() async {
    final text = context.l10n;
    final host = _hostController.text.trim();
    if (host.isEmpty) {
      _showError(text.text('请输入服务器地址'));
      return;
    }
    if (_parseHostInput(host) == null) {
      _showError(text.text('请输入有效的服务器地址'));
      return;
    }
    final portText = _portController.text.trim();
    if (portText.isNotEmpty) {
      final port = int.tryParse(portText);
      if (port == null || port < 1 || port > 65535) {
        _showError(text.text('请输入有效端口'));
        return;
      }
    }
    if (_usernameController.text.trim().isEmpty) {
      _showError(text.text('请输入用户名'));
      return;
    }
    await _submit();
  }

  Widget _insetTextField(
    BuildContext context, {
    required String label,
    required TextEditingController controller,
    String? placeholder,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enableSuggestions = false,
    bool autocorrect = false,
    int? maxLength,
    TextInputAction textInputAction = TextInputAction.next,
    Widget? suffix,
    ValueChanged<String>? onChanged,
    ValueChanged<String>? onSubmitted,
  }) => CoveCupertinoInsetFieldRow(
    label: label,
    child: CupertinoTextField(
      controller: controller,
      placeholder: placeholder,
      keyboardType: keyboardType,
      obscureText: obscureText,
      enableSuggestions: enableSuggestions,
      autocorrect: autocorrect,
      enabled: !_busy,
      maxLength: maxLength,
      textInputAction: textInputAction,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: null,
      style: CoveCupertinoTypography.settingsTitle(context),
      placeholderStyle: CoveCupertinoTypography.settingsTitle(context).copyWith(
        color: CupertinoColors.placeholderText.resolveFrom(context),
      ),
      suffix: suffix,
    ),
  );

  Widget _insetDivider(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 16),
    child: Container(
      height: .5,
      color: CupertinoColors.separator.resolveFrom(context),
    ),
  );

  Widget _buildCupertinoPage(BuildContext context) {
    final text = context.l10n;
    final currentServer = _editingServer ?? widget.initialServer;
    final productKey = _kind == ServerKind.emby ? 'emby' : 'jellyfin';
    final productLabel = _kind == ServerKind.emby ? 'Emby' : 'Jellyfin';
    final accent = CupertinoColors.systemBlue.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: CoveCupertinoColors.background(context),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  CoveCupertinoTokens.pageHorizontalInset,
                  CoveCupertinoTokens.pageTopInset,
                  CoveCupertinoTokens.pageHorizontalInset,
                  8,
                ),
                child: SizedBox(
                  height: CoveCupertinoLayout.usesAndroidStyle(context)
                      ? CoveCupertinoTypography.navigationBarHeight(context)
                      : CoveCupertinoTokens.controlSize,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Text(
                        text.text(_editing ? '编辑资源' : '添加资源'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: CoveCupertinoTypography.navigationTitle(context),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: _cupertinoCircleAction(
                          label: text.text('返回'),
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Icon(
                            CupertinoIcons.back,
                            size: CoveCupertinoTokens.controlIconSize,
                          ),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _cupertinoCircleAction(
                              label: text.text('从剪贴板识别'),
                              onPressed: _busy ? null : _pasteFromClipboard,
                              child: const Icon(
                                CupertinoIcons.doc_on_clipboard,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 8),
                            CupertinoButton(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              color: CupertinoColors
                                  .secondarySystemGroupedBackground
                                  .resolveFrom(context),
                              borderRadius: BorderRadius.circular(999),
                              onPressed: _busy ? null : _submitCupertino,
                              child: _submitting
                                  ? const CupertinoActivityIndicator(radius: 9)
                                  : Text(
                                      text.text('保存'),
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                        color: accent,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      CoveCupertinoTokens.pageHorizontalInset,
                      10,
                      CoveCupertinoTokens.pageHorizontalInset,
                      MediaQuery.viewInsetsOf(context).bottom +
                          CoveCupertinoTokens.pageBottomInset +
                          MediaQuery.paddingOf(context).bottom,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Column(
                            children: [
                              SizedBox.square(
                                dimension: 52,
                                child: Image.asset(
                                  'assets/images/servers/$productKey.png',
                                  fit: BoxFit.contain,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                productLabel,
                                style: CoveCupertinoTypography.sectionTitle(
                                  context,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        CoveCupertinoGroupedSurface(
                          child: Column(
                            children: [
                              _insetTextField(
                                context,
                                label: text.text('名称'),
                                controller: _displayNameController,
                                placeholder:
                                    currentServer?.displayName ?? '可选，如：家庭媒体库',
                                maxLength: 48,
                              ),
                              _insetDivider(context),
                              _insetTextField(
                                context,
                                label: text.text('主机'),
                                controller: _hostController,
                                placeholder: 'emby.example.com',
                                keyboardType: TextInputType.url,
                                onChanged: _handleHostChanged,
                              ),
                              _insetDivider(context),
                              _insetTextField(
                                context,
                                label: text.text('路径'),
                                controller: _pathController,
                                placeholder: 'emby（可选）',
                              ),
                              _insetDivider(context),
                              _insetTextField(
                                context,
                                label: text.text('端口'),
                                controller: _portController,
                                placeholder: _scheme == 'https' ? '443' : '80',
                                keyboardType: TextInputType.number,
                              ),
                              _insetDivider(context),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 3,
                                ),
                                child: _cupertinoEditToggle(
                                  label: text.text('使用 HTTPS'),
                                  value: _scheme == 'https',
                                  onChanged: (value) =>
                                      _setScheme(value ? 'https' : 'http'),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        CoveCupertinoGroupedSurface(
                          child: Column(
                            children: [
                              _insetTextField(
                                context,
                                label: text.text('用户'),
                                controller: _usernameController,
                                placeholder: text.text('请输入用户名'),
                              ),
                              _insetDivider(context),
                              _insetTextField(
                                context,
                                label: text.text('密码'),
                                controller: _passwordController,
                                obscureText: !_passwordVisible,
                                placeholder: _passwordController.text.isEmpty
                                    ? (_savedPasswordMask ?? text.text('可选'))
                                    : null,
                                textInputAction: TextInputAction.done,
                                onChanged: (_) {
                                  if (!_passwordEdited) {
                                    setState(() => _passwordEdited = true);
                                  }
                                },
                                onSubmitted: (_) =>
                                    _busy ? null : _submitCupertino(),
                                suffix: CupertinoButton(
                                  minimumSize: const Size.square(32),
                                  padding: EdgeInsets.zero,
                                  onPressed: _busy
                                      ? null
                                      : _togglePasswordVisibility,
                                  child: Icon(
                                    _passwordVisible
                                        ? CupertinoIcons.eye_slash
                                        : CupertinoIcons.eye,
                                    size: 19,
                                    color: CupertinoColors.secondaryLabel
                                        .resolveFrom(context),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        CoveCupertinoGroupedSurface(
                          child: Column(
                            children: [
                              if (_kind == ServerKind.emby) ...[
                                CupertinoButton(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 12,
                                  ),
                                  onPressed: _busy ? null : _openRoutes,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          text.text('线路管理'),
                                          style: CoveCupertinoTypography.body(
                                            context,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _editing
                                            ? (currentServer?.routeName ?? '主线路')
                                            : _draftManualRoutes.isEmpty
                                            ? text.text('主线路')
                                            : '${1 + _draftManualRoutes.length} ${text.text('条线路')}',
                                        style:
                                            CoveCupertinoTypography.settingsValue(
                                              context,
                                            ),
                                      ),
                                      const SizedBox(width: 6),
                                      Icon(
                                        CupertinoIcons.chevron_forward,
                                        size: 16,
                                        color: CupertinoColors.tertiaryLabel
                                            .resolveFrom(context),
                                      ),
                                    ],
                                  ),
                                ),
                                _insetDivider(context),
                              ],
                              CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                onPressed: () => setState(
                                  () => _advancedSettingsExpanded =
                                      !_advancedSettingsExpanded,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        text.text('高级设置'),
                                        style: CoveCupertinoTypography.body(
                                          context,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      _advancedSettingsExpanded
                                          ? CupertinoIcons.chevron_down
                                          : CupertinoIcons.chevron_forward,
                                      size: 16,
                                      color: CupertinoColors.tertiaryLabel
                                          .resolveFrom(context),
                                    ),
                                  ],
                                ),
                              ),
                              if (_advancedSettingsExpanded) ...[
                                _insetDivider(context),
                                _insetTextField(
                                  context,
                                  label: text.text('备注'),
                                  controller: _noteController,
                                  placeholder: text.text('输入备注信息（可选）'),
                                  maxLength: 24,
                                  textInputAction: TextInputAction.done,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        CupertinoButton(
                          color: CupertinoColors
                              .secondarySystemGroupedBackground
                              .resolveFrom(context),
                          borderRadius: BorderRadius.circular(14),
                          onPressed: _busy ? null : _testConnection,
                          child: _testingConnection
                              ? const CupertinoActivityIndicator(radius: 9)
                              : Text(
                                  text.text('测试连接'),
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: accent,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCupertinoSheet(BuildContext context, String title) {
    final text = context.l10n;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final availableHeight = MediaQuery.sizeOf(context).height - bottomInset;
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryBackground = CupertinoColors.systemGroupedBackground
        .resolveFrom(context);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: DefaultTextStyle(
        style: CupertinoTheme.of(context).textTheme.textStyle
            .copyWith(decoration: TextDecoration.none),
        child: Container(
          constraints: BoxConstraints(maxHeight: availableHeight * .92),
          decoration: BoxDecoration(
            color: secondaryBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 5,
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemGrey3.resolveFrom(context),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 16, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: labelColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              _editing
                                  ? '修改${_kind == ServerKind.emby ? 'Emby' : 'Jellyfin'}连接与资源信息'
                                  : '连接${_kind == ServerKind.emby ? 'Emby' : 'Jellyfin'}媒体服务器',
                              style: TextStyle(
                                fontSize: 14,
                                color: CupertinoColors.secondaryLabel
                                    .resolveFrom(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      CupertinoButton(
                        minimumSize: const Size.square(42),
                        padding: EdgeInsets.zero,
                        color: CupertinoColors.secondarySystemGroupedBackground
                            .resolveFrom(context),
                        borderRadius: BorderRadius.circular(21),
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: Icon(
                          CupertinoIcons.xmark,
                          size: 18,
                          color: CupertinoColors.secondaryLabel.resolveFrom(
                            context,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Form(
                    key: _formKey,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _cupertinoField(
                            label: text.text('服务器地址'),
                            controller: _hostController,
                            placeholder: 'emby.example.com',
                            keyboardType: TextInputType.url,
                            autocorrect: false,
                            onChanged: _handleHostChanged,
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return text.text('请输入服务器地址');
                              }
                              return _parseHostInput(value) == null
                                  ? text.text('请输入有效的服务器地址')
                                  : null;
                            },
                          ),
                          const SizedBox(height: 14),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        left: 4,
                                        bottom: 7,
                                      ),
                                      child: Text(
                                        text.text('协议'),
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: CupertinoColors.secondaryLabel
                                              .resolveFrom(context),
                                        ),
                                      ),
                                    ),
                                    CoveSegmentedControl<String>(
                                      value: _scheme,
                                      items: const [
                                        CoveSegmentedItem(
                                          value: 'https',
                                          label: 'HTTPS',
                                        ),
                                        CoveSegmentedItem(
                                          value: 'http',
                                          label: 'HTTP',
                                        ),
                                      ],
                                      onChanged: _busy ? null : _setScheme,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: _cupertinoField(
                                  label: text.text('端口'),
                                  controller: _portController,
                                  placeholder: _scheme == 'https'
                                      ? '443'
                                      : '80',
                                  keyboardType: TextInputType.number,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return null;
                                    }
                                    final port = int.tryParse(value.trim());
                                    return port == null ||
                                            port < 1 ||
                                            port > 65535
                                        ? text.text('请输入有效端口')
                                        : null;
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('路径（可选）'),
                            controller: _pathController,
                            placeholder: 'emby',
                            autocorrect: false,
                          ),
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('显示名称（可选）'),
                            controller: _displayNameController,
                            autocorrect: false,
                            maxLength: 48,
                          ),
                          if (_editing) ...[
                            const SizedBox(height: 14),
                            _cupertinoField(
                              label: text.text('备注（可选）'),
                              controller: _noteController,
                              maxLength: 24,
                            ),
                            if (_kind == ServerKind.emby) ...[
                              const SizedBox(height: 14),
                              _cupertinoRouteManagement(context),
                            ],
                          ],
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('用户名'),
                            controller: _usernameController,
                            autocorrect: false,
                            validator: (value) =>
                                value == null || value.trim().isEmpty
                                ? text.text('请输入用户名')
                                : null,
                          ),
                          const SizedBox(height: 14),
                          _cupertinoField(
                            label: text.text('密码'),
                            controller: _passwordController,
                            obscureText: !_passwordVisible,
                            enableSuggestions: false,
                            autocorrect: false,
                            placeholder: _passwordController.text.isEmpty
                                ? _savedPasswordMask
                                : null,
                            suffix: CupertinoButton(
                              minimumSize: const Size.square(36),
                              padding: EdgeInsets.zero,
                              onPressed: _busy
                                  ? null
                                  : _togglePasswordVisibility,
                              child: Icon(
                                _passwordVisible
                                    ? CupertinoIcons.eye_slash
                                    : CupertinoIcons.eye,
                                size: 20,
                              ),
                            ),
                            onChanged: (_) {
                              if (!_passwordEdited) {
                                setState(() => _passwordEdited = true);
                              }
                            },
                            onSubmitted: (_) => _busy ? null : _submit(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                  child: Row(
                    children: [
                      CupertinoButton(
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: Text(text.text('取消')),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: CupertinoButton.filled(
                          onPressed: _busy ? null : _submit,
                          child: _submitting
                              ? const CupertinoActivityIndicator(
                                  color: CupertinoColors.white,
                                )
                              : Text(text.text(_editing ? '保存' : '连接')),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = context.l10n;
    final title = _editing ? text.text('编辑服务器') : text.text('添加服务器');
    if (_usesCupertinoPage) return _buildCupertinoPage(context);
    if (widget.cupertinoSheet) return _buildCupertinoSheet(context, title);
    final hostField = CoveTextFormField(
      controller: _hostController,
      focusNode: _hostFocus,
      keyboardType: TextInputType.url,
      textInputAction: TextInputAction.next,
      autofocus: DeviceLayout.isTv(context),
      autocorrect: false,
      enabled: !_busy,
      onChanged: _handleHostChanged,
      label: text.text('服务器地址'),
      placeholder: 'emby.example.com',
      onSubmitted: (_) => _usernameFocus.requestFocus(),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return text.text('请输入服务器地址');
        }
        return _parseHostInput(value) == null ? text.text('请输入有效的服务器地址') : null;
      },
    );
    final schemeField = CoveChoiceFormField<String>(
      value: _scheme,
      label: text.text('协议'),
      items: const [
        CoveChoiceItem(value: 'https', label: 'HTTPS'),
        CoveChoiceItem(value: 'http', label: 'HTTP'),
      ],
      enabled: !_busy,
      onChanged: _setScheme,
    );
    final portField = CoveTextFormField(
      controller: _portController,
      keyboardType: TextInputType.number,
      enabled: !_busy,
      label: text.text('端口'),
      placeholder: _scheme == 'https' ? '443' : '80',
      validator: (value) {
        if (value == null || value.trim().isEmpty) return null;
        final port = int.tryParse(value.trim());
        return port == null || port < 1 || port > 65535
            ? text.text('请输入有效端口')
            : null;
      },
    );
    final pathField = CoveTextFormField(
      controller: _pathController,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('路径（可选）'),
      placeholder: 'emby',
    );
    final displayNameField = CoveTextFormField(
      controller: _displayNameController,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('显示名称（可选）'),
      maxLength: 48,
    );
    final usernameField = CoveTextFormField(
      controller: _usernameController,
      focusNode: _usernameFocus,
      textInputAction: TextInputAction.next,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('用户名'),
      onSubmitted: (_) => _passwordFocus.requestFocus(),
      validator: (value) =>
          value == null || value.trim().isEmpty ? text.text('请输入用户名') : null,
    );
    final passwordField = CoveTextFormField(
      controller: _passwordController,
      focusNode: _passwordFocus,
      textInputAction: TextInputAction.done,
      obscureText: !_passwordVisible,
      enableSuggestions: false,
      autocorrect: false,
      enabled: !_busy,
      label: text.text('密码'),
      placeholder: _passwordController.text.isEmpty ? _savedPasswordMask : null,
      suffix: CoveIconButton(
        onPressed: _busy ? null : _togglePasswordVisibility,
        tooltip: _passwordVisible ? '隐藏密码' : '显示密码',
        icon: Icon(
          _passwordVisible
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
        ),
      ),
      onChanged: (_) {
        if (!_passwordEdited) setState(() => _passwordEdited = true);
      },
      onSubmitted: (_) => _busy ? null : _submit(),
    );

    if (DeviceLayout.isTv(context)) {
      return FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Form(
          key: _formKey,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                '输入完整服务器地址，然后填写账号信息。',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              hostField,
              const SizedBox(height: 16),
              usernameField,
              const SizedBox(height: 16),
              passwordField,
              const SizedBox(height: 12),
              CoveTvFocusable(
                onActivate: () => setState(
                  () => _advancedSettingsExpanded = !_advancedSettingsExpanded,
                ),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.tune_rounded, size: 20),
                      const SizedBox(width: 10),
                      const Expanded(child: Text('高级设置')),
                      Icon(
                        _advancedSettingsExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                      ),
                    ],
                  ),
                ),
              ),
              if (_advancedSettingsExpanded) ...[
                Row(
                  children: [
                    Expanded(child: schemeField),
                    const SizedBox(width: 12),
                    Expanded(child: portField),
                  ],
                ),
                const SizedBox(height: 14),
                pathField,
                const SizedBox(height: 14),
                displayNameField,
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  CoveButton(
                    tone: CoveButtonTone.text,
                    onPressed: _busy ? null : () => Navigator.of(context).pop(),
                    child: Text(text.text('取消')),
                  ),
                  const SizedBox(width: 12),
                  CoveButton(
                    onPressed: _busy ? null : _submit,
                    child: _submitting
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(text.text('连接')),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (widget.windowsDialog) {
      final contentHeight = (MediaQuery.sizeOf(context).height - 190)
          .clamp(320.0, 430.0)
          .toDouble();
      return CoveDialog(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
        title: Text(title),
        content: SizedBox(
          width: 620,
          height: contentHeight,
          child: Form(
            key: _formKey,
            child: Scrollbar(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(right: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    hostField,
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 150, child: schemeField),
                        const SizedBox(width: 12),
                        SizedBox(width: 130, child: portField),
                        const SizedBox(width: 12),
                        Expanded(child: pathField),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: displayNameField),
                        const SizedBox(width: 12),
                        Expanded(child: usernameField),
                      ],
                    ),
                    const SizedBox(height: 12),
                    passwordField,
                  ],
                ),
              ),
            ),
          ),
        ),
        actions: [
          CoveDialogAction(
            label: text.text('取消'),
            onPressed: _busy ? null : () => Navigator.of(context).pop(),
          ),
          CoveDialogAction(
            label: text.text(_testingConnection ? '正在测试...' : '测试连接'),
            onPressed: _busy ? null : _testConnection,
          ),
          CoveDialogAction(
            label: text.text(
              _submitting
                  ? (_editing ? '正在保存...' : '正在连接...')
                  : (_editing ? '保存' : '连接'),
            ),
            tone: CoveButtonTone.filled,
            onPressed: _busy ? null : _submit,
          ),
        ],
      );
    }

    final form = Form(
      key: _formKey,
      child: ListView(
        shrinkWrap: widget.embedded,
        children: [
          if (widget.embedded) ...[
            Text(title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 20),
          ],
          hostField,
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: schemeField),
              const SizedBox(width: 12),
              Expanded(child: portField),
            ],
          ),
          const SizedBox(height: 14),
          pathField,
          const SizedBox(height: 14),
          displayNameField,
          const SizedBox(height: 14),
          usernameField,
          const SizedBox(height: 14),
          passwordField,
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              CoveButton(
                tone: CoveButtonTone.text,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
                child: Text(text.text('取消')),
              ),
              const SizedBox(width: 8),
              CoveButton(
                onPressed: _busy ? null : _submit,
                child: _submitting
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(text.text('连接')),
              ),
            ],
          ),
        ],
      ),
    );
    if (widget.embedded) return form;
    final interfaceStyle = CoveDesignSystemScope.of(context);
    if (interfaceStyle == CoveInterfaceStyle.fluent ||
        interfaceStyle == CoveInterfaceStyle.cupertino) {
      return CovePageScaffold(
        title: title,
        body: SafeArea(
          child: Padding(padding: const EdgeInsets.all(24), child: form),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Padding(padding: const EdgeInsets.all(24), child: form),
      ),
    );
  }
}
