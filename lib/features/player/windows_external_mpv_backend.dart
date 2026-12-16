import 'windows_external_mpv_backend_contract.dart';
import 'windows_external_mpv_backend_stub.dart'
    if (dart.library.io) 'windows_external_mpv_backend_io.dart'
    as platform;

export 'windows_external_mpv_backend_contract.dart';

WindowsExternalMpvBackend createWindowsExternalMpvBackend() =>
    platform.createWindowsExternalMpvBackend();
