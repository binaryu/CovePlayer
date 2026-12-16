import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../player/platform_channel_contract.dart';

const diagnosticTextTypeGroup = XTypeGroup(
  label: 'CovePlayer diagnostic text',
  extensions: ['txt'],
  mimeTypes: ['text/plain'],
);

/// Opens the platform save dialog for an explicitly requested diagnostic file.
/// Returns false when the user cancels and throws only when saving fails.
Future<bool> exportDiagnosticText({
  required String fileName,
  required String content,
}) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    final status =
        await const MethodChannel(
          CovePlatformChannels.crashDiagnostics,
        ).invokeMethod<String>('exportReport', {
          'fileName': fileName,
          'content': content,
        });
    if (status == null || status == 'cancelled') return false;
    if (status != 'saved') {
      throw StateError('Diagnostic export failed.');
    }
    return true;
  }

  final location = await getSaveLocation(
    suggestedName: fileName,
    acceptedTypeGroups: const [diagnosticTextTypeGroup],
  );
  if (location == null) return false;
  await XFile.fromData(
    utf8.encode(content),
    mimeType: 'text/plain',
    name: fileName,
  ).saveTo(location.path);
  return true;
}
