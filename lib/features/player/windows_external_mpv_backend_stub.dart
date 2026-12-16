import 'windows_external_mpv_backend_contract.dart';

WindowsExternalMpvBackend createWindowsExternalMpvBackend() =>
    const _UnsupportedWindowsExternalMpvBackend();

class _UnsupportedWindowsExternalMpvBackend
    implements WindowsExternalMpvBackend {
  const _UnsupportedWindowsExternalMpvBackend();

  @override
  Future<void> cleanupStaleSessions() async {}

  @override
  Future<WindowsExternalMpvManagedProcess> launch(
    WindowsExternalMpvLaunchSpec spec,
  ) => throw const WindowsExternalMpvBackendException('当前平台不支持受管 mpv 会话');
}
