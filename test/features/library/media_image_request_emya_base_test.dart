import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/media_image_request.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter_test/flutter_test.dart';

const _rootServer = Server(
  id: 'emya',
  kind: ServerKind.emby,
  url: 'https://emya.example.com',
  token: 'token',
  userId: 'user-1',
  userName: 'Cove',
  deviceId: 'device-1',
);

const _item = MediaItem(
  id: 'movie-1',
  name: 'Movie',
  type: 'Movie',
  isFolder: false,
  primaryImageTag: 'primary-tag',
  backdropImageTag: 'backdrop-tag',
  logoImageTag: 'logo-tag',
);

void main() {
  test(
    'Emya Hero images use the resolved /emby base and isolated cache keys',
    () {
      final resolved = _rootServer.copyWith(url: '${_rootServer.url}/emby');
      final requests = [
        MediaImageRequest.primary(
          resolved,
          _item,
          role: MediaImageRole.detailHero,
          quality: ImageQuality.standard,
        ),
        MediaImageRequest.backdrop(
          resolved,
          _item,
          role: MediaImageRole.detailHero,
          quality: ImageQuality.standard,
        ),
        MediaImageRequest.logo(resolved, _item, quality: ImageQuality.standard),
      ];
      final rootPrimary = MediaImageRequest.primary(
        _rootServer,
        _item,
        role: MediaImageRole.detailHero,
        quality: ImageQuality.standard,
      );

      for (final request in requests) {
        expect(request.uri.path, startsWith('/emby/Items/movie-1/Images/'));
        expect(request.headers['X-Emby-Token'], 'token');
        expect(
          request.headers['Authorization'],
          'MediaBrowser Token="token", Client="CovePlayer", '
          'Device="Android", DeviceId="device-1", Version="0.1.0"',
        );
        expect(
          request.headers['X-Emby-Authorization'],
          'MediaBrowser Client="CovePlayer", Device="Android", '
          'DeviceId="device-1", Version="0.1.0"',
        );
        expect(
          request.cacheKey,
          contains('base:https%3A%2F%2Femya.example.com%2Femby'),
        );
      }
      expect(requests.first.cacheKey, isNot(rootPrimary.cacheKey));
    },
  );

  test('list media keeps the resolved base for poster requests', () {
    final item = MediaItem(
      id: _item.id,
      name: _item.name,
      type: _item.type,
      isFolder: _item.isFolder,
      primaryImageTag: _item.primaryImageTag,
      imageBaseUrl: '${_rootServer.url}/emby',
    );
    final request = MediaImageRequest.primary(
      _rootServer,
      item,
      role: MediaImageRole.poster,
      quality: ImageQuality.standard,
    );

    expect(request.uri.path, '/emby/Items/movie-1/Images/Primary');
    expect(
      request.cacheKey,
      contains('base:https%3A%2F%2Femya.example.com%2Femby'),
    );
  });

  test('ordinary Emby root image requests keep the root base', () {
    final request = MediaImageRequest.primary(
      _rootServer.copyWith(
        url: 'https://emby.example.com',
        originUrl: 'https://emby.example.com',
      ),
      _item,
      role: MediaImageRole.poster,
      quality: ImageQuality.standard,
    );

    expect(request.uri.path, '/Items/movie-1/Images/Primary');
  });
}
