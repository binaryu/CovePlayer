part of '../../main_windows_fixture.dart';

class _WindowsFixtureCaptureBoundary extends StatefulWidget {
  const _WindowsFixtureCaptureBoundary({required this.child});

  final Widget child;

  @override
  State<_WindowsFixtureCaptureBoundary> createState() =>
      _WindowsFixtureCaptureBoundaryState();
}

class _WindowsFixtureCaptureBoundaryState
    extends State<_WindowsFixtureCaptureBoundary> {
  final _boundaryKey = GlobalKey();
  Timer? _requestTimer;
  bool _capturing = false;

  @override
  void initState() {
    super.initState();
    final requestPath =
        Platform.environment['COVE_WINDOWS_FIXTURE_CAPTURE_REQUEST_PATH'];
    if (requestPath != null && requestPath.trim().isNotEmpty) {
      _requestTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _pollCaptureRequest(requestPath),
      );
    }
  }

  void _pollCaptureRequest(String requestPath) {
    if (_capturing) return;
    final request = File(requestPath);
    if (!request.existsSync()) return;
    final outputPath = request.readAsStringSync().trim();
    request.deleteSync();
    if (outputPath.isEmpty) return;
    _capturing = true;
    unawaited(
      _capture(outputPath).whenComplete(() {
        _capturing = false;
      }),
    );
  }

  Future<void> _capture(String outputPath) async {
    final output = File(outputPath);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final boundary = _boundaryKey.currentContext?.findRenderObject();
      if (boundary is! RenderRepaintBoundary) {
        throw StateError('Fixture capture boundary is unavailable');
      }
      final image = await boundary.toImage(
        pixelRatio: View.of(context).devicePixelRatio,
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) throw StateError('Fixture frame encoding failed');
      await output.parent.create(recursive: true);
      await output.writeAsBytes(data.buffer.asUint8List(), flush: true);
    } catch (error, stackTrace) {
      await File(
        '$outputPath.error.txt',
      ).writeAsString('$error\n$stackTrace', flush: true);
    }
  }

  @override
  void dispose() {
    _requestTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      RepaintBoundary(key: _boundaryKey, child: widget.child);
}
