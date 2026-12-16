import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../core/storage/app_data_directory.dart';
import 'windows_external_mpv_backend_contract.dart';

WindowsExternalMpvBackend createWindowsExternalMpvBackend() =>
    WindowsExternalMpvIoBackend();

class WindowsExternalMpvIoBackend implements WindowsExternalMpvBackend {
  WindowsExternalMpvIoBackend({
    AppDataDirectory? appDataDirectory,
    DateTime Function()? now,
  }) : _appDataDirectory = appDataDirectory ?? AppDataDirectory.shared,
       _now = now ?? DateTime.now;

  static const _sessionRootName = 'external-mpv';
  static const _manifestName = 'session.json';
  static const _assName = 'danmaku.ass';
  static const _maximumAssCharacters = 32 * 1024 * 1024;

  final AppDataDirectory _appDataDirectory;
  final DateTime Function() _now;

  @override
  Future<void> cleanupStaleSessions() async {
    if (!Platform.isWindows) return;
    final root = await _sessionRoot();
    if (!await root.exists()) return;
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      try {
        final manifest = File(_join(entity.path, _manifestName));
        var processId = 0;
        if (await manifest.exists()) {
          final decoded = jsonDecode(await manifest.readAsString());
          if (decoded is Map<String, dynamic>) {
            processId = (decoded['pid'] as num?)?.round() ?? 0;
          }
        }
        if (processId > 0 && _isProcessRunning(processId)) continue;
        await _deleteOwnedSessionDirectory(root, entity);
      } on Object {
        // A corrupt leftover must not block application startup or playback.
      }
    }
  }

  @override
  Future<WindowsExternalMpvManagedProcess> launch(
    WindowsExternalMpvLaunchSpec spec,
  ) async {
    if (!Platform.isWindows) {
      throw const WindowsExternalMpvBackendException('当前平台不支持受管 mpv 会话');
    }
    if (!spec.config.isConfigured) {
      throw const WindowsExternalMpvBackendException('请先在设置中选择 mpv 可执行文件');
    }
    final assContents = spec.assContents;
    if (assContents != null && assContents.length > _maximumAssCharacters) {
      throw const WindowsExternalMpvBackendException('弹幕 ASS 超过大小限制');
    }

    await cleanupStaleSessions();
    final root = await _sessionRoot();
    await root.create(recursive: true);
    final sessionId = _randomSessionId();
    final sessionDirectory = Directory(_join(root.path, sessionId));
    await sessionDirectory.create();
    final assFile = assContents == null || assContents.isEmpty
        ? null
        : File(_join(sessionDirectory.path, _assName));
    if (assFile != null) {
      await assFile.writeAsString(assContents!, encoding: utf8, flush: true);
    }
    final pipePath = r'\\.\pipe\CovePlayer-mpv-' + sessionId;
    final arguments = WindowsExternalMpvArguments.build(
      spec: spec,
      pipePath: pipePath,
      assPath: assFile?.path,
    );

    Process process;
    try {
      process = await Process.start(
        spec.config.executablePath,
        arguments,
        runInShell: false,
        mode: ProcessStartMode.normal,
      );
    } on Object {
      await _deleteOwnedSessionDirectory(root, sessionDirectory);
      throw const WindowsExternalMpvBackendException('无法启动配置的 mpv 可执行文件');
    }
    unawaited(process.stdout.drain<void>().catchError((Object _) {}));
    unawaited(process.stderr.drain<void>().catchError((Object _) {}));
    await File(_join(sessionDirectory.path, _manifestName)).writeAsString(
      jsonEncode({
        'version': 1,
        'pid': process.pid,
        'createdAt': _now().toUtc().toIso8601String(),
      }),
      flush: true,
    );

    _WindowsMpvIpc ipc;
    try {
      ipc = await _WindowsMpvIpc.connect(
        pipePath,
        expectedServerProcessId: process.pid,
        timeout: const Duration(seconds: 8),
      );
    } on Object {
      unawaited(
        process.exitCode.whenComplete(
          () => _deleteOwnedSessionDirectory(root, sessionDirectory),
        ),
      );
      throw const WindowsExternalMpvBackendException('mpv 已启动，但未能建立受管 IPC 会话');
    }
    return _WindowsExternalMpvProcess(
      process,
      ipc,
      () => _deleteOwnedSessionDirectory(root, sessionDirectory),
    );
  }

  Future<Directory> _sessionRoot() async {
    final appRoot = await _appDataDirectory.root();
    return Directory(_join(appRoot.temporaryDirectory.path, _sessionRootName));
  }

  String _randomSessionId() {
    final random = math.Random.secure();
    return List<int>.generate(
      16,
      (_) => random.nextInt(256),
    ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
  }

  bool _isProcessRunning(int processId) {
    final open = OpenProcess(
      PROCESS_QUERY_LIMITED_INFORMATION,
      false,
      processId,
    );
    final handle = open.value;
    if (!handle.isValid) return false;
    final exitCode = calloc<Uint32>();
    try {
      final result = GetExitCodeProcess(handle, exitCode);
      return result.value && exitCode.value == STILL_ACTIVE;
    } finally {
      free(exitCode);
      CloseHandle(handle);
    }
  }

  Future<void> _deleteOwnedSessionDirectory(
    Directory root,
    Directory candidate,
  ) async {
    final separator = Platform.pathSeparator;
    final rootPrefix = '${root.absolute.path.toLowerCase()}$separator';
    final candidatePath = candidate.absolute.path.toLowerCase();
    if (!candidatePath.startsWith(rootPrefix) || candidatePath == root.path) {
      return;
    }
    if (await candidate.exists()) await candidate.delete(recursive: true);
  }

  String _join(String parent, String child) =>
      '$parent${Platform.pathSeparator}$child';
}

class _WindowsExternalMpvProcess implements WindowsExternalMpvManagedProcess {
  _WindowsExternalMpvProcess(this._process, this._ipc, this._cleanup)
    : pid = _process.pid {
    _ipcSubscription = _ipc.events.listen(
      _events.add,
      onError: _events.addError,
      onDone: _closeEvents,
    );
    exitCode = _process.exitCode.then((code) async {
      await _ipc.close();
      await _closeEvents();
      try {
        await _cleanup();
      } on Object {
        // Temp cleanup is best effort after the external process exits.
      }
      return code;
    });
  }

  final Process _process;
  final _WindowsMpvIpc _ipc;
  final Future<void> Function() _cleanup;
  final StreamController<Map<String, Object?>> _events =
      StreamController<Map<String, Object?>>.broadcast();
  late final StreamSubscription<Map<String, Object?>> _ipcSubscription;
  var _disconnected = false;

  @override
  final int pid;

  @override
  late final Future<int> exitCode;

  @override
  Stream<Map<String, Object?>> get events => _events.stream;

  @override
  Future<void> send(Map<String, Object?> message) {
    if (_disconnected) {
      throw const WindowsExternalMpvBackendException('mpv IPC 已断开');
    }
    return _ipc.send(message);
  }

  @override
  Future<void> disconnect() async {
    if (_disconnected) return;
    _disconnected = true;
    await _ipcSubscription.cancel();
    await _ipc.close();
    await _closeEvents();
  }

  Future<void> _closeEvents() async {
    if (!_events.isClosed) await _events.close();
  }
}

class _WindowsMpvIpc {
  _WindowsMpvIpc._(
    this._isolate,
    this._receivePort,
    this._receiveSubscription,
    this._commandPort,
    this._events,
    this._closed,
  );

  static const _maximumMessageBytes = 64 * 1024;

  final Isolate _isolate;
  final ReceivePort _receivePort;
  final StreamSubscription<dynamic> _receiveSubscription;
  final SendPort _commandPort;
  final StreamController<Map<String, Object?>> _events;
  final Completer<void> _closed;
  var _closing = false;

  Stream<Map<String, Object?>> get events => _events.stream;

  static Future<_WindowsMpvIpc> connect(
    String pipePath, {
    required int expectedServerProcessId,
    required Duration timeout,
  }) async {
    final receivePort = ReceivePort();
    final ready = Completer<SendPort>();
    final closed = Completer<void>();
    final events = StreamController<Map<String, Object?>>.broadcast();
    late final Isolate isolate;
    late final StreamSubscription<dynamic> subscription;
    subscription = receivePort.listen((message) {
      if (message is! Map<dynamic, dynamic>) return;
      final type = message['type'];
      if (type == 'ready' && message['port'] is SendPort) {
        if (!ready.isCompleted) ready.complete(message['port'] as SendPort);
        return;
      }
      if (type == 'event' && message['value'] is Map<dynamic, dynamic>) {
        final raw = message['value'] as Map<dynamic, dynamic>;
        events.add(<String, Object?>{
          for (final entry in raw.entries)
            if (entry.key is String) entry.key as String: entry.value,
        });
        return;
      }
      if (type == 'error') {
        final error = WindowsExternalMpvBackendException(
          message['message'] as String? ?? 'mpv IPC 连接失败',
        );
        if (!ready.isCompleted) {
          ready.completeError(error);
        } else if (!events.isClosed) {
          events.addError(error);
        }
        return;
      }
      if (type == 'closed') {
        if (!ready.isCompleted) {
          ready.completeError(
            const WindowsExternalMpvBackendException('mpv IPC 在连接前关闭'),
          );
        }
        if (!closed.isCompleted) closed.complete();
        if (!events.isClosed) unawaited(events.close());
      }
    });
    isolate = await Isolate.spawn<List<Object?>>(_mpvIpcWorker, [
      receivePort.sendPort,
      pipePath,
      expectedServerProcessId,
      timeout.inMilliseconds,
      _maximumMessageBytes,
    ]);
    try {
      final commandPort = await ready.future.timeout(timeout);
      return _WindowsMpvIpc._(
        isolate,
        receivePort,
        subscription,
        commandPort,
        events,
        closed,
      );
    } on Object {
      isolate.kill(priority: Isolate.immediate);
      await subscription.cancel();
      receivePort.close();
      if (!events.isClosed) await events.close();
      rethrow;
    }
  }

  Future<void> send(Map<String, Object?> message) async {
    if (_closing) {
      throw const WindowsExternalMpvBackendException('mpv IPC 已断开');
    }
    final encoded = jsonEncode(message);
    if (utf8.encode(encoded).length > _maximumMessageBytes) {
      throw const WindowsExternalMpvBackendException('mpv IPC 命令超过大小限制');
    }
    _commandPort.send({'type': 'write', 'value': encoded});
  }

  Future<void> close() async {
    if (_closing) return;
    _closing = true;
    _commandPort.send(const {'type': 'close'});
    try {
      await _closed.future.timeout(const Duration(seconds: 1));
    } on Object {
      _isolate.kill(priority: Isolate.immediate);
    }
    await _receiveSubscription.cancel();
    _receivePort.close();
    if (!_events.isClosed) await _events.close();
  }
}

typedef _GetNamedPipeServerProcessIdNative =
    Int32 Function(Pointer<Void>, Pointer<Uint32>);
typedef _GetNamedPipeServerProcessIdDart =
    int Function(Pointer<Void>, Pointer<Uint32>);

Future<void> _mpvIpcWorker(List<Object?> arguments) async {
  final parent = arguments[0]! as SendPort;
  final pipePath = arguments[1]! as String;
  final expectedProcessId = arguments[2]! as int;
  final timeoutMilliseconds = arguments[3]! as int;
  final maximumMessageBytes = arguments[4]! as int;
  final pipeName = pipePath.toNativeUtf16();
  HANDLE? handle;
  var handleClosed = false;
  try {
    final deadline = DateTime.now().add(
      Duration(milliseconds: timeoutMilliseconds),
    );
    while (DateTime.now().isBefore(deadline)) {
      final opened = CreateFile(
        PCWSTR(pipeName),
        GENERIC_READ | GENERIC_WRITE,
        const FILE_SHARE_MODE(0),
        null,
        OPEN_EXISTING,
        FILE_ATTRIBUTE_NORMAL,
        null,
      );
      if (opened.value.isValid) {
        handle = opened.value;
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 40));
    }
    if (handle == null) {
      parent.send(const {'type': 'error', 'message': '等待 mpv IPC 超时'});
      parent.send(const {'type': 'closed'});
      return;
    }

    final kernel32 = DynamicLibrary.open('kernel32.dll');
    final getServerProcessId = kernel32
        .lookupFunction<
          _GetNamedPipeServerProcessIdNative,
          _GetNamedPipeServerProcessIdDart
        >('GetNamedPipeServerProcessId');
    final serverProcessId = calloc<Uint32>();
    try {
      final verified =
          getServerProcessId(handle.cast<Void>(), serverProcessId) != 0 &&
          serverProcessId.value == expectedProcessId;
      if (!verified) {
        parent.send(const {'type': 'error', 'message': 'mpv IPC 进程身份校验失败'});
        CloseHandle(handle);
        handleClosed = true;
        parent.send(const {'type': 'closed'});
        return;
      }
    } finally {
      free(serverProcessId);
    }

    final commands = ReceivePort();
    final available = calloc<Uint32>();
    final bytesRead = calloc<Uint32>();
    final bytesWritten = calloc<Uint32>();
    var pending = <int>[];
    var closed = false;
    Timer? pollTimer;
    final workerDone = Completer<void>();

    void closePipe({String? error}) {
      if (closed) return;
      closed = true;
      pollTimer?.cancel();
      commands.close();
      if (error != null) {
        parent.send({'type': 'error', 'message': error});
      }
      CloseHandle(handle!);
      handleClosed = true;
      parent.send(const {'type': 'closed'});
      if (!workerDone.isCompleted) workerDone.complete();
    }

    void writeMessage(String value) {
      final payload = utf8.encode('$value\n');
      if (payload.length > maximumMessageBytes) {
        closePipe(error: 'mpv IPC 命令超过大小限制');
        return;
      }
      final buffer = calloc<Uint8>(payload.length);
      try {
        buffer.asTypedList(payload.length).setAll(0, payload);
        final result = WriteFile(
          handle!,
          buffer,
          payload.length,
          bytesWritten,
          null,
        );
        if (!result.value || bytesWritten.value != payload.length) {
          closePipe(error: '写入 mpv IPC 失败');
        }
      } finally {
        free(buffer);
      }
    }

    void readAvailable() {
      if (closed) return;
      final peeked = PeekNamedPipe(handle!, null, 0, null, available, null);
      if (!peeked.value) {
        closePipe();
        return;
      }
      if (available.value == 0) return;
      final length = math.min(available.value, 8192);
      final buffer = calloc<Uint8>(length);
      try {
        final result = ReadFile(handle, buffer, length, bytesRead, null);
        if (!result.value) {
          closePipe();
          return;
        }
        pending.addAll(buffer.asTypedList(bytesRead.value));
      } finally {
        free(buffer);
      }
      if (pending.length > maximumMessageBytes) {
        closePipe(error: 'mpv IPC 响应超过大小限制');
        return;
      }
      while (true) {
        final newline = pending.indexOf(10);
        if (newline < 0) break;
        var line = pending.sublist(0, newline);
        pending = pending.sublist(newline + 1);
        if (line.isNotEmpty && line.last == 13) {
          line = line.sublist(0, line.length - 1);
        }
        if (line.isEmpty) continue;
        try {
          final decoded = jsonDecode(utf8.decode(line));
          if (decoded is Map<String, dynamic>) {
            parent.send({'type': 'event', 'value': decoded});
          }
        } on Object {
          closePipe(error: 'mpv IPC 返回了无效 JSON');
          return;
        }
      }
    }

    commands.listen((message) {
      if (message is! Map<dynamic, dynamic> || closed) return;
      switch (message['type']) {
        case 'write':
          final value = message['value'];
          if (value is String) writeMessage(value);
          break;
        case 'close':
          closePipe();
          break;
      }
    });
    pollTimer = Timer.periodic(
      const Duration(milliseconds: 25),
      (_) => readAvailable(),
    );
    parent.send({'type': 'ready', 'port': commands.sendPort});
    await workerDone.future;
    free(available);
    free(bytesRead);
    free(bytesWritten);
  } on Object {
    parent.send(const {'type': 'error', 'message': 'mpv IPC 初始化失败'});
    parent.send(const {'type': 'closed'});
    final opened = handle;
    if (!handleClosed && opened != null && opened.isValid) {
      CloseHandle(opened);
    }
  } finally {
    free(pipeName);
  }
}
