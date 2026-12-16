import 'dart:convert';

import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/webdav_backup_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppPreferences preferences;
  late WebDavBackupService service;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    preferences = AppPreferences();
    service = WebDavBackupService();
  });

  tearDown(() => service.dispose());

  Map<String, dynamic> exportablePreferences() => {...preferences.toBackupJson()}
    ..remove('danmuApiEndpoints')
    ..remove('danmakuMatchMemories')
    ..remove('danmakuSeasonOffsets');

  Map<String, dynamic> localDocument() {
    return jsonDecode(
          service.buildLocalConfigurationExport(preferences: preferences),
        )
        as Map<String, dynamic>;
  }

  test('local export contains preferences but never server sessions', () {
    final document = localDocument();

    expect(document['format'], WebDavBackupService.localConfigurationFormat);
    expect(document['version'], WebDavBackupService.localConfigurationVersion);
    expect(document['createdAt'], isA<String>());
    expect(document['scope'], 'preferences');
    expect(document['protection'], <String, String>{'scheme': 'none'});
    expect(document['preferences'], exportablePreferences());
    final exportedPreferences = document['preferences'] as Map<String, dynamic>;
    expect(exportedPreferences['miuixMonetEnabled'], isFalse);
    expect(exportedPreferences['miuixPaletteStyle'], 'tonalSpot');
    expect(exportedPreferences['colorSpec'], 'spec2021');
    expect(exportedPreferences['miuixBlurEnabled'], isFalse);
    expect(exportedPreferences['miuixLiquidGlassEnabled'], isFalse);
    expect(document.containsKey('includesLoginSessions'), isFalse);
    expect(document.containsKey('servers'), isFalse);
  });

  test('local configuration rejects previous schema versions', () {
    for (final version in [1, 2, 3, 4, 5, 6]) {
      final document = localDocument()..['version'] = version;
      expect(
        () => service.preflightLocalConfigurationImport(
          jsonEncode(document),
          preferences: preferences,
        ),
        throwsA(isA<WebDavBackupException>()),
      );
    }
  });

  test('local configuration requires a valid colorSpec', () {
    final missingColorSpec = localDocument();
    missingColorSpec['preferences'] = Map<String, dynamic>.from(
      missingColorSpec['preferences'] as Map<String, dynamic>,
    )..remove('colorSpec');
    final invalidColorSpec = localDocument();
    invalidColorSpec['preferences'] = Map<String, dynamic>.from(
      invalidColorSpec['preferences'] as Map<String, dynamic>,
    )..['colorSpec'] = 'future';

    for (final document in [missingColorSpec, invalidColorSpec]) {
      expect(
        () => service.preflightLocalConfigurationImport(
          jsonEncode(document),
          preferences: preferences,
        ),
        throwsA(isA<WebDavBackupException>()),
      );
    }
  });

  test(
    'local import preflight returns immutable preferences without restoring',
    () {
      final preview = service.preflightLocalConfigurationImport(
        jsonEncode(localDocument()),
        preferences: preferences,
      );

      expect(preview.createdAt, isA<DateTime>());
      expect(preview.preferences, exportablePreferences());
      expect(preview.includesLoginSessions, isFalse);
      expect(preview.servers, isEmpty);
      expect(preview.hasRestorableSessions, isFalse);
      expect(
        () => preview.preferences['themeMode'] = 'dark',
        throwsUnsupportedError,
      );
      expect(preferences.themeMode, ThemeMode.system);
    },
  );

  test('local import rejects any server-session payload', () {
    final claimedSession = localDocument()..['includesLoginSessions'] = true;
    final hiddenSession = localDocument()..['servers'] = <Object?>[];

    for (final document in [claimedSession, hiddenSession]) {
      expect(
        () => service.preflightLocalConfigurationImport(
          jsonEncode(document),
          preferences: preferences,
        ),
        throwsA(isA<WebDavBackupException>()),
      );
    }
  });

  test('local import does not accept a WebDAV backup envelope', () {
    final webDavDocument = service.buildBackup(
      preferences: preferences,
      servers: const [],
      includeLoginSessions: false,
    );

    expect(
      () => service.preflightLocalConfigurationImport(
        webDavDocument,
        preferences: preferences,
      ),
      throwsA(isA<WebDavBackupException>()),
    );
  });

  test(
    'local import fails closed for protected session migration payloads',
    () {
      const marker = 'session-token-must-never-be-exposed';
      final protectedSession = localDocument()
        ..['scope'] = 'sessions'
        ..['protection'] = <String, String>{'scheme': 'password-aes-256-gcm'}
        ..['preferences'] = <String, String>{'token': marker};

      expect(
        () => service.preflightLocalConfigurationImport(
          jsonEncode(protectedSession),
          preferences: preferences,
        ),
        throwsA(
          isA<WebDavBackupException>().having(
            (error) => error.message,
            'message',
            isNot(contains(marker)),
          ),
        ),
      );
    },
  );

  test(
    'local import rejects malformed, incompatible, and invalid documents',
    () {
      final preV5Version = localDocument()..['version'] = 4;
      final incompatibleVersion = localDocument()
        ..['version'] = WebDavBackupService.localConfigurationVersion + 1;
      final invalidPreferences = localDocument()
        ..['preferences'] = <String, dynamic>{'themeMode': 'unsupported'};
      final unknownPreference = localDocument()
        ..['preferences'] = <String, dynamic>{
          ...localDocument()['preferences'] as Map<String, dynamic>,
          'unreviewedPreference': true,
        };
      final unknownTopLevelField = localDocument()..['servers'] = <Object?>[];

      final invalidPayloads = <String>[
        'not json',
        jsonEncode(<Object?>[]),
        jsonEncode(preV5Version),
        jsonEncode(incompatibleVersion),
        jsonEncode(invalidPreferences),
        jsonEncode(unknownPreference),
        jsonEncode(unknownTopLevelField),
      ];

      for (final payload in invalidPayloads) {
        expect(
          () => service.preflightLocalConfigurationImport(
            payload,
            preferences: preferences,
          ),
          throwsA(isA<WebDavBackupException>()),
        );
      }
      expect(preferences.themeMode, ThemeMode.system);
    },
  );

  test(
    'local import enforces its UTF-8 size limit without exposing content',
    () {
      const marker = 'secret-payload-marker';
      const character = '\u754c';
      final payload =
          List<String>.filled(
            (WebDavBackupService.localConfigurationMaxBytes ~/
                    utf8.encode(character).length) +
                1,
            character,
          ).join() +
          marker;

      expect(
        payload.length,
        lessThan(WebDavBackupService.localConfigurationMaxBytes),
      );
      expect(
        utf8.encode(payload).length,
        greaterThan(WebDavBackupService.localConfigurationMaxBytes),
      );
      expect(
        () => service.preflightLocalConfigurationImport(
          payload,
          preferences: preferences,
        ),
        throwsA(
          isA<WebDavBackupException>().having(
            (error) => error.message,
            'message',
            isNot(contains(marker)),
          ),
        ),
      );
    },
  );

  test('local import bounds its selectable accent palette', () {
    final document = localDocument();
    final values = Map<String, dynamic>.from(
      document['preferences'] as Map<String, dynamic>,
    );
    values['accentColors'] = List<int>.generate(
      AppPreferences.maxAccentColors + 1,
      (index) => 0xFF000000 + index,
    );
    document['preferences'] = values;

    expect(
      () => service.preflightLocalConfigurationImport(
        jsonEncode(document),
        preferences: preferences,
      ),
      throwsA(isA<WebDavBackupException>()),
    );
  });
}
