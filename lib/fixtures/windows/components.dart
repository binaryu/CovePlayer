part of '../../main_windows_fixture.dart';

class _FixtureScrollPage extends StatelessWidget {
  const _FixtureScrollPage({
    required this.title,
    required this.state,
    required this.children,
    this.actions = const [],
  });

  final String title;
  final WindowsUiFixtureState state;
  final List<Widget> children;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final gutter = MediaQuery.sizeOf(context).width < 1100
        ? CoveWindowsFluentTokens.compactPageGutter
        : CoveWindowsFluentTokens.pageGutter;
    return ColoredBox(
      color: CoveWindowsFluentTokens.pageBackground(
        Theme.of(context).brightness,
      ),
      child: CustomScrollView(
        physics: const ClampingScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: CoveWindowsFluentTokens.pageMaxWidth,
                ),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(gutter, 14, gutter, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: fluent.FluentTheme.of(
                                context,
                              ).typography.titleLarge,
                            ),
                          ),
                          ...actions,
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...children,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FixtureStatusBanner extends StatelessWidget {
  const _FixtureStatusBanner({required this.state, this.server});

  final WindowsUiFixtureState state;
  final Server? server;

  @override
  Widget build(BuildContext context) {
    final (title, message, color) = switch (state) {
      WindowsUiFixtureState.offline => (
        '服务器离线',
        '保留已加载内容，可重试连接。',
        Colors.orange,
      ),
      WindowsUiFixtureState.loading || WindowsUiFixtureState.slowLoading => (
        '正在同步',
        '内容保持可见，局部状态正在更新。',
        Colors.blue,
      ),
      WindowsUiFixtureState.imageFailure => (
        '图片加载失败',
        '媒体信息仍可浏览，图片稍后可重试。',
        Colors.orange,
      ),
      _ => (
        '已连接',
        server == null ? '多服务器内容已准备' : '内容来自 ${server!.displayName}',
        Colors.green,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: fluent.InfoBar(
        title: Text(title),
        content: Text(message),
        severity: color == Colors.green
            ? fluent.InfoBarSeverity.success
            : color == Colors.blue
            ? fluent.InfoBarSeverity.info
            : fluent.InfoBarSeverity.warning,
      ),
    );
  }
}

class _FixtureConnectionPill extends StatelessWidget {
  const _FixtureConnectionPill({required this.state});

  final WindowsUiFixtureState state;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      WindowsUiFixtureState.offline => ('离线', const Color(0xFFC45D14)),
      WindowsUiFixtureState.loading ||
      WindowsUiFixtureState.slowLoading => ('同步中', const Color(0xFF0067C0)),
      WindowsUiFixtureState.imageFailure => ('图片异常', const Color(0xFFC45D14)),
      _ => ('在线', const Color(0xFF107C10)),
    };
    final brightness = Theme.of(context).brightness;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 9),
      decoration: BoxDecoration(
        color: CoveWindowsFluentTokens.contentSurface(brightness),
        border: Border.all(color: CoveWindowsFluentTokens.border(brightness)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: fluent.FluentTheme.of(context).typography.caption),
        ],
      ),
    );
  }
}

class _FixtureHero extends StatelessWidget {
  const _FixtureHero({required this.server, this.state});

  final Server server;
  final WindowsUiFixtureState? state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imageFailure = state == WindowsUiFixtureState.imageFailure;
    final titleColor = imageFailure
        ? theme.colorScheme.onSurface
        : Colors.white;
    final metadataColor = imageFailure
        ? theme.colorScheme.onSurfaceVariant
        : Colors.white70;
    const title = '示例电影 · 4K HDR';
    return LayoutBuilder(
      builder: (context, constraints) {
        final fluentHeight = (constraints.maxWidth * .24)
            .clamp(220.0, 260.0)
            .toDouble();
        final height = fluentHeight;
        return SizedBox(
          height: height,
          child: ClipRSuperellipse(
            borderRadius: BorderRadius.circular(6),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (imageFailure)
                  ColoredBox(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: Icon(
                      Icons.image_not_supported_outlined,
                      size: 44,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  CustomPaint(painter: const _FixtureArtworkPainter(0)),
                if (!imageFailure)
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        stops: [0, .58, 1],
                        colors: [
                          Color(0xE6000000),
                          Color(0x66000000),
                          Color(0x10000000),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(24, 20, 24, 20),
                  child: Align(
                    alignment: Alignment.bottomLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 560),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: titleColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${server.displayName} · 2024 · 8.7 · 杜比视界',
                            style: TextStyle(color: metadataColor),
                          ),
                          if (!imageFailure) ...[
                            const SizedBox(height: 8),
                            Text(
                              '一段跨越海岸与城市的旅程，在夜色降临前寻找最后的归途。',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white70,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              children: [
                                fluent.FilledButton(
                                  onPressed: () {},
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.play_arrow_rounded, size: 17),
                                      SizedBox(width: 5),
                                      Text('播放'),
                                    ],
                                  ),
                                ),
                                fluent.Button(
                                  onPressed: () {},
                                  child: const Text('查看详情'),
                                ),
                              ],
                            ),
                          ],
                          if (imageFailure) ...[
                            const SizedBox(height: 8),
                            Text(
                              '图片不可用，仍可浏览媒体信息',
                              style: TextStyle(color: metadataColor),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _FixtureSection extends StatelessWidget {
  const _FixtureSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: fluent.FluentTheme.of(context).typography.subtitle,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        child,
      ],
    ),
  );
}

class _FixtureRail extends StatelessWidget {
  const _FixtureRail({required this.items, this.showServerBadge = false});

  final List<MediaItem> items;
  final bool showServerBadge;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 164,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: items.length + 3,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) {
        final item = items[index % items.length];
        return SizedBox(
          width: 188,
          child: _FixtureMediaCard(
            item: item,
            showServerBadge: showServerBadge,
            index: index,
          ),
        );
      },
    ),
  );
}

class _FixtureMediaCard extends StatelessWidget {
  const _FixtureMediaCard({
    required this.item,
    required this.index,
    this.showServerBadge = false,
  });

  final MediaItem item;
  final int index;
  final bool showServerBadge;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        height: 106,
        child: ClipRSuperellipse(
          borderRadius: BorderRadius.circular(6),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _FixtureArtworkPainter(index)),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0x52000000)],
                  ),
                ),
              ),
              const Positioned(
                top: 7,
                right: 7,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Color(0xA6000000),
                    borderRadius: BorderRadius.all(Radius.circular(3)),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    child: Text(
                      '4K',
                      style: TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                ),
              ),
              if (showServerBadge)
                const Positioned(
                  top: 8,
                  left: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      child: Text(
                        '主库',
                        style: TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ),
                ),
              if (item.hasResume)
                const Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: LinearProgressIndicator(value: .42, minHeight: 4),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      const SizedBox(height: 2),
      Text(
        item.year == null ? '媒体' : '${item.year} · 媒体',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class _FixtureArtworkPainter extends CustomPainter {
  const _FixtureArtworkPainter(this.index);

  final int index;

  @override
  void paint(Canvas canvas, Size size) {
    final scene = index % 4;
    final rect = Offset.zero & size;
    final colors = switch (scene) {
      0 => const [Color(0xFF14213D), Color(0xFF2A6F80), Color(0xFFE76F51)],
      1 => const [Color(0xFF171123), Color(0xFF5C2A5D), Color(0xFFE07A5F)],
      2 => const [Color(0xFF132A24), Color(0xFF386641), Color(0xFFA7C957)],
      _ => const [Color(0xFF190F20), Color(0xFF7A1E3A), Color(0xFFF2A65A)],
    };
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(rect),
    );

    switch (scene) {
      case 0:
        canvas.drawCircle(
          Offset(size.width * .78, size.height * .30),
          size.shortestSide * .16,
          Paint()..color = const Color(0xFFFFD18A),
        );
        final distant = Path()
          ..moveTo(0, size.height * .72)
          ..lineTo(size.width * .24, size.height * .34)
          ..lineTo(size.width * .47, size.height * .70)
          ..lineTo(size.width * .67, size.height * .45)
          ..lineTo(size.width, size.height * .76)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(distant, Paint()..color = const Color(0xA6132B38));
        final coast = Path()
          ..moveTo(0, size.height * .82)
          ..quadraticBezierTo(
            size.width * .42,
            size.height * .66,
            size.width,
            size.height * .90,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(coast, Paint()..color = const Color(0xFF0E1B26));
      case 1:
        final ground = size.height * .86;
        canvas.drawRect(
          Rect.fromLTRB(0, ground, size.width, size.height),
          Paint()..color = const Color(0xFF100D17),
        );
        for (var building = 0; building < 11; building++) {
          final left = size.width * building / 10 - size.width * .03;
          final width = size.width * (.075 + (building % 3) * .018);
          final top = size.height * (.30 + (building % 4) * .10);
          canvas.drawRect(
            Rect.fromLTRB(left, top, left + width, ground),
            Paint()
              ..color = building.isEven
                  ? const Color(0xFF21182B)
                  : const Color(0xFF302039),
          );
          for (var row = 0; row < 4; row++) {
            canvas.drawRect(
              Rect.fromLTWH(
                left + width * .22,
                top + 8 + row * 11,
                width * .16,
                3,
              ),
              Paint()
                ..color = row.isEven
                    ? const Color(0xFFF4B860)
                    : const Color(0xFF67D7F0),
            );
          }
        }
        canvas.drawLine(
          Offset(0, ground),
          Offset(size.width, ground),
          Paint()
            ..color = const Color(0xFFE970A4)
            ..strokeWidth = 2,
        );
      case 2:
        canvas.drawCircle(
          Offset(size.width * .72, size.height * .28),
          size.shortestSide * .14,
          Paint()..color = const Color(0xFFEAF4D3),
        );
        final ridge = Path()
          ..moveTo(0, size.height * .72)
          ..quadraticBezierTo(
            size.width * .35,
            size.height * .44,
            size.width * .62,
            size.height * .70,
          )
          ..quadraticBezierTo(
            size.width * .82,
            size.height * .52,
            size.width,
            size.height * .67,
          )
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
        canvas.drawPath(ridge, Paint()..color = const Color(0xCC183A31));
        for (var tree = 0; tree < 14; tree++) {
          final x = size.width * (tree + .35) / 14;
          final base = size.height * (.80 + (tree % 3) * .06);
          final treeHeight = size.height * (.20 + (tree % 4) * .035);
          final crown = Path()
            ..moveTo(x, base - treeHeight)
            ..lineTo(x - treeHeight * .18, base)
            ..lineTo(x + treeHeight * .18, base)
            ..close();
          canvas.drawPath(crown, Paint()..color = const Color(0xFF0D251F));
        }
      case _:
        canvas.drawCircle(
          Offset(size.width * .72, size.height * .53),
          size.shortestSide * .28,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0xFFFFD6A5), Color(0xFF9C2748)],
            ).createShader(rect),
        );
        canvas.save();
        canvas.translate(size.width * .72, size.height * .53);
        canvas.rotate(-.22);
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset.zero,
            width: size.width * .56,
            height: size.height * .12,
          ),
          Paint()
            ..color = const Color(0xB3FFE0B2)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
        canvas.restore();
        for (var star = 0; star < 18; star++) {
          final x = size.width * ((star * 37) % 97) / 97;
          final y = size.height * ((star * 53) % 89) / 89;
          canvas.drawCircle(
            Offset(x, y),
            star.isEven ? 1.2 : .7,
            Paint()..color = Colors.white70,
          );
        }
    }
  }

  @override
  bool shouldRepaint(covariant _FixtureArtworkPainter oldDelegate) =>
      oldDelegate.index != index;
}

class _FixtureStatCard extends StatelessWidget {
  const _FixtureStatCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => CoveCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 6),
        Text(value, style: fluent.FluentTheme.of(context).typography.subtitle),
      ],
    ),
  );
}

class _FixtureServerSummary extends StatelessWidget {
  const _FixtureServerSummary({required this.name, required this.status});

  final String name;
  final String status;

  @override
  Widget build(BuildContext context) => CoveCard(
    child: Row(
      children: [
        const Icon(Icons.dns_outlined, size: 24),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 4),
              Text(status, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        const Icon(Icons.chevron_right),
      ],
    ),
  );
}

class _FixtureEmptyState extends StatelessWidget {
  const _FixtureEmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 300,
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 42, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 14),
          Text(
            title,
            style: fluent.FluentTheme.of(context).typography.subtitle,
          ),
          const SizedBox(height: 6),
          Text(message, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    ),
  );
}

class _FixtureSegmentedTabs extends StatelessWidget {
  const _FixtureSegmentedTabs();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Wrap(
      spacing: 8,
      children: [
        fluent.Button(onPressed: () {}, child: const Text('继续观看')),
        fluent.FilledButton(onPressed: () {}, child: const Text('收藏')),
        fluent.Button(onPressed: () {}, child: const Text('媒体库')),
      ],
    ),
  );
}

class _FixtureSettingsGroup extends StatelessWidget {
  const _FixtureSettingsGroup({
    super.key,
    required this.title,
    required this.children,
  });

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: fluent.FluentTheme.of(context).typography.subtitle,
            ),
            const SizedBox(height: 10),
            for (var index = 0; index < children.length; index++)
              fluent.Card(
                padding: EdgeInsets.zero,
                margin: EdgeInsets.only(
                  bottom: index < children.length - 1 ? 8 : 0,
                ),
                child: children[index],
              ),
          ],
        ),
      ),
    ),
  );
}

class _FixtureSettingRow extends StatelessWidget {
  const _FixtureSettingRow({
    required this.icon,
    required this.title,
    required this.description,
    required this.value,
    this.control,
  });

  final IconData icon;
  final String title;
  final String description;
  final String value;
  final Widget? control;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 66),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title),
                const SizedBox(height: 2),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: fluent.FluentTheme.of(context).typography.caption,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (control != null)
            SizedBox(width: 160, child: control)
          else
            Text(value, style: fluent.FluentTheme.of(context).typography.body),
        ],
      ),
    ),
  );
}
