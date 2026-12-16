import 'dart:convert';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_source.dart';
import 'package:cove_player/features/library/remote_media_connection.dart';
import 'package:cove_player/features/library/remote_media_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('restores, browses, and disposes a remote media connection', (
    tester,
  ) async {
    final connection = RemoteMediaConnection(
      id: 'remote-test-id',
      protocol: RemoteMediaProtocol.webDav,
      name: 'Family DAV',
      endpoint: 'https://dav.example.test/media/',
      username: 'cove',
      password: 'not-visible',
    );
    FlutterSecureStorage.setMockInitialValues({
      RemoteMediaConnectionStore.storageKey: jsonEncode([connection.toJson()]),
    });
    final source = _FakeRemoteSource();

    await tester.pumpWidget(
      _host(
        RemoteMediaPage(
          preferences: AppPreferences(),
          sourceBuilder: (_) => source,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Family DAV'), findsOneWidget);
    expect(find.text('not-visible'), findsNothing);

    await tester.tap(find.text('Family DAV'));
    await tester.pumpAndSettle();
    expect(find.text('Movies'), findsOneWidget);

    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('Feature.mp4'), findsOneWidget);

    Navigator.of(tester.element(find.text('Feature.mp4'))).pop();
    await tester.pumpAndSettle();
    expect(source.disposed, isTrue);
  });

  testWidgets('WebDAV form keeps SMB-only fields out of the dialog', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(RemoteMediaPage(preferences: AppPreferences())),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('WebDAV').last);
    await tester.pumpAndSettle();

    final labels = tester
        .widgetList<CoveTextField>(find.byType(CoveTextField))
        .map((field) => field.label)
        .toSet();
    expect(labels, containsAll({'WebDAV 根地址', '密码（可选）'}));
    expect(labels, isNot(contains('共享根目录')));
    expect(labels, isNot(contains('域（可选）')));
  });
}

Widget _host(Widget child) => MaterialApp(
  locale: const Locale('zh'),
  localizationsDelegates: const [
    CoveLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  supportedLocales: CoveLocalizations.supportedLocales,
  home: CoveDesignSystemScope(
    style: CoveInterfaceStyle.material3,
    child: child,
  ),
);

class _FakeRemoteSource implements MediaSource, DisposableMediaSource {
  @override
  final descriptor = const MediaSourceDescriptor(
    id: 'webdav-remote-test-id',
    name: 'Family DAV',
    kind: MediaSourceKind.remote,
  );

  var disposed = false;

  @override
  Future<MediaBrowsePage> browse(MediaBrowseRequest request) async {
    final items = request.parent == null
        ? [
            MediaResource(
              ref: MediaResourceRef(
                sourceId: descriptor.id,
                resourceId: 'https://dav.example.test/media/Movies/',
              ),
              title: 'Movies',
              kind: MediaResourceKind.folder,
            ),
          ]
        : [
            MediaResource(
              ref: MediaResourceRef(
                sourceId: descriptor.id,
                resourceId: 'https://dav.example.test/media/Movies/Feature.mp4',
              ),
              title: 'Feature.mp4',
              kind: MediaResourceKind.video,
            ),
          ];
    return MediaBrowsePage(items: items, total: items.length);
  }

  @override
  Future<MediaResourceDetail> detail(MediaResourceRef resource) =>
      throw UnimplementedError();

  @override
  void dispose() => disposed = true;

  @override
  Future<MediaImage?> imageFor(
    MediaResourceRef resource, {
    required MediaImageKind kind,
  }) async => null;

  @override
  Future<MediaQueue> queueFor(MediaResourceRef resource) =>
      throw UnimplementedError();

  @override
  Future<void> recordPlayback(
    MediaResourceRef resource,
    MediaPlaybackProgress progress,
  ) async {}

  @override
  Future<MediaPlayback> resolvePlayback(MediaResourceRef resource) =>
      throw UnimplementedError();

  @override
  Future<void> setFavorite(
    MediaResourceRef resource, {
    required bool isFavorite,
  }) async {}
}
