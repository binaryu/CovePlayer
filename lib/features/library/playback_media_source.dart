import '../player/player_setting_models.dart';

/// A concise, display-safe description of one server media version.
///
/// This deliberately models an Emby/Jellyfin `MediaSources` entry rather than
/// the app-wide [MediaSource] catalog contract used for server and local
/// libraries. It only contains data useful for selecting a version before a
/// fresh PlaybackInfo negotiation.
class PlaybackMediaSource {
  const PlaybackMediaSource({
    required this.id,
    required this.label,
    this.description,
    this.container,
    this.fileName,
    this.sizeBytes,
    this.bitrate,
    this.videoBitrate,
    this.width,
    this.height,
    this.videoDisplayTitle,
    this.videoCodec,
    this.videoProfile,
    this.videoLevel,
    this.videoRange,
    this.videoRangeType,
    this.videoAspectRatio,
    this.videoIsInterlaced,
    this.videoColorSpace,
    this.videoColorPrimaries,
    this.videoColorTransfer,
    this.videoBitDepth,
    this.videoPixelFormat,
    this.videoFrameRate,
    this.supportsDirectPlay = false,
    this.supportsDirectStream = false,
    this.supportsTranscoding = false,
    this.audioTracks = const [],
    this.subtitleTracks = const [],
  });

  factory PlaybackMediaSource.fromJson(
    Map<String, dynamic> json, {
    required int index,
  }) {
    Map<String, dynamic>? videoStream;
    for (final value in json['MediaStreams'] as List<dynamic>? ?? const []) {
      if (value is Map<String, dynamic> && value['Type'] == 'Video') {
        videoStream = value;
        break;
      }
    }

    // `Path` can expose a server-side filesystem layout. A version selector
    // only needs server-supplied display metadata, so never derive a label
    // from it.
    final title = _displayTitle(
      _firstText([json['Name'], json['DisplayTitle']]),
    );
    final height = _integer(json['Height']) ?? _integer(videoStream?['Height']);
    final width = _integer(json['Width']) ?? _integer(videoStream?['Width']);
    final codec = _firstText([json['VideoCodec'], videoStream?['Codec']]);
    final container = _firstText([json['Container']]);
    final details = <String>[];

    void addDetail(String? value) {
      if (value == null || value.isEmpty) return;
      if (details.any((entry) => entry.toLowerCase() == value.toLowerCase())) {
        return;
      }
      details.add(value);
    }

    if (height != null && height > 0) addDetail('${height}p');
    if (codec != null) addDetail(codec.toUpperCase());
    if (container != null) addDetail(container.toUpperCase());
    addDetail(_bitrateLabel(json['Bitrate']));

    final streams = (json['MediaStreams'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .where(
          (stream) => stream['Type'] == 'Audio' || stream['Type'] == 'Subtitle',
        )
        .map(PlaybackMediaStream.fromJson)
        .toList(growable: false);

    return PlaybackMediaSource(
      id: (json['Id'] as String? ?? '').trim(),
      label: title ?? '版本 ${index + 1}',
      description: details.isEmpty ? null : details.join(' / '),
      container: container,
      fileName: _basename(json['Path']),
      sizeBytes: _integer(json['Size']),
      bitrate: _integer(json['Bitrate']),
      videoBitrate:
          _integer(videoStream?['BitRate']) ?? _integer(videoStream?['Bitrate']),
      width: width,
      height: height,
      videoDisplayTitle: _firstText([
        videoStream?['DisplayTitle'],
        videoStream?['Title'],
      ]),
      videoCodec: codec,
      videoProfile: _firstText([json['VideoProfile'], videoStream?['Profile']]),
      videoLevel: _number(videoStream?['Level']),
      videoRange: _firstText([json['VideoRange'], videoStream?['VideoRange']]),
      videoRangeType: _firstText([
        videoStream?['VideoDoViTitle'],
        videoStream?['VideoRangeType'],
        videoStream?['ExtendedVideoType'],
        json['VideoRangeType'],
      ]),
      videoAspectRatio: _firstText([
        videoStream?['AspectRatio'],
        json['AspectRatio'],
      ]),
      videoIsInterlaced: videoStream?['IsInterlaced'] as bool?,
      videoColorSpace: _firstText([
        json['ColorSpace'],
        videoStream?['ColorSpace'],
      ]),
      videoColorPrimaries: _firstText([
        videoStream?['ColorPrimaries'],
        json['ColorPrimaries'],
      ]),
      videoColorTransfer: _firstText([
        videoStream?['ColorTransfer'],
        json['ColorTransfer'],
      ]),
      videoBitDepth:
          _integer(json['BitDepth']) ?? _integer(videoStream?['BitDepth']),
      videoPixelFormat: _firstText([
        json['PixelFormat'],
        videoStream?['PixelFormat'],
      ]),
      videoFrameRate:
          _number(json['AverageFrameRate']) ??
          _number(json['RealFrameRate']) ??
          _number(videoStream?['AverageFrameRate']) ??
          _number(videoStream?['RealFrameRate']),
      supportsDirectPlay: json['SupportsDirectPlay'] as bool? ?? false,
      supportsDirectStream: json['SupportsDirectStream'] as bool? ?? false,
      supportsTranscoding: json['SupportsTranscoding'] as bool? ?? false,
      audioTracks: streams
          .where((stream) => stream.type == PlaybackMediaStreamType.audio)
          .toList(growable: false),
      subtitleTracks: streams
          .where((stream) => stream.type == PlaybackMediaStreamType.subtitle)
          .toList(growable: false),
    );
  }

  final String id;
  final String label;
  final String? description;
  final String? container;
  final String? fileName;
  final int? sizeBytes;
  final int? bitrate;
  final int? videoBitrate;
  final int? width;
  final int? height;
  final String? videoDisplayTitle;
  final String? videoCodec;
  final String? videoProfile;
  final double? videoLevel;
  final String? videoRange;
  final String? videoRangeType;
  List<String> get specificationLabels {
    final pixels = height ?? 0;
    final columns = width ?? 0;
    final range = [videoRangeType, videoRange, videoColorTransfer]
        .whereType<String>().join(' ').toLowerCase();
    final audio = audioTracks.firstOrNull?.codec;
    return [
      if (columns >= 7680 || pixels >= 4320) '8K'
      else if (columns >= 3840 || pixels >= 2160) '4K'
      else if (columns >= 1920 || pixels >= 1080) '1080P'
      else if (pixels > 0) '${pixels}P',
      if (range.contains('dolby') || range.contains('dovi') || range.startsWith('dv')) 'Dolby Vision'
      else if (range.contains('hlg') || range.contains('arib-std-b67')) 'HLG'
      else if (range.contains('hdr10+')) 'HDR10+'
      else if (range.contains('hdr') || range.contains('smpte2084')) 'HDR'
      else if (range.contains('sdr')) 'SDR',
      if (videoCodec?.isNotEmpty == true) videoCodec!.toUpperCase(),
      if (audio != null && audio.isNotEmpty) audio.toUpperCase(),
    ];
  }
  final String? videoAspectRatio;
  final bool? videoIsInterlaced;
  final String? videoColorSpace;
  final String? videoColorPrimaries;
  final String? videoColorTransfer;
  final int? videoBitDepth;
  final String? videoPixelFormat;
  final double? videoFrameRate;
  final bool supportsDirectPlay;
  final bool supportsDirectStream;
  final bool supportsTranscoding;
  final List<PlaybackMediaStream> audioTracks;
  final List<PlaybackMediaStream> subtitleTracks;

  /// Only indexed streams can be selected during PlaybackInfo negotiation.
  /// De-duplicate them because the stream index is the server-side identity.
  List<PlaybackMediaStream> get selectableAudioTracks =>
      _selectableTracks(audioTracks);

  List<PlaybackMediaStream> get selectableSubtitleTracks =>
      _selectableTracks(subtitleTracks);

  PlaybackSourceFingerprint get selectionFingerprint =>
      PlaybackSourceFingerprint(
        label: label,
        container: container,
        videoCodec: videoCodec,
        width: width,
        height: height,
        bitDepth: videoBitDepth,
        videoRange: videoRange,
      );

  bool get isSelectable => id.isNotEmpty;

  static List<PlaybackMediaSource> fromJsonList(Object? value) {
    final values = value as List<dynamic>? ?? const [];
    final ids = <String>{};
    final sources = <PlaybackMediaSource>[];
    for (var index = 0; index < values.length; index++) {
      final entry = values[index];
      if (entry is! Map<String, dynamic>) continue;
      final source = PlaybackMediaSource.fromJson(entry, index: index);
      if (source.isSelectable && ids.add(source.id)) sources.add(source);
    }
    return List<PlaybackMediaSource>.unmodifiable(sources);
  }

  static String? _firstText(Iterable<Object?> values) {
    for (final value in values) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }

  /// Some servers return a generic library label instead of a media version
  /// name. It conveys no selection information, so use the stable version
  /// ordinal rather than presenting it as a source title.
  static String? _displayTitle(String? value) {
    if (value == null) return null;
    final normalized = value.trim();
    if (normalized.isEmpty ||
        normalized == '首页' ||
        normalized.toLowerCase() == 'home') {
      return null;
    }
    return normalized;
  }

  static int? _integer(Object? value) => switch (value) {
    num value => value.toInt(),
    _ => null,
  };

  static double? _number(Object? value) => switch (value) {
    num value => value.toDouble(),
    String value => double.tryParse(value),
    _ => null,
  };

  static String? _basename(Object? value) {
    final path = value is String ? value.trim() : null;
    if (path == null || path.isEmpty) return null;
    final slash = path.lastIndexOf('/');
    final backslash = path.lastIndexOf('\\');
    final splitIndex = slash > backslash ? slash : backslash;
    final name = splitIndex >= 0 ? path.substring(splitIndex + 1).trim() : path;
    return name.isEmpty ? null : name;
  }

  static String? _bitrateLabel(Object? value) {
    final bitrate = _integer(value);
    if (bitrate == null || bitrate <= 0) return null;
    if (bitrate >= 1000000) {
      final megabits = bitrate / 1000000;
      final fractionDigits = megabits == megabits.roundToDouble() ? 0 : 1;
      return '${megabits.toStringAsFixed(fractionDigits)} Mbps';
    }
    return '${(bitrate / 1000).round()} kbps';
  }

  static List<PlaybackMediaStream> _selectableTracks(
    Iterable<PlaybackMediaStream> tracks,
  ) {
    final unique = <int, PlaybackMediaStream>{};
    for (final track in tracks) {
      final index = track.index;
      if (index != null) unique.putIfAbsent(index, () => track);
    }
    return unique.values.toList(growable: false);
  }
}

enum PlaybackMediaStreamType { audio, subtitle }

/// Display-only metadata returned with an Emby/Jellyfin media source.
///
/// Playback still obtains its selectable streams from a fresh PlaybackInfo
/// negotiation. This model is only for describing what the server included in
/// item detail, and intentionally never exposes filesystem paths or URLs.
class PlaybackMediaStream {
  const PlaybackMediaStream({
    required this.type,
    required this.label,
    this.index,
    this.language,
    this.displayLanguage,
    this.codec,
    this.profile,
    this.channels,
    this.channelLayout,
    this.rawChannelLayout,
    this.bitrate,
    this.bitDepth,
    this.sampleRate,
    this.isDefault = false,
    this.isForced = false,
    this.isHearingImpaired = false,
    required this.isExternal,
  });

  factory PlaybackMediaStream.fromJson(Map<String, dynamic> json) {
    final type = switch (json['Type']) {
      'Audio' => PlaybackMediaStreamType.audio,
      'Subtitle' => PlaybackMediaStreamType.subtitle,
      _ => null,
    };
    if (type == null) {
      throw ArgumentError.value(json['Type'], 'Type', 'Unsupported stream');
    }
    final channels = _integer(json['Channels']);
    final rawChannelLayout = _firstText([json['ChannelLayout']]);
    final channelLayout =
        rawChannelLayout ??
        (channels == null || channels <= 0 ? null : '$channels channels');
    return PlaybackMediaStream(
      type: type,
      label:
          _firstText([json['DisplayTitle'], json['Title'], json['Language']]) ??
          (type == PlaybackMediaStreamType.audio ? 'Audio' : 'Subtitle'),
      index: _integer(json['Index']),
      language: _firstText([json['Language']]),
      displayLanguage: _firstText([json['DisplayLanguage']]),
      codec: _firstText([json['Codec']]),
      profile: _firstText([json['Profile']]),
      channels: channels,
      channelLayout: channelLayout,
      rawChannelLayout: rawChannelLayout,
      bitrate: _integer(json['BitRate']) ?? _integer(json['Bitrate']),
      bitDepth: _integer(json['BitDepth']),
      sampleRate: _integer(json['SampleRate']),
      isDefault: json['IsDefault'] as bool? ?? false,
      isForced: json['IsForced'] as bool? ?? false,
      isHearingImpaired: json['IsHearingImpaired'] as bool? ?? false,
      isExternal: json['IsExternal'] as bool? ?? false,
    );
  }

  final PlaybackMediaStreamType type;
  final String label;

  /// The server media-stream index used by PlaybackInfo and playback reports.
  final int? index;
  final String? language;
  final String? displayLanguage;
  final String? codec;
  final String? profile;
  final int? channels;
  final String? channelLayout;
  final String? rawChannelLayout;
  final int? bitrate;
  final int? bitDepth;
  final int? sampleRate;
  final bool isDefault;
  final bool isForced;
  final bool isHearingImpaired;
  final bool isExternal;

  PlaybackTrackFingerprint get selectionFingerprint => PlaybackTrackFingerprint(
    type: type == PlaybackMediaStreamType.audio ? 'audio' : 'subtitle',
    label: label,
    language: language,
    codec: codec,
    channelLayout: channelLayout,
    isExternal: isExternal,
    isForced: isForced,
  );

  String? get description {
    final values = <String>[];
    final languageValue = language;
    if (languageValue != null &&
        languageValue.toLowerCase() != label.toLowerCase()) {
      values.add(languageValue);
    }
    final codecValue = codec;
    if (codecValue != null) values.add(codecValue.toUpperCase());
    final channelLayoutValue = channelLayout;
    if (channelLayoutValue != null) values.add(channelLayoutValue);
    final bitrateValue = bitrate;
    if (bitrateValue != null && bitrateValue > 0) {
      values.add(_bitrateLabel(bitrateValue));
    }
    final bitDepthValue = bitDepth;
    if (bitDepthValue != null && bitDepthValue > 0) {
      values.add('$bitDepthValue-bit');
    }
    final sampleRateValue = sampleRate;
    if (sampleRateValue != null && sampleRateValue > 0) {
      final kilohertz = sampleRateValue / 1000;
      values.add(
        '${kilohertz.toStringAsFixed(kilohertz == kilohertz.roundToDouble() ? 0 : 1)} kHz',
      );
    }
    if (isDefault) values.add('Default');
    if (isForced) values.add('Forced');
    if (isExternal) values.add('External');
    return values.isEmpty ? null : values.join(' / ');
  }

  static String _bitrateLabel(int bitrate) {
    if (bitrate >= 1000000) {
      final megabits = bitrate / 1000000;
      final fractionDigits = megabits == megabits.roundToDouble() ? 0 : 1;
      return '${megabits.toStringAsFixed(fractionDigits)} Mbps';
    }
    return '${(bitrate / 1000).round()} kbps';
  }

  static int? _integer(Object? value) => switch (value) {
    num value => value.toInt(),
    String value => int.tryParse(value),
    _ => null,
  };

  static String? _firstText(Iterable<Object?> values) {
    for (final value in values) {
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return null;
  }
}
