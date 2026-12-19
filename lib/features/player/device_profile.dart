/// Pure-Dart runtime selection and conservative Emby/Jellyfin device profiles.
///
/// This module deliberately does not inspect the host. Callers inject both
/// [platform] and [isWeb], which keeps negotiation deterministic and testable.
enum PlaybackPlatform { android, windows, linux, other }

/// The concrete playback route that owns a negotiated stream.
enum PlaybackRuntime {
  androidMedia3,
  androidMpv,
  androidMdk,
  androidCast,
  windowsMpv,
  windowsMdk,
  linuxMpv,
  linuxMdk,
  webBrowser,
}

/// A platform-independent representation of the user's engine preference.
///
/// [fromPersistedValue] accepts the existing preference values without taking a
/// dependency on Flutter storage or the preference enum.
enum PlaybackKernelPreference {
  automatic,
  media3,
  mpv,
  mdk;

  static PlaybackKernelPreference fromPersistedValue(String? value) =>
      switch (value) {
        'media3' || 'exoPlayer' => PlaybackKernelPreference.media3,
        'mpv' => PlaybackKernelPreference.mpv,
        'mdk' => PlaybackKernelPreference.mdk,
        _ => PlaybackKernelPreference.automatic,
      };
}

/// The outcome of choosing a [PlaybackRuntime].
class PlaybackRuntimeResolution {
  const PlaybackRuntimeResolution({
    required this.runtime,
    required this.requestedPreference,
    required this.fallbackApplied,
  });

  final PlaybackRuntime runtime;
  final PlaybackKernelPreference requestedPreference;

  /// Whether the requested non-automatic engine cannot run on this target.
  final bool fallbackApplied;
}

/// Resolves a runtime without importing `dart:io`, Flutter, or platform APIs.
class PlaybackRuntimeResolver {
  const PlaybackRuntimeResolver();

  PlaybackRuntimeResolution resolve({
    required PlaybackPlatform platform,
    required bool isWeb,
    PlaybackKernelPreference preference = PlaybackKernelPreference.automatic,
  }) {
    // A Flutter web build must never select a native player, even when it was
    // compiled on an Android or Windows host.
    if (isWeb) {
      return PlaybackRuntimeResolution(
        runtime: PlaybackRuntime.webBrowser,
        requestedPreference: preference,
        fallbackApplied: preference != PlaybackKernelPreference.automatic,
      );
    }

    return switch (platform) {
      PlaybackPlatform.android => PlaybackRuntimeResolution(
        runtime: switch (preference) {
          PlaybackKernelPreference.mdk => PlaybackRuntime.androidMdk,
          PlaybackKernelPreference.mpv => PlaybackRuntime.androidMpv,
          _ => PlaybackRuntime.androidMedia3,
        },
        requestedPreference: preference,
        fallbackApplied: false,
      ),
      PlaybackPlatform.windows => PlaybackRuntimeResolution(
        runtime: preference == PlaybackKernelPreference.mdk
            ? PlaybackRuntime.windowsMdk
            : PlaybackRuntime.windowsMpv,
        requestedPreference: preference,
        fallbackApplied: preference == PlaybackKernelPreference.media3,
      ),
      PlaybackPlatform.linux => PlaybackRuntimeResolution(
        runtime: preference == PlaybackKernelPreference.mdk
            ? PlaybackRuntime.linuxMdk
            : PlaybackRuntime.linuxMpv,
        requestedPreference: preference,
        fallbackApplied: preference == PlaybackKernelPreference.media3,
      ),
      PlaybackPlatform.other => throw UnsupportedPlaybackRuntime(platform),
    };
  }

  PlaybackRuntime resolveRuntime({
    required PlaybackPlatform platform,
    required bool isWeb,
    PlaybackKernelPreference preference = PlaybackKernelPreference.automatic,
  }) =>
      resolve(platform: platform, isWeb: isWeb, preference: preference).runtime;
}

class UnsupportedPlaybackRuntime implements Exception {
  const UnsupportedPlaybackRuntime(this.platform);

  final PlaybackPlatform platform;

  @override
  String toString() => 'No supported playback runtime for ${platform.name}.';
}

extension PlaybackRuntimeProfileIdentity on PlaybackRuntime {
  String get profileKey => switch (this) {
    PlaybackRuntime.androidMedia3 => 'android-media3',
    PlaybackRuntime.androidMpv => 'android-mpv',
    PlaybackRuntime.androidMdk => 'android-mdk',
    PlaybackRuntime.androidCast => 'android-cast',
    PlaybackRuntime.windowsMpv => 'windows-mpv',
    PlaybackRuntime.windowsMdk => 'windows-mdk',
    PlaybackRuntime.linuxMpv => 'linux-mpv',
    PlaybackRuntime.linuxMdk => 'linux-mdk',
    PlaybackRuntime.webBrowser => 'web-browser',
  };

  String get profileName => switch (this) {
    PlaybackRuntime.androidMedia3 => 'CovePlayer Android Media3',
    PlaybackRuntime.androidMpv => 'CovePlayer Android MPV',
    PlaybackRuntime.androidMdk => 'CovePlayer Android MDK',
    PlaybackRuntime.androidCast => 'CovePlayer Android Cast',
    PlaybackRuntime.windowsMpv => 'CovePlayer Windows MPV',
    PlaybackRuntime.windowsMdk => 'CovePlayer Windows MDK',
    PlaybackRuntime.linuxMpv => 'CovePlayer Linux MPV',
    PlaybackRuntime.linuxMdk => 'CovePlayer Linux MDK',
    PlaybackRuntime.webBrowser => 'CovePlayer Web Browser',
  };

  String get deviceName => switch (this) {
    PlaybackRuntime.androidMedia3 => 'Android Media3',
    PlaybackRuntime.androidMpv => 'Android MPV',
    PlaybackRuntime.androidMdk => 'Android MDK',
    PlaybackRuntime.androidCast => 'Android Cast',
    PlaybackRuntime.windowsMpv => 'Windows MPV',
    PlaybackRuntime.windowsMdk => 'Windows MDK',
    PlaybackRuntime.linuxMpv => 'Linux MPV',
    PlaybackRuntime.linuxMdk => 'Linux MDK',
    PlaybackRuntime.webBrowser => 'Web Browser',
  };
}

/// Protocol profile entries that were verified for a concrete runtime.
///
/// The default is intentionally empty. A runtime name alone is not evidence
/// that a browser, Android device, or bundled native library can decode a
/// particular container, codec, or subtitle format.
class DeviceProfileCapabilities {
  const DeviceProfileCapabilities({
    this.directPlayProfiles = const [],
    this.transcodingProfiles = const [],
    this.subtitleProfiles = const [],
    this.containerProfiles = const [],
    this.codecProfiles = const [],
  });

  static const none = DeviceProfileCapabilities();

  final List<Map<String, Object?>> directPlayProfiles;
  final List<Map<String, Object?>> transcodingProfiles;
  final List<Map<String, Object?>> subtitleProfiles;
  final List<Map<String, Object?>> containerProfiles;
  final List<Map<String, Object?>> codecProfiles;
}

/// Builds the protocol profile from the selected backend and probed device
/// decoders. Transcode targets stay deliberately narrow so the server cannot
/// stream-copy an unsupported source codec into a nominal fallback.
DeviceProfileCapabilities interoperabilityFloorFor(
  PlaybackRuntime runtime, {
  Set<String> deviceVideoCodecs = const {},
  Set<String> deviceAudioCodecs = const {},
  Set<String> excludedVideoCodecs = const {},
  Set<String> excludedAudioCodecs = const {},
  bool burnSubtitles = false,
}) {
  String codecs(Iterable<String> values, Set<String> excluded) =>
      values.where((codec) => !excluded.contains(codec)).join(',');
  final media3VideoCodecs = deviceVideoCodecs.isEmpty
      ? const {'h264'}
      : deviceVideoCodecs;
  final media3AudioCodecs = deviceAudioCodecs.isEmpty
      ? const {'aac', 'mp3'}
      : deviceAudioCodecs;
  final directPlayProfiles = switch (runtime) {
    PlaybackRuntime.androidMdk ||
    PlaybackRuntime.windowsMdk ||
    PlaybackRuntime.linuxMdk ||
    PlaybackRuntime.androidMpv ||
    PlaybackRuntime.windowsMpv ||
    PlaybackRuntime.linuxMpv => [
      {
        'Type': 'Video',
        'Container': 'mp4,mkv,webm,ts,m4v,mov,avi',
        'VideoCodec': codecs(const {
          'h264',
          'hevc',
          'av1',
          'vp9',
          'vp8',
          'mpeg4',
          'mpeg2video',
        }, excludedVideoCodecs),
        'AudioCodec': codecs(const {
          'aac',
          'mp3',
          'opus',
          'flac',
          'vorbis',
          'ac3',
          'eac3',
          'dts',
          'truehd',
        }, excludedAudioCodecs),
      },
      {
        'Type': 'Audio',
        'Container': 'aac,mp3,opus,flac,ogg,wav,m4a,ac3,eac3',
        'AudioCodec': codecs(const {
          'aac',
          'mp3',
          'opus',
          'flac',
          'vorbis',
          'ac3',
          'eac3',
        }, excludedAudioCodecs),
      },
    ],
    PlaybackRuntime.androidMedia3 => [
      {
        'Type': 'Video',
        'Container': 'mp4,mkv,webm,ts,m4v',
        'VideoCodec': codecs(media3VideoCodecs, excludedVideoCodecs),
        'AudioCodec': codecs(media3AudioCodecs, excludedAudioCodecs),
      },
      {
        'Type': 'Audio',
        'Container': 'aac,mp3,opus,flac,ogg,wav,m4a,ac3,eac3',
        'AudioCodec': codecs(media3AudioCodecs, excludedAudioCodecs),
      },
    ],
    PlaybackRuntime.androidCast => const [
      {
        'Type': 'Video',
        'Container': 'mp4,webm',
        'VideoCodec': 'h264,vp8,vp9',
        'AudioCodec': 'aac,opus,mp3',
      },
      {
        'Type': 'Audio',
        'Container': 'aac,mp3,opus',
        'AudioCodec': 'aac,mp3,opus',
      },
    ],
    PlaybackRuntime.webBrowser => const [
      {
        'Type': 'Video',
        'Container': 'mp4,webm,ogg',
        'VideoCodec': 'h264,vp9,av1,theora',
        'AudioCodec': 'aac,opus,vorbis,mp3',
      },
      {
        'Type': 'Audio',
        'Container': 'mp3,ogg,wav,m4a',
        'AudioCodec': 'aac,mp3,opus,vorbis',
      },
    ],
  };
  final subtitleProfiles = [
    if (!burnSubtitles)
      for (final format in const [
        'srt',
        'subrip',
        'ass',
        'ssa',
        'vtt',
        'webvtt',
        'sub',
        'smi',
      ])
        {'Format': format, 'Method': 'External'},
    if (!burnSubtitles && runtime != PlaybackRuntime.androidMpv)
      for (final format in const [
        'pgssub',
        'pgs',
        'hdmv_pgs_subtitle',
        'dvdsub',
        'dvbsub',
        'vobsub',
      ])
        {'Format': format, 'Method': 'Embed'},
    for (final format in const [
      'srt',
      'subrip',
      'ass',
      'ssa',
      'vtt',
      'webvtt',
      'sub',
      'idx',
      'smi',
      'pgssub',
      'pgs',
      'sup',
    ])
      {'Format': format, 'Method': 'Encode'},
  ];
  return DeviceProfileCapabilities(
    directPlayProfiles: directPlayProfiles,
    transcodingProfiles: const [
      {
        'Type': 'Video',
        'Container': 'mp4',
        'VideoCodec': 'h264',
        'AudioCodec': 'aac',
        'Protocol': 'hls',
        'Context': 'Streaming',
      },
      {
        'Type': 'Video',
        'Container': 'ts',
        'VideoCodec': 'h264',
        'AudioCodec': 'aac',
        'Protocol': 'hls',
        'Context': 'Streaming',
      },
    ],
    subtitleProfiles: subtitleProfiles,
  );
}

/// A versioned `DeviceProfile` payload for Emby/Jellyfin `PlaybackInfo`.
///
/// By default this profile only contributes the selected bitrate. Direct-play,
/// transcoding, container, codec, and subtitle claims must be supplied through
/// [verifiedCapabilities] after target-runtime validation.
class PlaybackDeviceProfile {
  factory PlaybackDeviceProfile.forRuntime({
    required PlaybackRuntime runtime,
    required int maxStreamingBitrate,
    int? maxStaticBitrate,
    int schemaVersion = currentSchemaVersion,
    DeviceProfileCapabilities verifiedCapabilities =
        DeviceProfileCapabilities.none,
  }) {
    _requirePositive('maxStreamingBitrate', maxStreamingBitrate);
    _requirePositive('maxStaticBitrate', maxStaticBitrate);
    _requirePositive('schemaVersion', schemaVersion);
    _validateProfiles(
      'directPlayProfiles',
      verifiedCapabilities.directPlayProfiles,
    );
    _validateProfiles(
      'transcodingProfiles',
      verifiedCapabilities.transcodingProfiles,
    );
    _validateProfiles(
      'subtitleProfiles',
      verifiedCapabilities.subtitleProfiles,
    );
    _validateProfiles(
      'containerProfiles',
      verifiedCapabilities.containerProfiles,
    );
    _validateProfiles('codecProfiles', verifiedCapabilities.codecProfiles);

    return PlaybackDeviceProfile._(
      runtime: runtime,
      maxStreamingBitrate: maxStreamingBitrate,
      maxStaticBitrate: maxStaticBitrate ?? maxStreamingBitrate,
      schemaVersion: schemaVersion,
      directPlayProfiles: _copyProfiles(
        verifiedCapabilities.directPlayProfiles,
      ),
      transcodingProfiles: _copyProfiles(
        verifiedCapabilities.transcodingProfiles,
      ),
      subtitleProfiles: _copyProfiles(verifiedCapabilities.subtitleProfiles),
      containerProfiles: _copyProfiles(verifiedCapabilities.containerProfiles),
      codecProfiles: _copyProfiles(verifiedCapabilities.codecProfiles),
    );
  }

  const PlaybackDeviceProfile._({
    required this.runtime,
    required this.maxStreamingBitrate,
    required this.maxStaticBitrate,
    required this.schemaVersion,
    required this._directPlayProfiles,
    required this._transcodingProfiles,
    required this._subtitleProfiles,
    required this._containerProfiles,
    required this._codecProfiles,
  });

  static const currentSchemaVersion = 1;

  final PlaybackRuntime runtime;
  final int maxStreamingBitrate;
  final int maxStaticBitrate;
  final int schemaVersion;
  final List<Map<String, Object?>> _directPlayProfiles;
  final List<Map<String, Object?>> _transcodingProfiles;
  final List<Map<String, Object?>> _subtitleProfiles;
  final List<Map<String, Object?>> _containerProfiles;
  final List<Map<String, Object?>> _codecProfiles;

  String get id => 'cove-player.${runtime.profileKey}.v$schemaVersion';

  /// Returns a fresh JSON-ready map so a request builder cannot mutate this
  /// profile's future payloads.
  Map<String, dynamic> toJson() => {
    'Id': id,
    'Name': runtime.profileName,
    'MaxStreamingBitrate': maxStreamingBitrate,
    'MaxStaticBitrate': maxStaticBitrate,
    'DirectPlayProfiles': _copyProfiles(_directPlayProfiles),
    'TranscodingProfiles': _copyProfiles(_transcodingProfiles),
    'SubtitleProfiles': _copyProfiles(_subtitleProfiles),
    'ContainerProfiles': _copyProfiles(_containerProfiles),
    'CodecProfiles': _copyProfiles(_codecProfiles),
  };

  static void _requirePositive(String name, int? value) {
    if (value != null && value <= 0) {
      throw ArgumentError.value(value, name, 'must be greater than zero');
    }
  }

  static List<Map<String, Object?>> _copyProfiles(
    List<Map<String, Object?>> profiles,
  ) => List<Map<String, Object?>>.unmodifiable(
    profiles.map((profile) => Map<String, Object?>.unmodifiable(profile)),
  );

  static void _validateProfiles(
    String name,
    List<Map<String, Object?>> profiles,
  ) {
    for (final profile in profiles) {
      if (profile.isEmpty) {
        throw ArgumentError.value(profile, name, 'entries must not be empty');
      }
      for (final entry in profile.entries) {
        if (entry.key.trim().isEmpty || !_isJsonScalar(entry.value)) {
          throw ArgumentError.value(
            profile,
            name,
            'entries must have non-empty keys and JSON scalar values',
          );
        }
      }
    }
  }

  static bool _isJsonScalar(Object? value) =>
      value == null || value is String || value is num || value is bool;
}
