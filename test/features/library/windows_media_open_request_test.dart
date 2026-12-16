import 'dart:io';

import 'package:cove_player/features/library/local_media_policy.dart';
import 'package:cove_player/features/library/windows_media_open_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WindowsMediaOpenRequest', () {
    test('accepts absolute paths and supported file URLs', () {
      expect(
        WindowsMediaOpenRequest.pathFrom(r'C:\Media\Movie.MKV'),
        r'C:\Media\Movie.MKV',
      );
      expect(
        WindowsMediaOpenRequest.pathFrom('file:///C:/Media/My%20Movie.mp4'),
        r'C:\Media\My Movie.mp4',
      );
      expect(
        WindowsMediaOpenRequest.pathFrom(
          'coveplayer://open?file=file:///C:/Media/Episode%2001.mkv',
        ),
        r'C:\Media\Episode 01.mkv',
      );
      expect(
        WindowsMediaOpenRequest.pathFrom(
          'coveplayer://open?file=file%3A%2F%2F%2FC%3A%2FMedia%2FSong.flac',
        ),
        r'C:\Media\Song.flac',
      );
    });

    test('rejects relative, remote, ambiguous, and unsupported requests', () {
      for (final request in <String>[
        r'Media\Movie.mkv',
        r'C:Media\Movie.mkv',
        r'\\server\share\Movie.mkv',
        'file://server/share/Movie.mkv',
        'file:///C:/Media/Notes.txt',
        'file:///C:/Media/Movie.mkv?token=value',
        'coveplayer://open?file=https://example.com/Movie.mkv',
        'coveplayer://open?file=file:///C:/Media/Movie.mkv&mode=play',
        'coveplayer://open?file=file:///C:/One.mkv&file=file:///C:/Two.mkv',
        'coveplayer://other?file=file:///C:/Media/Movie.mkv',
      ]) {
        expect(
          WindowsMediaOpenRequest.pathFrom(request),
          isNull,
          reason: request,
        );
      }
    });
  });

  test('Windows runner and Dart use the same playable extension whitelist', () {
    final source = File(
      'windows/runner/windows_open_request.cpp',
    ).readAsStringSync();
    final definition = RegExp(
      r'kPlayableExtensionsCsv\[\]\s*=\s*((?:\s*L"[^"]*"\s*)+);',
      multiLine: true,
    ).firstMatch(source);
    expect(definition, isNotNull);
    final nativeExtensions = RegExp(r'L"([^"]*)"')
        .allMatches(definition!.group(1)!)
        .map((match) => match.group(1)!)
        .join()
        .split(';')
        .where((value) => value.isNotEmpty)
        .toSet();
    expect(nativeExtensions, LocalMediaPolicy.playableExtensions);
  });

  test('Windows relay contract keeps IPC and registration user-scoped', () {
    final source = File(
      'windows/runner/windows_open_request.cpp',
    ).readAsStringSync();
    expect(source, contains('PIPE_REJECT_REMOTE_CLIENTS'));
    expect(source, contains('kMaximumRequestBytes = 32 * 1024'));
    expect(source, contains('D:P(A;;GA;;;SY)(A;;GA;;;'));
    expect(source, contains('PostMessageW(window_, kCoveOpenRequestMessage'));
    expect(source, contains(r'Software\\RegisteredApplications'));
    expect(source, contains(r'\\OpenWithProgids'));
    expect(source, contains('URL Protocol'));
  });
}
