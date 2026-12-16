import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test(
    'persists custom server folders and removes blank assignments',
    () async {
      final preferences = AppPreferences();

      await preferences.setServerFolder('server-a', '公益服');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(preferences.serverFolder('server-a'), '公益服');
      expect(preferences.serverFolderNames, ['公益服']);

      final restored = AppPreferences();
      await restored.restore();
      expect(restored.serverFolder('server-a'), '公益服');

      await restored.setServerFolder('server-a', '  ');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(restored.serverFolder('server-a'), isNull);
      expect(restored.serverFolderNames, isEmpty);
    },
  );
}
