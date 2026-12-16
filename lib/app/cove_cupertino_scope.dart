import 'package:flutter/widgets.dart';

import '../core/storage/app_preferences.dart';

/// 初始化失败时统一使用毛玻璃或实色表面。
bool coveCupertinoGlassShadersReady = false;

class CoveCupertinoArtwork {
  const CoveCupertinoArtwork(this.image, this.color);
  final ImageProvider? image;
  final Color? color;
}

class CoveCupertinoGeneralScope
    extends InheritedNotifier<ValueNotifier<CoveCupertinoArtwork>> {
  const CoveCupertinoGeneralScope({
    super.key,
    required this.preferences,
    required super.notifier,
    required super.child,
  });

  final AppPreferences preferences;

  static AppPreferences? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CoveCupertinoGeneralScope>()
      ?.preferences;

  static CoveCupertinoArtwork? artworkOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<CoveCupertinoGeneralScope>()
      ?.notifier
      ?.value;

  static bool canPublishArtwork(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<CoveCupertinoArtworkOwner>()
          ?.isCurrent() ??
      true;

  static void updateArtwork(
    BuildContext context,
    ImageProvider image,
    Color color,
  ) {
    if (!canPublishArtwork(context)) return;
    final notifier = context
        .getInheritedWidgetOfExactType<CoveCupertinoGeneralScope>()
        ?.notifier;
    if (notifier == null) return;
    final current = notifier.value;
    if (current.image == image && current.color == color) return;
    notifier.value = CoveCupertinoArtwork(image, color);
  }

  static void clearArtwork(BuildContext context) {
    if (!canPublishArtwork(context)) return;
    final notifier = context
        .getInheritedWidgetOfExactType<CoveCupertinoGeneralScope>()
        ?.notifier;
    final current = notifier?.value;
    if (notifier == null ||
        (current?.image == null && current?.color == null)) {
      return;
    }
    notifier.value = const CoveCupertinoArtwork(null, null);
  }

  @override
  bool updateShouldNotify(CoveCupertinoGeneralScope oldWidget) =>
      oldWidget.preferences != preferences || oldWidget.notifier != notifier;
}

/// Prevents an outgoing home scene from publishing after the active source changes.
class CoveCupertinoArtworkOwner extends InheritedWidget {
  const CoveCupertinoArtworkOwner({
    super.key,
    required this.isCurrent,
    required super.child,
  });

  final bool Function() isCurrent;

  @override
  bool updateShouldNotify(CoveCupertinoArtworkOwner oldWidget) => false;
}
