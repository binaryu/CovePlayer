import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final navigation = [
    File('lib/app/cove_navigation.dart').readAsStringSync(),
    File('lib/app/cove_navigation_models.dart').readAsStringSync(),
    File('lib/app/cove_navigation_windows.dart').readAsStringSync(),
  ].join('\n');
  final router = File('lib/app/router.dart').readAsStringSync();
  final home = [
    File('lib/features/home/home_page.dart').readAsStringSync(),
    File('lib/features/home/home_settings.dart').readAsStringSync(),
    File(
      'lib/features/home/home_settings_windows_workspace.dart',
    ).readAsStringSync(),
  ].join('\n');
  final serverHome = [
    File('lib/features/home/server_home_page.dart').readAsStringSync(),
    File('lib/features/home/server_home_featured.dart').readAsStringSync(),
  ].join('\n');
  final aggregate = File(
    'lib/features/home/aggregate_home_page.dart',
  ).readAsStringSync();
  final aggregateSearch = File(
    'lib/features/library/aggregate_search_page.dart',
  ).readAsStringSync();
  final search = File(
    'lib/features/library/search_page.dart',
  ).readAsStringSync();
  final detail = [
    File('lib/features/library/media_detail_page.dart').readAsStringSync(),
    File('lib/features/library/media_detail_widgets.dart').readAsStringSync(),
    File('lib/features/library/media_detail_body.dart').readAsStringSync(),
    File(
      'lib/features/library/media_detail_playback_actions.dart',
    ).readAsStringSync(),
    File(
      'lib/features/library/media_detail_windows_widgets.dart',
    ).readAsStringSync(),
  ].join('\n');

  test('Windows shell keeps a stable content Navigator around the stage', () {
    expect(navigation, contains('class CoveWindowsContentNavigator'));
    expect(navigation, contains('onGenerateInitialRoutes:'));
    expect(navigation, contains("'_windows-shell-stage'"));
    expect(home, contains('nestedWindows: true'));
    expect(serverHome, contains('CoveWindowsContentNavigator('));
  });

  test(
    'Windows shell uses the custom cinema navigation view and shared content Navigator',
    () {
      expect(home, isNot(contains('WindowsUiStyle')));
      expect(home, isNot(contains('CoveWindowsImmersiveNavigationView')));
      expect(home, contains('CoveWindowsNavigationView('));
      expect(home, contains('CoveWindowsServerSectionDestination('));
      expect(home, contains("context.l10n.text('我的收藏')"));
      expect(navigation, contains('serverSectionDestinations'));
      expect(navigation, contains('windows-server-section-'));
      expect(navigation, contains('windows-active-server-pill'));
    },
  );

  test('nested settings route uses two-column workspace without second HomePage', () {
    expect(router, contains('bool nestedWindows = false'));
    expect(router, contains('WindowsSettingsRoutePage('));
    expect(home, contains('class WindowsSettingsRoutePage'));
    expect(
      home,
      contains('final _windowsSettingsScrollController = ScrollController()'),
    );
    expect(home, contains("'windows-settings-category-strip'"));
    expect(home, contains('_scrollToWindowsSettingsGroup'));
    expect(home, contains('windows-settings-shortcuts-keycaps'));
  });

  test('player routes remain outside the Windows content stack', () {
    expect(detail, contains('Navigator.of(context, rootNavigator: true)'));
    expect(detail, contains('AppRoutes.player'));
    expect(detail, contains('_buildFluentWindowsDetail('));
    expect(detail, contains('fluent.SplitButton('));
    expect(detail, contains('showTitle: !isWindowsDesktop'));
  });

  test('Fluent detail reuses the existing detail state and actions', () {
    expect(detail, contains('class _DetailContentState'));
    expect(detail, isNot(contains('WindowsUiStyle')));
    expect(detail, isNot(contains('_buildImmersiveWindowsDetail(')));
    expect(detail, contains('showSummary: !fluentWindows'));
    expect(detail, contains('showPlaybackActions: !fluentWindows'));
    expect(detail, contains('Navigator.of(context, rootNavigator: true)'));
  });

  test('Fluent home reuses the existing SWR controllers', () {
    expect(serverHome, isNot(contains('_buildImmersiveWindowsHome(context)')));
    expect(serverHome, contains('controller: _resume'));
    expect(serverHome, contains('controller: _nextUp'));
    expect(serverHome, contains('controller: _latest'));
    expect(serverHome, contains('animation: _recommended'));
    expect(serverHome, contains('windows-spotlight-hero'));
  });

  test('Windows server pane exposes status, tooltip, and shared actions', () {
    expect(navigation, contains('final bool? reachable;'));
    expect(navigation, contains('final List<CoveMenuAction> menuActions;'));
    expect(navigation, contains('CoveWindowsContextFlyout('));
    expect(home, contains('serverReachability(item)'));
    expect(home, contains('_windowsServerMenuActions('));
  });

  test('Windows title-bar search preserves the submitted query', () {
    expect(navigation, contains('final ValueChanged<String>? onSearch;'));
    expect(navigation, contains('onSubmitted: widget.onSearch'));
    expect(navigation, contains('windows-title-bar-search-submit'));
    expect(navigation, contains('widget.onSearch(_controller.text)'));
    expect(home, contains('initialQuery: query'));
    expect(serverHome, contains('void _openSearch(String query)'));
    expect(serverHome, contains('initialQuery: _searchQuery'));
    expect(aggregateSearch, contains('final String initialQuery;'));
    expect(search, contains('final String initialQuery;'));
  });

  test('aggregate Windows rail uses the desktop information hierarchy', () {
    expect(aggregate, isNot(contains('全部资源源')));
    expect(aggregateSearch, isNot(contains('资源源')));
    expect(aggregateSearch, contains('搜索全部服务器'));
    expect(aggregate, contains("context.l10n.text('聚合视界')"));
    expect(aggregate, contains('windows-aggregate-tab-'));
    expect(aggregate, contains('landscape: true'));
  });

  test(
    'aggregate sections preserve favorites and library failure boundaries',
    () {
      expect(aggregate, contains('enum _AggregateSection'));
      expect(aggregate, contains('_AggregateSection.favorites'));
      expect(aggregate, contains('_AggregateSection.libraries'));
      expect(
        aggregate,
        contains('repository.favorites(server, abortTrigger: abortTrigger)'),
      );
      expect(aggregate, contains('onRetry: () => _retryFavorites(server)'));
      expect(aggregate, contains('LibrarySections('));
      expect(aggregate, contains('horizontalPadding: horizontalPadding'));
      expect(aggregate, contains('landscape: true'));
      expect(aggregate, contains('hideWhenEmpty: true'));
    },
  );
}
