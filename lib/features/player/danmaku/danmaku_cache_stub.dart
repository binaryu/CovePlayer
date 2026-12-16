import 'danmaku_models.dart';

class DanmakuCacheEntry {
  const DanmakuCacheEntry({required this.comments, required this.savedAt});

  final List<DanmakuComment> comments;
  final DateTime savedAt;
}

class DanmakuCacheStore {
  DanmakuCacheStore({Object? cacheDirectory});

  static final shared = DanmakuCacheStore();

  Future<DanmakuCacheEntry?> read({
    required String serverId,
    required String mediaId,
    required String endpointUrl,
    String? scopeToken,
  }) async => null;

  Future<void> write({
    required String serverId,
    required String mediaId,
    required String endpointUrl,
    required List<DanmakuComment> comments,
    String? scopeToken,
  }) async {}

  Future<void> remove({
    required String serverId,
    required String mediaId,
    required String endpointUrl,
  }) async {}
}
