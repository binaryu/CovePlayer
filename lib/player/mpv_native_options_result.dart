import '../core/domain/anime4k_policy.dart';

enum MpvNativeOptionIssue { tlsVerification, decoderPreference, replayGain }

class MpvNativeOptionsResult {
  const MpvNativeOptionsResult({
    required this.anime4kPlan,
    this.rejectedConfigurationLines = const [],
    this.optionIssues = const [],
  });

  final Anime4kPlan anime4kPlan;
  final List<String> rejectedConfigurationLines;
  final List<MpvNativeOptionIssue> optionIssues;

  bool get hasRejectedConfiguration => rejectedConfigurationLines.isNotEmpty;
}
