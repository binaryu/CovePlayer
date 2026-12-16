part of 'cove_navigation.dart';

class CoveNavigationDestination {
  const CoveNavigationDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
}

enum CoveWindowsMediaCategory { online, files }

/// A server entry rendered in the Windows navigation pane.
///
/// Server management remains owned by the home feature; this value object only
/// carries the small amount of information needed by the desktop shell.
class CoveWindowsServerDestination {
  const CoveWindowsServerDestination({
    required this.id,
    this.onMoveBeforeOrAfter,
    required this.label,
    required this.onSelected,
    this.subtitle,
    this.tooltip,
    this.icon,
    this.selected = false,
    this.reachable,
    this.menuActions = const [],
  });

  final String id;
  final String label;
  final String? subtitle;
  final String? tooltip;
  final Widget? icon;
  final VoidCallback onSelected;
  final bool selected;
  final bool? reachable;
  final ValueChanged<String>? onMoveBeforeOrAfter;
  final List<CoveMenuAction> menuActions;
}

/// A destination scoped to the active server, rendered separately from
/// aggregate destinations and the server switcher.
class CoveWindowsServerSectionDestination {
  const CoveWindowsServerSectionDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.onSelected,
    this.selected = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onSelected;
  final bool selected;
}

/// A non-server media source rendered beside server entries in the Windows
/// navigation pane.
class CoveWindowsMediaSourceDestination {
  const CoveWindowsMediaSourceDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.onSelected,
    this.selected = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onSelected;
  final bool selected;
}
