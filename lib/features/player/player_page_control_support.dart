part of 'player_page.dart';

// 安卓触屏播放器使用独立的 Cupertino 样式，两种应用主题共用控制层。
bool _isCupertinoAndroidPlayer(BuildContext context) =>
    CoveCupertinoLayout.usesAndroidStyle(context);

CoveInterfaceStyle? _playerModalStyle(BuildContext context) =>
    _isCupertinoAndroidPlayer(context) ? CoveInterfaceStyle.cupertino : null;

ColorScheme _playerDarkColorScheme(BuildContext context) {
  final scheme = Theme.of(context).colorScheme;
  return scheme.brightness == Brightness.dark
      ? scheme
      : coveColorScheme(seedColor: scheme.primary, brightness: Brightness.dark);
}

Widget _playerDarkControlTheme(BuildContext context, Widget child) {
  final scheme = _playerDarkColorScheme(context);
  return Theme(
    data: Theme.of(context).copyWith(
      brightness: Brightness.dark,
      colorScheme: scheme,
    ),
    child: CoveDesignSystemScope(
      style: CoveInterfaceStyle.cupertino,
      child: CupertinoTheme(
        data: CupertinoTheme.of(context).copyWith(
          brightness: Brightness.dark,
          primaryColor: scheme.primary,
          primaryContrastingColor: scheme.onPrimary,
        ),
        child: child,
      ),
    ),
  );
}

double _playerTouchMenuWidth(BuildContext context) =>
    math.min(232.0, math.max(0.0, MediaQuery.sizeOf(context).width - 24));

Future<T?> _showPlayerTouchMenu<T>({
  required BuildContext context,
  required RelativeRect position,
  required BoxConstraints constraints,
  required WidgetBuilder builder,
}) {
  final appleTouch = _isCupertinoAndroidPlayer(context);
  final width = _playerTouchMenuWidth(context);
  return showCoveCupertinoGlassMenu<T>(
    context: context,
    position: position,
    constraints: appleTouch
        ? BoxConstraints(
            minWidth: width,
            maxWidth: width,
            maxHeight: constraints.maxHeight,
          )
        : constraints,
    fallbackColor: appleTouch
        ? const Color(0xF02C2C30)
        : const Color(0xF01D1D20),
    borderColor: appleTouch ? Colors.transparent : const Color(0x24FFFFFF),
    radius: appleTouch ? CoveCorner.md : 18,
    fitToContent: appleTouch,
    builder: (menuContext) => appleTouch
        ? _playerDarkControlTheme(menuContext, Builder(builder: builder))
        : builder(menuContext),
  );
}

TextStyle _playerTouchMenuLabel(BuildContext context) =>
    CoveTextStyle.subheadline.of(context).copyWith(color: Colors.white);

class _ProgramDetailArtwork {
  const _ProgramDetailArtwork({required this.request, required this.isLogo});

  final MediaImageRequest request;
  final bool isLogo;
}

class _PlayerTouchProgramIdentity extends StatelessWidget {
  const _PlayerTouchProgramIdentity({
    required this.item,
    required this.artwork,
    required this.fallbackTitle,
    required this.onPressed,
  });

  final MediaItem item;
  final _ProgramDetailArtwork? artwork;
  final String fallbackTitle;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final logo = artwork?.isLogo == true ? artwork : null;
    final compact =
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context) &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final appleLandscape = compact && _isCupertinoAndroidPlayer(context);
    Widget fallback() => _PlayerTitleLabel(
      title: fallbackTitle,
      compact: compact,
      appleLandscape: appleLandscape,
    );

    return Tooltip(
      message: item.title,
      child: Semantics(
        button: true,
        label: '${context.l10n.text('节目详情')}, ${item.title}',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(4),
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: appleLandscape
                    ? 170
                    : compact
                    ? 150
                    : 220,
              ),
              child: SizedBox(
                height: appleLandscape
                    ? 36
                    : compact
                    ? 32
                    : 44,
                child: logo == null
                    ? Align(alignment: Alignment.centerLeft, child: fallback())
                    : CachedNetworkImage(
                        imageUrl: logo.request.uri.toString(),
                        httpHeaders: logo.request.headers,
                        cacheKey: logo.request.cacheKey,
                        fit: BoxFit.contain,
                        alignment: Alignment.centerLeft,
                        placeholder: (_, _) => Align(
                          alignment: Alignment.centerLeft,
                          child: fallback(),
                        ),
                        errorWidget: (_, _, _) => Align(
                          alignment: Alignment.centerLeft,
                          child: fallback(),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerTitleLabel extends StatelessWidget {
  const _PlayerTitleLabel({
    required this.title,
    this.compact = false,
    this.appleLandscape = false,
  });

  final String title;
  final bool compact;
  final bool appleLandscape;

  @override
  Widget build(BuildContext context) => Text(
    title,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      color: Colors.white,
      fontSize: appleLandscape
          ? 13
          : compact
          ? 11
          : 14,
      fontWeight: FontWeight.w600,
      shadows: appleLandscape
          ? const [Shadow(color: Colors.black54, blurRadius: 6)]
          : null,
    ),
  );
}

/// PP5:来源徽章——来源名首字母小 pill + 服务器名。
/// 数据只取现有 [Server] 信息,缺名字就不渲染,不编造。
class _PlayerSourceBadge extends StatelessWidget {
  const _PlayerSourceBadge({required this.server, this.compact = false});

  final Server server;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final name = server.displayName.trim();
    if (name.isEmpty) return const SizedBox.shrink();
    final apple = _isCupertinoAndroidPlayer(context);
    final pill = apple
        ? 18.0
        : compact
        ? 14.0
        : 16.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (apple)
          ClipOval(
            child: _PlayerSourceServerIcon(server: server, size: pill),
          )
        else
          Container(
            width: pill,
            height: pill,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: Colors.white.withValues(alpha: .16),
              shape: RoundedSuperellipseBorder(
                borderRadius: BorderRadius.circular(CoveCorner.full),
              ),
            ),
            child: Text(
              name.characters.first.toUpperCase(),
              style: TextStyle(
                color: Colors.white70,
                fontSize: compact ? 8 : 9,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        SizedBox(
          width: apple
              ? 6
              : compact
              ? 4
              : 5,
        ),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: apple
                ? 150
                : compact
                ? 96
                : 140,
          ),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: apple
                  ? Colors.white.withValues(alpha: .86)
                  : Colors.white70,
              fontSize: apple
                  ? 11
                  : compact
                  ? 9
                  : 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayerProgramDetailsButton extends StatefulWidget {
  const _PlayerProgramDetailsButton({
    required this.item,
    required this.artwork,
    required this.onPressed,
  });

  final MediaItem item;
  final _ProgramDetailArtwork? artwork;
  final VoidCallback onPressed;

  @override
  State<_PlayerProgramDetailsButton> createState() =>
      _PlayerProgramDetailsButtonState();
}

class _PlayerProgramDetailsButtonState
    extends State<_PlayerProgramDetailsButton> {
  var _focused = false;

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    if (isCoveActivationKey(event)) {
      widget.onPressed();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.artwork?.isLogo == true ? widget.artwork : null;
    final overview = widget.item.overview?.trim();
    final windows = isWindowsDesktop;
    return Focus(
      canRequestFocus:
          defaultTargetPlatform == TargetPlatform.windows ||
          DeviceLayout.isTv(context),
      onFocusChange: (focused) {
        if (mounted && focused != _focused) setState(() => _focused = focused);
      },
      onKeyEvent: _onKeyEvent,
      child: Tooltip(
        message: widget.item.title,
        child: Semantics(
          button: true,
          label: '${context.l10n.text('节目详情')}, ${widget.item.title}',
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: windows && _focused
                  ? Colors.white.withValues(alpha: .10)
                  : null,
              border: windows
                  ? null
                  : Border.all(
                      color: _focused
                          ? Colors.white.withValues(alpha: .86)
                          : Colors.transparent,
                    ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: widget.onPressed,
                child: SizedBox(
                  height: 64,
                  child: Row(
                    children: [
                      ClipRSuperellipse(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(
                          width: 88,
                          height: 50,
                          child: image == null
                              ? const ColoredBox(
                                  color: Colors.black38,
                                  child: Center(
                                    child: Icon(
                                      Icons.live_tv_outlined,
                                      color: Colors.white70,
                                    ),
                                  ),
                                )
                              : CachedNetworkImage(
                                  imageUrl: image.request.uri.toString(),
                                  httpHeaders: image.request.headers,
                                  cacheKey: image.request.cacheKey,
                                  fit: image.isLogo
                                      ? BoxFit.contain
                                      : BoxFit.cover,
                                  placeholder: (_, _) => const Center(
                                    child: SizedBox.square(
                                      dimension: 16,
                                      child: CircularProgressIndicator(
                                        color: Colors.white70,
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  ),
                                  errorWidget: (_, _, _) => const Center(
                                    child: Icon(
                                      Icons.live_tv_outlined,
                                      color: Colors.white70,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (overview?.isNotEmpty == true) ...[
                              const SizedBox(height: 3),
                              Text(
                                overview!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayerDeviceStatusStrip extends StatelessWidget {
  const _PlayerDeviceStatusStrip({
    required this.status,
    required this.showNetworkSpeed,
    required this.showBattery,
    this.compact = false,
    this.textOnly = false,
  });

  final PlayerDeviceStatus status;
  final bool showNetworkSpeed;
  final bool showBattery;
  final bool compact;
  final bool textOnly;

  @override
  Widget build(BuildContext context) {
    final speed = status.receiveBytesPerSecond;
    final battery = status.batteryPercent;
    final referenceStyle =
        compact &&
        defaultTargetPlatform == TargetPlatform.android &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final appleReference = referenceStyle && appleTouch;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showNetworkSpeed && speed != null) ...[
          SizedBox(width: compact ? 8 : 12),
          if (!textOnly) ...[
            Icon(
              _networkIcon,
              size: appleReference
                  ? 13
                  : referenceStyle
                  ? 11
                  : compact
                  ? 14
                  : 17,
              color: Colors.white70,
            ),
            const SizedBox(width: 3),
          ],
          Text(
            _networkSpeedLabel(speed),
            style: _PlayerStatusTextStyle(
              fontSize: appleReference
                  ? 11
                  : referenceStyle
                  ? 10
                  : compact
                  ? 12
                  : 14,
            ),
          ),
        ],
        if (showBattery && battery != null) ...[
          SizedBox(width: compact ? 8 : 12),
          if (appleReference || textOnly) ...[
            Text(
              '$battery%',
              style: const _PlayerStatusTextStyle(fontSize: 11),
            ),
            if (!textOnly) const SizedBox(width: 2),
          ],
          if (!textOnly)
            Icon(
              status.isCharging
                  ? Icons.battery_charging_full_rounded
                  : Icons.battery_std_rounded,
              size: appleReference
                  ? 15
                  : referenceStyle
                  ? 12
                  : compact
                  ? 15
                  : 19,
              color: Colors.white70,
            ),
          if (!appleReference && !textOnly) ...[
            const SizedBox(width: 2),
            Text(
              '$battery%',
              style: _PlayerStatusTextStyle(
                fontSize: referenceStyle
                    ? 10
                    : compact
                    ? 12
                    : 14,
              ),
            ),
          ],
        ],
      ],
    );
  }

  String _networkSpeedLabel(int value) {
    if (value >= 1024 * 1024) {
      return '${(value / (1024 * 1024)).toStringAsFixed(1)} MB/s';
    }
    if (value >= 1024) return '${(value / 1024).toStringAsFixed(0)} KB/s';
    return '$value B/s';
  }

  IconData get _networkIcon => switch (status.networkType) {
    PlayerNetworkType.wifi => Icons.wifi_rounded,
    PlayerNetworkType.cellular => Icons.signal_cellular_alt_rounded,
    PlayerNetworkType.other => Icons.network_check_rounded,
  };
}

class _PlayerStatusTextStyle extends TextStyle {
  const _PlayerStatusTextStyle({double fontSize = 14})
    : super(
        color: Colors.white,
        fontSize: fontSize,
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
}

class _PlayerOverlayIconButton extends StatefulWidget {
  const _PlayerOverlayIconButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
    this.onLongPress,
    this.icon,
    this.glyph,
    this.label,
    this.size = 40,
    this.selected = false,
    this.muted = false,
    this.prominent = false,
    this.surface = false,
    this.labelFontSize,
  });

  final String tooltip;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final IconData? icon;
  final Widget? glyph;
  final String? label;
  final double size;
  final bool selected;
  final bool muted;
  final bool prominent;
  final bool surface;
  final double? labelFontSize;

  @override
  State<_PlayerOverlayIconButton> createState() =>
      _PlayerOverlayIconButtonState();
}

class _PlayerOverlayIconButtonState extends State<_PlayerOverlayIconButton> {
  var _focused = false;

  KeyEventResult _onKeyEvent(FocusNode _, KeyEvent event) {
    final onPressed = widget.onPressed;
    if (onPressed == null || event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (isCoveActivationKey(event)) {
      onPressed();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final windows = isWindowsDesktop;
    final androidTouch =
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    final referenceStyle =
        androidTouch &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final buttonSize = appleTouch
        ? math.max(widget.size, 44.0)
        : (windows && widget.prominent)
        ? 52.0
        : widget.size;
    final foreground = androidTouch
        ? widget.muted || (appleTouch && widget.onPressed == null)
              ? Colors.white38
              : Colors.white
        : widget.prominent
        ? const Color(0xFF181818)
        : widget.muted
        ? Colors.white38
        : widget.selected
        ? const Color(0xFF9FC5FF)
        : Colors.white;
    final background = widget.prominent && !androidTouch
        ? Colors.white.withValues(alpha: 0.94)
        : widget.surface
        ? Colors.black.withValues(alpha: .38)
        : Colors.transparent;
    final iconSize = appleTouch && referenceStyle
        ? widget.prominent
              ? 26.0
              : 19.0
        : (windows && widget.prominent)
        ? 28.0
        : referenceStyle
        ? 16.0
        : 22.0;
    final button = Semantics(
      button: true,
      enabled: widget.onPressed != null,
      label: widget.tooltip,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: windows && _focused
              ? (widget.prominent && !androidTouch
                    ? Colors.black12
                    : Colors.white12)
              : background,
          shape: BoxShape.circle,
          boxShadow: windows && widget.prominent
              ? const [
                  BoxShadow(
                    color: Color(0x55000000),
                    blurRadius: 14,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
          border: windows
              ? null
              : Border.all(
                  color: _focused
                      ? Colors.white.withValues(alpha: .86)
                      : Colors.transparent,
                ),
        ),
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            customBorder: const CircleBorder(),
            hoverColor: widget.prominent && !androidTouch
                ? Colors.black12
                : Colors.white12,
            splashColor: widget.prominent && !androidTouch
                ? Colors.black12
                : Colors.white24,
            onTap: widget.onPressed,
            onLongPress: widget.onLongPress,
            child: SizedBox(
              width: buttonSize,
              height: buttonSize,
              child: Center(
                child: widget.label == null
                    ? widget.glyph == null
                          ? Icon(
                              widget.icon,
                              color: foreground,
                              size: iconSize,
                            )
                          : IconTheme.merge(
                              data: IconThemeData(
                                color: foreground,
                                size: iconSize,
                              ),
                              child: widget.glyph!,
                            )
                    : Align(
                        alignment: Alignment.center,
                        child: Text(
                          widget.label!,
                          style: TextStyle(
                            color: foreground,
                            fontSize:
                                widget.labelFontSize ??
                                (referenceStyle ? 10 : 12),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    final tooltip = isWindowsDesktop
        ? fluent.Tooltip(message: widget.tooltip, child: button)
        : Tooltip(message: widget.tooltip, child: button);
    return Focus(
      canRequestFocus: widget.onPressed != null,
      onFocusChange: (focused) {
        if (mounted && _focused != focused) {
          setState(() => _focused = focused);
        }
      },
      onKeyEvent: _onKeyEvent,
      child: tooltip,
    );
  }
}

class _PlayerDanmakuGlyph extends StatelessWidget {
  const _PlayerDanmakuGlyph({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    return ExcludeSemantics(
      child: isWindowsDesktop
          ? Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Text(
                  '弹',
                  style: TextStyle(
                    color: enabled
                        ? (iconTheme.color ?? Colors.white)
                        : Colors.white.withValues(alpha: 0.45),
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    height: 1,
                  ),
                ),
                if (!enabled)
                  Transform.rotate(
                    angle: -0.78,
                    child: Container(
                      width: 20,
                      height: 1.6,
                      color: Colors.white.withValues(alpha: 0.65),
                    ),
                  ),
              ],
            )
          : CustomPaint(
              size: Size.square(iconTheme.size ?? 24),
              painter: _PlayerDanmakuGlyphPainter(
                enabled: enabled,
                color: iconTheme.color ?? Colors.white,
              ),
            ),
    );
  }
}

class _PlayerDanmakuGlyphPainter extends CustomPainter {
  const _PlayerDanmakuGlyphPainter({
    required this.enabled,
    required this.color,
  });

  final bool enabled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final screen = Path()
      ..moveTo(13, 20)
      ..lineTo(6, 20)
      ..quadraticBezierTo(3, 20, 3, 17)
      ..lineTo(3, 9)
      ..quadraticBezierTo(3, 6, 6, 6)
      ..lineTo(17, 6)
      ..quadraticBezierTo(20, 6, 20, 9)
      ..lineTo(20, 13)
      ..moveTo(8, 2.5)
      ..lineTo(10.5, 6)
      ..moveTo(15, 2.5)
      ..lineTo(12.5, 6);
    canvas.drawPath(screen, stroke);

    final text = TextPainter(
      text: TextSpan(
        text: '弹',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, Offset(11.5 - text.width / 2, 13 - text.height / 2));
    text.dispose();

    if (enabled) {
      canvas.drawPath(
        Path()
          ..moveTo(15.5, 18)
          ..lineTo(18, 20.5)
          ..lineTo(22, 16),
        stroke,
      );
    } else {
      canvas.drawCircle(const Offset(19, 18), 3.3, stroke);
      canvas.drawLine(
        const Offset(16.7, 15.7),
        const Offset(21.3, 20.3),
        stroke,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PlayerDanmakuGlyphPainter oldDelegate) =>
      enabled != oldDelegate.enabled || color != oldDelegate.color;
}

class _PlayerSeekGlyph extends StatelessWidget {
  const _PlayerSeekGlyph({required this.backward});

  final bool backward;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size.square(20),
      painter: _PlayerSeekGlyphPainter(backward),
    ),
  );
}

class _PlayerSeekGlyphPainter extends CustomPainter {
  const _PlayerSeekGlyphPainter(this.backward);

  final bool backward;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    if (backward) {
      canvas.translate(24, 0);
      canvas.scale(-1, 1);
    }
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final chevrons = Path()
      ..moveTo(4.5, 5.5)
      ..lineTo(11, 12)
      ..lineTo(4.5, 18.5)
      ..moveTo(12.5, 5.5)
      ..lineTo(19, 12)
      ..lineTo(12.5, 18.5);
    canvas.drawPath(chevrons, stroke);
  }

  @override
  bool shouldRepaint(_PlayerSeekGlyphPainter oldDelegate) =>
      backward != oldDelegate.backward;
}

class _PlayerOverlayPanel extends StatelessWidget {
  const _PlayerOverlayPanel({
    required this.title,
    required this.children,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    const foreground = Colors.white;
    const secondary = Colors.white70;
    final androidTouch =
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    if (!androidTouch &&
        (style == CoveInterfaceStyle.fluent ||
            style == CoveInterfaceStyle.cupertino)) {
      return CoveModalSheetContent(
        title: title,
        subtitle: subtitle,
        content: Column(children: children),
      );
    }
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final glassPanel =
        appleTouch && _PlayerPanelNavigatorScope.maybeOf(context) != null;
    return Material(
      color: glassPanel
          ? Colors.transparent
          : androidTouch
          ? const Color(0xFF111113)
          : const Color(0xFF202124),
      child: SafeArea(
        left: !androidTouch,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  if (androidTouch &&
                      _PlayerPanelNavigatorScope.maybeOf(context)
                              ?.navigatorKey
                              .currentState
                              ?.canPop() ==
                          true)
                    _PlayerOverlayIconButton(
                      tooltip: context.l10n.text('返回'),
                      icon: Icons.arrow_back_rounded,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: appleTouch ? 2 : null,
                          overflow: appleTouch ? TextOverflow.ellipsis : null,
                          style: (appleTouch
                                  ? CoveTextStyle.headline
                                  : CoveTextStyle.title3)
                              .of(context, emphasized: true)
                              .copyWith(color: foreground),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitle!,
                            style: CoveTextStyle.footnote.of(context).copyWith(
                              color: secondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  _PlayerOverlayIconButton(
                    tooltip: context.l10n.text('关闭'),
                    icon: Icons.close_rounded,
                    onPressed: () => Navigator.of(
                      context,
                      rootNavigator: androidTouch,
                    ).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: appleTouch
                    ? const EdgeInsets.fromLTRB(10, 2, 10, 20)
                    : const EdgeInsets.fromLTRB(8, 0, 8, 18),
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlayerPanelNavigatorScope extends InheritedWidget {
  const _PlayerPanelNavigatorScope({
    required this.navigatorKey,
    required super.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;

  static _PlayerPanelNavigatorScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PlayerPanelNavigatorScope>();

  @override
  bool updateShouldNotify(_PlayerPanelNavigatorScope oldWidget) =>
      navigatorKey != oldWidget.navigatorKey;
}

class _PlayerSidePanelVisibilityScope extends InheritedWidget {
  const _PlayerSidePanelVisibilityScope({
    required this.onChanged,
    required super.child,
  });

  final ValueChanged<bool> onChanged;

  static _PlayerSidePanelVisibilityScope? maybeOf(
    BuildContext context,
  ) => context
      .dependOnInheritedWidgetOfExactType<_PlayerSidePanelVisibilityScope>();

  @override
  bool updateShouldNotify(_PlayerSidePanelVisibilityScope oldWidget) =>
      onChanged != oldWidget.onChanged;
}

RelativeRect? _playerMenuPosition(BuildContext anchorContext) {
  final anchor = anchorContext.findRenderObject();
  final overlay = Overlay.of(anchorContext).context.findRenderObject();
  if (anchor is! RenderBox || overlay is! RenderBox) return null;
  final rect = Rect.fromPoints(
    anchor.localToGlobal(Offset.zero, ancestor: overlay),
    anchor.localToGlobal(
      anchor.size.bottomRight(Offset.zero),
      ancestor: overlay,
    ),
  );
  return RelativeRect.fromRect(rect, Offset.zero & overlay.size);
}

Future<T?> _showPlayerPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) async {
  final appleTouch = _isCupertinoAndroidPlayer(context);
  final reduceMotion = appleTouch && MediaQuery.disableAnimationsOf(context);
  final panelScope = _PlayerPanelNavigatorScope.maybeOf(context);
  if (panelScope != null) {
    return await panelScope.navigatorKey.currentState!.push<T>(
      PageRouteBuilder<T>(
        pageBuilder: (pageContext, _, _) => builder(pageContext),
        transitionsBuilder: (context, animation, _, child) => reduceMotion
            ? FadeTransition(opacity: animation, child: child)
            : SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(.12, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
        transitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
        reverseTransitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 180),
      ),
    );
  }
  if (defaultTargetPlatform != TargetPlatform.android ||
      DeviceLayout.isTv(context)) {
    return await showCoveAdaptiveSheet<T>(context, builder: builder);
  }
  final onVisibilityChanged = _PlayerSidePanelVisibilityScope.maybeOf(context)
      ?.onChanged;
  onVisibilityChanged?.call(true);
  final navigatorKey = GlobalKey<NavigatorState>();
  try {
    return await showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l10n.text('关闭'),
      barrierColor: const Color(0x66000000),
      transitionDuration: reduceMotion
          ? Duration.zero
          : const Duration(milliseconds: 220),
      pageBuilder: (panelContext, _, _) {
        final size = MediaQuery.sizeOf(panelContext);
        final portrait = size.height > size.width;
        final width = appleTouch && portrait
            ? (size.width * .92).clamp(240.0, 560.0)
            : (size.width * .42).clamp(240.0, 560.0);
        const radius = BorderRadius.horizontal(left: Radius.circular(20));
        final navigator = _PlayerPanelNavigatorScope(
          navigatorKey: navigatorKey,
          child: NavigatorPopHandler<dynamic>(
            onPopWithResult: (result) => navigatorKey.currentState?.pop(result),
            child: Navigator(
              key: navigatorKey,
              onGenerateRoute: (_) => PageRouteBuilder<T>(
                pageBuilder: (pageContext, _, _) => builder(pageContext),
                transitionDuration: Duration.zero,
              ),
            ),
          ),
        );
        final apple =
            appleTouch ||
            CoveDesignSystemScope.of(panelContext) == CoveInterfaceStyle.cupertino;
        return Align(
          alignment: Alignment.centerRight,
          child: SafeArea(
            left: false,
            top: !appleTouch,
            bottom: !appleTouch,
            child: SizedBox(
              width: width.clamp(0.0, size.width).toDouble(),
              height: double.infinity,
              child: ClipRSuperellipse(
                borderRadius: radius,
                child: apple
                    ? CoveCupertinoMaterialSurface(
                        borderRadius: radius,
                        fallbackColor: const Color(0xF20F1012),
                        borderColor: Colors.white.withValues(alpha: .06),
                        liquid: false,
                        frostedFallback: true,
                        blur: 12,
                        child: Material(
                          color: Colors.transparent,
                          child: appleTouch
                              ? _playerDarkControlTheme(panelContext, navigator)
                              : navigator,
                        ),
                      )
                    : Material(
                        color: const Color(0xFF111113),
                        child: navigator,
                      ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, _, child) => reduceMotion
          ? FadeTransition(opacity: animation, child: child)
          : SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              child: child,
            ),
    );
  } finally {
    onVisibilityChanged?.call(false);
  }
}

void _popPlayerPanel<T>(BuildContext context, [T? result]) {
  final scope = _PlayerPanelNavigatorScope.maybeOf(context);
  if (scope == null) {
    Navigator.of(context).pop(result);
  } else if (scope.navigatorKey.currentState?.canPop() == true) {
    scope.navigatorKey.currentState!.pop(result);
  } else {
    Navigator.of(context, rootNavigator: true).pop(result);
  }
}

class _PlayerOverlayPanelAction extends StatelessWidget {
  const _PlayerOverlayPanelAction({
    required this.label,
    required this.onTap,
    this.icon,
    this.detail,
    this.selected = false,
    this.trailing,
    this.autofocus = false,
    this.referenceStyle = false,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final String? detail;
  final bool selected;
  final Widget? trailing;
  final bool autofocus;
  final bool referenceStyle;

  Widget _trackFocus(BuildContext context, Widget child) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onFocusChange: (focused) {
      if (!focused || !DeviceLayout.isTv(context)) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted) return;
        Scrollable.ensureVisible(
          context,
          alignment: .5,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      });
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    const foreground = Colors.white;
    const secondary = Colors.white60;
    if (style == CoveInterfaceStyle.fluent) {
      return _trackFocus(
        context,
        CoveSettingsTile(
          icon: icon ?? Icons.tune_rounded,
          title: label,
          description: detail,
          value: selected ? context.l10n.text('已选择') : null,
          trailing:
              trailing ??
              (selected
                  ? const Icon(Icons.check_rounded)
                  : const Icon(Icons.chevron_right_rounded)),
          onTap: onTap,
          autofocus: autofocus,
        ),
      );
    }
    if (style == CoveInterfaceStyle.cupertino &&
        defaultTargetPlatform != TargetPlatform.android) {
      return _trackFocus(
        context,
        CupertinoButton(
          autofocus: autofocus,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          alignment: Alignment.centerLeft,
          onPressed: onTap,
          child: Row(
            children: [
              if (icon != null) ...[Icon(icon), const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label),
                    if (detail != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        detail!,
                        style: TextStyle(fontSize: 13, color: secondary),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null)
                trailing!
              else if (selected)
                const Icon(Icons.check_rounded),
            ],
          ),
        ),
      );
    }
    if (_isCupertinoAndroidPlayer(context)) {
      final body = ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: referenceStyle ? 12 : 14,
            vertical: 9,
          ),
          child: Row(
            children: [
              if (!referenceStyle && icon != null) ...[
                Icon(icon, size: 20, color: Colors.white70),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: CoveTextStyle.subheadline
                          .of(context, emphasized: true)
                          .copyWith(
                            color: onTap == null ? Colors.white54 : Colors.white,
                          ),
                    ),
                    if (!referenceStyle && detail != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        detail!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: CoveTextStyle.footnote.of(context).copyWith(
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (referenceStyle && detail != null) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    detail!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: CoveTextStyle.footnote.of(context).copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ),
              ],
              if (trailing != null) ...[
                const SizedBox(width: 8),
                trailing!,
              ] else if (selected) ...[
                const SizedBox(width: 8),
                const Icon(Icons.check_rounded, color: Colors.white, size: 20),
              ] else if (referenceStyle && onTap != null) ...[
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Colors.white60,
                  size: 20,
                ),
              ],
            ],
          ),
        ),
      );
      return _trackFocus(
        context,
        Semantics(
          selected: selected,
          child: Material(
            color: selected && trailing == null
                ? Colors.white.withValues(alpha: .08)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              autofocus: autofocus,
              borderRadius: BorderRadius.circular(10),
              onTap: onTap,
              child: body,
            ),
          ),
        ),
      );
    }
    final referenceTouch =
        referenceStyle &&
        defaultTargetPlatform == TargetPlatform.android &&
        !DeviceLayout.isTv(context);
    final tile = ListTile(
      dense: referenceTouch,
      contentPadding: EdgeInsets.symmetric(
        horizontal: referenceTouch ? 22 : 14,
      ),
      leading: referenceTouch || icon == null
          ? null
          : Icon(icon, color: secondary),
      title: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontSize: referenceTouch ? 17 : null,
          fontWeight: referenceTouch ? FontWeight.w600 : null,
        ),
      ),
      subtitle: referenceTouch || detail == null
          ? null
          : Text(detail!, style: TextStyle(color: secondary)),
      trailing:
          trailing ??
          (referenceTouch
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (detail != null)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: (MediaQuery.sizeOf(context).width * .2)
                              .clamp(56.0, 120.0),
                        ),
                        child: Text(
                          detail!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ),
                    const SizedBox(width: 8),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white70,
                    ),
                  ],
                )
              : selected
              ? Icon(Icons.check_rounded, color: foreground)
              : null),
      enabled: onTap != null,
    );
    if (onTap == null) return _trackFocus(context, tile);
    return _trackFocus(
      context,
      CoveInteractiveSurface(
        onTap: onTap,
        autofocus: autofocus,
        semanticLabel: detail == null ? label : '$label, $detail',
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        child: tile,
      ),
    );
  }
}

class _PlayerOverlaySlider extends StatelessWidget {
  const _PlayerOverlaySlider({
    required this.icon,
    required this.label,
    required this.detail,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
    this.referenceStyle = false,
  });

  final IconData icon;
  final String label;
  final String detail;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final ValueChanged<double> onChanged;
  final bool referenceStyle;

  @override
  Widget build(BuildContext context) {
    final style = CoveDesignSystemScope.of(context);
    final darkPanel =
        style == CoveInterfaceStyle.material3 ||
        defaultTargetPlatform == TargetPlatform.android;
    final foreground = darkPanel
        ? Colors.white
        : Theme.of(context).colorScheme.onSurface;
    final secondary = darkPanel
        ? Colors.white70
        : Theme.of(context).colorScheme.onSurfaceVariant;
    final appleTouch = _isCupertinoAndroidPlayer(context);
    final appleReference = referenceStyle && appleTouch;
    return Padding(
      padding: appleReference
          ? const EdgeInsets.fromLTRB(12, 12, 12, 14)
          : referenceStyle
          ? const EdgeInsets.fromLTRB(22, 15, 22, 18)
          : const EdgeInsets.fromLTRB(14, 7, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (!referenceStyle) ...[
                Icon(icon, size: 20, color: secondary),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appleTouch
                      ? CoveTextStyle.subheadline
                            .of(context, emphasized: true)
                            .copyWith(color: foreground)
                      : TextStyle(
                          color: foreground,
                          fontSize: referenceStyle ? 17 : null,
                          fontWeight: referenceStyle ? FontWeight.w600 : null,
                        ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: appleTouch
                      ? CoveTextStyle.footnote.of(context).copyWith(
                          color: secondary,
                        )
                      : TextStyle(
                          color: referenceStyle ? foreground : secondary,
                          fontSize: referenceStyle ? 15 : null,
                        ),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: appleReference
                  ? 9
                  : referenceStyle
                  ? 10
                  : null,
              trackShape: appleReference
                  ? const RoundedRectSliderTrackShape()
                  : null,
              tickMarkShape: appleReference
                  ? SliderTickMarkShape.noTickMark
                  : null,
              thumbShape: appleReference
                  ? const RoundSliderThumbShape(enabledThumbRadius: 4)
                  : referenceStyle
                  ? const RoundSliderThumbShape(enabledThumbRadius: 5)
                  : null,
              activeTrackColor: appleTouch
                  ? Theme.of(context).colorScheme.primary
                  : referenceStyle
                  ? const Color(0xFF7958AD)
                  : darkPanel
                  ? Colors.white
                  : Theme.of(context).colorScheme.primary,
              inactiveTrackColor: appleTouch
                  ? Theme.of(context).colorScheme.surfaceContainerHighest
                  : referenceStyle
                  ? const Color(0xFFE9DFFA)
                  : darkPanel
                  ? Colors.white24
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              thumbColor: appleTouch
                  ? Theme.of(context).colorScheme.primary
                  : referenceStyle
                  ? const Color(0xFF7958AD)
                  : darkPanel
                  ? Colors.white
                  : Theme.of(context).colorScheme.primary,
              overlayColor:
                  (appleTouch
                          ? Theme.of(context).colorScheme.primary
                          : darkPanel
                          ? Colors.white
                          : Theme.of(context).colorScheme.primary)
                      .withValues(alpha: .12),
            ),
            child: Semantics(
              label: label,
              value: detail,
              child: Slider(
                value: value.clamp(min, max).toDouble(),
                min: min,
                max: max,
                divisions: divisions,
                label: detail,
                onChanged: onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension _PlayerPageDisplayFormatting on _PlayerPageState {
  String _clock(Duration value) {
    final total = value.inSeconds;
    final hours = total ~/ 3600;
    final minutes = (total % 3600) ~/ 60;
    final seconds = total % 60;
    String two(int number) => number.toString().padLeft(2, '0');
    return hours > 0
        ? '$hours:${two(minutes)}:${two(seconds)}'
        : '${two(minutes)}:${two(seconds)}';
  }

  String? _danmakuStatusLabel(BuildContext context) => _loadingEmbyDanmaku
      ? context.l10n.text('正在载入服务器弹幕')
      : switch (_danmakuLoadState) {
          _DanmakuLoadState.idle => null,
          _DanmakuLoadState.loading => context.l10n.text('正在载入弹幕'),
          _DanmakuLoadState.loaded => context.l10n.format('已载入 {count} 条弹幕', {
            'count': _danmakuCommentCount,
          }),
          _DanmakuLoadState.empty => context.l10n.text('当前媒体没有已载入的弹幕'),
          _DanmakuLoadState.failed =>
            _danmakuLoadError ?? context.l10n.text('弹幕载入失败'),
        };
}
