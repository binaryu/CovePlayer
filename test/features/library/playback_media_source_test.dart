import 'package:cove_player/features/library/playback_media_source.dart';
import 'package:cove_player/features/library/playback_media_source_sorter.dart';
import 'package:cove_player/features/player/player_setting_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses display-safe version, audio, and subtitle metadata', () {
    final source = PlaybackMediaSource.fromJson({
      'Id': 'source-1',
      'Name': 'Main file',
      'Height': 2160,
      'VideoCodec': 'hevc',
      'Container': 'mkv',
      'Bitrate': 11500000,
      'MediaStreams': [
        {
          'Index': 2,
          'Type': 'Audio',
          'DisplayTitle': 'Korean EAC3 stereo',
          'Language': 'Korean',
          'Codec': 'eac3',
          'Channels': 2,
        },
        {
          'Index': 5,
          'Type': 'Subtitle',
          'DisplayTitle': 'English (SUBRIP)',
          'Language': 'English',
          'Codec': 'subrip',
          'IsExternal': true,
        },
        {'Type': 'Video', 'Codec': 'hevc'},
      ],
    }, index: 0);

    expect(source.description, '2160p / HEVC / MKV / 11.5 Mbps');
    expect(source.audioTracks.single.label, 'Korean EAC3 stereo');
    expect(source.audioTracks.single.index, 2);
    expect(source.audioTracks.single.description, 'Korean / EAC3 / 2 channels');
    expect(
      source.subtitleTracks.single.description,
      'English / SUBRIP / External',
    );
    expect(source.subtitleTracks.single.index, 5);
  });

  test('ignores unsupported streams without failing detail parsing', () {
    final source = PlaybackMediaSource.fromJson({
      'Id': 'source-1',
      'MediaStreams': [
        {'Type': 'Video', 'Codec': 'h264'},
        {'Type': 'Data', 'Codec': 'bin'},
      ],
    }, index: 0);

    expect(source.audioTracks, isEmpty);
    expect(source.subtitleTracks, isEmpty);
  });

  test('replaces generic home source labels with a version ordinal', () {
    final source = PlaybackMediaSource.fromJson({
      'Id': 'source-1',
      'Name': 'Home',
      'Height': 1080,
    }, index: 1);

    expect(source.label, '版本 2');
  });

  test('preserves populated technical stream values for the detail cards', () {
    final source = PlaybackMediaSource.fromJson({
      'Id': 'source-technical',
      'Width': 3840,
      'Height': 2160,
      'VideoCodec': 'hevc',
      'VideoProfile': 'Main 10',
      'VideoRange': 'HDR10',
      'VideoColorSpace': 'bt2020nc',
      'VideoBitDepth': 10,
      'VideoPixelFormat': 'yuv420p10le',
      'VideoFrameRate': 23.976,
      'MediaStreams': [
        {
          'Type': 'Video',
          'Codec': 'hevc',
          'Profile': 'Main 10',
          'BitDepth': 10,
          'ColorSpace': 'bt2020nc',
          'PixelFormat': 'yuv420p10le',
          'RealFrameRate': 23.976,
        },
        {
          'Type': 'Audio',
          'DisplayTitle': 'English Dolby Atmos',
          'Codec': 'eac3',
          'BitRate': 768000,
          'SampleRate': 48000,
          'BitDepth': 24,
          'ChannelLayout': '5.1',
        },
        {
          'Type': 'Subtitle',
          'DisplayTitle': 'English SDH',
          'Codec': 'subrip',
          'IsDefault': true,
        },
      ],
    }, index: 0);

    expect(source.width, 3840);
    expect(source.height, 2160);
    expect(source.videoProfile, 'Main 10');
    expect(source.videoRange, 'HDR10');
    expect(source.videoColorSpace, 'bt2020nc');
    expect(source.videoBitDepth, 10);
    expect(source.videoPixelFormat, 'yuv420p10le');
    expect(source.videoFrameRate, 23.976);
    expect(source.audioTracks.single.bitrate, 768000);
    expect(source.audioTracks.single.sampleRate, 48000);
    expect(source.audioTracks.single.bitDepth, 24);
    expect(source.subtitleTracks.single.isDefault, isTrue);
  });

  test(
    'applies explicit version preferences without changing source metadata',
    () {
      PlaybackMediaSource source(String id, int height, bool direct) =>
          PlaybackMediaSource(
            id: id,
            label: id,
            height: height,
            supportsDirectPlay: direct,
          );
      final values = [
        source('low-direct', 720, true),
        source('high-transcode', 2160, false),
        source('mid-direct', 1080, true),
      ];

      expect(
        PlaybackMediaSourceSorter.sort(
          values,
          preference: PlaybackVersionPreference.highestQuality,
        ).map((value) => value.id),
        ['high-transcode', 'mid-direct', 'low-direct'],
      );
      expect(
        PlaybackMediaSourceSorter.sort(
          values,
          preference: PlaybackVersionPreference.directPlay,
        ).map((value) => value.id),
        ['low-direct', 'mid-direct', 'high-transcode'],
      );
      expect(
        PlaybackMediaSourceSorter.sort(
          values,
          preference: PlaybackVersionPreference.serverOrder,
        ).map((value) => value.id),
        ['low-direct', 'high-transcode', 'mid-direct'],
      );
    },
  );
}
