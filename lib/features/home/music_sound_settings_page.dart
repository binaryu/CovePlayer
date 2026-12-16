import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../app/cove_localizations.dart';
import '../../app/cove_settings.dart';
import '../../core/storage/app_preferences.dart';

class MusicSoundSettingsPage extends StatelessWidget {
  const MusicSoundSettingsPage({super.key, required this.preferences});

  final AppPreferences preferences;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: preferences,
    builder: (context, _) {
      final sound = preferences.musicSoundPreferences;
      const frequencies = ['60 Hz', '230 Hz', '910 Hz', '3.6 kHz', '14 kHz'];
      return CoveSettingsPage(
        title: context.l10n.text('音乐音效'),
        children: [
          CoveSettingsSection(
            children: [
              CoveSettingsSwitchTile(
                icon: Icons.graphic_eq_outlined,
                title: context.l10n.text('均衡器'),
                value: sound.equalizerEnabled,
                onChanged: (enabled) => preferences.setMusicSoundPreferences(
                  sound.copyWith(equalizerEnabled: enabled),
                ),
              ),
              if (sound.equalizerEnabled) ...[
                for (var index = 0; index < frequencies.length; index++)
                  CoveSettingsSliderTile(
                    icon: Icons.tune_outlined,
                    title: frequencies[index],
                    value: sound.bandGains[index].toDouble(),
                    min: -12,
                    max: 12,
                    divisions: 24,
                    valueLabel: '${sound.bandGains[index]} dB',
                    onChanged: (value) {
                      final gains = [...sound.bandGains];
                      gains[index] = value.round();
                      preferences.setMusicSoundPreferences(
                        sound.copyWith(bandGains: gains),
                      );
                    },
                  ),
                CoveSettingsSliderTile(
                  icon: Icons.speaker_outlined,
                  title: context.l10n.text('低音增强'),
                  value: sound.bassBoost.toDouble(),
                  min: 0,
                  max: 1000,
                  divisions: 20,
                  valueLabel: '${(sound.bassBoost / 10).round()}%',
                  onChanged: (value) => preferences.setMusicSoundPreferences(
                    sound.copyWith(bassBoost: value.round()),
                  ),
                ),
              ],
            ],
          ),
          CoveSettingsSection(
            children: [
              if (defaultTargetPlatform == TargetPlatform.android &&
                  preferences.playerEngine != PlayerEnginePreference.mpv)
                CoveSettingsSwitchTile(
                  icon: Icons.spatial_audio_off_outlined,
                  title: context.l10n.text('空间音频'),
                  subtitle: context.l10n.text('由系统空间音频能力决定实际效果'),
                  value: sound.spatialAudioEnabled,
                  onChanged: (enabled) => preferences.setMusicSoundPreferences(
                    sound.copyWith(spatialAudioEnabled: enabled),
                  ),
                ),
              CoveSettingsChoiceTile<MusicChannelMode>(
                icon: Icons.speaker_group_outlined,
                title: context.l10n.text('声道'),
                value: sound.channelMode,
                choices: [
                  CoveSettingsChoice(
                    value: MusicChannelMode.stereo,
                    label: context.l10n.text('立体声'),
                  ),
                  CoveSettingsChoice(
                    value: MusicChannelMode.left,
                    label: context.l10n.text('仅左声道'),
                  ),
                  CoveSettingsChoice(
                    value: MusicChannelMode.right,
                    label: context.l10n.text('仅右声道'),
                  ),
                ],
                onSelected: (mode) => preferences.setMusicSoundPreferences(
                  sound.copyWith(channelMode: mode),
                ),
              ),
              CoveSettingsSliderTile(
                icon: Icons.surround_sound_outlined,
                title: context.l10n.text('左右平衡'),
                value: sound.balance.toDouble(),
                min: -100,
                max: 100,
                divisions: 40,
                valueLabel: sound.balance == 0
                    ? context.l10n.text('居中')
                    : sound.balance < 0
                    ? 'L ${-sound.balance}%'
                    : 'R ${sound.balance}%',
                onChanged: (value) => preferences.setMusicSoundPreferences(
                  sound.copyWith(balance: value.round()),
                ),
              ),
              CoveSettingsSliderTile(
                icon: Icons.volume_up_outlined,
                title: context.l10n.text('预增益'),
                description: context.l10n.text('正增益可能削波；Android 需要系统音效支持'),
                value: sound.preampDb.toDouble(),
                min: -12,
                max: 12,
                divisions: 24,
                valueLabel:
                    '${sound.preampDb > 0 ? '+' : ''}${sound.preampDb} dB',
                onChanged: (value) => preferences.setMusicSoundPreferences(
                  sound.copyWith(preampDb: value.round()),
                ),
              ),
              CoveSettingsSwitchTile(
                icon: Icons.fast_forward_outlined,
                title: context.l10n.text('跳过静音'),
                value: sound.skipSilence,
                onChanged: (value) => preferences.setMusicSoundPreferences(
                  sound.copyWith(skipSilence: value),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}
