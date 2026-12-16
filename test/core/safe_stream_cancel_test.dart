import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cove_player/core/platform/safe_stream_cancel.dart';

void main() {
  test('ignores Flutter EventChannel teardown race', () async {
    final controller = StreamController<void>(
      onCancel: () => Future<void>.error(
        PlatformException(code: 'error', message: 'No active stream to cancel'),
      ),
    );
    final subscription = controller.stream.listen((_) {});

    await expectLater(cancelPlatformStream(subscription), completes);
    await controller.close();
  });

  test('keeps unrelated platform cancellation errors visible', () async {
    final controller = StreamController<void>(
      onCancel: () =>
          Future<void>.error(PlatformException(code: 'cancel_failed')),
    );
    final subscription = controller.stream.listen((_) {});

    await expectLater(
      cancelPlatformStream(subscription),
      throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'cancel_failed',
        ),
      ),
    );
    await controller.close();
  });
}
