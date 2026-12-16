import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/player/mpv_buffer_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every buffer preset maps to bounded MPV cache commands', () {
    for (final preset in BufferPreset.values) {
      final plan = MpvBufferPolicy.resolve(preset);

      expect(plan.maxBytes, inInclusiveRange(1, MpvBufferPolicy.maximumBytes));
      expect(
        plan.maxBackBytes,
        inInclusiveRange(1, MpvBufferPolicy.maximumBackBytes),
      );
      expect(
        plan.readAheadSeconds,
        inInclusiveRange(1, MpvBufferPolicy.maximumReadAheadSeconds),
      );
      expect(plan.commands.map((command) => command[1]), [
        'demuxer-max-bytes',
        'demuxer-max-back-bytes',
        'demuxer-readahead-secs',
      ]);
    }
  });

  test('explicit byte limit remains the cap across coarse presets', () {
    final balanced = MpvBufferPolicy.resolve(BufferPreset.balanced);
    final lessStalls = MpvBufferPolicy.resolve(BufferPreset.lessStalls);

    expect(lessStalls.maxBytes, balanced.maxBytes);
    expect(lessStalls.maxBackBytes, balanced.maxBackBytes);
    expect(lessStalls.readAheadSeconds, greaterThan(balanced.readAheadSeconds));
  });
}
