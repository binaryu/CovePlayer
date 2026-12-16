part of 'player_page.dart';

class _TimelineChapterMarkers extends StatelessWidget {
  const _TimelineChapterMarkers({
    required this.chapters,
    required this.position,
    required this.maximum,
    required this.onSelect,
    this.neutral = false,
  });

  final List<PlayerTimelineChapter> chapters;
  final double position;
  final double maximum;
  final ValueChanged<Duration> onSelect;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    if (chapters.isEmpty || maximum <= 0) return const SizedBox.shrink();
    final current = activePlayerTimelineChapter(
      chapters,
      Duration(milliseconds: position.round()),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width <= 0) return const SizedBox.shrink();
        final markerWidth = width < 24 ? width : 24.0;
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _TimelineChapterPainter(
                    active: current,
                    maximum: maximum,
                    neutral: neutral,
                  ),
                ),
              ),
            ),
            for (final chapter in chapters)
              Positioned(
                left:
                    (chapter.start.inMilliseconds / maximum * width -
                            markerWidth / 2)
                        .clamp(0.0, width - markerWidth)
                        .toDouble(),
                top: 0,
                bottom: 0,
                width: markerWidth,
                child: Tooltip(
                  message: chapter.name,
                  child: Semantics(
                    button: true,
                    label:
                        '${chapter.name} ${_formatTimelineDuration(chapter.start)}',
                    child: FocusableActionDetector(
                      shortcuts: coveActivationShortcuts,
                      actions: <Type, Action<Intent>>{
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            onSelect(chapter.start);
                            return null;
                          },
                        ),
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelect(chapter.start),
                        child: Center(
                          child: SizedBox(
                            width: 3,
                            height: 16,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: current == chapter
                                    ? Colors.white
                                    : Colors.white70,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TimelineChapterPainter extends CustomPainter {
  const _TimelineChapterPainter({
    required this.active,
    required this.maximum,
    required this.neutral,
  });

  final PlayerTimelineChapter? active;
  final double maximum;
  final bool neutral;

  @override
  void paint(Canvas canvas, Size size) {
    final chapter = active;
    final chapterEnd = chapter?.end;
    if (chapter == null || chapterEnd == null || maximum <= 0) return;
    final start = (chapter.start.inMilliseconds / maximum * size.width)
        .clamp(0.0, size.width)
        .toDouble();
    final end = (chapterEnd.inMilliseconds / maximum * size.width)
        .clamp(start, size.width)
        .toDouble();
    if (end <= start) return;
    final paint = Paint()
      ..color = neutral ? const Color(0x55FFFFFF) : const Color(0x669FC5FF);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          start,
          neutral ? (size.height - 3.5) / 2 : 1,
          (end - start).clamp(0, size.width - start),
          neutral ? 3.5 : size.height - 2,
        ),
        const Radius.circular(3),
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(_TimelineChapterPainter oldDelegate) =>
      oldDelegate.active != active ||
      oldDelegate.maximum != maximum ||
      oldDelegate.neutral != neutral;
}

String _formatTimelineDuration(Duration value) {
  final totalSeconds = value.inSeconds;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}
