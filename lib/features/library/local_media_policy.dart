import 'media_source.dart';

abstract final class LocalMediaPolicy {
  static const videoExtensions = <String>{
    'avi',
    'flv',
    'm4v',
    'mkv',
    'mov',
    'mp4',
    'mpeg',
    'mpg',
    'ts',
    'webm',
    'wmv',
  };

  static const audioExtensions = <String>{
    'aac',
    'alac',
    'flac',
    'm4a',
    'mp3',
    'ogg',
    'opus',
    'wav',
    'wma',
  };

  static const playableExtensions = <String>{
    ...videoExtensions,
    ...audioExtensions,
  };

  static MediaResourceKind? kindForPath(String path) {
    final extension = extensionFor(path);
    if (videoExtensions.contains(extension)) return MediaResourceKind.video;
    if (audioExtensions.contains(extension)) return MediaResourceKind.audio;
    return null;
  }

  static bool supportsPath(String path) => kindForPath(path) != null;

  static String extensionFor(String path) {
    final normalized = path.replaceAll('\\', '/');
    final name = normalized.split('/').last;
    final dot = name.lastIndexOf('.');
    if (dot <= 0 || dot == name.length - 1) return '';
    return name.substring(dot + 1).toLowerCase();
  }
}
