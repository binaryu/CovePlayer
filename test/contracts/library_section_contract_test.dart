import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/features/home/library_section.dart',
  ).readAsStringSync();
  final repository = File(
    'lib/features/library/media_server_repository.dart',
  ).readAsStringSync();

  test(
    'server home exposes a library overview before library content rails',
    () {
      final overview = source.indexOf('class _LibraryOverviewRail');
      final contentRail = source.indexOf('class _LibraryRail extends');

      expect(overview, greaterThanOrEqualTo(0));
      expect(contentRail, greaterThan(overview));
      expect(source, contains("title: context.l10n.text('媒体库')"));
      expect(source, contains('landscape: true'));
      expect(source, contains('ServerLibraryArguments('));
      expect(repository, contains("'/Users/\${server.userId}/Views'"));
    },
  );
}
