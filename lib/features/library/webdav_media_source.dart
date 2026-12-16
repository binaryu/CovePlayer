import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../../core/network/cove_user_agent.dart';
import '../../core/network/cove_http_client.dart';
import 'adaptive_range_prefetch.dart';
import 'directory_listing_cache.dart';
import 'local_media_state_store.dart';
import 'local_subtitle_matcher.dart';
import 'local_subtitle_text_cache.dart';
import 'media_source.dart';
import 'remote_media_connection.dart';
import 'remote_media_state_controller.dart';
import 'webdav_range_proxy.dart';

part 'webdav_media_transport.dart';
part 'webdav_media_source_impl.dart';
part 'webdav_media_lease.dart';
