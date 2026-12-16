import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('backup page follows a compact connection and action hierarchy', () {
    final page = File(
      'lib/features/home/webdav_backup_page.dart',
    ).readAsStringSync();

    expect(page, contains("title: context.l10n.text('WebDAV 连接')"));
    expect(page, contains("title: context.l10n.text('本地偏好')"));
    expect(page, contains("title: context.l10n.text('云端操作')"));
    expect(page, contains('_WebDavConnectionStatusTile('));
    expect(page, isNot(contains("context.l10n.text('外观、显示和播放偏好会包含")));
    expect(page, isNot(contains("description: context.l10n.text('填写远端目录")));
    expect(page, isNot(contains("description: context.l10n.text('默认不导出")));
    expect(page, isNot(contains("description: context.l10n.text('恢复会先展示")));
    expect(page, isNot(contains("title: context.l10n.text('连接状态')")));
  });
}
