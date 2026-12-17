import 'dart:io';

import 'package:cove_player/main.dart' as app;
import 'package:cove_player/ui/apple_navigation_dock.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

AppleNavigationDock? _dock(Element element) {
  final widget = element.widget;
  if (widget is AppleNavigationDock) return widget;
  AppleNavigationDock? result;
  element.visitChildren((child) => result ??= _dock(child));
  return result;
}

Future<void> main() async {
  app.main();
  final binding = WidgetsBinding.instance;
  await binding.waitUntilFirstFrameRasterized;
  final directory = await getApplicationDocumentsDirectory();
  for (var tab = 0; tab < 4; tab++) {
    while (_dock(binding.rootElement!) == null) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    _dock(binding.rootElement!)!.onChanged(tab);
    await binding.endOfFrame;
    if (_dock(binding.rootElement!)?.index != tab) {
      throw StateError('未切换到标签页 $tab');
    }
    await File('${directory.path}/ready-$tab').create();
    while (!await File('${directory.path}/captured-$tab').exists()) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }
}
