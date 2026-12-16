import 'offline_download_manifest_models.dart';

class OfflineDownloadManifestStore {
  OfflineDownloadManifestStore({Object? applicationSupportDirectory});

  static final shared = OfflineDownloadManifestStore();

  Future<OfflineDownloadManifestSnapshot> read() async =>
      const OfflineDownloadManifestSnapshot(entries: {});

  Future<void> put(OfflineDownloadManifestEntry entry) async {}

  Future<void> remove(String downloadId) async {}
}
