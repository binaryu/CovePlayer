import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final source = File(
    'lib/core/cache/cove_image_cache_manager.dart',
  ).readAsStringSync();

  test('image cache capacity trimming is throttled during poster bursts', () {
    expect(source, contains('void _scheduleCapacityTrim()'));
    expect(source, contains('Duration(seconds: 15)'));
    expect(source, contains('if (trim) _scheduleCapacityTrim();'));
    expect(source, isNot(contains('if (trim) await _trimToCapacity();')));
  });
}
