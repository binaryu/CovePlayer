import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/features/servers/server_icon_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const server = Server(
    id: 'server-1',
    kind: ServerKind.emby,
    url: 'https://emby.example.com',
    token: 'token',
    userId: 'user-1',
    userName: 'Alice',
    deviceId: 'device-1',
    icon: 'asset:assets/images/servers/emby.png',
    isPrivate: true,
  );

  test('server display fields survive an opted-in session backup', () {
    final restored = Server.decodeList(Server.encodeList([server])).single;

    expect(restored.isPrivate, isTrue);
    expect(restored.icon, 'asset:assets/images/servers/emby.png');
  });

  test('server icon packs accept only valid HTTPS icon entries', () {
    final pack = ServerIconPack.parse(
      'https://example.com/icons.json',
      jsonEncode({
        'name': 'Example icons',
        'description': 'Trusted user-selected icon pack',
        'icons': [
          {'name': 'Emby', 'url': 'https://example.com/emby.png'},
          {'name': 'Ignored', 'url': 'http://example.com/insecure.png'},
          {'name': 'Invalid'},
        ],
      }),
    );

    expect(pack.name, 'Example icons');
    expect(pack.icons, hasLength(1));
    expect(pack.icons.single.url, 'https://example.com/emby.png');
  });

  test(
    'server library display preferences are included in preference backups',
    () {
      final preferences = AppPreferences();
      final backup = preferences.toBackupJson();

      expect(backup, containsPair('serverListSort', 'defaultOrder'));
      expect(backup, containsPair('serverListLayout', 'grid'));
      expect(backup, containsPair('showServerLastOpened', isTrue));
      expect(backup, containsPair('showPrivateServers', isTrue));
      expect(backup, containsPair('serverFolders', isEmpty));
    },
  );
}
