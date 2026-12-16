import 'dart:io';

import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/playback_target.dart';
import 'package:cove_player/features/player/player_page.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:cove_player/player/player_engine.dart';
import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Windows PlayerPage supports frosted side drawer, timeline hover preview, and dark OSD pill',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final tempDir = Directory.systemTemp.createTempSync('cove_p2_player_');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'),
        (_) async => tempDir.path,
      );
      messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (_) async => null,
      );
      addTearDown(() {
        tester.view.reset();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      try {
        tester.view.physicalSize = const Size(1280, 760);
        tester.view.devicePixelRatio = 1.0;
        const server = Server(
          id: 'srv-1',
          kind: ServerKind.emby,
          url: 'https://emby.example.com',
          token: 'token',
          userId: 'user-1',
          userName: 'Alice',
          deviceId: 'win-device',
        );
        final prefs = AppPreferences();

        await tester.pumpWidget(
          CoveDesignSystemScope(
            style: CoveInterfaceStyle.fluent,
            child: AppDisplayLayoutScope(
              media: MediaBrowseLayout.fromPreferences(prefs),
              imageQuality: ImageQuality.standard,
              child: MaterialApp(
                theme: ThemeData.light(useMaterial3: true),
                localizationsDelegates: const [
                  CoveLocalizations.delegate,
                  fluent.FluentLocalizations.delegate,
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: CoveLocalizations.supportedLocales,
                home: PlayerPage(
                  server: server,
                  preferences: prefs,
                  playbackPreferences: prefs.playbackPreferences(),
                  engine: PlayerEnginePreference.mdk,
                  source: PlayerSource(
                    url: Uri.parse('http://127.0.0.1:0/test_mdk.mp4'),
                    title: 'Blade Runner 2049',
                    offlineOnly: true,
                  ),
                  target: PlaybackTarget(
                    itemId: 'item-1',
                    mediaSourceId: 'src-1',
                    playSessionId: 'sess-1',
                    playMethod: 'DirectPlay',
                    source: Uri.parse('http://127.0.0.1:0/test_mdk.mp4'),
                    externalSubtitles: const [],
                    mediaDuration: const Duration(minutes: 90),
                    resumePosition: Duration.zero,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        // Playback error should use the unified dark glass OSD pill on Windows.
        expect(
          find.byKey(const ValueKey('windows-player-osd-pill')),
          findsOneWidget,
        );

        // Open right-side frosted drawer and switch tabs.
        await tester.tap(
          find.byKey(const ValueKey('windows-player-side-drawer-button')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        expect(
          find.byKey(const ValueKey('windows-player-side-drawer')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('windows-drawer-tab-subtitle')),
        );
        await tester.pump();
        expect(find.text('字幕字号'), findsOneWidget);

        // Hover the Windows interactive timeline -> shows floating timestamp preview.
        final sliderCenter = tester.getCenter(find.byType(Slider));
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await gesture.addPointer(location: Offset.zero);
        addTearDown(gesture.removePointer);
        await tester.pump();
        await gesture.moveTo(sliderCenter);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('windows-player-timeline-hover-preview')),
          findsOneWidget,
        );
        await gesture.moveTo(Offset.zero);
        await tester.pump();

        // Close drawer.
        await tester.tap(find.byKey(const ValueKey('windows-drawer-close')));
        await tester.pump();
        expect(
          find.byKey(const ValueKey('windows-player-side-drawer')),
          findsNothing,
        );

        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(minutes: 2));
        expect(tester.takeException(), isNull);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
