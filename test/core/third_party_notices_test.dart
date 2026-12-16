import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('third-party notices cover required runtime components', () {
    final notices = File('docs/THIRD_PARTY_NOTICES.md').readAsStringSync();

    for (final component in const <String>[
      'Flutter SDK',
      'AndroidX Media3',
      'media_kit',
      'Google Cast Framework SDK',
      'Anime4K',
      'HarmonyOS Sans SC',
      'NOTICES.Z',
      'cached_network_image',
      'flutter_secure_storage',
      'smb_connect',
    ]) {
      expect(notices, contains(component));
    }
  });
}
