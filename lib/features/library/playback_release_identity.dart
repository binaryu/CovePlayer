/// Normalized release metadata used to keep matching media-version families
/// together across episodes. The parsing rules are adapted from NipaPlay-
/// Reload's MIT-licensed Emby release-name parser.
class PlaybackReleaseIdentity {
  const PlaybackReleaseIdentity({
    required this.normalizedName,
    required this.families,
    required this.features,
  });

  final String normalizedName;
  final Set<String> families;
  final Set<String> features;

  int matchScore(PlaybackReleaseIdentity other) {
    var score = 0;
    if (normalizedName.isNotEmpty && normalizedName == other.normalizedName) {
      score += 80;
    }
    score += families.intersection(other.families).length * 24;
    score += features.intersection(other.features).length * 8;
    return score;
  }
}

PlaybackReleaseIdentity parsePlaybackReleaseIdentity(String name) {
  final tokens = name
      .trim()
      .toLowerCase()
      .replaceAll(
        RegExp(r'[\s._/\\|,:;!?+&()\[\]{}<>\-\u00b7\u2022\u2013\u2014]+'),
        ' ',
      )
      .split(RegExp(r'\s+'))
      .where((token) => token.isNotEmpty)
      .toList(growable: false);
  final descriptive = tokens
      .where((token) => !_isTechnicalToken(token))
      .toList(growable: false);
  final format = _releaseFormat(descriptive);
  final features = <String>{
    ...descriptive.where(_isSubtitleFeature),
    ...format.features,
  };
  final families = <String>{
    for (final entry in descriptive.indexed)
      if (!_isSubtitleFeature(entry.$2) && !format.indexes.contains(entry.$1))
        entry.$2,
  };
  return PlaybackReleaseIdentity(
    normalizedName: descriptive.join(' '),
    families: Set.unmodifiable(families),
    features: Set.unmodifiable(features),
  );
}

bool _isTechnicalToken(String token) =>
    RegExp(r'^\d{3,4}p$').hasMatch(token) ||
    const {
      '2160p',
      '1440p',
      '1080p',
      '720p',
      '576p',
      '480p',
      'h264',
      'h265',
      'hevc',
      'av1',
      'x264',
      'x265',
      'vp9',
      '10bit',
      '8bit',
      'hdr',
      'hdr10',
      'dv',
      'dovi',
      'aac',
      'flac',
      'opus',
      'ac3',
      'eac3',
    }.contains(token);

({Set<String> features, Set<int> indexes}) _releaseFormat(List<String> tokens) {
  final features = <String>{};
  final indexes = <int>{};
  for (var index = 0; index < tokens.length; index++) {
    final token = tokens[index];
    final next = index + 1 < tokens.length ? tokens[index + 1] : null;
    final pair = switch ((token, next)) {
      ('web', 'dl') => 'web-dl',
      ('web', 'rip') => 'web-rip',
      ('blu', 'ray') => 'bluray',
      ('bd', 'rip') => 'bdrip',
      _ => null,
    };
    if (pair != null) {
      features.add(pair);
      indexes.addAll({index, index + 1});
      index++;
      continue;
    }
    final feature = switch (token) {
      'webdl' => 'web-dl',
      'webrip' => 'web-rip',
      'bluray' || 'bdrip' || 'remux' || 'raw' || 'encode' => token,
      _ => null,
    };
    if (feature != null) {
      features.add(feature);
      indexes.add(index);
    }
  }
  return (features: features, indexes: indexes);
}

bool _isSubtitleFeature(String token) => RegExp(
  r'[\u7b80\u7e41]|\u5185\u5c01|\u5185\u5d4c|\u5916\u6302|\u5b57\u5e55|\u53cc\u8bed|\u4e2d\u5b57',
).hasMatch(token);
