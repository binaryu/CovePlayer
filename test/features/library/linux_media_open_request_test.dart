import 'package:cove_player/features/library/windows_media_open_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses POSIX absolute paths and URIs when posix is true', () {
    expect(
      WindowsMediaOpenRequest.pathFrom('/tmp/movie.mkv', posix: true),
      '/tmp/movie.mkv',
    );
    expect(
      WindowsMediaOpenRequest.pathFrom('file:///tmp/my%20movie.mp4', posix: true),
      '/tmp/my movie.mp4',
    );
    expect(
      WindowsMediaOpenRequest.pathFrom(
        'coveplayer://open?file=file%3A%2F%2F%2Ftmp%2Fmovie.mp4',
        posix: true,
      ),
      '/tmp/movie.mp4',
    );
  });

  test('rejects unsupported, relative, and malformed POSIX requests', () {
    expect(
      WindowsMediaOpenRequest.pathFrom('relative/movie.mp4', posix: true),
      isNull,
    );
    expect(
      WindowsMediaOpenRequest.pathFrom('/tmp/readme.txt', posix: true),
      isNull,
    );
    expect(
      WindowsMediaOpenRequest.pathFrom('/tmp/movie.mp4\u0000', posix: true),
      isNull,
    );
  });
}
