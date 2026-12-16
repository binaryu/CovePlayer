import '../library/media_item.dart';

class OfflineDownloadManifestEntry {
  const OfflineDownloadManifestEntry({
    required this.downloadId,
    required this.serverId,
    required this.userId,
    required this.item,
  });

  final String downloadId;
  final String serverId;
  final String userId;
  final MediaItem item;

  Map<String, Object?> toJson() => {
    'downloadId': downloadId,
    'serverId': serverId,
    'userId': userId,
    'item': item.toSnapshotJson(),
  };

  factory OfflineDownloadManifestEntry.fromJson(Map<String, dynamic> json) {
    final downloadId = json['downloadId'];
    final serverId = json['serverId'];
    final userId = json['userId'];
    final item = json['item'];
    if (downloadId is! String ||
        downloadId.isEmpty ||
        serverId is! String ||
        serverId.isEmpty ||
        userId is! String ||
        userId.isEmpty ||
        item is! Map) {
      throw const FormatException('Invalid offline download manifest entry.');
    }
    return OfflineDownloadManifestEntry(
      downloadId: downloadId,
      serverId: serverId,
      userId: userId,
      item: MediaItem.fromSnapshotJson(Map<String, dynamic>.from(item)),
    );
  }
}

class OfflineDownloadManifestSnapshot {
  const OfflineDownloadManifestSnapshot({
    required this.entries,
    this.isCorrupted = false,
  });

  final Map<String, OfflineDownloadManifestEntry> entries;
  final bool isCorrupted;
}
