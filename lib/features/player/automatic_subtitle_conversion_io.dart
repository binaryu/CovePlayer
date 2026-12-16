import 'dart:async';
import 'dart:isolate';

import '../library/media_source.dart';
import '../library/subtitle_cue_parser.dart';
import 'ai_subtitle_translator.dart';
import 'subtitle_chinese_conversion.dart';

typedef AutomaticSubtitleResult = (String, List<MediaSubtitleCue>);
typedef _Request = (SendPort, String, String, SubtitleChineseConversion);

void _convert(_Request request) {
  try {
    final converted = convertChineseSubtitleDocument(
      request.$2, codec: request.$3, direction: request.$4,
    );
    final cues = parseSubtitleCues(converted, codec: request.$3);
    if (cues.isEmpty) throw const FormatException('字幕无法完整解析或字幕条数过多');
    request.$1.send((converted, cues));
  } on FormatException catch (error) {
    request.$1.send(('error', error.message));
  } on Object {
    request.$1.send(('error', '字幕简繁转换失败'));
  }
}

Future<AutomaticSubtitleResult> convertAutomaticSubtitle({
  required String document,
  required String codec,
  required SubtitleChineseConversion direction,
  required Future<void> abortTrigger,
}) async {
  final port = ReceivePort();
  final result = Completer<AutomaticSubtitleResult>();
  unawaited(result.future.then<void>((_) {}, onError: (Object _, StackTrace _) {}));
  Isolate? isolate;
  var canceled = false;
  final subscription = port.listen((message) {
    if (result.isCompleted) return;
    if (message is (String, List<MediaSubtitleCue>)) {
      result.complete(message);
    } else if (message is (String, String) && message.$1 == 'error') {
      result.completeError(AiSubtitleException(message.$2));
    } else {
      result.completeError(const AiSubtitleException('字幕简繁转换失败'));
    }
  });
  abortTrigger.then<void>((_) {
    canceled = true;
    isolate?.kill(priority: Isolate.immediate);
    if (!result.isCompleted) {
      result.completeError(const AiSubtitleException('字幕转换已取消'));
    }
  });
  final timer = Timer(const Duration(seconds: 30), () {
    isolate?.kill(priority: Isolate.immediate);
    if (!result.isCompleted) {
      result.completeError(const AiSubtitleException('字幕转换超时'));
    }
  });
  try {
    isolate = await Isolate.spawn<_Request>(
      _convert, (port.sendPort, document, codec, direction),
      onError: port.sendPort,
      onExit: port.sendPort,
    );
    if (canceled || result.isCompleted) isolate.kill(priority: Isolate.immediate);
    return await result.future;
  } finally {
    timer.cancel();
    isolate?.kill(priority: Isolate.immediate);
    await subscription.cancel();
    port.close();
  }
}
