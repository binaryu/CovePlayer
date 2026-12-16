import 'package:fluent_ui/fluent_ui.dart' as fluent;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:cove_player/app/cove_cupertino_design.dart';
import 'package:cove_player/app/cove_feedback.dart';
import 'package:cove_player/app/display_layout.dart';
import 'package:cove_player/app/cove_design_system.dart';
import 'package:cove_player/app/cove_fluent.dart';
import 'package:cove_player/app/cove_modal.dart';
import 'package:cove_player/app/cove_motion.dart';
import 'package:cove_player/app/cove_navigation.dart';
import 'package:cove_player/app/cove_settings.dart';
import 'package:cove_player/app/theme.dart';
import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/library/search_page.dart';
import 'package:cove_player/features/servers/server.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void _ignoreFeedbackAction() {}

void main() {
  testWidgets('Windows root shell uses Fluent navigation and preserves tabs', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var selected = 0;
    var serverSection = 'home';
    const destinations = [
      CoveNavigationDestination(
        icon: Icons.video_library_outlined,
        selectedIcon: Icons.video_library,
        label: 'Library',
      ),
      CoveNavigationDestination(
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        label: 'Settings',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: SizedBox(
          width: 1200,
          height: 800,
          child: CoveWindowsNavigationView(
            selectedIndex: selected,
            onSelected: (index) => selected = index,
            destinations: destinations,
            serverSectionLabel: 'Demo Server 分区',
            serverSectionDestinations: [
              CoveWindowsServerSectionDestination(
                id: 'home',
                label: '首页',
                icon: Icons.home_outlined,
                selected: serverSection == 'home',
                onSelected: () => serverSection = 'home',
              ),
              CoveWindowsServerSectionDestination(
                id: 'favorites',
                label: '我的收藏',
                icon: Icons.favorite_border,
                selected: serverSection == 'favorites',
                onSelected: () => serverSection = 'favorites',
              ),
            ],
            child: Column(
              children: [
                const Text('Desktop content'),
                CoveSettingsChoiceTile<String>(
                  icon: Icons.language_outlined,
                  title: 'Language',
                  value: 'System',
                  choices: const [
                    CoveSettingsChoice(value: 'System', label: 'System'),
                    CoveSettingsChoice(value: 'English', label: 'English'),
                  ],
                  onSelected: (_) {},
                ),
                CoveSettingsSwitchTile(
                  icon: Icons.dark_mode_outlined,
                  title: 'Dark mode',
                  value: false,
                  onChanged: (_) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('windows-navigation-pane-toggle')), findsOneWidget);
    expect(find.text('Desktop content'), findsOneWidget);
    expect(find.byType(fluent.ComboBox<String>), findsOneWidget);
    expect(find.byType(fluent.ToggleSwitch), findsOneWidget);
    final serverFavorites = find.byKey(
      const ValueKey('windows-server-section-favorites'),
    );
    expect(serverFavorites, findsOneWidget);

    await tester.tap(serverFavorites);
    await tester.pump(const Duration(milliseconds: 100));
    expect(serverSection, 'favorites');

    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(selected, 1);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Windows title-bar search forwards the submitted query', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    String? submitted;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: SizedBox(
          width: 1200,
          height: 800,
          child: CoveWindowsNavigationView(
            selectedIndex: 0,
            onSelected: (_) {},
            destinations: const [
              CoveNavigationDestination(
                icon: Icons.home_outlined,
                selectedIcon: Icons.home,
                label: 'Home',
              ),
            ],
            onSearch: (query) => submitted = query,
            child: const SizedBox.shrink(),
          ),
        ),
      ),
    );

    final search = find.byType(fluent.TextBox);
    expect(search, findsOneWidget);
    await tester.tap(search);
    await tester.pump();
    final editableText = find.descendant(
      of: search,
      matching: find.byType(EditableText),
    );
    expect(
      tester.widget<EditableText>(editableText).focusNode.hasFocus,
      isTrue,
    );
    await tester.enterText(search, 'blue harbor');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pump();
    expect(submitted, 'blue harbor');

    submitted = null;
    await tester.enterText(search, 'night train');
    await tester.tap(
      find.byKey(const ValueKey('windows-title-bar-search-submit')),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(submitted, 'night train');

    submitted = null;
    await tester.enterText(search, 'keyboard query');
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 200));
    expect(submitted, 'keyboard query');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('modal messages use the modal route scaffold', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCoveDialog<void>(
                context,
                builder: (context) => Dialog(
                  child: TextButton(
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('modal message')),
                    ),
                    child: const Text('show message'),
                  ),
                ),
              ),
              child: const Text('open modal'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open modal'));
    await tester.pumpAndSettle();
    expect(find.byType(Scaffold), findsNWidgets(2));

    await tester.tap(find.text('show message'));
    await tester.pump();
    expect(find.text('modal message'), findsOneWidget);
  });

  testWidgets('Windows confirmation dialog uses Fluent modal controls', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var confirmed = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                confirmed = await showCoveConfirmationDialog(
                  context,
                  title: 'Remove server',
                  message: 'This cannot be undone.',
                  confirmLabel: 'Remove',
                );
              },
              child: const Text('open confirmation'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open confirmation'));
    await tester.pumpAndSettle();

    expect(find.byType(fluent.Card), findsOneWidget);
    expect(find.byType(fluent.Button), findsOneWidget);
    expect(find.byType(fluent.FilledButton), findsOneWidget);

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iOS confirmation dialog uses Cupertino alert actions', (
    tester,
  ) async {

    var confirmed = false;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: child!,
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                confirmed = await showCoveConfirmationDialog(
                  context,
                  title: 'Remove server',
                  message: 'This cannot be undone.',
                  confirmLabel: 'Remove',
                );
              },
              child: const Text('open iOS confirmation'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open iOS confirmation'));
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    expect(find.byType(CupertinoDialogAction), findsNWidgets(2));

    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Windows adapts shared AlertDialogs to ContentDialogs', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var accepted = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                accepted =
                    await showCoveDialog<bool>(
                      context,
                      builder: (context) => AlertDialog(
                        title: const Text('Desktop prompt'),
                        content: const Text('Shared dialog content'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ) ??
                    false;
              },
              child: const Text('open shared dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open shared dialog'));
    await tester.pumpAndSettle();

    expect(find.byType(fluent.ContentDialog), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(fluent.FilledButton), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(accepted, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('iOS adapts shared AlertDialogs to Cupertino alerts', (
    tester,
  ) async {

    var accepted = false;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: child!,
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                accepted =
                    await showCoveDialog<bool>(
                      context,
                      builder: (context) => AlertDialog(
                        title: const Text('iOS prompt'),
                        content: const Text('Shared dialog content'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: const Text('Accept'),
                          ),
                        ],
                      ),
                    ) ??
                    false;
              },
              child: const Text('open iOS shared dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open iOS shared dialog'));
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(accepted, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('iOS choice dialogs use a Cupertino action sheet', (
    tester,
  ) async {

    String? selected;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: child!,
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                selected = await showCoveChoiceDialog<String>(
                  context,
                  title: 'Appearance',
                  value: 'system',
                  choices: const [
                    CoveChoiceOption(value: 'system', label: 'System'),
                    CoveChoiceOption(value: 'dark', label: 'Dark'),
                  ],
                );
              },
              child: const Text('open iOS choices'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open iOS choices'));
    await tester.pumpAndSettle();
    expect(find.byType(CoveCupertinoModalSurface), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(selected, 'dark');
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('iOS adaptive sheets use a shared Cupertino surface', (
    tester,
  ) async {

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.cupertino,
          child: child!,
        ),
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCoveAdaptiveSheet<void>(
                context,
                builder: (context) => const SizedBox(
                  width: double.infinity,
                  height: 120,
                  child: Center(child: Text('iOS panel')),
                ),
              ),
              child: const Text('open iOS panel'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open iOS panel'));
    await tester.pumpAndSettle();

    expect(find.byType(CoveCupertinoModalSurface), findsOneWidget);
    expect(find.text('iOS panel'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Windows adapts nested AlertDialogs through the shared wrapper', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCoveDialog<void>(
                context,
                builder: (_) => StatefulBuilder(
                  builder: (context, _) => CoveAdaptiveDialogContent(
                    child: AlertDialog(
                      title: const Text('Nested desktop prompt'),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              child: const Text('open nested dialog'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open nested dialog'));
    await tester.pumpAndSettle();
    expect(find.byType(fluent.ContentDialog), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(fluent.ContentDialog), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Windows feedback uses a Fluent InfoBar', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCoveFeedback(
                context,
                'Windows feedback',
                severity: CoveFeedbackSeverity.success,
                duration: const Duration(milliseconds: 1),
              ),
              child: const Text('show feedback'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show feedback'));
    await tester.pump();
    expect(find.byType(fluent.InfoBar), findsOneWidget);
    expect(find.text('Windows feedback'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(fluent.InfoBar)).dy,
      greaterThanOrEqualTo(48),
    );

    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(fluent.InfoBar), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Windows secondary click uses a Fluent menu flyout', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var selected = false;

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          fluent.FluentLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        home: Scaffold(
          body: CoveWindowsContextFlyout(
            items: [
              CoveWindowsMenuItem(
                label: 'Edit server',
                icon: Icons.edit_outlined,
                onPressed: () => selected = true,
              ),
            ],
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(120, 120), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.byType(fluent.MenuFlyout), findsOneWidget);
    expect(find.text('Edit server'), findsOneWidget);

    await tester.tap(find.text('Edit server'));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Android feedback displays and expires in the overlay', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () => showCoveFeedback(context, 'Mobile feedback'),
              child: const Text('show mobile feedback'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show mobile feedback'));
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Mobile feedback'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Mobile feedback'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('actionable mobile feedback expires and can be dismissed', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    CoveFeedbackHandle? feedback;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () {
                feedback = showCoveFeedback(
                  context,
                  'Recoverable failure',
                  action: const CoveFeedbackAction(
                    label: 'Retry',
                    onPressed: _ignoreFeedbackAction,
                  ),
                  duration: const Duration(milliseconds: 10),
                );
              },
              child: const Text('show actionable feedback'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('show actionable feedback'));
    await tester.pump();
    expect(find.text('Recoverable failure'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Recoverable failure'), findsNothing);

    feedback = showCoveFeedback(
      tester.element(find.byType(Scaffold)),
      'Owned feedback',
      duration: const Duration(seconds: 30),
    );
    await tester.pump();
    expect(find.text('Owned feedback'), findsOneWidget);

    feedback!.dismiss();
    await tester.pumpAndSettle();
    expect(find.text('Owned feedback'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'custom Cove dialogs provide a Material ancestor for form fields',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => showCoveDialog<void>(
                    context,
                    builder: (_) => const SizedBox(
                      width: 320,
                      child: CoveModalSheetContent(
                        title: 'Add danmaku API',
                        content: TextField(
                          decoration: InputDecoration(labelText: 'Base URL'),
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Open API editor'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open API editor'));
      await tester.pumpAndSettle();

      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      expect(
        find.ancestor(of: field, matching: find.byType(Material)),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('标准动效主题使用 Cove 页面过渡构建器', () {
    final theme = AppTheme.light(
      AppVisualStyle.material3,
      null,
      null,
      AppMotionPreference.standard,
      AppPageTransition.circularReveal,
    );

    final builder =
        theme.pageTransitionsTheme.builders[TargetPlatform.android]
            as CovePageTransitionsBuilder;
    expect(builder.preference, AppMotionPreference.standard);
    expect(builder.transition, AppPageTransition.circularReveal);
  });

  test('route duration separates selected style from motion intensity', () {
    final noAnimation = CoveRoute<void>(
      builder: (_) => const SizedBox(),
      preference: AppMotionPreference.standard,
      pageTransition: AppPageTransition.none,
    );
    final reducedMotion = CoveRoute<void>(
      builder: (_) => const SizedBox(),
      preference: AppMotionPreference.reduced,
      pageTransition: AppPageTransition.slideRight,
    );
    final player = CovePlayerRoute<void>(
      builder: (_) => const SizedBox(),
      preference: AppMotionPreference.standard,
    );

    expect(noAnimation.transitionDuration, Duration.zero);
    expect(noAnimation.reverseTransitionDuration, Duration.zero);
    expect(reducedMotion.transitionDuration, const Duration(milliseconds: 160));
    expect(player.transitionDuration, const Duration(milliseconds: 260));
  });

  testWidgets(
    'route transitions preserve style while accessibility settings override motion',
    (tester) async {
      Widget transition(
        BuildContext context, {
        required AppMotionPreference preference,
        required AppPageTransition pageTransition,
      }) => CoveRouteTransitions.build(
        context: context,
        animation: const AlwaysStoppedAnimation<double>(.5),
        secondaryAnimation: const AlwaysStoppedAnimation<double>(0),
        child: const SizedBox(key: ValueKey('transition-child')),
        preference: preference,
        transition: pageTransition,
      );

      Widget host({
        required AppMotionPreference preference,
        required AppPageTransition pageTransition,
        bool disableAnimations = false,
      }) => MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) => transition(
              context,
              preference: preference,
              pageTransition: pageTransition,
            ),
          ),
        ),
      );

      await tester.pumpWidget(
        host(
          preference: AppMotionPreference.standard,
          pageTransition: AppPageTransition.slideRight,
        ),
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('transition-child')),
          matching: find.byType(SlideTransition),
        ),
        findsNWidgets(2),
      );
      expect(find.byKey(const ValueKey('transition-child')), findsOneWidget);

      await tester.pumpWidget(
        host(
          preference: AppMotionPreference.reduced,
          pageTransition: AppPageTransition.zoom,
        ),
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('transition-child')),
          matching: find.byType(FadeTransition),
        ),
        findsNWidgets(2),
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('transition-child')),
          matching: find.byType(ScaleTransition),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('transition-child')),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );

      await tester.pumpWidget(
        host(
          preference: AppMotionPreference.standard,
          pageTransition: AppPageTransition.circularReveal,
          disableAnimations: true,
        ),
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('transition-child')),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('transition-child')),
          matching: find.byType(ClipPath),
        ),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('transition-child')), findsOneWidget);
    },
  );

  testWidgets('悬浮底栏会提交选择并保持可访问的选中语义', (tester) async {
    var selectedIndex = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: CoveNavigationBar(
            selectedIndex: selectedIndex,
            onSelected: (value) => selectedIndex = value,
            style: AppBottomNavigationStyle.floating,
          ),
        ),
      ),
    );

    expect(find.byType(CoveFloatingNavigationBar), findsOneWidget);
    final selected = tester.widget<Semantics>(
      find.byWidgetPredicate(
        (widget) => widget is Semantics && widget.properties.label == '媒体库',
      ),
    );
    expect(selected.properties.selected, isTrue);

    await tester.tap(find.text('聚合视界'));
    expect(selectedIndex, 1);
  });

  testWidgets('悬浮底栏会为辅助功能字号增加可用高度', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: child!,
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2.2)),
            child: const Scaffold(
              bottomNavigationBar: CoveNavigationBar(
                selectedIndex: 0,
                onSelected: _ignoreSelection,
                style: AppBottomNavigationStyle.floating,
              ),
            ),
          ),
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(CoveFloatingNavigationBar)).height,
      greaterThan(90),
    );
    expect(
      tester.getSize(find.byType(CoveFloatingNavigationBar)).height,
      lessThan(200),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('隐藏的悬浮底栏不会接收触摸或辅助功能焦点', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          bottomNavigationBar: CoveNavigationBar(
            selectedIndex: 0,
            onSelected: _ignoreSelection,
            style: AppBottomNavigationStyle.floating,
            visible: false,
          ),
        ),
      ),
    );

    final slideFinder = find.descendant(
      of: find.byType(CoveNavigationBar),
      matching: find.byType(AnimatedSlide),
    );
    final slide = tester.widget<AnimatedSlide>(slideFinder.first);
    expect(slide.offset, const Offset(0, 1.25));
    expect(
      tester
          .widget<IgnorePointer>(
            find
                .ancestor(
                  of: slideFinder.first,
                  matching: find.byType(IgnorePointer),
                )
                .first,
          )
          .ignoring,
      isTrue,
    );
    expect(
      tester
          .widget<ExcludeSemantics>(
            find
                .ancestor(
                  of: slideFinder.first,
                  matching: find.byType(ExcludeSemantics),
                )
                .first,
          )
          .excluding,
      isTrue,
    );
  });

  testWidgets('根级悬浮导航为大字号 ListView 预留真实底部空间', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            padding: EdgeInsets.only(bottom: 34),
            viewPadding: EdgeInsets.only(bottom: 34),
            textScaler: TextScaler.linear(2.2),
          ),
          child: Scaffold(
            body: CoveFloatingNavigationHost(
              selectedIndex: 0,
              onSelected: _ignoreSelection,
              destinations: _longNavigationDestinations,
              child: ListView.builder(
                padding: EdgeInsets.zero,
                itemExtent: 56,
                itemCount: 30,
                itemBuilder: (context, index) => SizedBox(
                  key: index == 29 ? const ValueKey('list-last') : null,
                  child: Text('List item $index'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.dragUntilVisible(
      find.byKey(const ValueKey('list-last')),
      find.byType(ListView),
      const Offset(0, -320),
    );
    await tester.pumpAndSettle();

    final lastRect = tester.getRect(find.byKey(const ValueKey('list-last')));
    final navigationRect = tester.getRect(
      find.byType(CoveFloatingNavigationBar),
    );
    expect(lastRect.bottom, lessThanOrEqualTo(navigationRect.top + .01));
    expect(navigationRect.height, greaterThan(110));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Scaffold 悬浮胶囊的滚动尾部空间包含安全区和额外间距', (tester) async {
    var inset = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            padding: EdgeInsets.only(bottom: 34),
            viewPadding: EdgeInsets.only(bottom: 34),
          ),
          child: Builder(
            builder: (context) {
              inset = CoveFloatingNavigationInsets.bottomPaddingFor(
                context,
                style: AppBottomNavigationStyle.floating,
                destinations: _longNavigationDestinations,
              );
              return const SizedBox();
            },
          ),
        ),
      ),
    );

    // 64dp pill + 8dp top gap + 34dp safe area + 20dp trailing gap.
    expect(inset, greaterThanOrEqualTo(126));
  });

  testWidgets('根级悬浮导航保护没有底部 SafeArea 的 sliver 内容', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            padding: EdgeInsets.only(bottom: 24),
            viewPadding: EdgeInsets.only(bottom: 24),
          ),
          child: Scaffold(
            body: CoveFloatingNavigationHost(
              selectedIndex: 0,
              onSelected: _ignoreSelection,
              destinations: _longNavigationDestinations,
              child: CustomScrollView(
                slivers: [
                  SliverList.builder(
                    itemCount: 30,
                    itemBuilder: (context, index) => SizedBox(
                      key: index == 29 ? const ValueKey('sliver-last') : null,
                      height: 56,
                      child: Text('Sliver item $index'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.dragUntilVisible(
      find.byKey(const ValueKey('sliver-last')),
      find.byType(CustomScrollView),
      const Offset(0, -320),
    );
    await tester.pumpAndSettle();

    final lastRect = tester.getRect(find.byKey(const ValueKey('sliver-last')));
    final navigationRect = tester.getRect(
      find.byType(CoveFloatingNavigationBar),
    );
    expect(lastRect.bottom, lessThanOrEqualTo(navigationRect.top + .01));
    expect(tester.takeException(), isNull);
  });

  testWidgets('横屏悬浮底栏在左右安全区内解析项目宽度', (tester) async {
    tester.view
      ..physicalSize = const Size(800, 400)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(800, 400),
            padding: EdgeInsets.symmetric(horizontal: 44),
            viewPadding: EdgeInsets.symmetric(horizontal: 44),
            textScaler: TextScaler.linear(2.2),
          ),
          child: Scaffold(
            body: CoveFloatingNavigationHost(
              selectedIndex: 0,
              onSelected: _ignoreSelection,
              destinations: _longNavigationDestinations,
              child: const ColoredBox(color: Colors.white),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final items = find.descendant(
      of: find.byType(CoveFloatingNavigationBar),
      matching: find.byType(InkResponse),
    );
    expect(items, findsNWidgets(3));
    expect(tester.getRect(items.first).left, greaterThanOrEqualTo(44));
    expect(tester.getRect(items.last).right, lessThanOrEqualTo(756));
    expect(tester.takeException(), isNull);
  });

  testWidgets('输入法出现时根级悬浮底栏隐藏且内容填满可用区域', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 720),
            viewInsets: EdgeInsets.only(bottom: 280),
          ),
          child: CoveFloatingNavigationHost(
            selectedIndex: 0,
            onSelected: _ignoreSelection,
            destinations: _longNavigationDestinations,
            child: const ColoredBox(
              key: ValueKey('ime-content'),
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CoveFloatingNavigationBar), findsNothing);
    expect(
      tester.getSize(find.byKey(const ValueKey('ime-content'))),
      const Size(360, 720),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('未选中的窄屏标签页不会取得输入焦点', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final hiddenFocusNode = FocusNode();
    addTearDown(hiddenFocusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CoveTabStage(
            selectedIndex: 0,
            children: [
              const Center(child: Text('当前页面')),
              TextField(focusNode: hiddenFocusNode, autofocus: true),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(hiddenFocusNode.hasFocus, isFalse);
    expect(find.text('当前页面'), findsOneWidget);
  });

  testWidgets('嵌入搜索页不会主动请求输入焦点', (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    await tester.pumpWidget(
      MaterialApp(
        home: AppDisplayLayoutScope(
          media: MediaBrowseLayout.fromPreferences(AppPreferences()),
          imageQuality: ImageQuality.standard,
          child: const Scaffold(body: SearchPage(server: _searchServer, embedded: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(searchField.autofocus, isFalse);
    expect(
      FocusManager.instance.primaryFocus?.context?.widget,
      isNot(isA<EditableText>()),
    );
  });

  testWidgets('搜索输入会显示匹配的历史建议', (tester) async {
    FlutterSecureStorage.setMockInitialValues(<String, String>{
      'search_history_search-server': '["Cowboy Bebop", "Conan"]',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: AppDisplayLayoutScope(
          media: MediaBrowseLayout.fromPreferences(AppPreferences()),
          imageQuality: ImageQuality.standard,
          child: const Scaffold(body: SearchPage(server: _searchServer, embedded: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(EditableText).first, 'co');
    await tester.pump();

    expect(find.text('搜索建议'), findsOneWidget);
    expect(find.text('Cowboy Bebop'), findsOneWidget);
    expect(find.text('Conan'), findsOneWidget);
  });

  testWidgets('悬浮底栏将交互反馈限制为连续曲率胶囊', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => CoveDesignSystemScope(
          style: CoveInterfaceStyle.material3,
          child: child!,
        ),
        theme: AppTheme.light(),
        home: const Scaffold(
          bottomNavigationBar: CoveNavigationBar(
            selectedIndex: 0,
            onSelected: _ignoreSelection,
            style: AppBottomNavigationStyle.floating,
          ),
        ),
      ),
    );

    final responses = tester.widgetList<InkResponse>(
      find.descendant(
        of: find.byType(CoveFloatingNavigationBar),
        matching: find.byType(InkResponse),
      ),
    );

    expect(responses, hasLength(3));
    for (final response in responses) {
      expect(response.customBorder, isA<RoundedSuperellipseBorder>());
      expect(response.splashFactory, same(NoSplash.splashFactory));
      expect(response.enableFeedback, isTrue);
      expect(response.canRequestFocus, isTrue);
      expect(
        response.overlayColor!.resolve(const {WidgetState.pressed}),
        isNot(Colors.transparent),
      );
      expect(
        response.overlayColor!.resolve(const {WidgetState.hovered}),
        isNot(Colors.transparent),
      );
      expect(
        response.overlayColor!.resolve(const <WidgetState>{}),
        Colors.transparent,
      );
    }
  });

  testWidgets('标签页过渡不会销毁未选中页面的状态', (tester) async {
    final selectedIndex = ValueNotifier(0);
    addTearDown(selectedIndex.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: selectedIndex,
          builder: (context, selected, _) => Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: CoveTabStage(
                    selectedIndex: selected,
                    children: const [
                      _CounterPage(key: ValueKey('first'), label: 'first'),
                      _CounterPage(key: ValueKey('second'), label: 'second'),
                    ],
                  ),
                ),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => selectedIndex.value = 0,
                      child: const Text('tab-first'),
                    ),
                    TextButton(
                      onPressed: () => selectedIndex.value = 1,
                      child: const Text('tab-second'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add-first'));
    await tester.pump();
    expect(find.text('first: 1'), findsOneWidget);

    await tester.tap(find.text('tab-second'));
    await tester.pumpAndSettle();

    final stageOpacities = tester
        .widgetList<AnimatedOpacity>(
          find.descendant(
            of: find.byType(CoveTabStage),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .map((widget) => widget.opacity)
        .toList();
    expect(stageOpacities, [0, 1]);

    await tester.tap(find.text('tab-first'));
    await tester.pumpAndSettle();

    final reversedOpacities = tester
        .widgetList<AnimatedOpacity>(
          find.descendant(
            of: find.byType(CoveTabStage),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .map((widget) => widget.opacity)
        .toList();
    expect(reversedOpacities, [1, 0]);

    expect(find.text('first: 1'), findsOneWidget);
  });

  testWidgets('标签页舞台在窄屏初始状态保持内容可见', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: CoveTabStage(
            selectedIndex: 0,
            children: [Center(child: Text('窄屏初始内容'))],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('窄屏初始内容'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('减少动效时标签页舞台仍会填满窄屏内容区', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 720)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const Scaffold(
          body: CoveTabStage(
            selectedIndex: 0,
            children: [Center(child: Text('减少动效内容'))],
          ),
        ),
      ),
    );

    expect(find.text('减少动效内容'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('长单选列表使用自适应面板而不是居中对话框', (tester) async {
    int? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  selected = await showCoveChoiceDialog<int>(
                    context,
                    title: '默认语言',
                    subtitle: '选择播放时优先使用的语言',
                    value: 1,
                    presentation: CoveChoicePresentation.adaptiveSheet,
                    choices: const [
                      CoveChoiceOption(value: 1, label: '一'),
                      CoveChoiceOption(value: 2, label: '二'),
                      CoveChoiceOption(value: 3, label: '三'),
                      CoveChoiceOption(value: 4, label: '四'),
                      CoveChoiceOption(value: 5, label: '五'),
                    ],
                  );
                },
                child: const Text('打开语言'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开语言'));
    await tester.pumpAndSettle();

    expect(find.byType(CoveCupertinoModalSurface), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);

    await tester.tap(find.text('五'));
    await tester.pumpAndSettle();

    expect(selected, 5);
  });

  testWidgets('统一模态可通过点击遮罩关闭', (tester) async {
    String? result = 'unresolved';
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showCoveDialog<String>(
                    context,
                    builder: (_) =>
                        const Dialog(child: SizedBox(width: 240, height: 160)),
                  );
                },
                child: const Text('打开模态'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开模态'));
    await tester.pumpAndSettle();
    expect(find.byType(CoveCupertinoModalSurface), findsOneWidget);

    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();

    expect(find.byType(CoveCupertinoModalSurface), findsNothing);
    expect(result, isNull);
  });

  testWidgets('自适应面板在窄屏下滚动正文并保留操作区', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 360)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(1.3)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showCoveAdaptiveSheet<void>(
                  context,
                  builder: (_) => CoveModalSheetContent(
                    title: '筛选媒体库',
                    subtitle: '按媒体类型和观看状态缩小范围',
                    showDragHandle: true,
                    content: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var index = 0; index < 12; index++)
                          Text('筛选项目 ${index + 1}'),
                      ],
                    ),
                    footer: const FilledButton(
                      onPressed: _ignoreSelection,
                      child: Text('应用筛选'),
                    ),
                  ),
                ),
                child: const Text('打开筛选'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开筛选'));
    await tester.pumpAndSettle();

    expect(find.byType(CoveModalSheetContent), findsOneWidget);
    expect(find.text('应用筛选'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void _ignoreSelection([Object? _]) {}

const _longNavigationDestinations = <CoveNavigationDestination>[
  CoveNavigationDestination(
    icon: Icons.video_library_outlined,
    selectedIcon: Icons.video_library,
    label: 'Very long media library',
  ),
  CoveNavigationDestination(
    icon: Icons.travel_explore_outlined,
    selectedIcon: Icons.travel_explore,
    label: 'Aggregate discovery view',
  ),
  CoveNavigationDestination(
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings,
    label: 'Application preferences',
  ),
];

const _searchServer = Server(
  id: 'search-server',
  kind: ServerKind.emby,
  url: 'https://emby.example.com',
  token: 'token',
  userId: 'user',
  userName: 'Alice',
  deviceId: 'device',
);

class _CounterPage extends StatefulWidget {
  const _CounterPage({super.key, required this.label});

  final String label;

  @override
  State<_CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<_CounterPage> {
  var _count = 0;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${widget.label}: $_count'),
        FilledButton(
          onPressed: () => setState(() => _count++),
          child: Text('add-${widget.label}'),
        ),
      ],
    ),
  );
}
