class Anime4kApplyFailure implements Exception {
  const Anime4kApplyFailure({required this.cleanupSucceeded});

  final bool cleanupSucceeded;
}
