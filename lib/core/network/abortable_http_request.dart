import 'dart:async';

import 'package:http/http.dart' as http;

import 'cove_user_agent.dart';

class AbortableHttpTimeoutException implements Exception {
  const AbortableHttpTimeoutException(this.uri);

  final Uri uri;
}

Future<http.Response> sendAbortableHttpRequest({
  required http.Client client,
  required String method,
  required Uri uri,
  required Duration timeout,
  Map<String, String> headers = const {},
  String? body,
  Future<void>? abortTrigger,
  bool followRedirects = true,
}) async {
  final abort = Completer<void>();
  var abortedByTimeout = false;

  void completeAbort({required bool timedOut}) {
    if (abort.isCompleted) return;
    abortedByTimeout = timedOut;
    abort.complete();
  }

  abortTrigger?.then<void>(
    (_) => completeAbort(timedOut: false),
    onError: (Object _, StackTrace _) {},
  );
  final timer = Timer(timeout, () => completeAbort(timedOut: true));
  final request = http.AbortableRequest(method, uri, abortTrigger: abort.future)
    ..followRedirects = followRedirects
    ..headers.addAll(withCovePlayerUserAgent(headers));
  if (body != null) request.body = body;

  try {
    final streamed = await client.send(request);
    return await http.Response.fromStream(streamed);
  } on http.RequestAbortedException {
    if (abortedByTimeout) throw AbortableHttpTimeoutException(uri);
    rethrow;
  } finally {
    timer.cancel();
  }
}
