import 'media_source.dart';

const _subtitleExtensions = {
  'srt',
  'vtt',
  'ass',
  'ssa',
  'smi',
  'sami',
  'sub',
  'idx',
  'pgs',
  'sup',
};
const localExternalAudioExtensions = {
  'aac',
  'ac3',
  'eac3',
  'flac',
  'm4a',
  'mka',
  'mp3',
  'oga',
  'ogg',
  'opus',
  'wav',
  'wma',
};

class LocalSubtitleCandidate {
  const LocalSubtitleCandidate({required this.uri, required this.name});

  final Uri uri;
  final String name;
}

class LocalAudioCandidate {
  const LocalAudioCandidate({
    required this.uri,
    required this.name,
    this.language,
  });

  final Uri uri;
  final String name;
  final String? language;
}

/// Matches sibling sidecar subtitles without treating similarly named media as
/// a match. For example, `Movie.zh-CN.srt` belongs to `Movie.mp4`, whereas
/// `Movie 2.srt` does not.
List<MediaExternalSubtitle> matchLocalExternalSubtitles({
  required String mediaName,
  required Iterable<LocalSubtitleCandidate> candidates,
}) {
  final filename = _filename(mediaName);
  final stem = _stem(filename);
  if (stem.isEmpty) return const [];

  final ordered = candidates.toList()
    ..sort((left, right) {
      final name = left.name.toLowerCase().compareTo(right.name.toLowerCase());
      return name == 0
          ? left.uri.toString().compareTo(right.uri.toString())
          : name;
    });
  final vobSubDataByStem = <String, LocalSubtitleCandidate>{};
  final vobSubIndexStems = <String>{};
  for (final candidate in ordered) {
    final name = _filename(candidate.name);
    final extension = _extension(name);
    final candidateStem = _stem(name).toLowerCase();
    if (extension == 'sub') {
      vobSubDataByStem.putIfAbsent(candidateStem, () => candidate);
    } else if (extension == 'idx') {
      vobSubIndexStems.add(candidateStem);
    }
  }
  final seenUris = <String>{};
  final subtitles = <MediaExternalSubtitle>[];
  for (final candidate in ordered) {
    final candidateName = _filename(candidate.name);
    final codec = _extension(candidateName);
    if (!_subtitleExtensions.contains(codec)) continue;
    final candidateStem = _stem(candidateName);
    if (!_matchesMedia(candidateStem, filename, stem)) continue;
    final vobSubCompanion = codec == 'idx'
        ? vobSubDataByStem[candidateStem.toLowerCase()]
        : null;
    if (codec == 'idx' && vobSubCompanion == null) continue;
    if (codec == 'sub' &&
        vobSubIndexStems.contains(candidateStem.toLowerCase())) {
      continue;
    }
    if (!seenUris.add(candidate.uri.toString())) continue;
    subtitles.add(
      MediaExternalSubtitle(
        uri: candidate.uri,
        label: _sidecarLabel(candidateStem, filename, stem, fallback: '外挂字幕'),
        codec: codec == 'idx' ? 'vobsub' : codec,
        companionUri: vobSubCompanion?.uri,
      ),
    );
  }
  return List.unmodifiable(subtitles);
}

/// Matches sibling audio sidecars using the same media-name boundary as
/// subtitles. The source decides how each URI is read; this function only
/// performs deterministic discovery and labeling.
List<MediaExternalAudio> matchLocalExternalAudio({
  required String mediaName,
  required Iterable<LocalAudioCandidate> candidates,
}) {
  final filename = _filename(mediaName);
  final stem = _stem(filename);
  if (stem.isEmpty) return const [];

  final ordered = candidates.toList()
    ..sort((left, right) {
      final name = left.name.toLowerCase().compareTo(right.name.toLowerCase());
      return name == 0
          ? left.uri.toString().compareTo(right.uri.toString())
          : name;
    });
  final seenUris = <String>{};
  final audioTracks = <MediaExternalAudio>[];
  for (final candidate in ordered) {
    final candidateName = _filename(candidate.name);
    final codec = _extension(candidateName);
    if (!localExternalAudioExtensions.contains(codec)) continue;
    final candidateStem = _stem(candidateName);
    if (!_matchesMedia(candidateStem, filename, stem)) continue;
    if (!seenUris.add(candidate.uri.toString())) continue;
    audioTracks.add(
      MediaExternalAudio(
        uri: candidate.uri,
        label: _sidecarLabel(candidateStem, filename, stem, fallback: '外挂音轨'),
        codec: codec,
        language: candidate.language,
      ),
    );
  }
  return List.unmodifiable(audioTracks);
}

/// Returns the first sibling `.xml` danmaku candidate matching [mediaName] on
/// a file-stem boundary (`Movie.xml`, `Movie.bilibili.xml`, etc.), if any.
LocalSubtitleCandidate? matchLocalExternalDanmaku({
  required String mediaName,
  required Iterable<LocalSubtitleCandidate> candidates,
}) {
  final filename = _filename(mediaName);
  final stem = _stem(filename);
  if (stem.isEmpty) return null;

  final ordered = candidates.toList()
    ..sort((left, right) {
      final name = left.name.toLowerCase().compareTo(right.name.toLowerCase());
      return name == 0
          ? left.uri.toString().compareTo(right.uri.toString())
          : name;
    });
  for (final candidate in ordered) {
    final candidateName = _filename(candidate.name);
    if (_extension(candidateName) != 'xml') continue;
    final candidateStem = _stem(candidateName);
    if (_matchesMedia(candidateStem, filename, stem)) {
      return candidate;
    }
  }
  return null;
}

List<MediaExternalSubtitle> applyLocalSubtitlePreference(
  Iterable<MediaExternalSubtitle> subtitles,
  MediaUserState state,
) {
  final values = subtitles.toList(growable: false);
  if (state.externalSubtitlesDisabled) return values;
  final selected = state.externalSubtitleLabel?.trim().toLowerCase();
  if (selected == null || selected.isEmpty) return values;
  return [
    for (final subtitle in values)
      MediaExternalSubtitle(
        uri: subtitle.uri,
        label: subtitle.label,
        codec: subtitle.codec,
        companionUri: subtitle.companionUri,
        selectedByDefault: subtitle.label.trim().toLowerCase() == selected,
        cues: subtitle.cues,
      ),
  ];
}

bool _matchesMedia(String candidateStem, String filename, String stem) {
  final normalizedCandidate = candidateStem.toLowerCase();
  return _matchesPrefix(normalizedCandidate, filename.toLowerCase()) ||
      _matchesPrefix(normalizedCandidate, stem.toLowerCase());
}

bool _matchesPrefix(String candidate, String media) {
  if (candidate == media) return true;
  if (!candidate.startsWith(media) || candidate.length <= media.length) {
    return false;
  }
  if (_isWordCharacter(candidate[media.length])) return false;
  final qualifier = candidate
      .substring(media.length)
      .replaceFirst(RegExp(r'^[._\-\s\[(]+'), '');
  return qualifier.isNotEmpty && !RegExp(r'^\d').hasMatch(qualifier);
}

bool _isWordCharacter(String value) => RegExp(r'[a-z0-9]').hasMatch(value);

String _sidecarLabel(
  String candidateStem,
  String filename,
  String stem, {
  required String fallback,
}) {
  final normalized = candidateStem.trim();
  for (final prefix in [filename, stem]) {
    if (normalized.toLowerCase() == prefix.toLowerCase()) {
      return fallback;
    }
    if (normalized.toLowerCase().startsWith('${prefix.toLowerCase()}.') ||
        normalized.toLowerCase().startsWith('${prefix.toLowerCase()}-') ||
        normalized.toLowerCase().startsWith('${prefix.toLowerCase()}_') ||
        normalized.toLowerCase().startsWith('${prefix.toLowerCase()} ')) {
      final suffix = normalized.substring(prefix.length + 1).trim();
      if (suffix.isNotEmpty) return suffix;
    }
  }
  return normalized;
}

String _filename(String value) => value.replaceAll('\\', '/').split('/').last;

String _stem(String value) {
  final index = value.lastIndexOf('.');
  return index <= 0 ? value : value.substring(0, index);
}

String _extension(String value) {
  final index = value.lastIndexOf('.');
  return index < 0 ? '' : value.substring(index + 1).toLowerCase();
}
