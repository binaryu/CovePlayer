import 'package:cove_player/core/storage/app_preferences.dart';
import 'package:cove_player/features/player/device_profile.dart';
import 'package:cove_player/player/linux_mpv_stability.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const resolver = PlaybackRuntimeResolver();

  test('Linux defaults to linuxMpv and supports linuxMdk and media3 fallback', () {
    final defaultRes = resolver.resolve(
      platform: PlaybackPlatform.linux,
      isWeb: false,
    );
    expect(defaultRes.runtime, PlaybackRuntime.linuxMpv);
    expect(defaultRes.fallbackApplied, isFalse);

    final mdkRes = resolver.resolve(
      platform: PlaybackPlatform.linux,
      isWeb: false,
      preference: PlaybackKernelPreference.mdk,
    );
    expect(mdkRes.runtime, PlaybackRuntime.linuxMdk);
    expect(mdkRes.fallbackApplied, isFalse);

    final media3Res = resolver.resolve(
      platform: PlaybackPlatform.linux,
      isWeb: false,
      preference: PlaybackKernelPreference.media3,
    );
    expect(media3Res.runtime, PlaybackRuntime.linuxMpv);
    expect(media3Res.fallbackApplied, isTrue);
  });

  test('Linux playback runtimes expose identities and DirectPlay profiles', () {
    expect(PlaybackRuntime.linuxMpv.profileKey, 'linux-mpv');
    expect(PlaybackRuntime.linuxMpv.profileName, 'CovePlayer Linux MPV');
    expect(PlaybackRuntime.linuxMpv.deviceName, 'Linux MPV');

    expect(PlaybackRuntime.linuxMdk.profileKey, 'linux-mdk');
    expect(PlaybackRuntime.linuxMdk.profileName, 'CovePlayer Linux MDK');
    expect(PlaybackRuntime.linuxMdk.deviceName, 'Linux MDK');

    final mpvFloor = interoperabilityFloorFor(PlaybackRuntime.linuxMpv);
    final mdkFloor = interoperabilityFloorFor(PlaybackRuntime.linuxMdk);
    expect(mpvFloor.directPlayProfiles, isNotEmpty);
    expect(mdkFloor.directPlayProfiles, isNotEmpty);
  });

  test('isLinuxHwdecFailureLog identifies hardware decode failures accurately', () {
    expect(isLinuxHwdecFailureLog('vaapi: failed to open display'), isTrue);
    expect(isLinuxHwdecFailureLog('VDPAU backend error during init'), isTrue);
    expect(isLinuxHwdecFailureLog('Cannot load libcuda.so.1'), isTrue);
    expect(
      isLinuxHwdecFailureLog('Failed creating VAAPI hardware surface'),
      isTrue,
    );
    expect(isLinuxHwdecFailureLog('hwdec init failed, retrying'), isTrue);

    expect(isLinuxHwdecFailureLog(''), isFalse);
    expect(isLinuxHwdecFailureLog('AO: [pulse] 48000Hz stereo'), isFalse);
    expect(isLinuxHwdecFailureLog('Using software decoding (lavc)'), isFalse);
  });

  test('LinuxHwdecFallbackWatchdog falls back once on timeout', () async {
    final reasons = <String>[];
    final watchdog = LinuxHwdecFallbackWatchdog(
      enabled: true,
      decoderPreference: DecoderPreference.automatic,
      timeout: const Duration(milliseconds: 25),
      onFallback: (reason) async => reasons.add(reason),
    );
    addTearDown(watchdog.dispose);

    watchdog.onMediaReady();
    await Future<void>.delayed(const Duration(milliseconds: 80));
    watchdog.onNativeLog('vaapi: failed');

    expect(reasons, ['first_frame_timeout']);
    expect(watchdog.fallbackTriggered, isTrue);
  });

  test('LinuxHwdecFallbackWatchdog falls back immediately on hwdec error', () async {
    final reasons = <String>[];
    final watchdog = LinuxHwdecFallbackWatchdog(
      enabled: true,
      decoderPreference: DecoderPreference.preferHardware,
      timeout: const Duration(seconds: 5),
      onFallback: (reason) async => reasons.add(reason),
    );
    addTearDown(watchdog.dispose);

    watchdog.onNativeLog('Cannot load libcuda.so.1');
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(reasons, ['hwdec_log_error']);
  });

  test('LinuxHwdecFallbackWatchdog skips fallback after first frame or software mode', () async {
    final reasons = <String>[];
    final firstFrameGuard = LinuxHwdecFallbackWatchdog(
      enabled: true,
      decoderPreference: DecoderPreference.automatic,
      timeout: const Duration(milliseconds: 25),
      onFallback: (reason) async => reasons.add(reason),
    );
    addTearDown(firstFrameGuard.dispose);
    firstFrameGuard.onMediaReady();
    firstFrameGuard.onFirstFrame();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    firstFrameGuard.onNativeLog('vaapi: failed');

    final swGuard = LinuxHwdecFallbackWatchdog(
      enabled: true,
      decoderPreference: DecoderPreference.preferSoftware,
      timeout: const Duration(milliseconds: 20),
      onFallback: (reason) async => reasons.add(reason),
    );
    addTearDown(swGuard.dispose);
    swGuard.onMediaReady();
    swGuard.onNativeLog('vaapi: failed');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(reasons, isEmpty);
  });
}
