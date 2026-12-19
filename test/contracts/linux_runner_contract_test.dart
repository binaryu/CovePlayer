import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Linux runner implements single-instance, window control, theme sync, and geometry state', () {
    final cmake = File('linux/CMakeLists.txt').readAsStringSync();
    final appCc = File('linux/runner/my_application.cc').readAsStringSync();

    expect(cmake, contains('set(APPLICATION_ID "com.coveplayer.app")'));
    expect(cmake, contains('CMAKE_INSTALL_PREFIX STREQUAL "/usr/local"'));

    expect(appCc, contains('G_APPLICATION_HANDLES_COMMAND_LINE'));
    expect(appCc, contains('G_APPLICATION_HANDLES_OPEN'));
    expect(appCc, contains('cove_player/window_control'));
    expect(appCc, contains('GDK_KEY_F11'));
    expect(appCc, contains('GDK_KEY_Escape'));
    expect(appCc, contains('setWindowTheme'));
    expect(appCc, contains('window_state.ini'));
    expect(appCc, contains('SetWindowIconFromBundle'));
  });
}
