import 'package:flutter/material.dart';

import '../../app/cove_fluent.dart';
import '../../app/cove_localizations.dart';

/// Polished desktop welcome & quick-start view shown when no Emby/Jellyfin
/// server is connected yet.
class DesktopWelcomeView extends StatelessWidget {
  const DesktopWelcomeView({
    super.key,
    required this.onAddServer,
    required this.onLocalMedia,
    required this.onRemoteMedia,
  });

  final VoidCallback onAddServer;
  final VoidCallback onLocalMedia;
  final VoidCallback onRemoteMedia;

  @override
  Widget build(BuildContext context) {
    final l10n = CoveLocalizations.maybeOf(context);
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final surface = CoveWindowsFluentTokens.contentSurface(brightness);
    final border = CoveWindowsFluentTokens.cardBorderColor(brightness);
    final accent = theme.colorScheme.primary;
    final muted = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Container(
            padding: const EdgeInsets.fromLTRB(36, 36, 36, 28),
            decoration: BoxDecoration(
              color: surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.34 : 0.06),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: accent.withValues(alpha: isDark ? 0.38 : 0.22),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Image.asset(
                      'assets/images/cove_icon_mint.png',
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  l10n?.text('欢迎使用 CovePlayer') ?? '欢迎使用 CovePlayer',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Text(
                    l10n?.text('连接 Emby / Jellyfin 媒体库，或直接播放本地视频与远程存储。') ??
                        '连接 Emby / Jellyfin 媒体库，或直接播放本地视频与远程存储。',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: muted,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final horizontal = constraints.maxWidth >= 560;
                    final cards = [
                      _WelcomeActionCard(
                        key: const ValueKey('welcome-add-server'),
                        icon: Icons.dns_rounded,
                        title: l10n?.text('添加服务器') ?? '添加服务器',
                        subtitle:
                            l10n?.text('Emby / Jellyfin 媒体库') ??
                            'Emby / Jellyfin 媒体库',
                        accent: accent,
                        primary: true,
                        onTap: onAddServer,
                      ),
                      _WelcomeActionCard(
                        key: const ValueKey('welcome-local-media'),
                        icon: Icons.video_file_rounded,
                        title: l10n?.text('打开本地媒体') ?? '打开本地媒体',
                        subtitle:
                            l10n?.text('本地视频与文件夹') ?? '本地视频与文件夹',
                        accent: const Color(0xFF10B981),
                        primary: false,
                        onTap: onLocalMedia,
                      ),
                      _WelcomeActionCard(
                        key: const ValueKey('welcome-remote-media'),
                        icon: Icons.cloud_outlined,
                        title: l10n?.text('连接远程存储') ?? '连接远程存储',
                        subtitle:
                            l10n?.text('WebDAV / SMB / AList') ??
                            'WebDAV / SMB / AList',
                        accent: const Color(0xFFF59E0B),
                        primary: false,
                        onTap: onRemoteMedia,
                      ),
                    ];
                    if (horizontal) {
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < cards.length; i++) ...[
                              if (i > 0) const SizedBox(width: 12),
                              Expanded(child: cards[i]),
                            ],
                          ],
                        ),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < cards.length; i++) ...[
                          if (i > 0) const SizedBox(height: 10),
                          cards[i],
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                Divider(height: 1, color: border),
                const SizedBox(height: 16),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    _ShortcutHint(
                      keys: const ['Ctrl', 'K'],
                      label: l10n?.text('快速搜索与命令') ?? '快速搜索与命令',
                    ),
                    _ShortcutHint(
                      keys: const ['F11'],
                      label: l10n?.text('切换全屏') ?? '切换全屏',
                    ),
                    _ShortcutHint(
                      keys: const ['Space'],
                      label: l10n?.text('播放 / 暂停') ?? '播放 / 暂停',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WelcomeActionCard extends StatefulWidget {
  const _WelcomeActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.primary,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final bool primary;
  final VoidCallback onTap;

  @override
  State<_WelcomeActionCard> createState() => _WelcomeActionCardState();
}

class _WelcomeActionCardState extends State<_WelcomeActionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final isDark = brightness == Brightness.dark;
    final baseBg = widget.primary
        ? widget.accent
        : CoveWindowsFluentTokens.contentSurfaceSecondary(brightness);
    final hoverBg = widget.primary
        ? Color.lerp(widget.accent, isDark ? Colors.white : Colors.black, 0.08)!
        : CoveWindowsFluentTokens.elevatedHoverSurface(brightness);
    final borderColor = widget.primary
        ? widget.accent.withValues(alpha: 0.4)
        : (_hovered
              ? widget.accent.withValues(alpha: 0.45)
              : CoveWindowsFluentTokens.cardBorderColor(brightness));
    final titleColor = widget.primary
        ? Colors.white
        : theme.colorScheme.onSurface;
    final subtitleColor = widget.primary
        ? Colors.white.withValues(alpha: 0.86)
        : (isDark ? const Color(0xFF9CA3AF) : const Color(0xFF64748B));
    final iconBg = widget.primary
        ? Colors.white.withValues(alpha: 0.18)
        : widget.accent.withValues(alpha: isDark ? 0.18 : 0.12);
    final iconColor = widget.primary ? Colors.white : widget.accent;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : baseBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(widget.icon, size: 20, color: iconColor),
              ),
              const SizedBox(height: 14),
              Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: titleColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: subtitleColor,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShortcutHint extends StatelessWidget {
  const _ShortcutHint({required this.keys, required this.label});

  final List<String> keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;
    final keyBg = CoveWindowsFluentTokens.keycapSurface(brightness);
    final keyBorder = CoveWindowsFluentTokens.keycapBorder(brightness);
    final textColor = isDark
        ? const Color(0xFF9CA3AF)
        : const Color(0xFF64748B);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '+',
                style: TextStyle(fontSize: 11, color: textColor),
              ),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: keyBg,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: keyBorder),
            ),
            child: Text(
              keys[i],
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFFE5E7EB)
                    : const Color(0xFF334155),
              ),
            ),
          ),
        ],
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: textColor),
        ),
      ],
    );
  }
}
