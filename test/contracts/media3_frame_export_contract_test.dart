import 'dart:io';

import 'package:cove_player/player/platform_channel_contract.dart';
import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  test('Media3 current-frame export stays within the native save boundary', () {
    final playerPage = readPlayerLibrary();
    final mainActivity = _frameExportSources();

    expect(CovePlatformChannels.media3ControlMethods, contains('exportFrame'));
    expect(playerPage, contains("'exportFrame'"));
    expect(playerPage, contains('_isAndroid && !_usesMpv'));
    expect(mainActivity, contains('"exportFrame" ->'));
    expect(mainActivity, contains('media3Player.exportFrame('));
    expect(mainActivity, contains('Intent(Intent.ACTION_CREATE_DOCUMENT)'));
    expect(mainActivity, contains('Intent.CATEGORY_OPENABLE'));
    expect(mainActivity, contains('setType("image/png")'));
    expect(mainActivity, contains('putExtra(Intent.EXTRA_TITLE, filename)'));
    expect(mainActivity, isNot(contains('registerForActivityResult')));
    expect(mainActivity, isNot(contains('ActivityResultContracts')));
    expect(
      mainActivity,
      contains('contentResolver.openOutputStream(uri, "w")'),
    );
    expect(mainActivity, contains('Bitmap.CompressFormat.PNG'));
    expect(mainActivity, contains('captureDisplayedFrame { displayedFrame ->'));
    expect(mainActivity, contains('PixelCopy.request(surface, bitmap'));
    expect(mainActivity, contains('is TextureView'));
    expect(
      mainActivity,
      contains(
        'decodeExportFrame(url, headers, positionMs, session, callback)',
      ),
    );
    expect(mainActivity, contains('retriever.getFrameAtTime('));
    expect(
      mainActivity,
      contains('MediaMetadataRetriever.OPTION_CLOSEST_SYNC'),
    );
    expect(mainActivity, contains(r'return "CovePlayer-frame-$timestamp.png"'));
  });

  test(
    'Media3 frame export has controlled outcomes and clears replacement work',
    () {
      final mainActivity = _frameExportSources();

      for (final status in [
        '"saved"',
        '"cancelled"',
        '"unsupported"',
        '"failed"',
        '"in_progress"',
      ]) {
        expect(mainActivity, contains(status));
      }
      expect(
        mainActivity,
        contains('frameExportCancellationListener?.invoke()'),
      );
      expect(mainActivity, contains('pendingFrameExport?.bitmap?.recycle()'));
      expect(
        mainActivity,
        contains('thumbnailHeaders = CoveNetworkPolicy.withUserAgent(headers)'),
      );
      expect(
        mainActivity,
        contains('HashMap(CoveNetworkPolicy.withUserAgent(headers))'),
      );
    },
  );

  test('Media3 frame export completes failed and cancelled native paths', () {
    final mainActivity = _frameExportSources();

    expect(
      mainActivity,
      contains('launchFrameDocument(suggestedFrameFilename())'),
    );
    expect(
      mainActivity,
      contains(
        'startActivityForResult(documentIntent, frameDocumentRequestCode)',
      ),
    );
    expect(
      mainActivity,
      contains(
        'override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?)',
      ),
    );
    expect(
      mainActivity,
      contains('resultCode != Activity.RESULT_OK || uri == null'),
    );
    expect(mainActivity, contains('catch (error: Exception) {'));
    expect(mainActivity, contains('finishFrameExport("failed")'));
    expect(
      mainActivity,
      matches(RegExp(r'override fun onDestroy\(\) \{.*?cancelFrameExport\(\).*?super.onDestroy', dotAll: true)),
    );
    expect(mainActivity, contains('val result = activeFrameExportResult'));
    expect(mainActivity, contains('activeFrameExportResult = null'));
    expect(mainActivity, contains('clearFrameExport()'));
    expect(mainActivity, contains('result?.success(status)'));
  });

  test(
    'offline-only playback never reopens a stream for preview or export',
    () {
      final playerPage = readPlayerLibrary();
      final mainActivity = _frameExportSources();

      expect(
        playerPage,
        matches(
          RegExp(r'_isAndroid\s*&&\s*!_usesMpv\s*&&\s*!_source\.offlineOnly'),
        ),
      );
      expect(
        playerPage,
        matches(
          RegExp(r'_isAndroid\s*&&\s*!_usesMpv\s*&&\s*!_source\.offlineOnly'),
        ),
      );
      expect(mainActivity, contains('this.offlineOnly = offlineOnly'));
      expect(mainActivity, contains('if (offlineOnly || url.isNullOrBlank())'));
      expect(
        mainActivity,
        contains(
          'if (offlineOnly || url.isNullOrBlank() || exoPlayer == null)',
        ),
      );
      expect(mainActivity, contains('offlineOnly = false'));
    },
  );

  test(
    'MPV and Windows export the native video frame through a save dialog',
    () {
      final playerPage = readPlayerLibrary();
      final mpvVideo = _projectFile('lib/player/mpv_video.dart');

      expect(playerPage, contains('await _exportNativeFrame()'));
      expect(playerPage, contains('getSaveLocation('));
      expect(playerPage, contains('XFile.fromData('));
      expect(playerPage, contains("mimeType: 'image/png'"));
      expect(playerPage, contains('_usesNativeVideo && (_isWindows || _isAndroid)'));
      expect(playerPage, contains('await _nativeController.screenshot()'));
      expect(playerPage, contains('!_source.offlineOnly'));
      expect(mpvVideo, contains("screenshot(format: 'image/png')"));
    },
  );
}

String _frameExportSources() {
  const root = 'android/app/src/main/kotlin/com/coveplayer/app';
  return [_projectFile('$root/MainActivity.kt'), _projectFile('$root/Media3Playback.kt')].join('\n');
}

String _projectFile(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: '缺少跨层契约文件：$relativePath');
  return file.readAsStringSync().replaceAll('\r\n', '\n');
}
