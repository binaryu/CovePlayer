import 'package:cove_player/features/player/device_profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const resolver = PlaybackRuntimeResolver();

  group('PlaybackRuntimeResolver', () {
    test('resolves Android Media3 and MPV from injected inputs', () {
      final automatic = resolver.resolve(
        platform: PlaybackPlatform.android,
        isWeb: false,
      );
      final mpv = resolver.resolve(
        platform: PlaybackPlatform.android,
        isWeb: false,
        preference: PlaybackKernelPreference.mpv,
      );

      expect(automatic.runtime, PlaybackRuntime.androidMedia3);
      expect(automatic.fallbackApplied, isFalse);
      expect(mpv.runtime, PlaybackRuntime.androidMpv);
      expect(mpv.fallbackApplied, isFalse);
    });

    test('uses the MPV route on Windows and records incompatible Media3', () {
      final resolution = resolver.resolve(
        platform: PlaybackPlatform.windows,
        isWeb: false,
        preference: PlaybackKernelPreference.media3,
      );

      expect(resolution.runtime, PlaybackRuntime.windowsMpv);
      expect(resolution.fallbackApplied, isTrue);
    });

    test('web wins over the host platform and native preference', () {
      final resolution = resolver.resolve(
        platform: PlaybackPlatform.android,
        isWeb: true,
        preference: PlaybackKernelPreference.mpv,
      );

      expect(resolution.runtime, PlaybackRuntime.webBrowser);
      expect(resolution.fallbackApplied, isTrue);
      expect(
        resolver.resolveRuntime(
          platform: PlaybackPlatform.windows,
          isWeb: true,
        ),
        PlaybackRuntime.webBrowser,
      );
    });

    test('rejects platforms without a declared runtime', () {
      expect(
        () => resolver.resolve(platform: PlaybackPlatform.other, isWeb: false),
        throwsA(isA<UnsupportedPlaybackRuntime>()),
      );
    });

    test('maps existing persisted engine values without importing storage', () {
      expect(
        PlaybackKernelPreference.fromPersistedValue('exoPlayer'),
        PlaybackKernelPreference.media3,
      );
      expect(
        PlaybackKernelPreference.fromPersistedValue('mpv'),
        PlaybackKernelPreference.mpv,
      );
      expect(
        PlaybackKernelPreference.fromPersistedValue('future-engine'),
        PlaybackKernelPreference.automatic,
      );
    });
  });

  group('PlaybackDeviceProfile', () {
    test('uses a dedicated conservative profile for Android Cast', () {
      final profile = PlaybackDeviceProfile.forRuntime(
        runtime: PlaybackRuntime.androidCast,
        maxStreamingBitrate: 40000000,
        verifiedCapabilities: interoperabilityFloorFor(
          PlaybackRuntime.androidCast,
        ),
      );

      expect(profile.id, 'cove-player.android-cast.v1');
      final payload = profile.toJson();
      expect(payload['Name'], 'CovePlayer Android Cast');
      expect(PlaybackRuntime.androidCast.deviceName, 'Android Cast');
      expect(payload['DirectPlayProfiles'], isNotEmpty);
    });

    test('creates a stable conservative Android Media3 payload', () {
      final profile = PlaybackDeviceProfile.forRuntime(
        runtime: PlaybackRuntime.androidMedia3,
        maxStreamingBitrate: 40000000,
      );

      expect(profile.schemaVersion, PlaybackDeviceProfile.currentSchemaVersion);
      expect(profile.toJson(), {
        'Id': 'cove-player.android-media3.v1',
        'Name': 'CovePlayer Android Media3',
        'MaxStreamingBitrate': 40000000,
        'MaxStaticBitrate': 40000000,
        'DirectPlayProfiles': <Map<String, Object?>>[],
        'TranscodingProfiles': <Map<String, Object?>>[],
        'SubtitleProfiles': <Map<String, Object?>>[],
        'ContainerProfiles': <Map<String, Object?>>[],
        'CodecProfiles': <Map<String, Object?>>[],
      });
    });

    test('distinguishes every runtime without claiming default codecs', () {
      final profiles = {
        for (final runtime in PlaybackRuntime.values)
          runtime: PlaybackDeviceProfile.forRuntime(
            runtime: runtime,
            maxStreamingBitrate: 8000000,
          ).toJson(),
      };

      expect(profiles.keys, containsAll(PlaybackRuntime.values));
      expect(
        profiles.values.map((profile) => profile['Id']).toSet(),
        hasLength(PlaybackRuntime.values.length),
      );
      for (final payload in profiles.values) {
        expect(payload['DirectPlayProfiles'], isEmpty);
        expect(payload['TranscodingProfiles'], isEmpty);
        expect(payload['SubtitleProfiles'], isEmpty);
      }
    });

    test('declares container and subtitle support per runtime', () {
      for (final runtime in PlaybackRuntime.values) {
        final capabilities = interoperabilityFloorFor(runtime);
        final video = capabilities.directPlayProfiles.first;

        expect(video['Container'], switch (runtime) {
          PlaybackRuntime.androidMedia3 => 'mp4,mkv,webm,ts,m4v',
          PlaybackRuntime.androidCast => 'mp4,webm',
          PlaybackRuntime.webBrowser => 'mp4,webm,ogg',
          _ => 'mp4,mkv,webm,ts,m4v,mov,avi',
        });
        expect((video['VideoCodec'] as String).split(','), contains('h264'));
        expect((video['AudioCodec'] as String).split(','), contains('aac'));
        expect(capabilities.subtitleProfiles, containsAll([
          {'Format': 'srt', 'Method': 'External'},
          {'Format': 'vtt', 'Method': 'External'},
          {'Format': 'ass', 'Method': 'External'},
        ]));
      }
    });

    test('copies explicit verified claims into a fresh payload', () {
      const capabilities = DeviceProfileCapabilities(
        directPlayProfiles: <Map<String, Object?>>[
          <String, Object?>{
            'Type': 'Video',
            'Container': 'mp4',
            'VideoCodec': 'h264',
            'AudioCodec': 'aac',
          },
        ],
        subtitleProfiles: <Map<String, Object?>>[
          <String, Object?>{'Format': 'srt', 'Method': 'External'},
        ],
      );
      final profile = PlaybackDeviceProfile.forRuntime(
        runtime: PlaybackRuntime.windowsMpv,
        maxStreamingBitrate: 120000000,
        maxStaticBitrate: 60000000,
        verifiedCapabilities: capabilities,
      );

      final payload = profile.toJson();
      expect(payload['Id'], 'cove-player.windows-mpv.v1');
      expect(payload['MaxStaticBitrate'], 60000000);
      expect(payload['DirectPlayProfiles'], [
        {
          'Type': 'Video',
          'Container': 'mp4',
          'VideoCodec': 'h264',
          'AudioCodec': 'aac',
        },
      ]);
      expect(payload['SubtitleProfiles'], [
        {'Format': 'srt', 'Method': 'External'},
      ]);

      expect(
        () => (payload['DirectPlayProfiles'] as List<Map<String, Object?>>)
            .clear(),
        throwsUnsupportedError,
      );
      expect(profile.toJson()['DirectPlayProfiles'], hasLength(1));
    });

    test('rejects invalid bitrate and non-JSON capability entries', () {
      expect(
        () => PlaybackDeviceProfile.forRuntime(
          runtime: PlaybackRuntime.webBrowser,
          maxStreamingBitrate: 0,
        ),
        throwsArgumentError,
      );
      expect(
        () => PlaybackDeviceProfile.forRuntime(
          runtime: PlaybackRuntime.androidMpv,
          maxStreamingBitrate: 8000000,
          verifiedCapabilities: DeviceProfileCapabilities(
            directPlayProfiles: [
              <String, Object?>{'Type': Object()},
            ],
          ),
        ),
        throwsArgumentError,
      );
    });
  });
}
