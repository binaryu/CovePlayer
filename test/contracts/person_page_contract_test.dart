import 'dart:io';

import 'package:cove_player/app/cove_localizations.dart';
import 'package:cove_player/features/library/media_item.dart';
import 'package:cove_player/features/library/tmdb_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/library/person_page.dart',
  ).readAsStringSync();
  final tmdbSource = File(
    'lib/features/library/tmdb_widgets.dart',
  ).readAsStringSync();

  test('person page uses a dynamic hero and server-scoped work groups', () {
    expect(source, contains('class _PersonHero extends StatelessWidget'));
    expect(source, contains('ColorScheme.fromImageProvider'));
    expect(source, contains('var _artworkGeneration = 0;'));
    expect(source, contains("item.type == 'Movie'"));
    expect(source, contains("item.type == 'Series'"));
    expect(source, contains("item.type == 'Episode'"));
    expect(source, contains('class _PersonWorkRail extends StatelessWidget'));
    expect(source, contains('class PersonWorksPage extends StatelessWidget'));
    expect(source, contains('MaterialPageRoute<void>'));
    expect(source, contains('SliverGridDelegateWithMaxCrossAxisExtent'));
    expect(source, contains('_repository.personDetails'));
    expect(source, contains('widget.person.merge(serverPerson)'));
  });

  test(
    'TMDB person enhancement can avoid duplicate image, credits, and links',
    () {
      expect(tmdbSource, contains('showProfileImage'));
      expect(tmdbSource, contains('showCredits'));
      expect(tmdbSource, contains('showExternalLinks'));
      expect(
        tmdbSource,
        contains('class TmdbPersonLinks extends StatelessWidget'),
      );
      expect(tmdbSource, contains("context.l10n.text('出生日期')"));
      expect(tmdbSource, contains("context.l10n.text('出生地')"));
      expect(tmdbSource, contains('person.overview'));
      expect(tmdbSource, contains('_displayPersonDate'));
    },
  );

  testWidgets('server person fields render without TMDB configuration', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('zh'),
        localizationsDelegates: const [
          CoveLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: CoveLocalizations.supportedLocales,
        home: Scaffold(
          body: TmdbPersonSection(
            person: MediaPerson(
              name: 'Example actor',
              overview: 'A complete server biography',
              birthday: '1990-01-02T00:00:00.0000000Z',
              placeOfBirth: 'Guangzhou, China',
            ),
            showProfileImage: false,
            showCredits: false,
            showExternalLinks: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('出生日期：1990-01-02'), findsOneWidget);
    expect(find.text('出生地：Guangzhou, China'), findsOneWidget);
    expect(find.text('A complete server biography'), findsOneWidget);
  });
}
