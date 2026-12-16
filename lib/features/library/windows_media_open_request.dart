import 'local_media_policy.dart';

/// Strict, platform-independent parser for requests accepted by the Windows
/// runner. File existence is checked separately by the IO coordinator.
abstract final class WindowsMediaOpenRequest {
  static String? pathFrom(String request) {
    final value = request.trim();
    if (value.isEmpty || value.contains('\u0000')) return null;

    final rawPath = _absoluteDrivePath(value);
    if (rawPath != null) return _supported(rawPath);

    final uri = Uri.tryParse(value);
    if (uri == null || uri.fragment.isNotEmpty) return null;
    if (uri.scheme.toLowerCase() == 'file') {
      return _pathFromFileUri(uri);
    }
    if (uri.scheme.toLowerCase() != 'coveplayer' ||
        uri.host.toLowerCase() != 'open' ||
        (uri.path.isNotEmpty && uri.path != '/') ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return null;
    }
    final parameters = uri.queryParametersAll;
    if (parameters.length != 1 ||
        parameters['file']?.length != 1 ||
        parameters['file']!.single.isEmpty) {
      return null;
    }
    final nested = Uri.tryParse(parameters['file']!.single);
    if (nested == null || nested.scheme.toLowerCase() != 'file') return null;
    return _pathFromFileUri(nested);
  }

  static String? _pathFromFileUri(Uri uri) {
    if (uri.query.isNotEmpty ||
        uri.fragment.isNotEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort ||
        (uri.host.isNotEmpty && uri.host.toLowerCase() != 'localhost')) {
      return null;
    }
    try {
      return _supported(uri.toFilePath(windows: true));
    } on FormatException {
      return null;
    } on UnsupportedError {
      return null;
    }
  }

  static String? _absoluteDrivePath(String value) {
    if (value.length < 3 ||
        !_isAsciiLetter(value.codeUnitAt(0)) ||
        value.codeUnitAt(1) != 0x3a ||
        (value.codeUnitAt(2) != 0x5c && value.codeUnitAt(2) != 0x2f)) {
      return null;
    }
    return value.replaceAll('/', r'\');
  }

  static bool _isAsciiLetter(int value) =>
      (value >= 0x41 && value <= 0x5a) || (value >= 0x61 && value <= 0x7a);

  static String? _supported(String path) {
    final absolute = _absoluteDrivePath(path);
    if (absolute == null || !LocalMediaPolicy.supportsPath(absolute)) {
      return null;
    }
    return absolute;
  }
}
