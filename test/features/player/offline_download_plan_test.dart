import 'dart:io';

import 'package:cove_player/features/player/offline_download.dart';
import 'package:cove_player/features/player/offline_download_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const planner = OfflineDownloadPlanner(maximumCandidates: 3);

  OfflineDownloadPlanCandidate candidate(String id) =>
      OfflineDownloadPlanCandidate(
        id: 'server:$id',
        mediaItemId: id,
        title: 'Episode $id',
      );

  OfflineDownload download(String id, OfflineDownloadState state) =>
      OfflineDownload(
        id: 'server:$id',
        title: 'Episode $id',
        state: state,
        bytesDownloaded: 0,
        contentLength: 0,
      );

  test(
    'preflight is bounded and keeps only non-sensitive plan results',
    () async {
      final inspected = <String>[];
      final plan = await planner.plan(
        candidates: [
          candidate('existing'),
          candidate('transcode'),
          candidate('ready'),
          candidate('unavailable'),
          candidate('later'),
        ],
        existingDownloads: [
          download('existing', OfflineDownloadState.completed),
        ],
        probe: (entry) async {
          inspected.add(entry.mediaItemId);
          return switch (entry.mediaItemId) {
            'transcode' => const OfflineDownloadPlanProbe.skipped(
              OfflineDownloadPlanSkipReason.requiresTranscoding,
            ),
            'ready' => const OfflineDownloadPlanProbe.downloadable(
              expectedBytes: 123,
            ),
            'unavailable' => throw StateError('untrusted server response'),
            _ => const OfflineDownloadPlanProbe.downloadable(),
          };
        },
      );

      expect(inspected, ['transcode', 'ready', 'unavailable']);
      expect(plan.downloadableCount, 1);
      expect(plan.knownBytes, 123);
      expect(plan.unknownSizeCount, 0);
      expect(
        plan.skippedCountFor(OfflineDownloadPlanSkipReason.existingDownload),
        1,
      );
      expect(
        plan.skippedCountFor(OfflineDownloadPlanSkipReason.requiresTranscoding),
        1,
      );
      expect(
        plan.skippedCountFor(OfflineDownloadPlanSkipReason.unavailable),
        1,
      );
      expect(plan.skippedCountFor(OfflineDownloadPlanSkipReason.batchLimit), 1);
    },
  );

  test(
    'execution rechecks state and serializes fresh negotiated requests',
    () async {
      final plan = OfflineDownloadPlan([
        OfflineDownloadPlanEntry(candidate: candidate('managed')),
        OfflineDownloadPlanEntry(candidate: candidate('ready')),
        OfflineDownloadPlanEntry(candidate: candidate('changed')),
      ]);
      final events = <String>[];

      final result = await planner.enqueue(
        plan: plan,
        hasManagedTask: (entry) async {
          events.add('status:${entry.mediaItemId}');
          return entry.mediaItemId == 'managed';
        },
        resolveRequest: (entry) async {
          events.add('resolve:${entry.mediaItemId}');
          if (entry.mediaItemId == 'changed') return null;
          return OfflineDownloadBatchRequest(
            candidate: entry,
            source: Uri.parse('https://example.invalid/${entry.mediaItemId}'),
            headers: const {'Authorization': 'redacted-in-test'},
            expectedBytes: 10,
          );
        },
        enqueue: (request) async {
          events.add('enqueue:${request.candidate.mediaItemId}');
        },
      );

      expect(result.enqueuedCount, 1);
      expect(result.skippedDuringExecution, 2);
      expect(result.failedCount, 0);
      expect(result.stoppedForStorage, isFalse);
      expect(events, [
        'status:managed',
        'status:ready',
        'resolve:ready',
        'enqueue:ready',
        'status:changed',
        'resolve:changed',
      ]);
    },
  );

  test('execution stops after the first storage rejection', () async {
    final plan = OfflineDownloadPlan([
      OfflineDownloadPlanEntry(candidate: candidate('first')),
      OfflineDownloadPlanEntry(candidate: candidate('second')),
    ]);
    final attempted = <String>[];

    final result = await planner.enqueue(
      plan: plan,
      hasManagedTask: (_) async => false,
      resolveRequest: (entry) async {
        attempted.add(entry.mediaItemId);
        return OfflineDownloadBatchRequest(
          candidate: entry,
          source: Uri.parse('https://example.invalid/${entry.mediaItemId}'),
          headers: const {},
        );
      },
      enqueue: (_) async => throw const OfflineDownloadStorageException(
        availableBytes: 1,
        requiredBytes: 2,
      ),
    );

    expect(result.enqueuedCount, 0);
    expect(result.stoppedForStorage, isTrue);
    expect(attempted, ['first']);
  });

  test('storage status keeps only aggregate byte counts', () {
    final status = OfflineDownloadStorageStatus.fromMap({
      'availableBytes': 900,
      'storageReserveBytes': 500,
      'pendingReservedBytes': 125,
      'ignoredPath': '/private/cache',
    });

    expect(status.bytesAvailableForDownloads, 275);
  });

  test('known batch size accounts for the configured storage reserve', () {
    final plan = OfflineDownloadPlan([
      OfflineDownloadPlanEntry(
        candidate: candidate('large'),
        expectedBytes: 401,
      ),
    ]);
    const storage = OfflineDownloadStorageStatus(
      availableBytes: 900,
      storageReserveBytes: 500,
    );
    final assessment = OfflineDownloadStorageAssessment(
      plan: plan,
      storage: storage,
    );

    expect(assessment.knownSizeExceedsBudget, isTrue);
  });

  test('existing known download reservations reduce the next batch budget', () {
    final plan = OfflineDownloadPlan([
      OfflineDownloadPlanEntry(
        candidate: candidate('next'),
        expectedBytes: 276,
      ),
    ]);
    const storage = OfflineDownloadStorageStatus(
      availableBytes: 900,
      storageReserveBytes: 500,
      pendingReservedBytes: 125,
    );

    expect(
      OfflineDownloadStorageAssessment(
        plan: plan,
        storage: storage,
      ).knownSizeExceedsBudget,
      isTrue,
    );
  });

  test(
    'Android exposes the aggregate storage snapshot through the download channel',
    () {
      final activity = File(
        'android/app/src/main/kotlin/com/coveplayer/app/MainActivity.kt',
      ).readAsStringSync();
      final manager = File(
        'android/app/src/main/kotlin/com/coveplayer/app/OfflineDownloadManager.kt',
      ).readAsStringSync();

      expect(
        activity,
        contains(
          '"storageStatus" -> result.success(offlineDownloads.storageStatus())',
        ),
      );
      expect(manager, contains('fun storageStatus(): Map<String, Long>'));
      expect(manager, contains('"availableBytes" to availableStorageBytes()'));
      expect(manager, contains('"storageReserveBytes" to storageReserveBytes'));
      expect(
        manager,
        contains('"pendingReservedBytes" to pendingReservedBytes()'),
      );
    },
  );

  test('episode playback uses its own completed download cache key', () {
    final detailPage = File(
      'lib/features/library/media_detail_page.dart',
    ).readAsStringSync();

    expect(
      detailPage,
      contains('final offlineDownloadId = OfflineDownloads.idFor('),
    );
    expect(
      detailPage,
      contains("playSessionId: 'offline-\$offlineDownloadId'"),
    );
    expect(
      detailPage,
      contains('offlineCacheKey: hasCompletedOfflineDownload'),
    );
    expect(detailPage, contains('!detail.isSeries && !detail.isSeason'));
    expect(detailPage, contains('showCoveAdaptiveSheet<bool>'));
  });
}
