import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';

/// Describes where app-owned files are stored for this process.
///
/// In Windows portable mode this root also owns the isolated secure-storage
/// file, so a package cannot reuse the installed app's credentials or session.
enum AppDataRootKind { system, portable }

class AppDataRoot {
  const AppDataRoot({
    required this.kind,
    required this.rootDirectory,
    required this.applicationSupportDirectory,
    required this.cacheDirectory,
    required this.temporaryDirectory,
    required this.downloadsDirectory,
  });

  final AppDataRootKind kind;
  final Directory rootDirectory;
  final Directory applicationSupportDirectory;
  final Directory cacheDirectory;
  final Directory temporaryDirectory;
  final Directory downloadsDirectory;

  bool get isPortable => kind == AppDataRootKind.portable;
}

/// Resolves the single file-data layout used by the current process.
///
/// Windows portable mode is opt-in: pass [portableArgument] or place an empty
/// [portableMarkerFileName] beside `CovePlayer.exe`. The marker is read once,
/// so adding or removing it while the app runs cannot split files between two
/// roots. Existing system data is never copied, moved or deleted implicitly.
class AppDataDirectory {
  AppDataDirectory({
    Future<Directory> Function()? systemApplicationSupportDirectory,
    bool? isWindows,
    Directory? executableDirectory,
    List<String>? executableArguments,
    bool? portableMode,
    bool Function(File)? markerExists,
  }) : _systemApplicationSupportDirectory =
           systemApplicationSupportDirectory ?? getApplicationSupportDirectory,
       _isWindows =
           isWindows ?? (!kIsWeb && (Platform.isWindows || Platform.isLinux)),
       _executableDirectoryOverride = executableDirectory,
       _executableArgumentsOverride = executableArguments,
       _portableModeOverride = portableMode,
       _markerExists = markerExists ?? ((file) => file.existsSync());

  static final shared = AppDataDirectory();

  static const portableArgument = '--cove-portable';
  static const portableMarkerFileName = 'CovePlayer.portable';
  static const portableRootDirectoryName = 'userdata';

  final Future<Directory> Function() _systemApplicationSupportDirectory;
  final bool _isWindows;
  final Directory? _executableDirectoryOverride;
  final List<String>? _executableArgumentsOverride;
  final bool? _portableModeOverride;
  final bool Function(File) _markerExists;

  late final bool _portableRequested = _resolvePortableRequest();
  late final Future<AppDataRoot> _root = _resolveRoot();

  /// Whether this process is using the explicit Windows portable layout.
  bool get portableRequested => _portableRequested;

  /// The marker that enables portable mode when it exists beside the executable.
  File get portableMarkerFile =>
      File(_join(_executableDirectory.path, portableMarkerFileName));

  /// Returns the resolved root and its child-directory boundaries.
  Future<AppDataRoot> root() => _root;

  /// The equivalent of `getApplicationSupportDirectory()` for Cove-owned files.
  Future<Directory> applicationSupportDirectory() async =>
      (await root()).applicationSupportDirectory;

  AppDataRoot? get portableRoot {
    if (!_portableRequested) return null;
    return _portableRoot();
  }

  Future<AppDataRoot> _resolveRoot() async {
    final selectedPortableRoot = portableRoot;
    if (selectedPortableRoot != null) return selectedPortableRoot;

    final directory = await _systemApplicationSupportDirectory();
    return AppDataRoot(
      kind: AppDataRootKind.system,
      rootDirectory: directory,
      applicationSupportDirectory: directory,
      cacheDirectory: Directory(_join(directory.path, 'cache')),
      temporaryDirectory: Directory(_join(directory.path, 'temp')),
      downloadsDirectory: Directory(_join(directory.path, 'downloads')),
    );
  }

  AppDataRoot _portableRoot() {
    final rootDirectory = Directory(
      _join(_executableDirectory.path, portableRootDirectoryName),
    );
    return AppDataRoot(
      kind: AppDataRootKind.portable,
      rootDirectory: rootDirectory,
      applicationSupportDirectory: Directory(_join(rootDirectory.path, 'data')),
      cacheDirectory: Directory(_join(rootDirectory.path, 'cache')),
      temporaryDirectory: Directory(_join(rootDirectory.path, 'temp')),
      downloadsDirectory: Directory(_join(rootDirectory.path, 'downloads')),
    );
  }

  bool _resolvePortableRequest() {
    if (!_isWindows) return false;
    final override = _portableModeOverride;
    if (override != null) return override;
    return _executableArguments.contains(portableArgument) ||
        _markerExists(portableMarkerFile);
  }

  Directory get _executableDirectory =>
      _executableDirectoryOverride ?? File(Platform.resolvedExecutable).parent;

  List<String> get _executableArguments =>
      _executableArgumentsOverride ?? Platform.executableArguments;

  String _join(String parent, String child) =>
      '$parent${Platform.pathSeparator}$child';
}
