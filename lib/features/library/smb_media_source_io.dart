import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:smb_connect/smb_connect.dart';

import 'adaptive_range_prefetch.dart';
import 'directory_listing_cache.dart';
import 'local_media_state_store.dart';
import 'local_subtitle_matcher.dart';
import 'local_subtitle_text_cache.dart';
import 'media_source.dart';
import 'remote_media_connection.dart';
import 'remote_media_state_controller.dart';

part 'smb_backend_io.dart';
part 'smb_range_proxy_io.dart';
part 'smb_media_source_io_impl.dart';
part 'smb_media_lease_io.dart';

class SmbEntry {
  const SmbEntry({
    required this.path,
    required this.name,
    required this.isDirectory,
    required this.size,
  });

  final String path;
  final String name;
  final bool isDirectory;
  final int size;
}

String _normalizeSmbPath(String raw) {
  var value = raw.trim().replaceAll('\\', '/').replaceAll(RegExp('/+'), '/');
  if (!value.startsWith('/')) value = '/$value';
  if (value.length > 1 && value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  if (value.split('/').contains('..')) {
    throw const MediaSourceException(
      'SMB paths cannot contain parent segments.',
    );
  }
  return value;
}

String _extension(String name) {
  final dot = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
}
