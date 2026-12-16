import 'package:cove_player/core/storage/last_library_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('remembers the last library independently for each server', () async {
    final store = LastLibraryStore();

    await store.writeLibraryId('server-a', 'library-1');
    await store.writeLibraryId('server-b', 'library-2');

    expect(await store.readLibraryId('server-a'), 'library-1');
    expect(await store.readLibraryId('server-b'), 'library-2');

    await store.writeLibraryId('server-a', 'library-3');
    expect(await store.readLibraryId('server-a'), 'library-3');
  });

  test('ignores blank values and malformed stored data', () async {
    final store = LastLibraryStore();

    await store.writeLibraryId('', 'library-1');
    await store.writeLibraryId('server-a', '');
    expect(await store.readLibraryId('server-a'), isNull);

    FlutterSecureStorage.setMockInitialValues({
      'last_library_by_server': 'not-json',
    });
    expect(await LastLibraryStore().readLibraryId('server-a'), isNull);
  });
}
