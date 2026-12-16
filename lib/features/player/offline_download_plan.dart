import 'offline_download.dart';

/// A media item that can be considered for one explicit offline batch.
///
/// This deliberately carries identifiers, display metadata, and the server's
/// item-level download permission only. Official download URLs and
/// authentication headers are resolved again immediately before an item is
/// handed to Media3, rather than being retained by the plan or confirmation
/// dialog.
class OfflineDownloadPlanCandidate {
  const OfflineDownloadPlanCandidate({
    required this.id,
    required this.mediaItemId,
    required this.title,
    this.canDownload,
  });

  /// The stable Media3 download id.
  final String id;

  /// The Emby/Jellyfin item id used to build the official download endpoint.
  final String mediaItemId;
  final String title;
  final bool? canDownload;
}

enum OfflineDownloadPlanSkipReason {
  existingDownload,
  requiresTranscoding,
  downloadDisabled,
  unavailable,
  batchLimit,
  duplicate,
}

/// The non-sensitive result of one preflight official download-target lookup.
class OfflineDownloadPlanProbe {
  const OfflineDownloadPlanProbe.downloadable({this.expectedBytes})
    : skipReason = null;

  const OfflineDownloadPlanProbe.skipped(this.skipReason)
    : expectedBytes = null;

  final int? expectedBytes;
  final OfflineDownloadPlanSkipReason? skipReason;

  bool get isDownloadable => skipReason == null;
}

class OfflineDownloadPlanEntry {
  const OfflineDownloadPlanEntry({
    required this.candidate,
    this.expectedBytes,
    this.skipReason,
  });

  final OfflineDownloadPlanCandidate candidate;
  final int? expectedBytes;
  final OfflineDownloadPlanSkipReason? skipReason;

  bool get isDownloadable => skipReason == null;
  bool get hasKnownSize => (expectedBytes ?? 0) > 0;
}

/// A bounded, non-persistent preflight result for a season download request.
class OfflineDownloadPlan {
  const OfflineDownloadPlan(this.entries);

  final List<OfflineDownloadPlanEntry> entries;

  Iterable<OfflineDownloadPlanEntry> get downloadableEntries =>
      entries.where((entry) => entry.isDownloadable);

  int get downloadableCount => downloadableEntries.length;
  int get skippedCount => entries.length - downloadableCount;

  int get knownBytes => downloadableEntries.fold(
    0,
    (total, entry) => total + (entry.expectedBytes ?? 0),
  );

  int get unknownSizeCount =>
      downloadableEntries.where((entry) => !entry.hasKnownSize).length;

  int skippedCountFor(OfflineDownloadPlanSkipReason reason) =>
      entries.where((entry) => entry.skipReason == reason).length;
}

class OfflineDownloadStorageAssessment {
  const OfflineDownloadStorageAssessment({
    required this.plan,
    required this.storage,
  });

  final OfflineDownloadPlan plan;
  final OfflineDownloadStorageStatus storage;

  bool get knownSizeExceedsBudget =>
      plan.knownBytes > storage.bytesAvailableForDownloads;
}

/// The short-lived request created only while its item is being enqueued.
class OfflineDownloadBatchRequest {
  const OfflineDownloadBatchRequest({
    required this.candidate,
    required this.source,
    required this.headers,
    this.expectedBytes,
  });

  final OfflineDownloadPlanCandidate candidate;
  final Uri source;
  final Map<String, String> headers;
  final int? expectedBytes;
}

class OfflineDownloadBatchExecution {
  const OfflineDownloadBatchExecution({
    required this.enqueuedCount,
    required this.skippedDuringExecution,
    required this.failedCount,
    required this.stoppedForStorage,
  });

  final int enqueuedCount;
  final int skippedDuringExecution;
  final int failedCount;
  final bool stoppedForStorage;
}

/// Builds and executes small explicit batches without replacing Media3's
/// DownloadManager queue. Both phases are strictly sequential: this avoids a
/// burst of server policy requests and keeps only one download target in
/// memory at a time during enqueueing.
class OfflineDownloadPlanner {
  const OfflineDownloadPlanner({this.maximumCandidates = 50})
    : assert(maximumCandidates > 0);

  final int maximumCandidates;

  Future<OfflineDownloadPlan> plan({
    required Iterable<OfflineDownloadPlanCandidate> candidates,
    required Iterable<OfflineDownload> existingDownloads,
    required Future<OfflineDownloadPlanProbe> Function(
      OfflineDownloadPlanCandidate candidate,
    )
    probe,
  }) async {
    final existingById = {
      for (final download in existingDownloads) download.id: download,
    };
    final entries = <OfflineDownloadPlanEntry>[];
    final seen = <String>{};
    var inspectedCandidates = 0;

    for (final candidate in candidates) {
      if (!seen.add(candidate.id)) {
        entries.add(
          OfflineDownloadPlanEntry(
            candidate: candidate,
            skipReason: OfflineDownloadPlanSkipReason.duplicate,
          ),
        );
        continue;
      }
      final existing = existingById[candidate.id];
      if (existing != null && existing.state != OfflineDownloadState.none) {
        entries.add(
          OfflineDownloadPlanEntry(
            candidate: candidate,
            skipReason: OfflineDownloadPlanSkipReason.existingDownload,
          ),
        );
        continue;
      }
      if (inspectedCandidates >= maximumCandidates) {
        entries.add(
          OfflineDownloadPlanEntry(
            candidate: candidate,
            skipReason: OfflineDownloadPlanSkipReason.batchLimit,
          ),
        );
        continue;
      }

      inspectedCandidates++;
      try {
        final result = await probe(candidate);
        entries.add(
          OfflineDownloadPlanEntry(
            candidate: candidate,
            expectedBytes: result.expectedBytes,
            skipReason: result.skipReason,
          ),
        );
      } on Object {
        // A batch preflight must not surface a server response body or source
        // URL. The caller can only render the controlled unavailable state.
        entries.add(
          OfflineDownloadPlanEntry(
            candidate: candidate,
            skipReason: OfflineDownloadPlanSkipReason.unavailable,
          ),
        );
      }
    }

    return OfflineDownloadPlan(List.unmodifiable(entries));
  }

  Future<OfflineDownloadBatchExecution> enqueue({
    required OfflineDownloadPlan plan,
    required Future<bool> Function(OfflineDownloadPlanCandidate candidate)
    hasManagedTask,
    required Future<OfflineDownloadBatchRequest?> Function(
      OfflineDownloadPlanCandidate candidate,
    )
    resolveRequest,
    required Future<void> Function(OfflineDownloadBatchRequest request) enqueue,
  }) async {
    var enqueuedCount = 0;
    var skippedDuringExecution = 0;
    var failedCount = 0;

    for (final entry in plan.downloadableEntries) {
      try {
        // Recheck native state so an independently started task is never
        // replaced between the dialog preflight and this enqueue operation.
        if (await hasManagedTask(entry.candidate)) {
          skippedDuringExecution++;
          continue;
        }
        final request = await resolveRequest(entry.candidate);
        if (request == null) {
          skippedDuringExecution++;
          continue;
        }
        await enqueue(request);
        enqueuedCount++;
      } on OfflineDownloadStorageException {
        return OfflineDownloadBatchExecution(
          enqueuedCount: enqueuedCount,
          skippedDuringExecution: skippedDuringExecution,
          failedCount: failedCount,
          stoppedForStorage: true,
        );
      } on Object {
        // Per-item negotiation/enqueue failures are intentionally aggregated.
        // Detailed native causes remain in the established redacted task state.
        failedCount++;
      }
    }

    return OfflineDownloadBatchExecution(
      enqueuedCount: enqueuedCount,
      skippedDuringExecution: skippedDuringExecution,
      failedCount: failedCount,
      stoppedForStorage: false,
    );
  }
}
