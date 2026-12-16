import 'package:flutter_test/flutter_test.dart';

import 'player_library_source.dart';

void main() {
  test(
    'player uses one scale recognizer for single and multi-pointer gestures',
    () {
      final source = readDartLibrary('lib/features/player/player_page.dart');

      expect(source, contains('_onUnifiedScaleStart'));
      expect(source, contains('_onUnifiedScaleUpdate'));
      expect(source, contains('_onUnifiedScaleEnd'));
      expect(source, contains('details.pointerCount >= 2'));
      expect(source, isNot(contains('onHorizontalDragStart:')));
      expect(source, isNot(contains('onVerticalDragStart:')));
    },
  );
}
