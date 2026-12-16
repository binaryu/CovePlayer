import 'dart:async';

import 'package:flutter/services.dart';

/// Cancels a platform-backed stream without surfacing Flutter's benign
/// EventChannel teardown race as an unhandled framework error.
Future<void> cancelPlatformStream<T>(
  StreamSubscription<T>? subscription,
) async {
  if (subscription == null) return;
  try {
    await subscription.cancel();
  } on PlatformException catch (error) {
    if (error.code == 'error' &&
        error.message == 'No active stream to cancel') {
      return;
    }
    rethrow;
  }
}
