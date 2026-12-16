import 'package:cove_player/app/app_version.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formats the public version with an optional numeric build', () {
    expect(CoveAppVersion.format('0.1.1'), '0.1.1');
    expect(CoveAppVersion.format('0.1.1', buildNumber: '42'), '0.1.1+42');
    expect(CoveAppVersion.format('0.1.1', buildNumber: 'dev'), CoveAppVersion.fallback);
    expect(CoveAppVersion.format('not-a-version'), CoveAppVersion.fallback);
  });
}
