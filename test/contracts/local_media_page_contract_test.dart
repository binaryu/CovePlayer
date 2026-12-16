import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  test('local media page watches the selected directory and cleans up', () {
    final source = readDartLibrary('lib/features/library/local_media_page.dart');

    expect(source, contains('.watch(recursive: true)'));
    expect(source, contains('_rootChanges?.cancel()'));
    expect(source, contains('_refreshTimer?.cancel()'));
    expect(source, contains('final generation = ++_watchGeneration'));
    expect(source, contains('generation != _watchGeneration'));
    expect(source, contains('Timer(const Duration(milliseconds: 350)'));
    expect(source, contains('if (!mounted || generation != _watchGeneration)'));
    expect(source, contains('static const _pageSize = 60'));
    expect(source, contains('offset: _items.length'));
    expect(source, contains('generation != _browseGeneration'));
    expect(source, contains("context.l10n.text('加载更多')"));
    expect(
      source,
      contains("sourceName == null || sourceName == 'Local media'"),
    );
    expect(source, contains("context.l10n.text('本地媒体')"));
    expect(source, contains('await _stateStore.readLastRoot()'));
    expect(source, contains('AndroidDocumentTreeSource.canRead(path)'));
    expect(source, contains('本地媒体文件夹权限已失效，请重新选择'));
    expect(source, contains('上次使用的本地媒体文件夹已不可用，请重新选择'));
    expect(
      source,
      contains("import 'package:flutter/foundation.dart' show kIsWeb;"),
    );
    expect(source, contains('Web 端不支持恢复设备本地媒体文件夹'));
    expect(source, contains('Web 端不支持选择设备本地媒体文件夹'));
  });

  test('Android local media uses persisted SAF tree permissions', () {
    final source = File(
      'lib/features/library/android_document_tree_source.dart',
    ).readAsStringSync();
    final activity = File(
      'android/app/src/main/kotlin/com/coveplayer/app/MainActivity.kt',
    ).readAsStringSync();
    final browser = File(
      'android/app/src/main/kotlin/com/coveplayer/app/DocumentTreeBrowser.kt',
    ).readAsStringSync();

    expect(source, contains('MethodChannel(CovePlatformChannels.documentTree)'));
    expect(activity, contains('MethodChannel(messenger, CovePlatformChannels.documentTree)'));
    expect(source, contains('uri: Uri.parse(resource.resourceId)'));
    expect(source, contains('final Map<String, String?> _parents'));
    expect(activity, contains('Intent.ACTION_OPEN_DOCUMENT_TREE'));
    expect(activity, contains('takePersistableUriPermission'));
    expect(browser, contains('DocumentsContract.isChildDocument'));
  });

  test('local media player checkpoints progress and cancels the timer', () {
    final source = readDartLibrary('lib/features/player/player_page.dart');

    expect(source, contains('Timer? _localProgressCheckpoint'));
    expect(source, contains('Duration(seconds: 15)'));
    expect(source, contains('_recordLocalProgress()'));
    expect(source, contains('_localProgressCheckpoint?.cancel()'));
    expect(
      source,
      matches(RegExp(r'if [(]_isLocalPlayback [|][|] _source.offlineOnly[)] [{]\s*unawaited[(]_recordLocalProgress[(][)][)]')),
    );
    expect(source, contains('with WidgetsBindingObserver'));
    expect(
      source,
      contains('didChangeAppLifecycleState(AppLifecycleState state)'),
    );
    expect(source, contains('WidgetsBinding.instance.removeObserver(this)'));
  });

  test(
    'local queue replacement resolves the next resource without PlaybackInfo',
    () {
      final source = readDartLibrary('lib/features/player/player_page.dart');
      final switchTo = _methodBody(source, '_switchTo');
      final localStart = switchTo.indexOf('if (_isLocalPlayback)');
      final localBodyStart = switchTo.indexOf('{', localStart);
      final localBodyEnd = _closingDelimiter(
        switchTo,
        localBodyStart,
        '{',
        '}',
      );
      final localBranch = switchTo.substring(localBodyStart, localBodyEnd + 1);

      expect(localStart, greaterThanOrEqualTo(0));
      expect(
        localBranch,
        contains('session.source.resolvePlayback(resource.ref)'),
      );
      expect(localBranch, contains('_localPlayerSource('));
      expect(localBranch, contains('_localPlaybackTarget(resource, playback)'));
      expect(localBranch, contains('_localMediaItem(resource)'));
      expect(localBranch, isNot(contains('_repository.playbackTarget')));
    },
  );

  test(
    'local media is added from the library source picker and reuses PlayerPage',
    () {
      final home = readDartLibrary('lib/features/home/home_page.dart');
      final localPage = readDartLibrary('lib/features/library/local_media_page.dart');
      final localPlayer = readDartLibrary('lib/features/library/local_media_player_page.dart');

      expect(home, contains('_showAddMediaSource'));
      expect(home, contains('_MediaSourceType.localMedia'));
      expect(home, contains('_LocalMediaSourceCard'));
      expect(home, contains('(hasLocalMedia ? 1 : 0)'));
      expect(home, contains('(hasRemoteMedia ? 1 : 0)'));
      expect(home, isNot(contains('_LibraryMenuAction.localMedia')));
      expect(
        home,
        contains("if (normalized.startsWith('content://')) return null"),
      );
      expect(localPage, contains('required this.preferences'));
      expect(localPage, contains('preferences: widget.preferences'));
      expect(localPlayer, contains('PlayerPage.local'));
    },
  );

  test('remote media is restored from secure storage and uses MediaSource', () {
    final home = readDartLibrary('lib/features/home/home_page.dart');
    final page = readDartLibrary('lib/features/library/remote_media_page.dart');
    final connection = File(
      'lib/features/library/remote_media_connection.dart',
    ).readAsStringSync();

    expect(home, contains('_MediaSourceType.remoteMedia'));
    expect(home, contains('_RemoteMediaSourceCard'));
    expect(home, contains('RemoteMediaConnectionStore'));
    expect(page, contains('WebDavMediaSource('));
    expect(page, contains('SmbMediaSource('));
    expect(page, contains('LocalMediaPlayerPage('));
    expect(page, contains('DisposableMediaSource disposable'));
    expect(connection, contains('cove_remote_media_connections_v1'));
  });
}

String _methodBody(String source, String name) {
  final declaration = RegExp(
    '(?:Future<[^>]+>|void)\\s+${RegExp.escape(name)}\\s*\\(',
  ).firstMatch(source);
  if (declaration == null) {
    throw StateError('Missing PlayerPage method: $name');
  }
  final parametersEnd = _closingDelimiter(
    source,
    declaration.end - 1,
    '(',
    ')',
  );
  final bodyStart = source.indexOf('{', parametersEnd);
  if (bodyStart < 0) throw StateError('Missing PlayerPage body: $name');

  final bodyEnd = _closingDelimiter(source, bodyStart, '{', '}');
  return source.substring(bodyStart, bodyEnd + 1);
}

int _closingDelimiter(String source, int start, String open, String close) {
  var depth = 0;
  for (var index = start; index < source.length; index++) {
    final character = source[index];
    if (character == open) depth++;
    if (character == close) depth--;
    if (depth == 0) return index;
  }
  throw StateError('Unterminated delimiter: $open');
}
