import 'dart:io';

import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/core/storage/session_store.dart';
import 'package:cove_player/features/servers/server_authenticator.dart';
import 'package:cove_player/features/servers/session_controller.dart';
import 'package:cove_player/features/player/offline_download.dart';
import 'package:cove_player/features/player/offline_download_manifest.dart';
import 'package:cove_player/features/player/offline_downloads_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('OfflineDownload', () {
    test('keeps queued downloads active', () {
      final download = OfflineDownload.fromMap({
        'id': 'server:item',
        'title': 'Episode 1',
        'state': 'queued',
        'bytesDownloaded': 12,
        'contentLength': 100,
      });

      expect(download.state, OfflineDownloadState.queued);
      expect(download.isActive, isTrue);
      expect(download.isDownloaded, isFalse);
    });

    test('treats a Wi-Fi-waiting task as active without exposing an error', () {
      final download = OfflineDownload.fromMap({
        'id': 'server:item',
        'state': 'waitingForWifi',
      });

      expect(download.state, OfflineDownloadState.waitingForWifi);
      expect(download.isActive, isTrue);
      expect(download.failureReason, isNull);
    });

    test('accepts paused state and safely handles unknown native values', () {
      final paused = OfflineDownload.fromMap({
        'id': 'server:item',
        'state': 'paused',
      });
      final unknown = OfflineDownload.fromMap({
        'id': 'server:item',
        'state': 'future_state',
      });

      expect(paused.state, OfflineDownloadState.paused);
      expect(paused.isActive, isFalse);
      expect(unknown.state, OfflineDownloadState.none);
    });

    test('only decodes allow-listed failure reasons for failed snapshots', () {
      final failed = OfflineDownload.fromMap({
        'id': 'server:item',
        'state': 'failed',
        'failureReason': 'network',
      });
      final active = OfflineDownload.fromMap({
        'id': 'server:item',
        'state': 'downloading',
        'failureReason': 'network',
      });
      final untrusted = OfflineDownload.fromMap({
        'id': 'server:item',
        'state': 'failed',
        'failureReason': 'unexpected-native-value',
      });

      expect(failed.failureReason, OfflineDownloadFailureReason.network);
      expect(active.failureReason, isNull);
      expect(untrusted.failureReason, isNull);
    });

    test(
      'management page exposes pause, resume, retry, and removal actions',
      () {
        final page = File(
          'lib/features/player/offline_downloads_page.dart',
        ).readAsStringSync();
        final detail = File(
          'lib/features/library/media_detail_page.dart',
        ).readAsStringSync();

        expect(page, contains('MenuAnchor('));
        expect(page, contains('if (OfflineDownloads.isSupported)'));
        expect(detail, contains('if (OfflineDownloads.isSupported)'));
        expect(page, contains('if (onPause != null)'));
        expect(page, contains('onPressed: onPause,'));
        expect(page, contains('if (onResume != null)'));
        expect(page, contains('onPressed: onResume,'));
        expect(page, contains('if (onRetry != null)'));
        expect(page, contains('onPressed: onRetry,'));
        expect(page, contains('onPressed: onRemove,'));
      },
    );

    testWidgets(
      'management page shows a safe failure reason only for failed tasks',
      (tester) async {
        const downloads = MethodChannel('cove_player/offline_downloads');
        const events = MethodChannel('cove_player/offline_download_events');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(downloads, (call) async {
          if (call.method == 'list') {
            return [
              {
                'id': 'server:failed',
                'title': 'Failed episode',
                'state': 'failed',
                'bytesDownloaded': 0,
                'contentLength': 100,
                'failureReason': 'network',
              },
              {
                'id': 'server:active',
                'title': 'Active episode',
                'state': 'downloading',
                'bytesDownloaded': 50,
                'contentLength': 100,
                'failureReason': 'unexpected-native-value',
              },
            ];
          }
          return null;
        });
        messenger.setMockMethodCallHandler(events, (_) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(downloads, null));
        addTearDown(() => messenger.setMockMethodCallHandler(events, null));

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            supportedLocales: CoveLocalizations.supportedLocales,
            localizationsDelegates: const [
              CoveLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: OfflineDownloadsPage(
              readManifest: () async =>
                  const OfflineDownloadManifestSnapshot(entries: {}),
              preferences: AppPreferences(),
              sessionController: SessionController(
                SessionStore(),
                ServerAuthenticator(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Download failed'), findsOneWidget);
        expect(
          find.text(
            'The network connection was interrupted. Check the network and retry the download.',
          ),
          findsOneWidget,
        );
        expect(find.text('unexpected-native-value'), findsNothing);
      },
    );
  });
}
