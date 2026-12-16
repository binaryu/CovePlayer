import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';

import 'lan_remote_models.dart';

typedef LanRemoteCommandHandler = Future<void> Function(
  LanRemoteCommand command,
);
typedef LanRemoteSettingHandler = Future<void> Function(
  String key,
  Object? value,
);

class LanRemoteBridge extends ChangeNotifier {
  LanRemoteBridge._();

  static final shared = LanRemoteBridge._();

  Object? _owner;
  LanRemoteCommandHandler? _handler;
  LanRemotePlaybackState _state = const LanRemotePlaybackState.unavailable();
  Object? _settingsOwner;
  Map<String, Object?> Function()? _settingsSnapshot;
  LanRemoteSettingHandler? _settingHandler;
  final Queue<_QueuedLanRemoteCommand> _commands = Queue();
  bool _drainingCommands = false;
  EditableTextState? _textInputState;
  String? _textInputSessionId;
  int _nextTextInputSession = 0;
  int _acceptedTextRevision = -1;

  static const _maximumPendingCommands = 12;
  static const _maximumCommandAge = Duration(seconds: 2);

  LanRemotePlaybackState get state => _state;

  void attachSettings(
    Object owner, {
    required Map<String, Object?> Function() snapshot,
    required LanRemoteSettingHandler handler,
  }) {
    _settingsOwner = owner;
    _settingsSnapshot = snapshot;
    _settingHandler = handler;
  }

  void detachSettings(Object owner) {
    if (!identical(_settingsOwner, owner)) return;
    _settingsOwner = null;
    _settingsSnapshot = null;
    _settingHandler = null;
  }

  void attach(Object owner, LanRemoteCommandHandler handler) {
    _owner = owner;
    _handler = handler;
  }

  void update(Object owner, LanRemotePlaybackState state) {
    if (!identical(_owner, owner)) return;
    _state = state;
    notifyListeners();
  }

  void detach(Object owner) {
    if (!identical(_owner, owner)) return;
    _owner = null;
    _handler = null;
    _state = const LanRemotePlaybackState.unavailable();
    notifyListeners();
  }

  Future<void> execute(LanRemoteCommand command) {
    if (_commands.length >= _maximumPendingCommands) {
      throw StateError('遥控命令过多，请稍后重试');
    }
    final completer = Completer<void>();
    _commands.add(_QueuedLanRemoteCommand(command, DateTime.now(), completer));
    if (!_drainingCommands) unawaited(_drainCommands());
    return completer.future;
  }

  Future<void> _executeNow(LanRemoteCommand command) async {
    if (_isNavigationCommand(command.type)) {
      await _executeNavigation(command.type);
      return;
    }
    final handler = _handler;
    if (handler == null || !_state.available) {
      throw StateError('当前没有可控制的播放器');
    }
    await handler(command);
  }

  Map<String, Object?> snapshot() => {
    ..._refreshTextInputSession(),
    ..._state.toJson(),
    'navigationAvailable': FocusManager.instance.primaryFocus != null,
    'settings': _settingsSnapshot?.call() ?? const <String, Object?>{},
  };

  Future<void> submitText(
    String text, {
    required String sessionId,
    required int revision,
    bool replace = true,
  }) async {
    if (text.length > 4096) throw StateError('输入内容过长');
    _refreshTextInputSession();
    final editable = _textInputState;
    if (editable == null) throw StateError('电视端当前没有可输入的文本框');
    if (sessionId != _textInputSessionId || revision <= _acceptedTextRevision) {
      throw StateError('文字输入会话已过期，请重新发送');
    }
    _acceptedTextRevision = revision;
    final controller = editable.widget.controller;
    final current = controller.value;
    final selection = current.selection.isValid
        ? current.selection
        : TextSelection.collapsed(offset: current.text.length);
    final value = replace
        ? TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          )
        : current.replaced(selection, text);
    controller.value = value;
    editable.requestKeyboard();
  }

  Future<void> updateSetting(String key, Object? value) async {
    final handler = _settingHandler;
    if (handler == null) throw StateError('电视端设置服务尚未就绪');
    await handler(key, value);
    notifyListeners();
  }

  Future<void> _drainCommands() async {
    _drainingCommands = true;
    try {
      while (_commands.isNotEmpty) {
        final queued = _commands.removeFirst();
        if (DateTime.now().difference(queued.queuedAt) > _maximumCommandAge) {
          queued.completer.completeError(StateError('遥控命令已过期，请重试'));
          continue;
        }
        try {
          await _executeNow(queued.command);
          queued.completer.complete();
        } on Object catch (error, stackTrace) {
          queued.completer.completeError(error, stackTrace);
        }
      }
    } finally {
      _drainingCommands = false;
    }
  }

  Map<String, Object?> _refreshTextInputSession() {
    final editable = _editableTextState();
    if (!identical(editable, _textInputState)) {
      _textInputState = editable;
      _acceptedTextRevision = -1;
      _textInputSessionId = editable == null
          ? null
          : 'input-${++_nextTextInputSession}';
    }
    return {
      'textInputAvailable': editable != null,
      'textInputSessionId': _textInputSessionId,
      'textInputRevision': _acceptedTextRevision,
    };
  }

  bool _isNavigationCommand(LanRemoteCommandType type) => switch (type) {
    LanRemoteCommandType.navigateUp ||
    LanRemoteCommandType.navigateDown ||
    LanRemoteCommandType.navigateLeft ||
    LanRemoteCommandType.navigateRight ||
    LanRemoteCommandType.activate ||
    LanRemoteCommandType.back => true,
    _ => false,
  };

  Future<void> _executeNavigation(LanRemoteCommandType type) async {
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    if (focus == null || context == null) {
      throw StateError('电视端当前没有可导航的界面');
    }
    switch (type) {
      case LanRemoteCommandType.navigateUp:
        focus.focusInDirection(TraversalDirection.up);
      case LanRemoteCommandType.navigateDown:
        focus.focusInDirection(TraversalDirection.down);
      case LanRemoteCommandType.navigateLeft:
        focus.focusInDirection(TraversalDirection.left);
      case LanRemoteCommandType.navigateRight:
        focus.focusInDirection(TraversalDirection.right);
      case LanRemoteCommandType.activate:
        final action = Actions.maybeFind<ActivateIntent>(context);
        if (action == null) {
          throw StateError('当前焦点项目不可确认');
        }
        Actions.invoke(context, const ActivateIntent());
      case LanRemoteCommandType.back:
        final navigator = Navigator.maybeOf(context);
        if (navigator == null || !await navigator.maybePop()) {
          throw StateError('当前页面无法返回');
        }
      default:
        throw StateError('不是导航命令');
    }
  }

  EditableTextState? _editableTextState() {
    final context = FocusManager.instance.primaryFocus?.context;
    if (context == null) return null;
    if (context case final StatefulElement element) {
      final state = element.state;
      if (state is EditableTextState) return state;
    }
    return context.findAncestorStateOfType<EditableTextState>();
  }
}

class _QueuedLanRemoteCommand {
  const _QueuedLanRemoteCommand(this.command, this.queuedAt, this.completer);

  final LanRemoteCommand command;
  final DateTime queuedAt;
  final Completer<void> completer;
}
